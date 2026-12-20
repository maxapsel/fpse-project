type t
(** A game session, including the current battle, history of events, and RNG. *)

type history_entry = { round_number : Types.round_number; event : Battle.event }
(** A single entry in the game's history, consisting of a round number and an
    event. *)

type game_view = {
  difficulty : Types.difficulty;
  battle_view : Battle.battle_view;
  history : history_entry list;
}
(** A view of the game's current state. *)

type start_error =
  | Teams_incomplete
      (** The game could not be started because the teams are incomplete. *)

type action_error =
  | Battle_action_failed of Battle.action_error
  | Ai_selection_failed of Ai.error
      (** The possible errors that can occur when submitting an action. *)

val start : Catalog.t -> Setup.t -> seed:Rng.seed -> (t, start_error) result
(** Start a new game with the given catalog, setup, and seed. *)

val view : t -> game_view
(** Return a view of the game's current state. *)

val legal_actions : t -> Battle.action list
(** The player's legal actions this round, in a stable order, or [] when the
    player owes no action (a replacement is due or the battle is over). *)

val legal_replacements : t -> Team.Roster.slot list
(** The player's legal replacements, in a stable order, or [] when the player
    owes none. *)

val submit : t -> player_action:Battle.action -> (t, action_error) result
(** Play one round. The AI chooses without seeing [player_action], then one
    outcome is drawn, and any opponent replacement is made automatically. Errors
    on an illegal action or when a replacement is owed instead. *)

val replace : t -> replacement_slot:Team.Roster.slot -> (t, action_error) result
(** Send in the player's replacement for a fainted Pokémon. Errors if none is
    owed or the slot isn't legal. *)

val to_json : t -> Yojson.Safe.t
(** Convert the game to a JSON object. *)

val of_json : Catalog.t -> Yojson.Safe.t -> t option
(** Read a game written by [to_json], or [None] if the JSON is malformed,
    inconsistent or doesn't match the catalog. *)
