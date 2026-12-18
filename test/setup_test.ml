(* Tests for Setup: the steps before a battle. One side builds its team first,
   then the other side builds its team (by hand, from a trainer preset, or with
   the optimizer), and then the setup is ready. *)

open Pokelab
open Types
open OUnit2
open Fixtures

let string_of_error : Setup.error -> string = function
  | Wrong_side { expected; received } ->
      Printf.sprintf "Wrong_side (expected %s, received %s)"
        (string_of_side expected) (string_of_side received)
  | Already_complete -> "Already_complete"
  | Trainer_unavailable (TrainerID id) -> "Trainer_unavailable " ^ id
  | Optimization_unavailable -> "Optimization_unavailable"
  | Optimization_failed _ -> "Optimization_failed"

let string_of_stage : Setup.stage -> string = function
  | Choosing_first side -> "Choosing_first " ^ string_of_side side
  | Choosing_second { choosing; _ } ->
      "Choosing_second " ^ string_of_side choosing
  | Ready _ -> "Ready"

let start first_side = Setup.create ~difficulty:Medium ~first_side
let ok result = get_ok "expected the step to succeed" result
let roster_of team = Team.Roster.to_list (Team.selection team).roster
let red = TrainerID "kanto-red"

let assert_error expected = function
  | Ok _ -> assert_failure ("expected " ^ string_of_error expected)
  | Error error -> assert_equal ~printer:string_of_error expected error

(* The species on each side once the setup is ready. *)
let ready_rosters setup =
  match Setup.teams setup with
  | Some { player_team; opponent_team } ->
      (roster_of player_team, roster_of opponent_team)
  | None -> assert_failure "expected the setup to be ready"

let string_of_rosters (player, opponent) =
  let ids roster =
    String.concat "; "
      (List.map (fun (SpeciesID id) -> string_of_int id) roster)
  in
  Printf.sprintf "player [%s], opponent [%s]" (ids player) (ids opponent)

(* A new setup *)

let test_new_setup _ =
  let setup = Setup.create ~difficulty:Hard ~first_side:Opponent in
  assert_equal Hard (Setup.difficulty setup);
  assert_equal ~printer:string_of_stage (Choosing_first Opponent)
    (Setup.stage setup);
  assert_equal None (Setup.optimization_target setup);
  assert_bool "no teams yet" (Option.is_none (Setup.teams setup))

(* Building the teams in either order *)

(* Whichever side goes first, each team ends up on its own side, and the
   second side is the one the optimizer works for. *)
let order_tests =
  List.map
    (fun first ->
      let second = Battle.other_side first in
      Printf.sprintf "%s first" (string_of_side first) >:: fun _ ->
      let team_for side =
        team (match side with Player -> 25 | Opponent -> 9)
      in
      let setup =
        ok (Setup.set_team (start first) ~side:first (team_for first))
      in
      assert_equal ~printer:string_of_stage
        (Choosing_second { choosing = second; first_team = team_for first })
        (Setup.stage setup);
      assert_equal (Some second) (Setup.optimization_target setup);
      assert_bool "not ready yet" (Option.is_none (Setup.teams setup));
      let setup = ok (Setup.set_team setup ~side:second (team_for second)) in
      assert_equal None (Setup.optimization_target setup);
      assert_equal ~printer:string_of_rosters
        (roster_of (team 25), roster_of (team 9))
        (ready_rosters setup))
    [ Player; Opponent ]

(* Wrong side and finished setups *)

let test_wrong_side_first _ =
  assert_error
    (Wrong_side { expected = Player; received = Opponent })
    (Setup.set_team (start Player) ~side:Opponent (team 9))

let test_wrong_side_second _ =
  let setup = ok (Setup.set_team (start Player) ~side:Player (team 25)) in
  assert_error
    (Wrong_side { expected = Opponent; received = Player })
    (Setup.set_team setup ~side:Player (team 9))

let ready =
  let setup = ok (Setup.set_team (start Player) ~side:Player (team 25)) in
  ok (Setup.set_team setup ~side:Opponent (team 9))

let test_complete_rejects_changes _ =
  assert_error Already_complete (Setup.set_team ready ~side:Player (team 6));
  assert_error Already_complete (Setup.choose_trainer catalog ready red)

(* Trainer presets *)

(* A trainer can fill the opponent's side, whether it goes first or second. *)
let test_trainer_first _ =
  let setup = ok (Setup.choose_trainer catalog (start Opponent) red) in
  assert_equal ~printer:string_of_stage
    (Choosing_second
       { choosing = Player; first_team = ok (Team.of_trainer catalog red) })
    (Setup.stage setup)

let test_trainer_second _ =
  let setup = ok (Setup.set_team (start Player) ~side:Player (team 25)) in
  let setup = ok (Setup.choose_trainer catalog setup red) in
  assert_equal ~printer:string_of_rosters
    (roster_of (team 25), roster_of (ok (Team.of_trainer catalog red)))
    (ready_rosters setup)

(* Trainers only ever play the opponent, so a trainer cannot fill the player's
   side, at either stage. *)
let test_trainer_wrong_side _ =
  let player_second = ok (Setup.choose_trainer catalog (start Opponent) red) in
  List.iter
    (fun setup ->
      assert_error
        (Wrong_side { expected = Player; received = Opponent })
        (Setup.choose_trainer catalog setup red))
    [ start Player; player_second ]

let test_unknown_trainer _ =
  let missing = TrainerID "missing" in
  assert_error (Trainer_unavailable missing)
    (Setup.choose_trainer catalog (start Opponent) missing)

(* The optimizer *)

(* Recommendations are only for the second team, built against the first. *)
let test_recommend_second _ =
  let setup = ok (Setup.choose_trainer catalog (start Opponent) red) in
  match
    Setup.recommend catalog setup ~pool:All_species ~beam_width:(BeamWidth 5)
  with
  | Ok recommendations ->
      assert_equal ~printer:string_of_int 3 (List.length recommendations)
  | Error error -> assert_failure (string_of_error error)

let test_recommend_unavailable _ =
  List.iter
    (fun setup ->
      assert_error Optimization_unavailable
        (Setup.recommend catalog setup ~pool:All_species
           ~beam_width:(BeamWidth 5)))
    [ start Player; ready ]

(* An optimizer error comes back as Optimization_failed. *)
let test_recommend_failed _ =
  let setup = ok (Setup.set_team (start Player) ~side:Player (team 25)) in
  match
    Setup.recommend catalog setup ~pool:All_species ~beam_width:(BeamWidth 0)
  with
  | Error (Optimization_failed (Invalid_beam_width (BeamWidth 0))) -> ()
  | Error error -> assert_failure ("unexpected " ^ string_of_error error)
  | Ok _ -> assert_failure "expected the optimizer to reject width 0"

let tests =
  "setup"
  >::: [
         "new setup" >:: test_new_setup;
         "wrong side first" >:: test_wrong_side_first;
         "wrong side second" >:: test_wrong_side_second;
         "complete rejects changes" >:: test_complete_rejects_changes;
         "trainer first" >:: test_trainer_first;
         "trainer second" >:: test_trainer_second;
         "trainer wrong side" >:: test_trainer_wrong_side;
         "unknown trainer" >:: test_unknown_trainer;
         "recommend second" >:: test_recommend_second;
         "recommend unavailable" >:: test_recommend_unavailable;
         "recommend failed" >:: test_recommend_failed;
       ]
       @ order_tests

let () = run_test_tt_main tests
