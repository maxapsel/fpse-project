type choice =
  | No_action_required
  | Chosen_action of Battle.action
  | Chosen_replacement of Team.Roster.slot

type error =
  | Search_failed of Search.error
  | Battle_model_failed of Battle.action_error

(* Evaluation, from the AI's (opponent side's) point of view. A finished battle
   is worth far more than any material difference, and the round it ends on is
   subtracted so that winning sooner (and losing later) is better; otherwise a
   deep search sees no reason not to waste a turn before a certain win.
   Otherwise each living Pokémon is worth a small bonus plus its HP fraction,
   less a penalty for its condition, and the value is the AI's total minus the
   player's.

   The bonus breaks ties toward knockouts. It must stay small: at 0.5 the AI
   kept switching to keep low-HP Pokémon alive, and lost more often (in 200
   simulated games against a player who always uses their most damaging move,
   about 50% wins against 60% at 0.1). *)

let win_value = 1000.
let alive_bonus = 0.1

let condition_penalty : Battle.condition -> float = function
  | None -> 0.
  | Some (Burn | Poisoned | Drowsiness) -> 0.1
  | Some Paralysis -> 0.15
  | Some (Freeze | Sleep _) -> 0.2

let combatant_value (pokemon : Battle.combatant) =
  if Battle.fainted pokemon then 0.
  else
    let (Types.HP hp) = pokemon.current_hp in
    let (Types.HP max_hp) = pokemon.maximum_hp in
    alive_bonus
    +. (float_of_int hp /. float_of_int max_hp)
    -. condition_penalty pokemon.condition

let team_value (team : Battle.team_view) =
  Team.Roster.fold_left
    (fun total pokemon -> total +. combatant_value pokemon)
    0. team.members

let evaluate battle =
  let view = Battle.view battle in
  let (RoundNumber round) = view.round_number in
  Search.Value
    (match view.phase with
    | Finished (Winner Opponent) -> win_value -. float_of_int round
    | Finished (Winner Player) -> float_of_int round -. win_value
    | Finished (Draw _) -> 0.
    | Choosing_actions | Replacing _ ->
        team_value view.opponent_team -. team_value view.player_team)

(* The battle as a Search.MODEL. Every state handed to the search is one where
   the AI acts next or the battle is over. The AI cannot see the player's
   choice, so the player's actions and forced replacements are chance outcomes. *)

exception Model_failed of Battle.action_error

(* [total] spread over [choices] in proportion to [weights]. *)
let weighted ?(total = 1.) weights choices =
  let sum = List.fold_left ( +. ) 0. weights in
  List.map2
    (fun weight choice -> Battle.weighted (total *. weight /. sum) choice)
    weights choices

let uniform ?total choices =
  weighted ?total (List.map (fun _ -> 1.) choices) choices

(* A difficulty's strategy: how likely the player is to pick each of their
   attacks (as relative weights), and how a position is scored. *)
module type STRATEGY = sig
  val attack_weights : Battle.t -> Battle.action list -> float list
  val evaluate : Battle.t -> Search.value
end

(* Medium: every attack is equally likely, and a position is worth its HP. *)
module Medium_strategy : STRATEGY = struct
  let attack_weights _ attacks = List.map (fun _ -> 1.) attacks
  let evaluate = evaluate
end

(* What a move can do, worked out once per turn. Species, moves and stats
   never change during a battle, so the damage each Pokémon's move does to
   each Pokémon on the other team is the same at every position the search
   visits. *)
type move_threat =
  | Status_threat of { accuracy : float }
  | Damage_threat of { accuracy : float; damage : float Team.Roster.t }
      (** Damage against each member of the other team, by roster slot. *)

type threat_table = {
  ai_moves : move_threat Types.move_slots Team.Roster.t;
  player_moves : move_threat Types.move_slots Team.Roster.t;
}

let move_threats battle ~(attackers : Battle.team_view)
    ~(defenders : Battle.team_view) =
  Team.Roster.map
    (fun (attacker : Battle.combatant) ->
      let threat slot =
        let move = Battle.catalog_move battle attacker slot in
        let accuracy =
          match move.accuracy with
          | Always_hits -> 1.
          | Hit_chance { probability } -> probability
        in
        match move.kind with
        | Status_move -> Status_threat { accuracy }
        | Damaging { damage_class; power = MovePower power } ->
            let damage =
              Team.Roster.map
                (fun defender ->
                  Battle.damage
                    (Battle.species_of battle attacker)
                    (Battle.species_of battle defender)
                    ~damage_class ~power ~element:(Some move.element))
                defenders.members
            in
            Damage_threat { accuracy; damage }
      in
      {
        Types.move1 = threat MoveSlot1;
        move2 = threat MoveSlot2;
        move3 = threat MoveSlot3;
        move4 = threat MoveSlot4;
      })
    attackers.members

let threat_table battle =
  let ai = Battle.team_for battle Opponent in
  let player = Battle.team_for battle Player in
  {
    ai_moves = move_threats battle ~attackers:ai ~defenders:player;
    player_moves = move_threats battle ~attackers:player ~defenders:ai;
  }

(* A status move counts as a fair threat while its target has no condition and
   as none once it has one. *)
let status_threat = 0.3

(* The share of the defending active Pokémon's remaining HP that the attacking
   active Pokémon's move in [slot] is expected to remove (at most all of it),
   allowing for accuracy. *)
let active_threat table battle ~(side : Types.side) slot =
  let attacking = Battle.team_for battle side in
  let defending = Battle.team_for battle (Battle.other_side side) in
  let moves =
    match side with Opponent -> table.ai_moves | Player -> table.player_moves
  in
  let defender = Battle.active defending in
  match
    Types.move_at (Team.Roster.get moves ~slot:attacking.active_pokemon) ~slot
  with
  | Status_threat { accuracy } -> (
      match defender.condition with
      | None -> accuracy *. status_threat
      | Some _ -> 0.)
  | Damage_threat { accuracy; damage } ->
      let (Types.HP hp) = defender.current_hp in
      let damage = Team.Roster.get damage ~slot:defending.active_pokemon in
      accuracy *. Float.min 1. (damage /. float_of_int (max 1 hp))

(* The biggest threat among the moves the attacking active Pokémon still has
   PP for. *)
let best_threat table battle ~side =
  let attacker = Battle.active (Battle.team_for battle side) in
  List.fold_left
    (fun best slot ->
      let { Battle.remaining_pp = PP pp; _ } =
        Types.move_at attacker.moves ~slot
      in
      if pp > 0 then Float.max best (active_threat table battle ~side slot)
      else best)
    0.
    [ Types.MoveSlot1; MoveSlot2; MoveSlot3; MoveSlot4 ]

module type THREATS = sig
  val table : threat_table
end

(* Hard: a player who means to win picks the attacks that hurt most, so each
   attack is weighted by its threat to the AI's active Pokémon, with a small
   floor that keeps every attack possible.

   Hard's evaluation adds what the HP count misses. Each unused item is worth
   [item_value] (the AI's minus the player's), so an item is spent only when it
   does more than that, not wasted on a scratch. And the active matchup is worth
   [matchup_weight] times the difference between the two sides' best threats,
   so standing in a bad type matchup costs something before the damage lands.

   Threats come from a table built once per turn, so Hard applies this functor
   afresh for each decision. *)
module Hard_strategy (Threats : THREATS) : STRATEGY = struct
  let floor = 0.05
  let item_value = 0.1
  let matchup_weight = 0.2

  let attack_weights battle attacks =
    List.map
      (fun (action : Battle.action) ->
        floor
        +.
        match action with
        | Use_move slot -> active_threat Threats.table battle ~side:Player slot
        | Use_struggle | Switch_to _ | Use_item _ -> 1.)
      attacks

  let available_items (team : Battle.team_view) =
    Team.Bag.fold_left
      (fun count -> function
        | Battle.Available _ -> count + 1 | Used _ -> count)
      0 team.bag

  let evaluate battle =
    let (Search.Value value) = evaluate battle in
    let view = Battle.view battle in
    match view.phase with
    | Finished _ -> Search.Value value
    | Choosing_actions | Replacing _ ->
        let items =
          item_value
          *. float_of_int
               (available_items view.opponent_team
               - available_items view.player_team)
        in
        let matchup =
          if
            Battle.fainted (Battle.active view.opponent_team)
            || Battle.fainted (Battle.active view.player_team)
          then 0.
          else
            matchup_weight
            *. (best_threat Threats.table battle ~side:Opponent
               -. best_threat Threats.table battle ~side:Player)
        in
        Search.Value (value +. items +. matchup)
end

(* The AI's move in the search: a round's action or a forced replacement. *)
type model_action = Act of Battle.action | Replace of Team.Roster.slot

module Battle_model (Strategy : STRATEGY) = struct
  type state = Battle.t
  type action = model_action

  let legal_actions battle =
    match Battle.legal_replacements battle ~side:Opponent with
    | _ :: _ as slots -> List.map (fun slot -> Replace slot) slots
    | [] ->
        Battle.legal_actions battle ~side:Opponent
        |> List.map (fun action -> Act action)

  let evaluate = Strategy.evaluate

  let get = function
    | Ok value -> value
    | Error error -> raise (Model_failed error)

  (* The player is expected to attack: 90% of the weight goes to their moves,
     shared as [Strategy] predicts, and 10% evenly to everything else. Expecting each legal action
     equally often (mostly switches, early on) made the AI switch too freely,
     and it lost more often (about 50% wins against 60%, in the same games as
     the evaluation's bonus). *)
  let non_attack_share = 0.1

  let player_actions battle =
    let attacks, others =
      Battle.legal_actions battle ~side:Player
      |> List.partition (function
        | Battle.Use_move _ | Use_struggle -> true
        | Switch_to _ | Use_item _ -> false)
    in
    let attack_share =
      match others with [] -> 1. | _ :: _ -> 1. -. non_attack_share
    in
    weighted ~total:attack_share
      (Strategy.attack_weights battle attacks)
      attacks
    @ uniform ~total:non_attack_share others

  (* If the player owes a replacement, branch on each choice. When both sides
     owe one, the player replaces first, as in the game flow; the AI then
     chooses with the player's new Pokémon in view. *)
  let settle
      ({ outcome = battle; probability } : Battle.t Types.weighted_outcome) =
    match (Battle.view battle).phase with
    | Replacing (Player_replacement | Both_replacements) ->
        Battle.legal_replacements battle ~side:Player
        |> uniform
        |> List.map
             (fun
               ({ outcome = replacement_slot; probability = chance } :
                 Team.Roster.slot Types.weighted_outcome)
             ->
               let resolution =
                 get (Battle.replace battle ~side:Player ~replacement_slot)
               in
               Battle.weighted (probability *. chance)
                 resolution.resulting_battle)
    | Choosing_actions | Replacing Opponent_replacement | Finished _ ->
        [ Battle.weighted probability battle ]

  let outcomes battle ~action =
    let results =
      match action with
      | Replace replacement_slot ->
          let resolution =
            get (Battle.replace battle ~side:Opponent ~replacement_slot)
          in
          [ Battle.weighted 1. resolution.resulting_battle ]
      | Act opponent_action ->
          player_actions battle
          |> List.concat_map
               (fun
                 ({ outcome = player_action; probability } :
                   Battle.action Types.weighted_outcome)
               ->
                 Battle.round_outcomes battle { player_action; opponent_action }
                 |> get
                 |> List.map
                      (fun
                        ({ outcome; probability = chance } :
                          Battle.resolution Types.weighted_outcome)
                      ->
                        Battle.weighted (probability *. chance)
                          outcome.resulting_battle))
    in
    List.concat_map settle results
    |> List.map (fun { Types.outcome; probability } ->
        { Search.state = outcome; probability })
end

module Medium_search = Search.Make (Battle_model (Medium_strategy))

(* Run a search and turn its decision into a choice. *)
let decide search =
  match search () with
  | Ok { Search.action = Act action; _ } -> Ok (Chosen_action action)
  | Ok { action = Replace slot; _ } -> Ok (Chosen_replacement slot)
  | Error Search.No_legal_action -> Ok No_action_required
  | Error error -> Error (Search_failed error)
  | exception Model_failed error -> Error (Battle_model_failed error)

(* A forced replacement takes no round, so a search that starts with one needs
   an extra step to see the round that follows. *)
let replacement_step battle =
  match Battle.legal_replacements battle ~side:Opponent with
  | [] -> 0
  | _ :: _ -> 1

(* Medium is the search cut off after one round: the greedy choice. *)
let medium battle =
  decide (fun () ->
      Medium_search.best_action
        ~max_depth:(Depth (1 + replacement_step battle))
        battle)

(* Hard looks as many rounds ahead as the node budget allows, up to
   [hard_rounds]. Each round multiplies the tree by every pair of actions and
   every roll, so a busy midgame usually stops at two rounds while an endgame
   with few options can see further. The budget keeps every turn quick. *)
let hard_rounds = 4
let hard_budget = Search.NodeBudget 100_000

let hard battle =
  decide (fun () ->
      let module Threats = struct
        let table = threat_table battle
      end in
      let module Hard_search = Search.Make (Battle_model (Hard_strategy (Threats)))
      in
      Hard_search.best_action
        ~max_depth:(Depth (hard_rounds + replacement_step battle))
        ~max_nodes:hard_budget battle)

let choose ~(difficulty : Types.difficulty) (battle : Battle.t) :
    (choice, error) result Rng.t =
  match difficulty with
  | Hard -> Rng.return (hard battle)
  | Medium -> Rng.return (medium battle)
  | Easy -> (
      let choices =
        match Battle.legal_replacements battle ~side:Opponent with
        | [] ->
            Battle.legal_actions battle ~side:Opponent
            |> List.filter_map (function
              | (Battle.Use_move _ | Use_struggle) as action ->
                  Some (Chosen_action action)
              | Switch_to _ | Use_item _ -> None)
        | slots -> List.map (fun slot -> Chosen_replacement slot) slots
      in
      match choices with
      | [] -> Rng.return (Ok No_action_required)
      | choices ->
          let outcomes = uniform choices in
          Rng.map (Rng.sample outcomes) (function
            | Some choice -> Ok choice
            | None -> Error (Search_failed Search.No_legal_action)))
