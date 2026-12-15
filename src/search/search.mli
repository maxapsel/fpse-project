(** Depth-limited expectimax over any game. *)

type depth = Depth of int  (** The depth of the search. *)

type node_budget =
  | NodeBudget of int  (** The maximum number of nodes to expand. *)

type value = Value of float  (** The value of a state or action. *)

type error =
  | Invalid_limits
  | No_legal_action
      (** The possible errors that can occur during the search. *)

val default_max_depth : depth
(** The depth [best_action] searches when none is given: [Depth 2]. *)

val default_max_nodes : node_budget
(** The node budget [best_action] uses when none is given. *)

type 'state outcome = { state : 'state; probability : float }
(** One possible result of an action and its probability. *)

type 'action decision = {
  action : 'action;
  value : float;
  completed_depth : int;
  expanded_nodes : int;
}
(** [value] is the chosen action's expected value. [completed_depth] is the
    depth limit seached, even when all branches end earlier. [expanded_nodes]
    counts expanded decision nodes, including the root and excluding leaves and
    chance nodes. *)

module type MODEL = sig
  type state
  type action

  val legal_actions : state -> action list
  (** Return the legal actions for a state. *)

  val evaluate : state -> value
  (** Evaluate a state and return its value. *)

  val outcomes : state -> action:action -> state outcome list
  (** Each legal action leads from a decision node to a chance node.
      [outcomes state ~action] gives that chance node's successor states and
      their probabilities, which must sum to 1. The serach generates these
      branches on demand. *)
end

(** A search built by {!Make}. *)
module type S = sig
  type state
  type action

  val best_action :
    ?max_depth:depth ->
    ?max_nodes:node_budget ->
    state ->
    (action decision, error) result
  (** Return the best action to take in a state.

      This is a depth-limited expectimax: the action with the highest expected
      value [max_depth] steps ahead (default {!default_max_depth}), where each
      action's outcome weights must sum to 1. Anything the deciding agent does
      not control (dice, accuracy rolls, an opponent's unknown choice) belongs
      in [outcomes]. Ties go to the action listed first. [max_nodes] (default
      {!default_max_nodes}) is not used yet; the node budget is for Hard.

      Returns [Error Invalid_limits] if [max_depth] is below 1 and
      [Error No_legal_action] if the state has no legal actions. *)
end

module Make (Model : MODEL) :
  S with type state = Model.state and type action = Model.action
