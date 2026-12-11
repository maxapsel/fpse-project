open OUnit2
module Fraction = Utils.Fraction

let fraction = Fixtures.fraction
let printer = Fraction.to_string
let option_printer = Fixtures.string_of_option Fraction.to_string

(* Construction *)

let make_cases =
  [
    ("lowest terms", 2, 4, Some (1, 2));
    ("whole number", 6, 3, Some (2, 1));
    ("zero", 0, 5, Some (0, 1));
    ("more than one", 3, 2, Some (3, 2));
    ("zero denominator", 1, 0, None);
    ("negative denominator", 1, -2, None);
    ("negative numerator", -1, 2, None);
  ]

let make_tests =
  List.map
    (fun (name, numerator, denominator, expected) ->
      "make " ^ name >:: fun _ ->
      assert_equal ~printer:option_printer
        (Option.map (fun (n, d) -> fraction n d) expected)
        (Fraction.make ~numerator ~denominator))
    make_cases

let test_parts _ =
  let half = fraction 3 6 in
  assert_equal ~printer:string_of_int 1 (Fraction.numerator half);
  assert_equal ~printer:string_of_int 2 (Fraction.denominator half)

let test_of_int _ =
  assert_equal ~printer:option_printer (Some (fraction 4 1)) (Fraction.of_int 4);
  assert_equal ~printer:option_printer None (Fraction.of_int (-1))

let test_to_string _ =
  assert_equal ~printer:Fun.id "1/2" (Fraction.to_string (fraction 2 4));
  assert_equal ~printer:Fun.id "3" (Fraction.to_string (fraction 6 2))

(* Arithmetic: (left, right, sum, product). *)

let arithmetic_cases =
  [
    ((1, 2), (1, 3), (5, 6), (1, 6));
    ((1, 2), (1, 2), (1, 1), (1, 4));
    ((2, 3), (3, 4), (17, 12), (1, 2));
    ((0, 1), (5, 7), (5, 7), (0, 1));
    ((3, 1), (1, 3), (10, 3), (1, 1));
  ]

let arithmetic_tests =
  List.concat_map
    (fun ((a, b), (c, d), (sum_n, sum_d), (product_n, product_d)) ->
      let name = Printf.sprintf "%d/%d and %d/%d" a b c d in
      [
        ( "plus " ^ name >:: fun _ ->
          assert_equal ~printer (fraction sum_n sum_d)
            (Fraction.plus (fraction a b) (fraction c d)) );
        ( "times " ^ name >:: fun _ ->
          assert_equal ~printer
            (fraction product_n product_d)
            (Fraction.times (fraction a b) (fraction c d)) );
      ])
    arithmetic_cases

(* Laws checked over every pair from a small set of fractions. *)

let samples =
  List.concat_map
    (fun d -> List.init (d + 2) (fun n -> fraction n d))
    [ 1; 2; 3; 4; 6; 7 ]

let for_all_pairs check =
  List.iter
    (fun left -> List.iter (fun right -> check left right) samples)
    samples

let test_laws _ =
  for_all_pairs (fun left right ->
      assert_equal ~printer (Fraction.plus left right)
        (Fraction.plus right left);
      assert_equal ~printer
        (Fraction.times left right)
        (Fraction.times right left);
      assert_equal ~printer left (Fraction.plus left Fraction.zero);
      assert_equal ~printer left (Fraction.times left Fraction.one);
      assert_equal ~printer:string_of_int 0
        (Fraction.compare (Fraction.plus left right) (Fraction.plus right left));
      assert_bool "adding never makes a fraction smaller"
        (Fraction.compare (Fraction.plus left right) left >= 0))

let test_compare _ =
  assert_bool "1/3 < 1/2" (Fraction.compare (fraction 1 3) (fraction 1 2) < 0);
  assert_bool "3/2 > 1" (Fraction.compare (fraction 3 2) Fraction.one > 0);
  assert_bool "2/4 = 1/2" (Fraction.equal (fraction 2 4) (fraction 1 2))

(* Scaling an integer, rounding down, including values where n * numerator
   would overflow. *)

let scale_cases =
  [
    (140, (1, 2), 70);
    (7, (1, 2), 3);
    (0, (1, 2), 0);
    (10, (2, 3), 6);
    (95, (1, 1), 95);
    (5, (3, 2), 7);
    (max_int, (1, 1), max_int);
    (max_int, (2, 3), 3074457345618258602);
    (max_int, (3, 4), 3458764513820540927);
  ]

let scale_tests =
  List.map
    (fun (n, (numerator, denominator), expected) ->
      Printf.sprintf "scale %d by %d/%d" n numerator denominator >:: fun _ ->
      assert_equal ~printer:string_of_int expected
        (Fraction.scale n (fraction numerator denominator)))
    scale_cases

(* For small values, scale matches the plain formula. *)
let test_scale_matches_formula _ =
  List.iter
    (fun n ->
      List.iter
        (fun f ->
          assert_equal ~printer:string_of_int
            (n * Fraction.numerator f / Fraction.denominator f)
            (Fraction.scale n f))
        samples)
    (List.init 50 Fun.id)

let tests =
  "fraction"
  >::: [
         "parts" >:: test_parts;
         "of_int" >:: test_of_int;
         "to_string" >:: test_to_string;
         "laws" >:: test_laws;
         "compare" >:: test_compare;
         "scale matches formula" >:: test_scale_matches_formula;
       ]
       @ make_tests @ arithmetic_tests @ scale_tests

let () = run_test_tt_main tests
