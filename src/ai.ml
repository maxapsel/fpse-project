type choice =
  | No_action_required
  | Chosen_action of Battle.action
  | Chosen_replacement of Types.team_slot

type selection = { choice : choice; next_rng : Rng.t }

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
  let { Types.member1; member2; member3; member4; member5; member6 } =
    team.members
  in
  [ member1; member2; member3; member4; member5; member6 ]
  |> List.fold_left (fun total pokemon -> total +. combatant_value pokemon) 0.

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

module Battle_model = struct
  type state = Battle.t
  type action = Act of Battle.action | Replace of Types.team_slot
  type key = Battle.battle_view

  let key = Battle.view

  let legal_actions battle =
    match Battle.legal_replacements battle ~side:Opponent with
    | _ :: _ as slots -> List.map (fun slot -> Replace slot) slots
    | [] ->
        Battle.legal_actions battle ~side:Opponent
        |> List.map (fun action -> Act action)

  let evaluate = evaluate

  let get = function
    | Ok value -> value
    | Error error -> raise (Model_failed error)

  let uniform ?(total = 1.) choices =
    let probability = total /. float_of_int (List.length choices) in
    List.map (fun choice -> Battle.weighted probability choice) choices

  (* The player is expected to attack: 90% of the weight is spread evenly over
     their moves and 10% over everything else. Expecting each legal action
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
    match others with
    | [] -> uniform attacks
    | _ :: _ ->
        uniform ~total:(1. -. non_attack_share) attacks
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
                 Types.team_slot Types.weighted_outcome)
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

module Battle_search = Search.Make (Battle_model)

(* Medium is the search cut off after one round: the greedy choice. A forced
   replacement takes no round, so when the AI owes one it searches one step
   further and judges each replacement by the round that follows. *)
let medium ~rng battle =
  let depth =
    match Battle.legal_replacements battle ~side:Opponent with
    | [] -> 1
    | _ :: _ -> 2
  in
  match Battle_search.best_action ~max_depth:(Depth depth) battle with
  | Ok { action = Act action; _ } ->
      Ok { choice = Chosen_action action; next_rng = rng }
  | Ok { action = Replace slot; _ } ->
      Ok { choice = Chosen_replacement slot; next_rng = rng }
  | Error Search.No_legal_action ->
      Ok { choice = No_action_required; next_rng = rng }
  | Error error -> Error (Search_failed error)
  | exception Model_failed error -> Error (Battle_model_failed error)

let choose ~(difficulty : Types.difficulty) ~(rng : Rng.t) (battle : Battle.t) :
    (selection, error) result =
  match difficulty with
  | Hard -> failwith "unimplemented"
  | Medium -> medium ~rng battle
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
      | [] -> Ok { choice = No_action_required; next_rng = rng }
      | choices -> (
          let probability = 1. /. float_of_int (List.length choices) in
          let outcomes =
            List.map (fun outcome -> { Types.outcome; probability }) choices
          in
          match Rng.sample rng outcomes with
          | Some { sampled_value; next_rng } ->
              Ok { choice = sampled_value; next_rng }
          | None -> Error (Search_failed Search.No_legal_action)))
