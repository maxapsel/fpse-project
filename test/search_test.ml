(* Tests for Search.Make on a small dice game that has nothing to do with
   Pokémon. This also shows the library working on its own.

   Each turn the player picks one action:
   - Safe adds 1 point.
   - Gamble adds 3 points or nothing, 50/50 (worth 1.5 on average).
   - Idle adds nothing.
   The game ends when no turns are left. A state's value is its score. *)

open Pokelab
open OUnit2

type action = Safe | Also_safe | Gamble | Idle
type state = { score : float; turns_left : int; ties_only : bool }

module Dice : Search.MODEL with type state = state and type action = action =
struct
  type nonrec state = state
  type nonrec action = action
  type key = float * int

  let key state = (state.score, state.turns_left)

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
    | Safe | Also_safe -> [ { Types.outcome = after 1.; probability = 1. } ]
    | Idle -> [ { outcome = after 0.; probability = 1. } ]
    | Gamble ->
        [
          { outcome = after 3.; probability = 0.5 };
          { outcome = after 0.; probability = 0.5 };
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

let decide ?ties_only ~turns ~depth () =
  match
    Dice_search.best_action ~max_depth:(Depth depth) (start ?ties_only turns)
  with
  | Ok decision -> decision
  | Error _ -> assert_failure "expected a decision"

let value_of { Search.value = Value value; _ } = value
let nodes_of { Search.expanded_nodes = NodeCount count; _ } = count

(* One turn: Gamble has the best expected value even though it is listed last. *)
let test_best_expected_value _ =
  let decision = decide ~turns:3 ~depth:1 () in
  assert_equal ~printer:string_of_action Gamble decision.action;
  assert_equal ~printer:string_of_float 1.5 (value_of decision)

(* Expected values add up over turns. *)
let depth_cases = [ (1, 1.5); (2, 3.); (3, 4.5) ]

let depth_tests =
  List.map
    (fun (depth, expected) ->
      Printf.sprintf "depth %d" depth >:: fun _ ->
      let decision = decide ~turns:5 ~depth () in
      assert_equal ~printer:string_of_float expected (value_of decision);
      assert_equal ~printer:string_of_int depth
        (let (Search.Depth depth) = decision.completed_depth in
         depth))
    depth_cases

(* A state with no turns left is a leaf even when depth remains. *)
let test_game_ends_before_depth _ =
  let decision = decide ~turns:1 ~depth:4 () in
  assert_equal ~printer:string_of_float 1.5 (value_of decision);
  assert_equal ~printer:string_of_int 1 (nodes_of decision)

(* The root counts as one node; at depth 2 each of the 4 states after one
   turn (1 for Idle, 1 for Safe, 2 for Gamble) is expanded too. *)
let test_expanded_nodes _ =
  assert_equal ~printer:string_of_int 1 (nodes_of (decide ~turns:5 ~depth:1 ()));
  assert_equal ~printer:string_of_int 5 (nodes_of (decide ~turns:5 ~depth:2 ()))

(* With no limits given, the search uses the default depth (2 turns, so 3
   points expected) and accepts a node budget without changing the answer. *)
let test_default_limits _ =
  match Dice_search.best_action (start 5) with
  | Error _ -> assert_failure "expected a decision"
  | Ok decision ->
      assert_equal ~printer:string_of_float 3. (value_of decision);
      assert_equal Search.default_max_depth decision.completed_depth;
      let with_budget =
        Dice_search.best_action ~max_nodes:(NodeBudget 1) (start 5)
        |> Result.map value_of
      in
      assert_equal (Ok 3.) with_budget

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

let tests =
  "search"
  >::: [
         "best expected value" >:: test_best_expected_value;
         "game ends before depth" >:: test_game_ends_before_depth;
         "expanded nodes" >:: test_expanded_nodes;
         "ties go to first" >:: test_ties_go_to_first;
         "no legal action" >:: test_no_legal_action;
         "default limits" >:: test_default_limits;
       ]
       @ depth_tests @ invalid_limit_tests

let () = run_test_tt_main tests
