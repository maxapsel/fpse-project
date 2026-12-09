(** Bounded iterative expectimax. *)

type depth = Depth of int  (** The depth of the search. *)

type node_budget =
  | NodeBudget of int  (** The maximum number of nodes to expand. *)

type node_count =
  | NodeCount of int  (** The number of nodes that have been expanded. *)

type value = Value of float  (** The value of a state or action. *)

type limits = { max_depth : depth; max_nodes : node_budget }
(** The search limits. *)

type error =
  | Invalid_limits
  | No_legal_action
      (** The possible errors that can occur during the search. *)

type 'action decision = {
  action : 'action;
  value : value;
  completed_depth : depth;
  expanded_nodes : node_count;
}
(** A decision made during the search. *)

module type MODEL = sig
  type state
  type action
  type key

  val key : state -> key
  (** Return the key for a state. *)

  val legal_actions : state -> action list
  (** Return the legal actions for a state. *)

  val evaluate : state -> value
  (** Evaluate a state and return its value. *)

  val outcomes : state -> action:action -> state Types.weighted_outcome list
  (** Return the possible outcomes of taking an action in a state. *)
end

module Make (Model : MODEL) : sig
  val best_action :
    limits:limits -> Model.state -> (Model.action decision, error) result
  (** Return the best action to take in a state, given the search limits.

      This is a depth-limited expectimax: the action with the highest expected
      value [limits.max_depth] steps ahead, where each action's outcome weights
      must sum to 1. Anything the deciding agent does not control (dice,
      accuracy rolls, an opponent's unknown choice) belongs in [outcomes]. Ties
      go to the action listed first. [limits.max_nodes] is not used yet; the
      node budget is for Hard.

      Returns [Error Invalid_limits] if [limits.max_depth] is below 1 and
      [Error No_legal_action] if the state has no legal actions. *)
end
