open Pokelab
open Types
open OUnit2
open Fixtures

let string_of_error : Team.error -> string = function
  | Unknown_species { slot; id = SpeciesID id } ->
      Printf.sprintf "Unknown_species %d in %s" id (string_of_team_slot slot)
  | Repeated_species { id = SpeciesID id; first_slot; repeated_slot } ->
      Printf.sprintf "Repeated_species %d in %s and %s" id
        (string_of_team_slot first_slot)
        (string_of_team_slot repeated_slot)
  | Unknown_item { slot; id = ItemID id } ->
      Printf.sprintf "Unknown_item %s in %s" id (string_of_bag_slot slot)
  | Unknown_trainer (TrainerID id) -> "Unknown_trainer " ^ id

let create roster bag = Team.create catalog { roster; bag }

let expect_error expected result =
  match result with
  | Ok _ -> assert_failure ("expected " ^ string_of_error expected)
  | Error error -> assert_equal ~printer:string_of_error expected error

let valid_roster = roster [ 25; 3; 6; 9; 143; 54 ]

let test_valid _ =
  match create valid_roster default_bag with
  | Error error -> assert_failure (string_of_error error)
  | Ok team ->
      let species slot =
        let (SpeciesID id) = Team.member team ~slot in
        id
      in
      assert_equal ~printer:string_of_int 25 (species Team.Roster.first);
      assert_equal ~printer:string_of_int 54 (species (team_slot 6));
      let (ItemID first) = Team.item team ~slot:Team.Bag.first in
      let (ItemID last) = Team.item team ~slot:(bag_slot 6) in
      assert_equal ~printer:Fun.id "potion" first;
      assert_equal ~printer:Fun.id "awakening" last

(* Items may repeat, unlike species. *)
let test_repeated_items _ =
  let bag = Team.Bag.set default_bag ~slot:(bag_slot 2) (ItemID "potion") in
  assert_bool "a bag may hold two potions"
    (Result.is_ok (create valid_roster bag))

let test_unknown_species _ =
  expect_error
    (Unknown_species { slot = team_slot 3; id = SpeciesID 999 })
    (create (roster [ 25; 3; 999; 9; 143; 54 ]) default_bag)

let test_repeated_species _ =
  expect_error
    (Repeated_species
       {
         id = SpeciesID 25;
         first_slot = Team.Roster.first;
         repeated_slot = team_slot 4;
       })
    (create (roster [ 25; 3; 6; 25; 143; 54 ]) default_bag)

let test_unknown_item _ =
  expect_error
    (Unknown_item { slot = bag_slot 2; id = ItemID "rare-candy" })
    (create valid_roster
       (Team.Bag.set default_bag ~slot:(bag_slot 2) (ItemID "rare-candy")))

(* An unknown species is reported before an unknown item. *)
let test_species_checked_first _ =
  expect_error
    (Unknown_species { slot = team_slot 2; id = SpeciesID 1 })
    (create
       (roster [ 25; 1; 6; 9; 143; 54 ])
       (Team.Bag.set default_bag ~slot:Team.Bag.first (ItemID "rare-candy")))

let tests =
  "team"
  >::: [
         "valid team" >:: test_valid;
         "repeated items" >:: test_repeated_items;
         "unknown species" >:: test_unknown_species;
         "repeated species" >:: test_repeated_species;
         "unknown item" >:: test_unknown_item;
         "species checked first" >:: test_species_checked_first;
       ]

let () = run_test_tt_main tests
