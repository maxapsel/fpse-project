type choice =
  | No_action_required
  | Chosen_action of Battle.action
  | Chosen_replacement of Types.team_slot  (** A choice made by the AI. *)

type selection = { choice : choice; next_rng : Rng.t }
(** A selection made by the AI, including the chosen action and the updated RNG.
*)

type error =
  | Search_failed of Search.error
  | Battle_model_failed of Battle.action_error
      (** The possible errors that can occur during the AI's decision-making
          process. *)

val evaluate : Battle.t -> Search.value
(** Heuristic value of a battle from the AI's (opponent side's) point of view. A
    win is worth [1000.] and a loss [-1000.], each moved toward zero by the
    round the battle ended on, so sooner wins and later losses are preferred. A
    draw is worth [0.]. Otherwise each living Pokémon is worth [0.1] plus its HP
    fraction, less a small penalty for a condition, and the result is the AI's
    total minus the player's. *)

val choose :
  difficulty:Types.difficulty ->
  limits:Search.limits ->
  rng:Rng.t ->
  Battle.t ->
  (selection, error) result
(** Choose an action for the AI based on the specified difficulty, search
    limits, and RNG state.

    - Easy picks a random legal move (or replacement) and advances the RNG.
    - Medium picks the action with the best expected value after one round, and
      judges a forced replacement by the round that follows. It is
      deterministic, returns [rng] unchanged, and ignores [limits]. It expects
      the player to attack: 90% of the weight goes evenly to the player's moves
      and 10% to their other actions, and their forced replacements are equally
      likely.
    - Hard is not implemented yet. *)
