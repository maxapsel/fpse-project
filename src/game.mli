type t
(** A battle, difficulty setting, RNG, event history, and revision. *)

type view = {
  difficulty : Types.difficulty;
  battle : Battle.view;
  history : (int * Battle.event) list;
  revision : int;
}

val start : Catalog.t -> Setup.t -> seed:int -> (t, string) result
(** Start a game from a complete setup and reproducible seed. *)

val view : t -> view
(** Return a view of the game state. *)

val submit : t -> expected_revision:int -> Battle.action -> (t, string) result
(** Validate the player's action, choose the opponent's action without revealing
    the submitted player action to the AI, sample a battle outcome, and append
    its events.

    Resolve opponent-only replacements automatically. Pause for a required
    player replacement. Reject stale revisions, invalid phases, and illegal
    actions. *)

val replace : t -> expected_revision:int -> slot:int -> (t, string) result
(** Perform a required player replacement and then any required opponent
    replacement. Do not advance the battle round. *)

val to_json : t -> Yojson.Basic.t
(** Save all session information, including RNG and history. Include schema,
    rules, and catalog version identifiers. *)

val of_json : Catalog.t -> Yojson.Basic.t -> (t, string list) result
(** Validate the entire snapshot and reject incompatible versions. *)
