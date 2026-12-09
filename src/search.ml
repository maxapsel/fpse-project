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
      ~(limits : limits)
      (state : Model.state)
      : (Model.action decision, error) result =
    let { max_depth = Depth max_depth; _ } = limits in
    if max_depth < 1 then Error Invalid_limits
    else
      match Model.legal_actions state with
      | [] -> Error No_legal_action
      | first_action :: other_actions ->
          let expanded = ref 0 in
          let leaf state =
            let (Value value) = Model.evaluate state in
            value
          in
          (* Max node: the deciding agent picks its best action. A state with
             no legal actions is terminal and is evaluated directly. *)
          let rec state_value state ~depth =
            if depth = 0 then leaf state
            else
              match Model.legal_actions state with
              | [] -> leaf state
              | actions ->
                  incr expanded;
                  List.fold_left
                    (fun best action ->
                      Float.max best (action_value state action ~depth))
                    Float.neg_infinity actions
          (* Chance node: the probability-weighted sum of the outcomes. *)
          and action_value state action ~depth =
            List.fold_left
              (fun sum { Types.outcome; probability } ->
                sum +. (probability *. state_value outcome ~depth:(depth - 1)))
              0.
              (Model.outcomes state ~action)
          in
          (* The root is a max node that also remembers which action won. Ties
             go to the action listed first. *)
          let value_of action = action_value state action ~depth:max_depth in
          incr expanded;
          let action, value =
            List.fold_left
              (fun ((_, best_value) as best) action ->
                let value = value_of action in
                if value > best_value then (action, value) else best)
              (first_action, value_of first_action)
              other_actions
          in
          Ok
            {
              action;
              value = Value value;
              completed_depth = Depth max_depth;
              expanded_nodes = NodeCount !expanded;
            }

end
