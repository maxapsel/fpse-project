open Pokelab
open OUnit2

let weighted probability outcome = { Types.outcome; probability }
let rng = Rng.of_seed (Seed 42)
let sampled outcomes = Rng.sample rng outcomes

let sampled_value rng outcomes =
  Option.map
    (fun { Rng.sampled_value; _ } -> sampled_value)
    (Rng.sample rng outcomes)

let printer = Fixtures.string_of_option Fun.id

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
      name >:: fun _ -> assert_equal ~printer None (sampled_value rng outcomes))
    invalid_cases

let test_single_outcome _ =
  assert_equal ~printer (Some "only")
    (sampled_value rng [ weighted 0.3 "only" ])

(* Draw [count] values, passing each draw's next_rng to the next one. *)
let draws ~seed ~count outcomes =
  let rec go rng count acc =
    if count = 0 then List.rev acc
    else
      match Rng.sample rng outcomes with
      | None -> List.rev acc
      | Some { sampled_value; next_rng } ->
          go next_rng (count - 1) (sampled_value :: acc)
  in
  go (Rng.of_seed (Seed seed)) count []

let test_zero_weight_never_drawn _ =
  let outcomes =
    [ weighted 0. "never"; weighted 1. "always"; weighted 0. "no" ]
  in
  List.iter
    (fun seed ->
      List.iter
        (fun value -> assert_equal ~printer:Fun.id "always" value)
        (draws ~seed ~count:20 outcomes))
    (List.init 20 Fun.id)

let coin = [ weighted 1. "heads"; weighted 1. "tails" ]

let test_same_seed_same_draws _ =
  assert_equal
    ~printer:(Fixtures.string_of_list Fun.id)
    (draws ~seed:7 ~count:50 coin)
    (draws ~seed:7 ~count:50 coin)

(* Sampling does not change the state it is given. *)
let test_input_unchanged _ =
  let first = sampled_value rng coin in
  ignore (sampled coin);
  assert_equal ~printer first (sampled_value rng coin)

(* Chaining through next_rng moves on: fifty draws are not all the same. *)
let test_next_rng_advances _ =
  let values = draws ~seed:7 ~count:50 coin in
  assert_bool "both sides of the coin appear"
    (List.mem "heads" values && List.mem "tails" values)

(* Weights need not sum to one; a 1:3 split comes out near 25%. *)
let test_frequencies _ =
  let count = 4000 in
  let values = draws ~seed:3 ~count [ weighted 1. "a"; weighted 3. "b" ] in
  let share =
    float_of_int (List.length (List.filter (( = ) "a") values))
    /. float_of_int count
  in
  assert_bool
    (Printf.sprintf "share of a was %.3f" share)
    (Float.abs (share -. 0.25) < 0.03)

let tests =
  "rng"
  >::: invalid_tests
       @ [
           "single outcome" >:: test_single_outcome;
           "zero weight never drawn" >:: test_zero_weight_never_drawn;
           "same seed same draws" >:: test_same_seed_same_draws;
           "input unchanged" >:: test_input_unchanged;
           "next rng advances" >:: test_next_rng_advances;
           "frequencies" >:: test_frequencies;
         ]

let () = run_test_tt_main tests
