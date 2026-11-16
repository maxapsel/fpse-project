(** A stochastic decision problem viewed from the maximizing agent. This
    interface contains no Pokémon-specific types. *)
module type MODEL = sig
  type state
  type action

  val actions : state -> action list
  (** Legal actions in deterministic tie-breaking order. Every nonterminal
      decision state must have at least one. *)

  val outcomes : state -> action -> (float * state) Seq.t
  (** The distribution of next decision states after an action. Includes
      environmental randomness and any opponent policy. Outcomes must be finite,
      replayable, and normalized. *)

  val terminal_value : state -> float option
  (** Exact utility for terminal states; otherwise [None]. *)

  val evaluate : state -> float
  (** Estimate utility when the depth limit is reached. Values use the same
      maximizing perspective as terminal utility. *)

  val key : state -> string
  (** Canonical identity containing all information relevant to future actions,
      outcomes, and evaluation. *)
end

module Make (M : MODEL) : sig
  type decision = {
    action : M.action;
    value : float option;
    completed_depth : int;
    expanded_nodes : int;
  }

  val best_action :
    max_depth:int ->
    max_nodes:int ->
    M.state ->
    (decision option, string) result
  (** Use iterative-deepening expectimax with a total node budget. Cache fully
      evaluated results by state and remaining depth.

      Return [None] for a terminal state. Discard incomplete deeper iterations.
      If no iteration finishes, return the first legal action with
      [value = None] and [completed_depth = 0].

      Reject nonpositive limits. *)
end
