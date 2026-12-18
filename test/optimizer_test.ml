(* Tests for the team optimizer's recommendations, on the starter catalog:
   the alternatives must be real alternatives, and each team must be ordered
   so its best answer to the opponent's lead goes first. *)

open Pokelab
open Types
open OUnit2
open Fixtures

let ids team =
  List.map
    (fun (SpeciesID id) -> id)
    (Team.Roster.to_list (Team.selection team).roster)

let only ids = Optimizer.Only_species (List.map (fun id -> SpeciesID id) ids)

let recommend ?(pool = Optimizer.All_species) ?(width = 5) against =
  match
    Optimizer.recommend catalog ~against ~pool ~beam_width:(BeamWidth width)
  with
  | Ok recommendations -> recommendations
  | Error _ -> assert_failure "expected recommendations"

let rosters recommendations =
  List.map
    (fun (recommendation : Optimizer.recommendation) -> ids recommendation.team)
    recommendations

let total (recommendation : Optimizer.recommendation) =
  let (Optimizer.Score score) = recommendation.assessment.total in
  score

(* How many members of [a] are not in [b]. *)
let changes a b = List.length (List.filter (fun id -> not (List.mem id b)) a)

let string_of_ids ids =
  "[" ^ String.concat "; " (List.map string_of_int ids) ^ "]"

(* Distinct alternatives *)

(* With all 8 starter species and a beam wide enough to keep every partial
   team, every possible team is ranked. Each alternative then differs from
   every team above it by at least 2 members, and the best team comes first.
   (A narrow beam over so few species can run out of such teams; then the
   best remaining ones fill the list, as below.) *)
let test_alternatives_differ _ =
  let recommendations = recommend ~width:100 (team 59) in
  let teams = rosters recommendations in
  assert_equal ~printer:string_of_int 3 (List.length teams);
  List.iteri
    (fun i a ->
      List.iteri
        (fun j b ->
          if i < j then
            assert_bool
              (string_of_ids a ^ " and " ^ string_of_ids b
             ^ " differ by fewer than 2")
              (changes a b >= 2))
        teams)
    teams;
  let best = total (List.hd recommendations) in
  List.iter
    (fun recommendation ->
      assert_bool "the first team scores highest" (best >= total recommendation))
    recommendations

(* With 7 candidates, any two teams share 5 members, so no alternative can
   differ by 2. The best remaining teams fill the list instead. *)
let test_small_pool_fills _ =
  let teams =
    rosters (recommend ~pool:(only [ 3; 6; 9; 25; 54; 59; 94 ]) (team 143))
  in
  assert_equal ~printer:string_of_int 3 (List.length teams);
  let distinct = List.sort_uniq compare (List.map (List.sort compare) teams) in
  assert_equal ~printer:string_of_int 3 (List.length distinct)

(* With exactly 6 candidates there is only one team to recommend. *)
let test_exact_pool _ =
  let teams =
    rosters (recommend ~pool:(only [ 3; 6; 9; 25; 54; 143 ]) (team 59))
  in
  assert_equal ~printer:string_of_int 1 (List.length teams)

(* Lead *)

(* Against an Arcanine (fire) lead, Blastoise (water) hits hardest and keeps
   the most HP, so it leads; the rest stay in Pokédex order. *)
let test_lead_answers_opponent _ =
  match
    rosters (recommend ~pool:(only [ 3; 9; 25; 54; 94; 143 ]) (team 59))
  with
  | [ roster ] ->
      assert_equal ~printer:string_of_ids [ 9; 3; 25; 54; 94; 143 ] roster
  | teams ->
      assert_failure
        (Printf.sprintf "expected one team, got %d" (List.length teams))

(* Every recommended team, whatever its lead, keeps the rest in Pokédex
   order. *)
let lead_cases = [ 3; 6; 9; 25; 54; 59; 94; 143 ]

let order_tests =
  List.map
    (fun lead ->
      Printf.sprintf "rest in Pokédex order against %d" lead >:: fun _ ->
      List.iter
        (fun roster ->
          let rest = List.tl roster in
          assert_equal ~printer:string_of_ids (List.sort compare rest) rest)
        (rosters (recommend (team lead))))
    lead_cases

let tests =
  "optimizer"
  >::: [
         "alternatives differ" >:: test_alternatives_differ;
         "small pool fills" >:: test_small_pool_fills;
         "exact pool" >:: test_exact_pool;
         "lead answers opponent" >:: test_lead_answers_opponent;
       ]
       @ order_tests

let () = run_test_tt_main tests
