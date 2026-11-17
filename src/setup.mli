type t
(** An immutable, possibly incomplete game configuration. *)

val create : difficulty:Types.difficulty -> order:Types.selection_order -> t
(** Create a new game configuration with the specified difficulty and selection order. *)

val difficulty : t -> Types.difficulty
(** Return the difficulty of the game configuration. *)

val order : t -> Types.selection_order
(** Return the selection order of the game configuration. *)

val team : t -> Types.side -> Team.t option
(** Read a selected team, if present. *)

val set_team : t -> side:Types.side -> Team.t -> (t, string) result
(** Set a manually selected or recommended team. The first side must be selected
    before the second. Changing the first team clears the second team's
    selection. *)

val choose_trainer :
  Catalog.t -> t -> Types.trainer_id -> (t, string list) result
(** Select a preset opponent while respecting selection order. *)

val optimization_target : t -> Types.side option
(** Return the second-selected side once the first team exists. Optimization is
    never available for the first-selected side. *)

val recommend :
  Catalog.t ->
  t ->
  pool:Types.species_id list ->
  (Optimizer.recommendation list, string list) result
(** Optimize the second team against the fixed first team. Use the supplied
    candidate pool and return up to three results. *)

val teams : t -> (Team.t * Team.t, string) result
(** Return [(player_team, opponent_team)] when setup is complete. *)
