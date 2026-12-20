type t
(** Flow of the game setup. *)

type teams = { player_team : Team.t; opponent_team : Team.t }
(** The teams in the game setup. *)

type stage =
  | Choosing_first of Types.side
  | Choosing_second of { choosing : Types.side; first_team : Team.t }
  | Ready of teams  (** The different stages of the game setup. *)

type error =
  | Wrong_side of { expected : Types.side; received : Types.side }
  | Already_complete
  | Trainer_unavailable of Types.trainer_id
  | Optimization_unavailable
  | Optimization_failed of Optimizer.error
      (** The possible errors that can occur during the game setup. *)

val create : difficulty:Types.difficulty -> first_side:Types.side -> t
(** Create a new game setup. *)

val difficulty : t -> Types.difficulty
(** Get the difficulty of the game setup. *)

val stage : t -> stage
(** Get the current stage of the game setup. *)

val set_team : t -> side:Types.side -> Team.t -> (t, error) result
(** Set the team for the side whose turn it is. Errors with [Wrong_side] for the
    other side and [Already_complete] once both are set. *)

val choose_trainer : Catalog.t -> t -> Types.trainer_id -> (t, error) result
(** Select a preset for the opponent when the opponent is the choosing side. *)

val optimization_target : t -> Types.side option
(** Get the side for which optimization is currently being performed. *)

val recommend :
  Catalog.t ->
  t ->
  pool:Optimizer.candidate_pool ->
  beam_width:Optimizer.beam_width ->
  (Optimizer.recommendation list, error) result
(** Optimizer recommendations for the side choosing second, against the first
    team. [Optimization_unavailable] at any other stage. *)

val teams : t -> teams option
(** Get the teams if both sides have been set. *)
