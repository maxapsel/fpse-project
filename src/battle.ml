type t = unit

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

type bag_entry =
  | Available of Types.item_id
  | Used of Types.item_id

type team_view = {
  members : combatant Types.team_slots;
  active_pokemon : Types.team_slot;
  bag : bag_entry Types.bag_slots;
}

type required_replacements =
  | Player_replacement
  | Opponent_replacement
  | Both_replacements

type draw_reason =
  | Both_teams_fainted
  | Round_limit_reached

type outcome =
  | Winner of Types.side
  | Draw of draw_reason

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

type used_move =
  | Catalog_move of Types.move_id
  | Struggle_move

type skip_reason =
  | Frozen_solid
  | Fully_paralyzed
  | Fast_asleep
  | User_fainted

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

let create (_ : Catalog.t) ~player:(_ : Team.t) ~opponent:(_ : Team.t) : t =
  failwith "unimplemented"

let view (_ : t) : battle_view =
  failwith "unimplemented"

let legal_actions (_ : t) ~side:(_ : Types.side) : action list =
  failwith "unimplemented"

let legal_replacements (_ : t) ~side:(_ : Types.side) : Types.team_slot list =
  failwith "unimplemented"

let round_outcomes
    (_ : t)
    (_ : round_actions)
    : (resolution Types.weighted_outcome list, action_error) result =
  failwith "unimplemented"

let replace
    (_ : t)
    ~side:(_ : Types.side)
    ~replacement_slot:(_ : Types.team_slot)
    : (resolution, action_error) result =
  failwith "unimplemented"

type position_key =
  | PositionKey of string

let position_key (_ : t) : position_key =
  failwith "unimplemented"

let to_json (_ : t) : Yojson.Safe.t =
  failwith "unimplemented"

let of_json (_ : Catalog.t) (_ : Yojson.Safe.t) : t option =
  failwith "unimplemented"
