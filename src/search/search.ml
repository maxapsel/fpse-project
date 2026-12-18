type depth = Depth of int
type node_budget = NodeBudget of int
type value = Value of float
type error = Invalid_limits | No_legal_action
type 'state outcome = { state : 'state; probability : float }

type 'action decision = {
  action : 'action;
  value : float;
  completed_depth : int;
  expanded_nodes : int;
}

module type MODEL = sig
  type state
  type action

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

(* Fold that stops at the first [None]: a search that runs out of budget
   abandons the rest of its branches. *)
let rec fold_until f acc = function
  | [] -> Some acc
  | x :: rest -> Option.bind (f acc x) (fun acc -> fold_until f acc rest)

(* What one depth-limited search has used so far: the nodes it may still visit,
   and whether the depth limit cut any branch off. When nothing was cut off,
   every branch reached the end of the game, so a deeper search would give the
   same answer. *)
type progress = { remaining : int; cut_off : bool }

let visit progress =
  if progress.remaining <= 0 then None
  else Some { progress with remaining = progress.remaining - 1 }

module Make (Model : MODEL) = struct
  type state = Model.state
  type action = Model.action

  let leaf state =
    let (Value value) = Model.evaluate state in
    value

  (* Max node: the deciding agent picks its best action. A leaf at the depth
     limit is evaluated without asking for its legal actions, so it counts as
     cut off even if the game has ended there. A state with no legal actions is
     terminal. Returns [None] when the budget runs out. *)
  let rec state_value state ~depth progress =
    Option.bind (visit progress) (fun progress ->
        if depth = 0 then Some (leaf state, { progress with cut_off = true })
        else
          match Model.legal_actions state with
          | [] -> Some (leaf state, progress)
          | actions ->
              fold_until
                (fun (best, progress) action ->
                  action_value state action ~depth progress
                  |> Option.map (fun (value, progress) ->
                      (Float.max best value, progress)))
                (Float.neg_infinity, progress)
                actions)

  (* Chance node: the probability-weighted sum of the outcomes. Chance nodes
     are not counted against the budget; the states they lead to are. *)
  and action_value state action ~depth progress =
    fold_until
      (fun (sum, progress) { state = outcome; probability } ->
        state_value outcome ~depth:(depth - 1) progress
        |> Option.map (fun (value, progress) ->
            (sum +. (probability *. value), progress)))
      (0., progress)
      (Model.outcomes state ~action)

  (* One search to a fixed depth from the root, which is a max node that also
     remembers which action won. The first action starts as the best, so there
     always is one; a later action replaces it only if strictly better, so ties
     go to the action listed first. Returns [None] if it needs more than
     [budget] nodes. *)
  let search (first, rest) state ~depth ~budget =
    let start = { remaining = budget - 1; cut_off = false } in
    let consider (best, best_value, progress) action =
      action_value state action ~depth progress
      |> Option.map (fun (value, progress) ->
          if value <= best_value then (best, best_value, progress)
          else (action, value, progress))
    in
    Option.bind (action_value state first ~depth start)
      (fun (value, progress) ->
        fold_until consider (first, value, progress) rest)
    |> Option.map (fun (action, value, { remaining; cut_off }) ->
        ( {
            action;
            value;
            completed_depth = depth;
            expanded_nodes = budget - remaining;
          },
          cut_off ))

  (* Iterative deepening: search one step deep, then two, and so on up to
     [max_depth], keeping the deepest search that finished within the budget.
     The first search always finishes, so there is always an answer; each
     deeper one gets whatever budget is left, and [expanded_nodes] counts the
     nodes of every search. Deepening stops early once a search reaches the end
     of the game on every branch, since searching deeper would change nothing.

     Each search is expected to grow by the same factor as the last one did
     (from a lone root, before the first). A search predicted not to fit in the
     remaining budget is skipped rather than started and abandoned. *)
  let best_action ?(max_depth = default_max_depth)
      ?(max_nodes = default_max_nodes) (state : Model.state) :
      (Model.action decision, error) result =
    let (Depth max_depth) = max_depth in
    let (NodeBudget max_nodes) = max_nodes in
    if max_depth < 1 || max_nodes < 1 then Error Invalid_limits
    else
      match Model.legal_actions state with
      | [] -> Error No_legal_action
      | first :: rest ->
          let actions = (first, rest) in
          let rec deepen best ~cut_off ~last ~before =
            let depth = best.completed_depth + 1 in
            let budget = max_nodes - best.expanded_nodes in
            let predicted =
              float_of_int last *. float_of_int last /. float_of_int before
            in
            if not cut_off then { best with completed_depth = max_depth }
            else if depth > max_depth || predicted > float_of_int budget then
              best
            else
              match search actions state ~depth ~budget with
              | None -> best
              | Some (next, cut_off) ->
                  deepen
                    {
                      next with
                      expanded_nodes = best.expanded_nodes + next.expanded_nodes;
                    }
                    ~cut_off ~last:next.expanded_nodes ~before:last
          in
          (* With an unlimited budget the one-step search cannot run out, so
             it always gives an answer. *)
          let first, cut_off =
            Option.get (search actions state ~depth:1 ~budget:max_int)
          in
          Ok (deepen first ~cut_off ~last:first.expanded_nodes ~before:1)
end
