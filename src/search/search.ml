type depth = Depth of int
type node_budget = NodeBudget of int
type node_count = NodeCount of int
type value = Value of float
type error = Invalid_limits | No_legal_action
type 'state outcome = { state : 'state; probability : float }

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
  val outcomes : state -> action:action -> state outcome list
end

module type S = sig
  type state
  type action

  val best_action :
    ?max_depth:depth ->
    ?max_nodes:node_budget ->
    state ->
    (action decision, error) result
end

let default_max_depth = Depth 2
let default_max_nodes = NodeBudget 100_000

module Make (Model : MODEL) = struct
  type state = Model.state
  type action = Model.action

  let leaf state =
    let (Value value) = Model.evaluate state in
    value

  (* Each function returns a value together with the number of max nodes it
     expanded, so the count is passed along instead of kept in a ref. *)

  (* Max node: the deciding agent picks its best action. A state with no legal
     actions is terminal and is evaluated directly. *)
  let rec state_value state ~depth =
    if depth = 0 then (leaf state, 0)
    else
      match Model.legal_actions state with
      | [] -> (leaf state, 0)
      | actions ->
          List.fold_left
            (fun (best, nodes) action ->
              let value, expanded = action_value state action ~depth in
              (Float.max best value, nodes + expanded))
            (Float.neg_infinity, 1) actions

  (* Chance node: the probability-weighted sum of the outcomes. *)
  and action_value state action ~depth =
    List.fold_left
      (fun (sum, nodes) { state = outcome; probability } ->
        let value, expanded = state_value outcome ~depth:(depth - 1) in
        (sum +. (probability *. value), nodes + expanded))
      (0., 0)
      (Model.outcomes state ~action)

  let best_action ?(max_depth = default_max_depth)
      ?max_nodes:(_ : node_budget = default_max_nodes) (state : Model.state) :
      (Model.action decision, error) result =
    let (Depth depth) = max_depth in
    if depth < 1 then Error Invalid_limits
    else
      match Model.legal_actions state with
      | [] -> Error No_legal_action
      | first_action :: other_actions ->
          (* The root is a max node that also remembers which action won. Ties
             go to the action listed first. *)
          let first_value, first_nodes =
            action_value state first_action ~depth
          in
          let action, value, nodes =
            List.fold_left
              (fun (best_action, best_value, nodes) action ->
                let value, expanded = action_value state action ~depth in
                if value > best_value then (action, value, nodes + expanded)
                else (best_action, best_value, nodes + expanded))
              (first_action, first_value, first_nodes)
              other_actions
          in
          Ok
            {
              action;
              value = Value value;
              completed_depth = max_depth;
              expanded_nodes = NodeCount (1 + nodes);
            }
end
