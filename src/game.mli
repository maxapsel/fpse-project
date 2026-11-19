type t
(** A game session, including the current battle, history of events, and RNG. *)

type history_entry = { round_number : Types.round_number; event : Battle.event }
(** A single entry in the game's history, consisting of a round number and an
    event. *)

type game_view = {
  difficulty : Types.difficulty;
  battle_view : Battle.battle_view;
  history : history_entry list;
  revision : Types.game_revision;
}
(** A view of the game's current state. *)

type start_error =
  | Teams_incomplete
      (** The game could not be started because the teams are incomplete. *)

type action_error =
  | Stale_revision of {
      expected : Types.game_revision;
      actual : Types.game_revision;
    }
  | Battle_action_failed of Battle.action_error
  | Ai_selection_failed of Ai.error
      (** The possible errors that can occur when submitting an action. *)

val start : Catalog.t -> Setup.t -> seed:Rng.seed -> (t, start_error) result
(** Start a new game with the given catalog, setup, and seed. *)

val view : t -> game_view
(** Return a view of the game's current state. *)

val submit : t -> player_action:Battle.action -> (t, action_error) result
(** Submit a player action to the game. *)

val replace : t -> replacement_slot:Types.team_slot -> (t, action_error) result
(** Replace a team slot in the game. *)

val to_json : t -> Yojson.Safe.t
(** Convert the game to a JSON object. *)

val of_json : Catalog.t -> Yojson.Safe.t -> t option
(** Convert a JSON object to a game. *)
