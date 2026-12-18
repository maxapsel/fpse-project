type choice =
  | No_action_required
  | Chosen_action of Battle.action
  | Chosen_replacement of Team.Roster.slot  (** A choice made by the AI. *)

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
  difficulty:Types.difficulty -> Battle.t -> (choice, error) result Rng.t
(** Choose the AI's action, or its replacement when it owes one, as a random
    computation: run it with [Rng.run] to get the choice and the next state.

    - Easy picks a random legal move (or replacement).
    - Medium picks the action with the best expected value after one round, and
      judges a forced replacement by the round that follows. It is deterministic
      and draws nothing ([Rng.return]). It expects the player to attack: 90% of
      the weight goes evenly to the player's moves and 10% to their other
      actions, and their forced replacements are equally likely.
    - Hard looks as many rounds ahead as a budget of [100_000] visited states
      allows, up to four (one more when it owes a replacement): a busy position
      usually gets two rounds and an endgame with few options gets more. It
      expects the player's strongest attacks, weighting each by the share of the
      AI's active Pokémon's HP it threatens, and it scores a position by
      {!evaluate} plus [0.1] per unused item (its own minus the player's) and a
      bonus for the better active matchup. It is deterministic and draws
      nothing. *)
