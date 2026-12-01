type t = unit

type history_entry = { round_number : Types.round_number; event : Battle.event }

type game_view = {
  difficulty : Types.difficulty;
  battle_view : Battle.battle_view;
  history : history_entry list;
}

type start_error =
  | Teams_incomplete

type action_error =
  | Battle_action_failed of Battle.action_error
  | Ai_selection_failed of Ai.error

let start
    (_ : Catalog.t)
    (_ : Setup.t)
    ~seed:(_ : Rng.seed)
    : (t, start_error) result =
  failwith "unimplemented"

let view (_ : t) : game_view =
  failwith "unimplemented"

let submit (_ : t) ~player_action:(_ : Battle.action) : (t, action_error) result =
  failwith "unimplemented"

let replace
    (_ : t)
    ~replacement_slot:(_ : Types.team_slot)
    : (t, action_error) result =
  failwith "unimplemented"

let to_json (_ : t) : Yojson.Safe.t =
  failwith "unimplemented"

let of_json (_ : Catalog.t) (_ : Yojson.Safe.t) : t option =
  failwith "unimplemented"
