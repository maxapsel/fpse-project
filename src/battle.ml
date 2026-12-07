type condition =
  | Healthy
  | Burned
  | Frozen
  | Paralyzed
  | Poisoned
  | Drowsy
  | Asleep of { remaining_turns : Types.sleep_turns }

type move_state = { move_id : Types.move_id; remaining_pp : Types.pp }

type combatant = {
  species_id : Types.species_id;
  current_hp : Types.hp;
  maximum_hp : Types.hp;
  condition : condition;
  moves : move_state Types.move_slots;
}

type bag_entry = Available of Types.item_id | Used of Types.item_id

type team_view = {
  members : combatant Types.team_slots;
  active_pokemon : Types.team_slot;
  bag : bag_entry Types.bag_slots;
}

type required_replacements =
  | Player_replacement
  | Opponent_replacement
  | Both_replacements

type draw_reason = Both_teams_fainted | Round_limit_reached
type outcome = Winner of Types.side | Draw of draw_reason

type phase =
  | Choosing_actions
  | Replacing of required_replacements
  | Finished of outcome

type battle_view = {
  round_number : Types.round_number;
  player_team : team_view;
  opponent_team : team_view;
  phase : phase;
}

type t = { catalog : Catalog.t; state : battle_view }

type item_target =
  | Pokemon_target of Types.team_slot
  | Move_target of {
      pokemon_slot : Types.team_slot;
      move_slot : Types.move_slot;
    }

type action =
  | Use_move of Types.move_slot
  | Switch_to of Types.team_slot
  | Use_item of { bag_slot : Types.bag_slot; target : item_target }
  | Use_struggle

type used_move = Catalog_move of Types.move_id | Struggle_move
type skip_reason = Frozen_solid | Fully_paralyzed | Fast_asleep | User_fainted

type event =
  | Move_used of { user : Types.pokemon_ref; move : used_move }
  | Move_missed of { user : Types.pokemon_ref; move : used_move }
  | HP_changed of { pokemon : Types.pokemon_ref; new_hp : Types.hp }
  | Condition_changed of {
      pokemon : Types.pokemon_ref;
      new_condition : condition;
    }
  | Pokemon_switched of {
      side : Types.side;
      from_slot : Types.team_slot;
      to_slot : Types.team_slot;
    }
  | Item_used of {
      user_side : Types.side;
      bag_slot : Types.bag_slot;
      item : Types.item_id;
      target : item_target;
    }
  | Action_skipped of { pokemon : Types.pokemon_ref; reason : skip_reason }
  | Pokemon_fainted of Types.pokemon_ref
  | Battle_ended of outcome

type round_actions = { player_action : action; opponent_action : action }
type resolution = { resulting_battle : t; events : event list }

type action_error =
  | Wrong_phase of { actual_phase : phase }
  | Illegal_action of { side : Types.side; attempted : action }
  | Illegal_replacement of { side : Types.side; slot : Types.team_slot }

let create catalog ~player ~opponent =
  let make_team team =
    let member slot =
      let species_id = Team.member team ~slot in
      let species = Option.get (Catalog.species catalog species_id) in
      let move slot =
        let move_id = Types.move_at species.moves ~slot in
        let move = Option.get (Catalog.move catalog move_id) in
        { move_id; remaining_pp = move.max_pp }
      in
      let moves =
        Types.
          {
            move1 = move Types.Move1;
            move2 = move Types.Move2;
            move3 = move Types.Move3;
            move4 = move Types.Move4;
          }
      in
      let maximum_hp = species.base_stats.hp in
      {
        species_id;
        current_hp = maximum_hp;
        maximum_hp;
        condition = Healthy;
        moves;
      }
    in
    let item slot = Available (Team.item team ~slot) in
    {
      members =
        Types.
          {
            member1 = member TeamSlot1;
            member2 = member TeamSlot2;
            member3 = member TeamSlot3;
            member4 = member TeamSlot4;
            member5 = member TeamSlot5;
            member6 = member TeamSlot6;
          };
      active_pokemon = Types.TeamSlot1;
      bag =
        Types.
          {
            item1 = item BagSlot1;
            item2 = item BagSlot2;
            item3 = item BagSlot3;
            item4 = item BagSlot4;
            item5 = item BagSlot5;
            item6 = item BagSlot6;
          };
    }
  in
  {
    catalog;
    state =
      {
        round_number = Types.RoundNumber 1;
        player_team = make_team player;
        opponent_team = make_team opponent;
        phase = Choosing_actions;
      };
  }

let view battle = battle.state

let other_side = function
  | Types.Player -> Types.Opponent
  | Types.Opponent -> Types.Player

let team_for battle = function
  | Types.Player -> battle.state.player_team
  | Types.Opponent -> battle.state.opponent_team

let with_team battle side team =
  let state =
    match side with
    | Types.Player -> { battle.state with player_team = team }
    | Types.Opponent -> { battle.state with opponent_team = team }
  in
  { battle with state }

let active team = Types.team_at team.members ~slot:team.active_pokemon

let update_active battle side update =
  let team = team_for battle side in
  let member = update (active team) in
  let members =
    match team.active_pokemon with
    | Types.TeamSlot1 -> { team.members with member1 = member }
    | Types.TeamSlot2 -> { team.members with member2 = member }
    | Types.TeamSlot3 -> { team.members with member3 = member }
    | Types.TeamSlot4 -> { team.members with member4 = member }
    | Types.TeamSlot5 -> { team.members with member5 = member }
    | Types.TeamSlot6 -> { team.members with member6 = member }
  in
  with_team battle side { team with members }

let fainted combatant = combatant.current_hp = Types.HP 0

let bench team =
  Types.
    [
      team.members.member1;
      team.members.member2;
      team.members.member3;
      team.members.member4;
      team.members.member5;
      team.members.member6;
    ]
  |> List.filter (fun slot ->
      slot <> team.active_pokemon
      && not (fainted (Types.team_at team.members ~slot)))

let catalog_move battle pokemon slot =
  let state = Types.move_at pokemon.moves ~slot in
  Option.get (Catalog.move battle.catalog state.move_id)

let legal_actions battle ~side =
  match battle.state.phase with
  | Replacing _ | Finished _ -> []
  | Choosing_actions ->
      let team = team_for battle side in
      let pokemon = active team in
      let moves =
        Types.[ MoveSlot1; MoveSlot2; MoveSlot3; MoveSlot4 ]
        |> List.filter_map (fun slot ->
            let { remaining_pp = Types.PP; _ } =
              Types.move_at pokemon.moves ~slot
            in
            match (catalog_move battle pokemon slot).kind with
            | Catalog.Damaging _ when pp > 0 -> Some (Use_move slot)
            | _ -> None)
      in
      let moves = if moves = [] then [ Use_struggle ] else moves in
      moves @ List.map (fun slot -> Switch_to slot) (bench team)

let legal_replacements battle ~side =
  match (battle.state.phase, side) with
  | Replacing Both_replacements, _
  | Replacing Player_replacement, Types.Player
  | Replacing Opponent_replacement, Types.Opponent ->
      bench (team_for battle side)
  | _ -> []

let switch battle side to_slot =
  let team = team_for battle side in
  let from_slot = team.active_pokemon in
  ( with_team battle side { team with active_pokemon = to_slot },
    [ Pokemon_switched { side; from_slot; to_slot } ] )

let pokemon_ref battle side =
  Types.{ side; slot = (team_for battle side).active_pokemon }

let species_of battle pokemon =
  Option.get (Catalog.species battle.catalog pokemon.species_id)

type action_category = Move | Switch

type order_key = {
  category : action_category;
  priority : Catalog.priority;
  speed : Types.speed;
}

let order_key battle side action =
  let pokemon = active (team_for battle side) in
  let speed = (species_of battle pokemon).stats.speed in
  let category, priority =
    match action with
    | Switch_to _ -> (Switch, Catalog.Priority 0)
    | Use_struggle -> (Move, Catalog.Priority 0)
    | Use_move slot -> (Move, (catalog_move battle pokemon slot).priority)
    | Use_item _ ->
        failwith "unimplemented" (* TODO: handle items/status effects *)
  in
  { category; priority; speed }

let spend_pp pokemon slot =
  let move = Types.move_at pokemon.moves ~slot in
  let (Types.PP pp) = move.remaining_pp in
  let move = { move with remaining_pp = Types.PP (pp - 1) } in
  let moves =
    match slot with
    | Types.MoveSlot1 -> { pokemon.moves with move1 = move }
    | Types.MoveSlot2 -> { pokemon.moves with move2 = move }
    | Types.MoveSlot3 -> { pokemon.moves with move3 = move }
    | Types.MoveSlot4 -> { pokemon.moves with move4 = move }
  in
  { pokemon with moves }

let damage (attacker : Catalog.species) (defender : Catalog.species)
    ~damage_class ~power ~element =
  let attack, defense =
    match damage_class with
    | Catalog.Physical ->
        let (Types.Attack attack) = attack.stats.attack in
        let (Types.Defense defense) = defender.stats.defense in
        (attack, defense)
    | Catalog.Special ->
        let (Types.SpAttack attack) = attacker.stats.sp_attack in
        let (Types.SpDefense defense) = defender.stats.sp_defense in
        (attack, defense)
  in
  let stab, effectiveness =
    match element with
    | None -> (1., 1.)
    | Some element ->
        let same_type =
          match attacker.typing with
          | Types.Mono first -> first = element
          | Types.Dual (first, second) -> first = element || second = element
        in
        let (Catalog.TypeMultiplier effectiveness) =
          Catalog.effectiveness ~attacking:element ~defending:defender.typing
        in
        ((if same_type then 1.5 else 1.), effectiveness)
  in
  if effectiveness = 0. then 0.
  else
    let base =
      floor
        (22. *. float_of_int power *. float_of_int attack
       /. float_of_int defense /. 50.)
      +. 2.
    in
    max 1. (floor (base *. stab *. effectiveness))

let hit battle side ~damage_class ~power ~element =
  let target_side = other_side side in
  let attacker = active (team_for battle side) in
  let defender = active (team_for battle target_side) in
  let amount =
    damage
      (species_of battle attacker)
      (species_of battle defender)
      ~damage_class ~power ~element
  in
  let (Types.HP old_hp) = defender.current_hp in
  if amount = 0. then (battle, [])
  else
    let new_hp =
      Types.HP
        (if amount >= float_of_int old_hp then 0
         else old_hp - int_of_float amount)
    in
    let pokemon = pokemon_ref battle target_side in
    let events = [ HP_changed { pokemon; new_hp } ] in
    let events =
      if new_hp = Types.HP 0 then events @ [ Pokemon_fainted pokemon ]
      else events
    in
    ( update_active battle target_side (fun target ->
          { target with current_hp = new_hp }),
      events )

let weighted probability outcome = Types.{ outcome; probability }

let execute battle side action =
  let pokemon = active (team_for battle side) in
  let user = pokemon_ref battle side in
  if fainted pokemon then
    [
      weighted 1.
        (battle, [ Action_skipped { pokemon = user; reason = User_fainted } ]);
    ]
  else
    match action with
    | Switch_to slot -> [ weighted 1. (switch battle side slot) ]
    | Use_struggle ->
        let battle, events =
          hit battle side ~damage_class:Catalog.Physical ~power:50 ~element:None
        in
        [
          weighted 1.
            (battle, Move_used { user; move = Struggle_move } :: events);
        ]
    | Use_move slot ->
        let move = catalog_move battle pokemon slot in
        let battle =
          update_active battle side (fun pokemon -> spend_pp pokemon slot)
        in
        let used = Catalog_move move.move_id in
        let event = Move_used { user; move = used } in
        let probability =
          match move.accuracy with
          | Catalog.Always_hits -> 1.
          | Catalog.Hit_chance { probability } -> probability
        in
        let misses =
          if probability = 1. then []
          else
            [
              weighted (1. -. probability)
                (battle, [ Move_missed { user; move = used } ]);
            ]
        in
        if probability = 0. then misses
        else
          let hit_battle, events =
            match move.kind with
            | Catalog.Damagine { damage_class; power = Catalog.MovePower power }
              ->
                hit battle side ~damage_class ~power
                  ~element:(Some move.element)
            | Catalog.Status_move ->
                failwith "unimplemented" (* TODO: handle status moves *)
          in
          weighted probability (hit_battle, event :: events) :: misses
    | Use_item _ ->
        failwith "unimplemented" (* TODO: handle items/status effects *)

let replacement_phase battle =
  let needs side = fainted (active (team_for battle side)) in
  match (needs Types.Player, needs Types.Opponent) with
  | true, true -> Replacing Both_replacements
  | true, false -> Replacing Player_replacement
  | false, true -> Replacing Opponent_replacement
  | false, false -> Choosing_actions

let finish_round battle events =
  let defeated side =
    let team = team_for battle side in
    fainted (active team) && bench team = []
  in
  let (Types.RoundNumber round) = battle.state.round_number in
  let phase =
    match (defeated Types.Player, defeated Types.Opponent) with
    | true, true -> Finished (Draw Both_teams_fainted)
    | true, false -> Finished (Winner Types.Opponent)
    | false, true -> Finished (Winner Types.Player)
    | false, false when round >= 200 -> Finished (Draw Round_limit_reached)
    | false, false -> replacement_phase battle
  in
  let round_number, events =
    match phase with
    | Finished outcome ->
        (battle.state.round_number, events @ [ Battle_ended outcome ])
    | _ -> (Types.RoundNumber (round + 1), events)
  in
  {
    resulting_battle =
      { battle with state = { battle.state with phase; round_number } };
    events;
  }

let round_outcomes battle { player_action; opponent_action } =
  let open Types in
  match battle.state.phase with
  | Replacing _ | Finished _ ->
      Error (Wrong_phase { actual_phase = battle.state.phase })
  | Choosing_actions ->
      if not (List.mem player_action (legal_actions battle ~side:Player)) then
        Error (Illegal_action { side = Player; attempted = player_action })
      else if
        not (List.mem opponent_action (legal_actions battle ~side:Opponent))
      then
        Error (Illegal_action { side = Opponent; attempted = opponent_action })
      else
        let player_first =
          ((PLayer, player_action), (Opponent, opponent_action))
        in
        let opponent_first =
          ((Opponent, opponent_action), (Player, player_action))
        in
        let order =
          compare
            (order_key battle Player player_action)
            (order_key battle Opponent opponent_action)
        in
        let orders =
          if order > 0 then [ weighted 1. player_first ]
          else if order < 0 then [ weighted 1. opponent_first ]
          else [ weighted 0.5 player_first; weighted 0.5 opponent_first ]
        in
        let resolve_order
            { probability; outcome = (first, action), (second, reply) } =
          let resolve_reply
              {
                probability = first_weight;
                outcome = after_first, first_events;
              } =
            execute after_first second reply
            |> List.map
                 (fun
                   {
                     probability = second_weight;
                     outcome = after_second, second_events;
                   }
                 ->
                   weighted
                     (probability *. first_weight *. second_weight)
                     (finish_round after_second (first_events @ second_events)))
          in
          List.concat (List.map resolve_reply orders)
        in
        Ok (List.concat (List.map resolve_order orders))

let replace battle ~side ~replacement_slot =
  match battle.state.phase with
  | Choosing_actions | Finished _ ->
      Error (Wrong_phase { actual_phase = battle.state.phase })
  | Replacing _ ->
      if not (List.mem replacement_slot (legal_replacements battle ~side)) then
        Error (Illegal_replacement { side; slot = replacement_slot })
      else
        let battle, events = switch battle side replacement_slot in
        let phase = replacement_phase battle in
        Ok { resulting_battle = { battle with state = { battle.state with phase } }; events }
  
let to_json (_ : t) : Yojson.Safe.t = failwith "unimplemented"

let of_json (_ : Catalog.t) (_ : Yojson.Safe.t) : t option =
  failwith "unimplemented"
