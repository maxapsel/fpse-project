(* Tests for Search.Make on a small dice game that has nothing to do with
   Pokémon. This also shows the library working on its own.

   Each turn the player picks one action:
   - Safe adds 1 point.
   - Gamble adds 3 points or nothing, 50/50 (worth 1.5 on average).
   - Idle adds nothing.
   The game ends when no turns are left. A state's value is its score. *)

open OUnit2

type action = Safe | Also_safe | Gamble | Idle
type state = { score : float; turns_left : int; ties_only : bool }

module Dice : Search.MODEL with type state = state and type action = action =
struct
  type nonrec state = state
  type nonrec action = action

  (* With [ties_only], the two actions are worth the same. *)
  let legal_actions state =
    if state.turns_left = 0 then []
    else if state.ties_only then [ Also_safe; Safe ]
    else [ Idle; Safe; Gamble ]

  let evaluate state = Search.Value state.score

  let outcomes state ~action =
    let after points =
      {
        state with
        score = state.score +. points;
        turns_left = state.turns_left - 1;
      }
    in
    match action with
    | Safe | Also_safe -> [ { Search.state = after 1.; probability = 1. } ]
    | Idle -> [ { state = after 0.; probability = 1. } ]
    | Gamble ->
        [
          { state = after 3.; probability = 0.5 };
          { state = after 0.; probability = 0.5 };
        ]
end

module Dice_search = Search.Make (Dice)

let string_of_action = function
  | Safe -> "Safe"
  | Also_safe -> "Also_safe"
  | Gamble -> "Gamble"
  | Idle -> "Idle"

let start ?(ties_only = false) turns_left =
  { score = 0.; turns_left; ties_only }

let decide ?ties_only ?budget ~turns ~depth () =
  let max_nodes = Option.map (fun nodes -> Search.NodeBudget nodes) budget in
  match
    Dice_search.best_action ~max_depth:(Depth depth) ?max_nodes
      (start ?ties_only turns)
  with
  | Ok decision -> decision
  | Error _ -> assert_failure "expected a decision"

(* One turn: Gamble has the best expected value even though it is listed last. *)
let test_best_expected_value _ =
  let decision = decide ~turns:3 ~depth:1 () in
  assert_equal ~printer:string_of_action Gamble decision.action;
  assert_equal ~printer:string_of_float 1.5 decision.value

(* Expected values add up over turns. *)
let depth_cases = [ (1, 1.5); (2, 3.); (3, 4.5) ]

let depth_tests =
  List.map
    (fun (depth, expected) ->
      Printf.sprintf "depth %d" depth >:: fun _ ->
      let decision = decide ~turns:5 ~depth () in
      assert_equal ~printer:string_of_float expected decision.value;
      assert_equal ~printer:string_of_int depth decision.completed_depth)
    depth_cases

(* A state with no turns left is a leaf even when depth remains. The one-step
   search reaches the depth limit, so a two-step search runs too; it ends the
   game on every branch, so deeper searches would agree and the search stops,
   reporting the full depth. Each search visits the root and its 4 outcome
   states (1 for Idle, 1 for Safe, 2 for Gamble). *)
let test_game_ends_before_depth _ =
  let decision = decide ~turns:1 ~depth:4 () in
  assert_equal ~printer:string_of_float 1.5 decision.value;
  assert_equal ~printer:string_of_int 4 decision.completed_depth;
  assert_equal ~printer:string_of_int (5 + 5) decision.expanded_nodes

(* Every state counts, the root and leaves included. One step visits the root
   and 4 outcomes. Two steps search one step first, then visit 1 + 4 + 16. *)
let test_expanded_nodes _ =
  let one = decide ~turns:5 ~depth:1 () in
  let two = decide ~turns:5 ~depth:2 () in
  assert_equal ~printer:string_of_int 5 one.expanded_nodes;
  assert_equal ~printer:string_of_int (5 + 21) two.expanded_nodes

(* With no limits given, the search uses the default depth (2 turns, so 3
   points expected) within the default budget. *)
let test_default_limits _ =
  match Dice_search.best_action (start 5) with
  | Error _ -> assert_failure "expected a decision"
  | Ok decision ->
      assert_equal ~printer:string_of_float 3. decision.value;
      let (Search.Depth expected) = Search.default_max_depth in
      assert_equal ~printer:string_of_int expected decision.completed_depth

(* The one-step search always finishes, even past the budget, so there is
   always an answer; a budget of 1 then allows nothing deeper. *)
let test_one_step_always_finishes _ =
  let decision = decide ~budget:1 ~turns:5 ~depth:3 () in
  assert_equal ~printer:string_of_float 1.5 decision.value;
  assert_equal ~printer:string_of_int 1 decision.completed_depth;
  assert_equal ~printer:string_of_int 5 decision.expanded_nodes

(* After the 5-node first step, a second step is predicted to take 5 * 5 = 25
   nodes. A budget of 30 leaves room for it (it takes 21); a budget of 29 does
   not, so the search keeps the one-step answer without trying. After two
   steps, the third is predicted far beyond 30, so it is never started. *)
let budget_cases = [ (29, 1, 1.5, 5); (30, 2, 3., 26) ]

let budget_tests =
  List.map
    (fun (budget, depth, value, nodes) ->
      Printf.sprintf "budget %d" budget >:: fun _ ->
      let decision = decide ~budget ~turns:5 ~depth:3 () in
      assert_equal ~printer:string_of_int depth decision.completed_depth;
      assert_equal ~printer:string_of_float value decision.value;
      assert_equal ~printer:string_of_int nodes decision.expanded_nodes)
    budget_cases

(* A game that widens: the root has one move and every later state has ten.
   Each state is worth its level. One step visits 2 states, so the second step
   is predicted to need 2 * 2 = 4 but needs 1 + 1 + 10 = 12. *)
module Widening : Search.MODEL with type state = int and type action = int =
struct
  type state = int
  type action = int

  let legal_actions level = if level = 0 then [ 0 ] else List.init 10 Fun.id
  let evaluate level = Search.Value (float_of_int level)

  let outcomes level ~action:_ =
    [ { Search.state = level + 1; probability = 1. } ]
end

module Widening_search = Search.Make (Widening)

(* With 2 + 12 = 14 nodes the second step finishes. With 13 it is started (the
   prediction fits) but runs out partway, so it is abandoned and the one-step
   answer stands. *)
let widening_cases = [ (13, 1, 1.); (14, 2, 2.) ]

let widening_tests =
  List.map
    (fun (budget, depth, value) ->
      Printf.sprintf "widening game, budget %d" budget >:: fun _ ->
      match
        Widening_search.best_action ~max_depth:(Depth 3)
          ~max_nodes:(NodeBudget budget) 0
      with
      | Error _ -> assert_failure "expected a decision"
      | Ok decision ->
          assert_equal ~printer:string_of_int depth decision.completed_depth;
          assert_equal ~printer:string_of_float value decision.value)
    widening_cases

let test_ties_go_to_first _ =
  let decision = decide ~ties_only:true ~turns:2 ~depth:2 () in
  assert_equal ~printer:string_of_action Also_safe decision.action

let test_no_legal_action _ =
  assert_equal (Error Search.No_legal_action)
    (Dice_search.best_action (start 0)
    |> Result.map (fun decision -> decision.Search.action))

let invalid_limit_tests =
  List.map
    (fun depth ->
      Printf.sprintf "depth %d is invalid" depth >:: fun _ ->
      assert_equal (Error Search.Invalid_limits)
        (Dice_search.best_action ~max_depth:(Depth depth) (start 3)
        |> Result.map (fun decision -> decision.Search.action)))
    [ 0; -1 ]

let invalid_budget_tests =
  List.map
    (fun nodes ->
      Printf.sprintf "budget %d is invalid" nodes >:: fun _ ->
      assert_equal (Error Search.Invalid_limits)
        (Dice_search.best_action ~max_nodes:(NodeBudget nodes) (start 3)
        |> Result.map (fun decision -> decision.Search.action)))
    [ 0; -1 ]

let tests =
  "search"
  >::: [
         "best expected value" >:: test_best_expected_value;
         "game ends before depth" >:: test_game_ends_before_depth;
         "expanded nodes" >:: test_expanded_nodes;
         "ties go to first" >:: test_ties_go_to_first;
         "no legal action" >:: test_no_legal_action;
         "default limits" >:: test_default_limits;
         "one step always finishes" >:: test_one_step_always_finishes;
       ]
       @ depth_tests @ budget_tests @ widening_tests @ invalid_limit_tests
       @ invalid_budget_tests

let () = run_test_tt_main tests
