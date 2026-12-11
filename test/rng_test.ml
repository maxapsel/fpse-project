open Pokelab
open OUnit2
open Rng.Syntax

let weighted probability outcome = { Types.outcome; probability }
let state = Rng.of_seed (Seed 42)

(* Run a computation from the fixed test state, keeping only its result. *)
let result computation = fst (Rng.run computation state)
let printer = Fixtures.string_of_option Fun.id

(* Sampling *)

(* Inputs that cannot be sampled. *)
let invalid_cases =
  [
    ("no outcomes", []);
    ("negative weight", [ weighted 1. "a"; weighted (-0.5) "b" ]);
    ("nan weight", [ weighted Float.nan "a" ]);
    ("infinite weight", [ weighted Float.infinity "a" ]);
    ("all zero", [ weighted 0. "a"; weighted 0. "b" ]);
  ]

let invalid_tests =
  List.map
    (fun (name, outcomes) ->
      name >:: fun _ ->
      let value, after = Rng.run (Rng.sample outcomes) state in
      assert_equal ~printer None value;
      assert_bool "nothing is drawn" (after == state))
    invalid_cases

let test_single_outcome _ =
  assert_equal ~printer (Some "only")
    (result (Rng.sample [ weighted 0.3 "only" ]))

(* [count] draws in a row, each from the state the previous one left. *)
let rec draws count outcomes =
  if count = 0 then Rng.return []
  else
    let* first = Rng.sample outcomes in
    let+ rest = draws (count - 1) outcomes in
    Option.get first :: rest

let draws_from ~seed ~count outcomes =
  fst (Rng.run (draws count outcomes) (Rng.of_seed (Seed seed)))

let test_zero_weight_never_drawn _ =
  let outcomes =
    [ weighted 0. "never"; weighted 1. "always"; weighted 0. "no" ]
  in
  List.iter
    (fun seed ->
      List.iter
        (fun value -> assert_equal ~printer:Fun.id "always" value)
        (draws_from ~seed ~count:20 outcomes))
    (List.init 20 Fun.id)

let coin = [ weighted 1. "heads"; weighted 1. "tails" ]
let list_printer = Fixtures.string_of_list Fun.id

let test_same_seed_same_draws _ =
  assert_equal ~printer:list_printer
    (draws_from ~seed:7 ~count:50 coin)
    (draws_from ~seed:7 ~count:50 coin)

(* Running a computation does not change the state it is given, so running it
   again from the same state gives the same answer. *)
let test_repeatable _ =
  let computation = draws 10 coin in
  let first = result computation in
  assert_equal ~printer:list_printer first (result computation)

(* bind passes the state along: fifty draws in a row are not all the same. *)
let test_bind_advances _ =
  let values = draws_from ~seed:7 ~count:50 coin in
  assert_bool "both sides of the coin appear"
    (List.mem "heads" values && List.mem "tails" values)

(* Weights need not sum to one; a 1:3 split comes out near 25%. *)
let test_frequencies _ =
  let count = 4000 in
  let values = draws_from ~seed:3 ~count [ weighted 1. "a"; weighted 3. "b" ] in
  let share =
    float_of_int (List.length (List.filter (( = ) "a") values))
    /. float_of_int count
  in
  assert_bool
    (Printf.sprintf "share of a was %.3f" share)
    (Float.abs (share -. 0.25) < 0.03)

(* The monad *)

let test_return_draws_nothing _ =
  let value, after = Rng.run (Rng.return 5) state in
  assert_equal ~printer:string_of_int 5 value;
  assert_bool "the state is unchanged" (after == state)

let test_map _ =
  assert_equal ~printer
    (Option.map String.uppercase_ascii (result (Rng.sample coin)))
    (result (Rng.map (Rng.sample coin) (Option.map String.uppercase_ascii)))

(* The monad laws, checked by running both sides from several seeds. A die
   roll and a function that draws a number of coin flips based on it. *)
let die = List.init 6 (fun face -> weighted 1. (face + 1))
let roll = Rng.map (Rng.sample die) Option.get
let flips n = draws n coin
let describe flips = String.concat "," flips

let same_result left right =
  List.iter
    (fun seed ->
      let run computation =
        fst (Rng.run computation (Rng.of_seed (Seed seed)))
      in
      assert_equal ~printer:Fun.id (run left) (run right))
    (List.init 10 Fun.id)

let test_left_identity _ =
  same_result
    (Rng.map (Rng.bind (Rng.return 3) flips) describe)
    (Rng.map (flips 3) describe)

let test_right_identity _ =
  same_result
    (Rng.map (Rng.bind roll Rng.return) string_of_int)
    (Rng.map roll string_of_int)

(* (m >>= f) >>= g gives the same as m >>= (fun x -> f x >>= g), with m a die
   roll, f flipping that many coins, and g a second roll after the flips. *)
let test_associativity _ =
  let f n = flips n in
  let g flips =
    Rng.map roll (fun second -> describe flips ^ "+" ^ string_of_int second)
  in
  same_result
    (Rng.bind (Rng.bind roll f) g)
    (Rng.bind roll (fun n -> Rng.bind (f n) g))

let tests =
  "rng"
  >::: invalid_tests
       @ [
           "single outcome" >:: test_single_outcome;
           "zero weight never drawn" >:: test_zero_weight_never_drawn;
           "same seed same draws" >:: test_same_seed_same_draws;
           "repeatable" >:: test_repeatable;
           "bind advances" >:: test_bind_advances;
           "frequencies" >:: test_frequencies;
           "return draws nothing" >:: test_return_draws_nothing;
           "map" >:: test_map;
           "left identity" >:: test_left_identity;
           "right identity" >:: test_right_identity;
           "associativity" >:: test_associativity;
         ]

let () = run_test_tt_main tests
