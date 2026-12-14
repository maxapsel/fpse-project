type condition = Types.sleep_turns Types.status option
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
            move1 = move Types.MoveSlot1;
            move2 = move Types.MoveSlot2;
            move3 = move Types.MoveSlot3;
            move4 = move Types.MoveSlot4;
          }
      in
      let maximum_hp = species.stats.hp in
      {
        species_id;
        current_hp = maximum_hp;
        maximum_hp;
        condition = None;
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

let with_member team slot member =
  let members =
    match slot with
    | Types.TeamSlot1 -> { team.members with member1 = member }
    | Types.TeamSlot2 -> { team.members with member2 = member }
    | Types.TeamSlot3 -> { team.members with member3 = member }
    | Types.TeamSlot4 -> { team.members with member4 = member }
    | Types.TeamSlot5 -> { team.members with member5 = member }
    | Types.TeamSlot6 -> { team.members with member6 = member }
  in
  { team with members }

let update_active battle side update =
  let team = team_for battle side in
  with_team battle side
    (with_member team team.active_pokemon (update (active team)))

let fainted combatant = combatant.current_hp = Types.HP 0

let team_slots =
  Types.[ TeamSlot1; TeamSlot2; TeamSlot3; TeamSlot4; TeamSlot5; TeamSlot6 ]

let move_slots = Types.[ MoveSlot1; MoveSlot2; MoveSlot3; MoveSlot4 ]

let bag_slots =
  Types.[ BagSlot1; BagSlot2; BagSlot3; BagSlot4; BagSlot5; BagSlot6 ]

let bench team =
  team_slots
  |> List.filter (fun slot ->
      slot <> team.active_pokemon
      && not (fainted (Types.team_at team.members ~slot)))

let catalog_move battle pokemon slot =
  let state = Types.move_at pokemon.moves ~slot in
  Option.get (Catalog.move battle.catalog state.move_id)

let with_pp pokemon slot remaining_pp =
  let move = { (Types.move_at pokemon.moves ~slot) with remaining_pp } in
  let moves =
    match slot with
    | Types.MoveSlot1 -> { pokemon.moves with move1 = move }
    | Types.MoveSlot2 -> { pokemon.moves with move2 = move }
    | Types.MoveSlot3 -> { pokemon.moves with move3 = move }
    | Types.MoveSlot4 -> { pokemon.moves with move4 = move }
  in
  { pokemon with moves }

let ailment_of_condition condition =
  Option.map Types.ailment_of_status condition

(* A fraction of a Pokémon's HP, rounded down. *)
let hp_fraction (Types.HP hp) fraction = Utils.Fraction.scale hp fraction

let restore_hp pokemon amount =
  let (Types.HP current) = pokemon.current_hp in
  let (Types.HP maximum) = pokemon.maximum_hp in
  if current = 0 || current >= maximum || amount <= 0 then None
  else
    Some
      {
        pokemon with
        current_hp = Types.HP (current + min amount (maximum - current));
      }

let available_item battle team bag_slot =
  match Types.bag_at team.bag ~slot:bag_slot with
  | Available id -> Catalog.item battle.catalog id
  | Used _ -> None

let item_update battle team item_effect target =
  let slot =
    match target with
    | Pokemon_target slot | Move_target { pokemon_slot = slot; _ } -> slot
  in
  let pokemon = Types.team_at team.members ~slot in
  let updated =
    match (item_effect, target) with
    | Catalog.Restore_hp (Types.HP amount), Pokemon_target _ ->
        restore_hp pokemon amount
    | Cure ailment, Pokemon_target _
      when ailment_of_condition pokemon.condition = Some ailment ->
        Some { pokemon with condition = None }
    | Revive { fraction_of_max_hp }, Pokemon_target _ when fainted pokemon ->
        let hp = max 1 (hp_fraction pokemon.maximum_hp fraction_of_max_hp) in
        Some { pokemon with current_hp = Types.HP hp }
    | Restore_pp (Types.PP amount), Move_target { move_slot; _ } ->
        let (Types.PP current) =
          (Types.move_at pokemon.moves ~slot:move_slot).remaining_pp
        in
        let (Types.PP maximum) =
          (catalog_move battle pokemon move_slot).max_pp
        in
        if current >= maximum then None
        else
          let pp = Types.PP (current + min amount (maximum - current)) in
          Some (with_pp pokemon move_slot pp)
    | _ -> None
  in
  Option.map (fun updated -> (slot, updated)) updated

let legal_items battle team =
  bag_slots
  |> List.concat_map (fun bag_slot ->
      match available_item battle team bag_slot with
      | None -> []
      | Some item ->
          team_slots
          |> List.concat_map (fun pokemon_slot ->
              let targets =
                match item.item_effect with
                | Catalog.Restore_pp _ ->
                    List.map
                      (fun move_slot -> Move_target { pokemon_slot; move_slot })
                      move_slots
                | _ -> [ Pokemon_target pokemon_slot ]
              in
              List.filter_map
                (fun target ->
                  Option.map
                    (fun _ -> Use_item { bag_slot; target })
                    (item_update battle team item.item_effect target))
                targets))

let legal_actions battle ~side =
  match battle.state.phase with
  | Replacing _ | Finished _ -> []
  | Choosing_actions ->
      let team = team_for battle side in
      let pokemon = active team in
      let moves =
        move_slots
        |> List.filter_map (fun slot ->
            let { remaining_pp = Types.PP pp; _ } =
              Types.move_at pokemon.moves ~slot
            in
            if pp > 0 then Some (Use_move slot) else None)
      in
      let moves = if moves = [] then [ Use_struggle ] else moves in
      moves
      @ List.map (fun slot -> Switch_to slot) (bench team)
      @ legal_items battle team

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

type action_category = Move | Item | Switch

type order_key = {
  category : action_category;
  priority : Catalog.priority;
  speed : Types.speed * int;
}

let order_key battle side action =
  let pokemon = active (team_for battle side) in
  let (Types.Speed speed) = (species_of battle pokemon).stats.speed in
  let speed, quarter_units =
    match pokemon.condition with
    | Some (Types.Paralysis | Types.Drowsiness) ->
        (* Keep the fractional speed for ties without scaling the whole stat. *)
        let quarters = speed mod 4 * 3 in
        ((speed / 4 * 3) + (quarters / 4), quarters mod 4)
    | _ -> (speed, 0)
  in
  let category, priority =
    match action with
    | Switch_to _ -> (Switch, Catalog.Priority 0)
    | Use_struggle -> (Move, Catalog.Priority 0)
    | Use_move slot -> (Move, (catalog_move battle pokemon slot).priority)
    | Use_item _ -> (Item, Catalog.Priority 0)
  in
  { category; priority; speed = (Types.Speed speed, quarter_units) }

let spend_pp pokemon slot =
  let (Types.PP pp) = (Types.move_at pokemon.moves ~slot).remaining_pp in
  with_pp pokemon slot (Types.PP (pp - 1))

let damage (attacker : Catalog.species) (defender : Catalog.species)
    ~damage_class ~power ~element =
  let attack, defense =
    match damage_class with
    | Catalog.Physical ->
        let (Types.Attack attack) = attacker.stats.attack in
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

let change_active_hp battle side new_hp =
  let pokemon = pokemon_ref battle side in
  let events = [ HP_changed { pokemon; new_hp } ] in
  let events =
    if new_hp = Types.HP 0 then events @ [ Pokemon_fainted pokemon ] else events
  in
  ( update_active battle side (fun target -> { target with current_hp = new_hp }),
    events )

let change_condition battle side new_condition =
  let pokemon = pokemon_ref battle side in
  ( update_active battle side (fun target ->
        { target with condition = new_condition }),
    [ Condition_changed { pokemon; new_condition } ] )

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
  let amount =
    if defender.condition = Some Types.Drowsiness then floor (amount *. 1.33)
    else amount
  in
  let (Types.HP old_hp) = defender.current_hp in
  if amount = 0. || old_hp = 0 then (battle, [])
  else
    let new_hp =
      Types.HP
        (if amount >= float_of_int old_hp then 0
         else old_hp - int_of_float amount)
    in
    change_active_hp battle target_side new_hp

let weighted probability outcome = Types.{ outcome; probability }

let continue_outcomes outcomes next =
  List.concat_map
    (fun { Types.probability; outcome = battle, events } ->
      next battle
      |> List.map (fun { Types.probability = chance; outcome = battle, more } ->
          weighted (probability *. chance) (battle, events @ more)))
    outcomes

let inflicted_conditions :
    Types.ailment -> condition Types.weighted_outcome list = function
  | Types.Burn -> [ weighted 1. (Some Types.Burn) ]
  | Freeze -> [ weighted 1. (Some Types.Freeze) ]
  | Paralysis -> [ weighted 1. (Some Types.Paralysis) ]
  | Poisoned -> [ weighted 1. (Some Types.Poisoned) ]
  | Drowsiness -> [ weighted 1. (Some Types.Drowsiness) ]
  | Sleep () ->
      List.map
        (fun turns -> weighted (1. /. 3.) (Some (Types.Sleep turns)))
        Types.[ Sleep1; Sleep2; Sleep3 ]

let apply_move_effect battle side move_effect =
  let target_side = function Catalog.User -> side | Foe -> other_side side in
  let unchanged = [ weighted 1. (battle, []) ] in
  match move_effect with
  | Catalog.Inflict { target; ailment; chance } ->
      let target = target_side target in
      let pokemon = active (team_for battle target) in
      if fainted pokemon || Option.is_some pokemon.condition || chance = 0. then
        unchanged
      else
        let inflicted =
          inflicted_conditions ailment
          |> List.map (fun { Types.probability; outcome } ->
              weighted (chance *. probability)
                (change_condition battle target outcome))
        in
        if chance = 1. then inflicted
        else inflicted @ [ weighted (1. -. chance) (battle, []) ]
  | Heal { target; fraction_of_max_hp } -> (
      let target = target_side target in
      let pokemon = active (team_for battle target) in
      let amount = hp_fraction pokemon.maximum_hp fraction_of_max_hp in
      match restore_hp pokemon amount with
      | None -> unchanged
      | Some healed ->
          [ weighted 1. (change_active_hp battle target healed.current_hp) ])

let attempt_move battle side perform =
  let pokemon = active (team_for battle side) in
  let skip reason =
    Action_skipped { pokemon = pokemon_ref battle side; reason }
  in
  match pokemon.condition with
  | Some Types.Freeze ->
      continue_outcomes
        [ weighted 0.2 (change_condition battle side None) ]
        perform
      @ [ weighted 0.8 (battle, [ skip Frozen_solid ]) ]
  | Some Paralysis ->
      continue_outcomes [ weighted 0.75 (battle, []) ] perform
      @ [ weighted 0.25 (battle, [ skip Fully_paralyzed ]) ]
  | Some (Sleep remaining_turns) ->
      let condition =
        match remaining_turns with
        | Types.Sleep1 -> None
        | Sleep2 -> Some (Types.Sleep Types.Sleep1)
        | Sleep3 -> Some (Types.Sleep Types.Sleep2)
      in
      let battle, events = change_condition battle side condition in
      [ weighted 1. (battle, skip Fast_asleep :: events) ]
  | None | Some (Burn | Poisoned | Drowsiness) -> perform battle

let use_move battle side slot =
  let pokemon = active (team_for battle side) in
  let user = pokemon_ref battle side in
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
    let hit_battle, events, effects =
      match move.kind with
      | Catalog.Damaging { damage_class; power = Catalog.MovePower power } ->
          let battle, events =
            hit battle side ~damage_class ~power ~element:(Some move.element)
          in
          (* An immune hit produces no HP change and does not apply effects. *)
          let effects = if events = [] then [] else move.effects in
          (battle, events, effects)
      | Catalog.Status_move -> (battle, [], move.effects)
    in
    let hits = [ weighted probability (hit_battle, event :: events) ] in
    let hits =
      List.fold_left
        (fun outcomes move_effect ->
          continue_outcomes outcomes (fun battle ->
              apply_move_effect battle side move_effect))
        hits effects
    in
    hits @ misses

let use_item battle side bag_slot target =
  let team = team_for battle side in
  let update =
    Option.bind (available_item battle team bag_slot) (fun item ->
        Option.map
          (fun (slot, updated) -> (item.Catalog.item_id, slot, updated))
          (item_update battle team item.item_effect target))
  in
  match update with
  | None -> (battle, [])
  | Some (item, slot, updated) ->
      let pokemon = Types.{ side; slot } in
      let original = Types.team_at team.members ~slot in
      let events =
        if original.current_hp <> updated.current_hp then
          [ HP_changed { pokemon; new_hp = updated.current_hp } ]
        else if original.condition <> updated.condition then
          [ Condition_changed { pokemon; new_condition = updated.condition } ]
        else []
      in
      let entry = Used item in
      let bag =
        match bag_slot with
        | Types.BagSlot1 -> { team.bag with item1 = entry }
        | Types.BagSlot2 -> { team.bag with item2 = entry }
        | Types.BagSlot3 -> { team.bag with item3 = entry }
        | Types.BagSlot4 -> { team.bag with item4 = entry }
        | Types.BagSlot5 -> { team.bag with item5 = entry }
        | Types.BagSlot6 -> { team.bag with item6 = entry }
      in
      ( with_team battle side { (with_member team slot updated) with bag },
        Item_used { user_side = side; bag_slot; item; target } :: events )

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
        attempt_move battle side (fun battle ->
            let battle, events =
              hit battle side ~damage_class:Catalog.Physical ~power:50
                ~element:None
            in
            [
              weighted 1.
                (battle, Move_used { user; move = Struggle_move } :: events);
            ])
    | Use_move slot ->
        attempt_move battle side (fun battle -> use_move battle side slot)
    | Use_item { bag_slot; target } ->
        [ weighted 1. (use_item battle side bag_slot target) ]

let replacement_phase battle =
  let needs side = fainted (active (team_for battle side)) in
  match (needs Types.Player, needs Types.Opponent) with
  | true, true -> Replacing Both_replacements
  | true, false -> Replacing Player_replacement
  | false, true -> Replacing Opponent_replacement
  | false, false -> Choosing_actions

let residual_damage battle side =
  let pokemon = active (team_for battle side) in
  let (Types.HP current) = pokemon.current_hp in
  let (Types.HP maximum) = pokemon.maximum_hp in
  let tick divisor =
    let hp = Types.HP (max 0 (current - max 1 (maximum / divisor))) in
    change_active_hp battle side hp
  in
  match pokemon.condition with
  | Some Types.Burn when current > 0 -> tick 16
  | Some Types.Poisoned when current > 0 -> tick 8
  | _ -> (battle, [])

let finish_round battle events =
  let battle, player_residual = residual_damage battle Types.Player in
  let battle, opponent_residual = residual_damage battle Types.Opponent in
  let events = events @ player_residual @ opponent_residual in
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
          ((Player, player_action), (Opponent, opponent_action))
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
          List.concat_map resolve_reply (execute battle first action)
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
        Ok
          {
            resulting_battle =
              { battle with state = { battle.state with phase } };
            events;
          }

exception Invalid_save

let require = function Some value -> value | None -> raise Invalid_save

let codec (choices : ('a * Yojson.Safe.t) list) =
  let inverse = List.map (fun (a, b) -> (b, a)) choices in
  ( (fun value -> List.assoc value choices),
    fun json -> require (List.assoc_opt json inverse) )

let slots values = codec (List.mapi (fun i slot -> (slot, `Int (i + 1))) values)
let team_slot_json, team_slot = slots team_slots
let bag_slot_json, bag_slot = slots bag_slots
let move_slot_json, move_slot = slots move_slots

let side_json, side =
  codec Types.[ (Player, `String "player"); (Opponent, `String "opponent") ]

let condition_json, condition =
  codec
    Types.
      [
        (None, `String "healthy");
        (Some Burn, `String "burn");
        (Some Freeze, `String "freeze");
        (Some Paralysis, `String "paralysis");
        (Some Poisoned, `String "poison");
        (Some Drowsiness, `String "drowsy");
        (Some (Sleep Sleep1), `String "sleep1");
        (Some (Sleep Sleep2), `String "sleep2");
        (Some (Sleep Sleep3), `String "sleep3");
      ]

let phase_json, phase =
  codec
    [
      (Choosing_actions, `String "actions");
      (Replacing Player_replacement, `String "replace-player");
      (Replacing Opponent_replacement, `String "replace-opponent");
      (Replacing Both_replacements, `String "replace-both");
      (Finished (Winner Player), `String "player-won");
      (Finished (Winner Opponent), `String "opponent-won");
      (Finished (Draw Both_teams_fainted), `String "all-fainted");
      (Finished (Draw Round_limit_reached), `String "round-limit");
    ]

let to_json battle : Yojson.Safe.t =
  let team t =
    let pokemon slot = Types.team_at t.members ~slot in
    let species slot =
      let (Types.SpeciesID id) = (pokemon slot).species_id in
      `Int id
    in
    let item slot =
      match Types.bag_at t.bag ~slot with
      | Available (ItemID id) | Used (ItemID id) -> `String id
    in
    let used slot =
      match Types.bag_at t.bag ~slot with
      | Used _ -> Some (bag_slot_json slot)
      | Available _ -> None
    in
    let member slot =
      let p = pokemon slot in
      let (Types.HP hp) = p.current_hp in
      let pp slot =
        let (Types.PP n) = (Types.move_at p.moves ~slot).remaining_pp in
        `Int n
      in
      `List
        [ `Int hp; condition_json p.condition; `List (List.map pp move_slots) ]
    in
    `Assoc
      [
        ("roster", `List (List.map species team_slots));
        ("bag", `List (List.map item bag_slots));
        ("active", team_slot_json t.active_pokemon);
        ("used", `List (List.filter_map used bag_slots));
        ("members", `List (List.map member team_slots));
      ]
  in
  let (Types.RoundNumber round) = battle.state.round_number in
  `Assoc
    [
      ("round", `Int round);
      ("phase", phase_json battle.state.phase);
      ("player", team battle.state.player_team);
      ("opponent", team battle.state.opponent_team);
    ]

let of_json catalog json =
  let open Yojson.Safe.Util in
  let initial data = require (Team.of_json catalog data) in
  let restore team data =
    let used = member "used" data |> to_list |> List.map bag_slot in
    if List.length used <> List.length (List.sort_uniq compare used) then
      raise Invalid_save;
    let item slot =
      match Types.bag_at team.bag ~slot with
      | Available id when List.mem slot used -> Used id
      | entry -> entry
    in
    let bag =
      Types.
        {
          item1 = item BagSlot1;
          item2 = item BagSlot2;
          item3 = item BagSlot3;
          item4 = item BagSlot4;
          item5 = item BagSlot5;
          item6 = item BagSlot6;
        }
    in
    let restore_member team slot = function
      | `List [ `Int hp; status; `List pps ] when List.length pps = 4 ->
          let pokemon = Types.team_at team.members ~slot in
          if hp < 0 || Types.HP hp > pokemon.maximum_hp then raise Invalid_save;
          let pp p slot = function
            | `Int n
              when n >= 0
                   && Types.PP n <= (Types.move_at p.moves ~slot).remaining_pp
              ->
                with_pp p slot (Types.PP n)
            | _ -> raise Invalid_save
          in
          let pokemon = List.fold_left2 pp pokemon move_slots pps in
          with_member team slot
            {
              pokemon with
              current_hp = Types.HP hp;
              condition = condition status;
            }
      | _ -> raise Invalid_save
    in
    let members = member "members" data |> to_list in
    if List.length members <> 6 then raise Invalid_save;
    let team = List.fold_left2 restore_member team team_slots members in
    { team with bag; active_pokemon = team_slot (member "active" data) }
  in
  try
    let round = member "round" json |> to_int in
    if round < 1 || round > 200 then raise Invalid_save;
    let player = member "player" json and opponent = member "opponent" json in
    let start =
      create catalog ~player:(initial player) ~opponent:(initial opponent)
    in
    let player_team = restore start.state.player_team player
    and opponent_team = restore start.state.opponent_team opponent in
    let phase = phase (member "phase" json) in
    let battle =
      {
        catalog;
        state =
          {
            player_team;
            opponent_team;
            phase;
            round_number = Types.RoundNumber round;
          };
      }
    in
    let defeated team = fainted (active team) && bench team = [] in
    let expected =
      match (defeated player_team, defeated opponent_team) with
      | true, true -> Finished (Draw Both_teams_fainted)
      | true, false -> Finished (Winner Opponent)
      | false, true -> Finished (Winner Player)
      | false, false
        when round = 200 && phase = Finished (Draw Round_limit_reached) ->
          phase
      | false, false -> replacement_phase battle
    in
    if phase = expected then Some battle else None
  with Invalid_save | Type_error _ -> None

let skip_json, skip =
  codec
    [
      (Frozen_solid, `String "frozen");
      (Fully_paralyzed, `String "paralyzed");
      (Fast_asleep, `String "asleep");
      (User_fainted, `String "fainted");
    ]

let event_to_json event : Yojson.Safe.t =
  let pokemon { Types.side; slot } =
    `List [ side_json side; team_slot_json slot ]
  in
  let used_move = function
    | Catalog_move (MoveID id) -> `String id
    | Struggle_move -> `Null
  in
  let target = function
    | Pokemon_target slot -> team_slot_json slot
    | Move_target { pokemon_slot; move_slot } ->
        `List [ team_slot_json pokemon_slot; move_slot_json move_slot ]
  in
  match event with
  | Move_used { user; move } ->
      `List [ `String "move"; pokemon user; used_move move ]
  | Move_missed { user; move } ->
      `List [ `String "miss"; pokemon user; used_move move ]
  | HP_changed { pokemon = p; new_hp = HP n } ->
      `List [ `String "hp"; pokemon p; `Int n ]
  | Condition_changed { pokemon = p; new_condition } ->
      `List [ `String "condition"; pokemon p; condition_json new_condition ]
  | Pokemon_switched { side; from_slot; to_slot } ->
      `List
        [
          `String "switch";
          side_json side;
          team_slot_json from_slot;
          team_slot_json to_slot;
        ]
  | Item_used { user_side; bag_slot; item = ItemID id; target = t } ->
      `List
        [
          `String "item";
          side_json user_side;
          bag_slot_json bag_slot;
          `String id;
          target t;
        ]
  | Action_skipped { pokemon = p; reason } ->
      `List [ `String "skip"; pokemon p; skip_json reason ]
  | Pokemon_fainted p -> `List [ `String "faint"; pokemon p ]
  | Battle_ended outcome ->
      `List [ `String "end"; phase_json (Finished outcome) ]

let event_of_json battle json =
  let pokemon = function
    | `List [ s; slot ] -> { Types.side = side s; slot = team_slot slot }
    | _ -> raise Invalid_save
  in
  let member { Types.side; slot } =
    Types.team_at (team_for battle side).members ~slot
  in
  let used_move user = function
    | `Null -> Struggle_move
    | `String id
      when List.exists
             (fun slot ->
               (Types.move_at (member user).moves ~slot).move_id
               = Types.MoveID id)
             move_slots ->
        Catalog_move (Types.MoveID id)
    | _ -> raise Invalid_save
  in
  let target item data =
    match ((require (Catalog.item battle.catalog item)).item_effect, data) with
    | Restore_pp _, `List [ p; m ] ->
        Move_target { pokemon_slot = team_slot p; move_slot = move_slot m }
    | Restore_pp _, _ -> raise Invalid_save
    | _, p -> Pokemon_target (team_slot p)
  in
  try
    match json with
    | `List [ `String "move"; p; m ] ->
        let user = pokemon p in
        Some (Move_used { user; move = used_move user m })
    | `List [ `String "miss"; p; m ] ->
        let user = pokemon p in
        Some (Move_missed { user; move = used_move user m })
    | `List [ `String "hp"; p; `Int hp ] ->
        let pokemon = pokemon p in
        if hp < 0 || Types.HP hp > (member pokemon).maximum_hp then None
        else Some (HP_changed { pokemon; new_hp = Types.HP hp })
    | `List [ `String "condition"; p; status ] ->
        Some
          (Condition_changed
             { pokemon = pokemon p; new_condition = condition status })
    | `List [ `String "switch"; s; a; b ] when a <> b ->
        Some
          (Pokemon_switched
             { side = side s; from_slot = team_slot a; to_slot = team_slot b })
    | `List [ `String "item"; s; b; `String id; t ] ->
        let user_side = side s
        and bag_slot = bag_slot b
        and item = Types.ItemID id in
        if
          Types.bag_at (team_for battle user_side).bag ~slot:bag_slot
          <> Used item
        then None
        else
          Some (Item_used { user_side; bag_slot; item; target = target item t })
    | `List [ `String "skip"; p; reason ] ->
        Some (Action_skipped { pokemon = pokemon p; reason = skip reason })
    | `List [ `String "faint"; p ] -> Some (Pokemon_fainted (pokemon p))
    | `List [ `String "end"; result ] -> (
        match phase result with
        | Finished outcome when battle.state.phase = Finished outcome ->
            Some (Battle_ended outcome)
        | _ -> None)
    | _ -> None
  with Invalid_save -> None
