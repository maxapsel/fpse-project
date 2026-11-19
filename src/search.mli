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
  (** Return the best action to take in a state, given the search limits. *)
end
