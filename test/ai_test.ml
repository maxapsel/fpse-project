open Pokelab
open Types
open OUnit2
open Fixtures

let rng = Rng.of_seed (Seed 1)

let value battle =
  let (Search.Value value) = Ai.evaluate battle in
  value

let string_of_choice : Ai.choice -> string = function
  | No_action_required -> "No_action_required"
  | Chosen_action action -> "Chosen_action " ^ string_of_action action
  | Chosen_replacement slot -> "Chosen_replacement " ^ string_of_team_slot slot

(* The AI's choice, run from [rng], and the state after it. *)
type selection = { choice : Ai.choice; next_rng : Rng.state }

let choose ?(rng = rng) difficulty battle =
  match Rng.run (Ai.choose ~difficulty battle) rng with
  | Ok choice, next_rng -> { choice; next_rng }
  | Error _, _ -> assert_failure "the AI should be able to choose"

(* The battle after the active Pokémon on [side] faints, waiting for a
   replacement. *)
let needs_replacement side =
  (Battle.finish_round (set_hp 0 (battle 25 9) side) []).resulting_battle

let finished ~player_defeated ~opponent_defeated =
  let battle = battle 25 9 in
  let battle = if player_defeated then faint_all battle Player else battle in
  let battle =
    if opponent_defeated then faint_all battle Opponent else battle
  in
  (Battle.finish_round battle []).resulting_battle

(* Evaluation *)

let test_even_start _ =
  assert_equal ~printer:string_of_float 0. (value (battle 25 25))

let test_hp_advantage _ =
  let hurt_player = set_hp 1 (battle 25 25) Player in
  let hurt_opponent = set_hp 1 (battle 25 25) Opponent in
  assert_bool "the AI is ahead when the player is hurt" (value hurt_player > 0.);
  assert_bool "the AI is behind when it is hurt" (value hurt_opponent < 0.)

let test_condition_penalty _ =
  let poisoned = set_condition (Some Poisoned) (battle 25 25) Opponent in
  let asleep = set_condition (Some (Sleep Sleep2)) (battle 25 25) Opponent in
  assert_bool "poison counts against the AI" (close (value poisoned) (-0.1));
  assert_bool "sleep costs more than poison" (value asleep < value poisoned)

(* A finished battle on round 1 is worth 1000 - 1 to the winner. *)
let finished_cases =
  [
    ("AI wins", true, false, 999.);
    ("AI loses", false, true, -999.);
    ("draw", true, true, 0.);
  ]

let finished_tests =
  List.map
    (fun (name, player_defeated, opponent_defeated, expected) ->
      name >:: fun _ ->
      assert_equal ~printer:string_of_float expected
        (value (finished ~player_defeated ~opponent_defeated)))
    finished_cases

(* Easy *)

let test_easy_picks_a_move _ =
  match (choose Easy (battle 25 9)).choice with
  | Chosen_action (Use_move _) -> ()
  | choice -> assert_failure ("expected a move, got " ^ string_of_choice choice)

let test_easy_same_seed _ =
  let pick () = (choose Easy (battle 25 9)).choice in
  assert_equal ~printer:string_of_choice (pick ()) (pick ())

(* Over many seeds Easy uses more than one move, and only ever moves. *)
let test_easy_varies _ =
  let choices =
    List.init 30 (fun seed ->
        (choose ~rng:(Rng.of_seed (Seed seed)) Easy (battle 25 9)).choice)
  in
  assert_bool "only moves"
    (List.for_all
       (function Ai.Chosen_action (Use_move _) -> true | _ -> false)
       choices);
  assert_bool "more than one move"
    (List.length (List.sort_uniq compare choices) > 1)

let test_easy_replacement _ =
  let battle = needs_replacement Opponent in
  match (choose Easy battle).choice with
  | Chosen_replacement slot ->
      assert_bool "a benched slot"
        (List.exists
           (Team.Roster.equal_slot slot)
           (Battle.legal_replacements battle ~side:Opponent))
  | choice ->
      assert_failure ("expected a replacement, got " ^ string_of_choice choice)

let no_action_tests =
  List.map
    (fun difficulty ->
      let name =
        match difficulty with
        | Easy -> "easy"
        | Medium -> "medium"
        | Hard -> "hard"
      in
      name ^ " owes nothing" >:: fun _ ->
      let finished = finished ~player_defeated:true ~opponent_defeated:false in
      assert_equal ~printer:string_of_choice No_action_required
        (choose difficulty finished).choice;
      (* Only the player owes a replacement, so the AI has nothing to do. *)
      assert_equal ~printer:string_of_choice No_action_required
        (choose difficulty (needs_replacement Player)).choice)
    [ Easy; Medium ]

(* Medium *)

(* Pikachu is faster than Blastoise, which has 1 HP left: Thunderbolt (the
   first move that knocks it out) beats switching or the status move. *)
let test_medium_finishing_blow _ =
  let battle = set_hp 1 (battle 9 25) Player in
  assert_equal ~printer:string_of_choice (Chosen_action (Use_move MoveSlot1))
    (choose Medium battle).choice

(* Medium is not a fixed rule: against a full-HP Blastoise it may switch, but
   whatever it picks must be legal. *)
let test_medium_legal _ =
  let battle = battle 9 25 in
  match (choose Medium battle).choice with
  | Chosen_action action ->
      assert_bool
        (string_of_action action ^ " is legal")
        (List.mem action (Battle.legal_actions battle ~side:Opponent))
  | choice ->
      assert_failure ("expected an action, got " ^ string_of_choice choice)

(* Medium is deterministic: it draws nothing, so the state comes back as is. *)
let test_medium_draws_nothing _ =
  let selection = choose Medium (battle 9 25) in
  assert_bool "Medium leaves the state unchanged" (selection.next_rng == rng)

(* Easy draws once, so the state moves on. *)
let test_easy_draws _ =
  let selection = choose Easy (battle 25 9) in
  assert_bool "Easy advances the state" (selection.next_rng != rng)

let test_medium_replacement _ =
  let battle = needs_replacement Opponent in
  match (choose Medium battle).choice with
  | Chosen_replacement slot ->
      assert_bool "a benched slot"
        (List.exists
           (Team.Roster.equal_slot slot)
           (Battle.legal_replacements battle ~side:Opponent))
  | choice ->
      assert_failure ("expected a replacement, got " ^ string_of_choice choice)

let tests =
  "ai"
  >::: [
         "even start" >:: test_even_start;
         "hp advantage" >:: test_hp_advantage;
         "condition penalty" >:: test_condition_penalty;
         "easy picks a move" >:: test_easy_picks_a_move;
         "easy same seed" >:: test_easy_same_seed;
         "easy varies" >:: test_easy_varies;
         "easy replacement" >:: test_easy_replacement;
         "medium finishing blow" >:: test_medium_finishing_blow;
         "medium legal" >:: test_medium_legal;
         "medium draws nothing" >:: test_medium_draws_nothing;
         "easy draws" >:: test_easy_draws;
         "medium replacement" >:: test_medium_replacement;
       ]
       @ finished_tests @ no_action_tests

let () = run_test_tt_main tests
