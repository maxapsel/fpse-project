type choice =
  | No_action_required
  | Chosen_action of Battle.action
  | Chosen_replacement of Types.team_slot  (** A choice made by the AI. *)

type selection = { choice : choice; next_rng : Rng.state }
(** A selection made by the AI, including the chosen action and the updated RNG.
*)

type error =
  | Search_failed of Search.error
  | Battle_model_failed of Battle.action_error
      (** The possible errors that can occur during the AI's decision-making
          process. *)

val choose :
  difficulty:Types.difficulty ->
  limits:Search.limits ->
  rng:Rng.state ->
  Battle.t ->
  (selection, error) result
(** Choose an action for the AI based on the specified difficulty, search
    limits, and RNG state. *)
