type depth = Depth of int

type node_budget =
  | NodeBudget of int

type node_count =
  | NodeCount of int

type value = Value of float

type limits = { max_depth : depth; max_nodes : node_budget }

type error =
  | Invalid_limits
  | No_legal_action

type 'action decision = {
  action : 'action;
  value : value;
  completed_depth : depth;
  expanded_nodes : node_count;
}

module type MODEL = sig
  type state
  type action
  type key

  val key : state -> key

  val legal_actions : state -> action list

  val evaluate : state -> value

  val outcomes : state -> action:action -> state Types.weighted_outcome list

end

module Make (Model : MODEL) = struct
  let best_action
      ~limits:(_ : limits)
      (_ : Model.state)
      : (Model.action decision, error) result =
    failwith "unimplemented"

end
