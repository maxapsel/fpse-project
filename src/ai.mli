val evaluate : Battle.t -> for_side:Types.side -> float
(** Evaluate HP, surviving Pokémon, status, PP, and matchups from the specified
    side's perspective. *)

val choose :
  Types.difficulty ->
  Battle.t ->
  Rng.t ->
  (Battle.action option * Rng.t, string) result
(** Select an action for the opponent.

    Easy: sample uniformly among legal actions. Medium: maximize a one-step
    expected evaluation. Hard: use bounded, deeper expectimax through
    Search.Make.

    Handle forced opponent replacements. Return [None] when no opponent action
    is currently required.

    The player's submitted action is deliberately not an argument. Return the
    updated RNG; deterministic policies leave it unchanged. *)
