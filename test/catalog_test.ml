open Pokelab
open Types
open OUnit2
open Fixtures

let string_of_path (Catalog.CsvPath path) = Filename.basename path

let string_of_error : Catalog.csv_error -> string = function
  | Cannot_read { path; _ } -> "Cannot_read " ^ string_of_path path
  | Invalid_header { path; column } ->
      Printf.sprintf "Invalid_header %s %s" (string_of_path path) column
  | Invalid_row { at = { path; row; column }; reason } ->
      Printf.sprintf "Invalid_row %s row %d column %s: %s" (string_of_path path)
        row
        (Option.value column ~default:"-")
        reason
  | Missing_species (SpeciesID id) -> Printf.sprintf "Missing_species %d" id
  | Missing_move_slot { species = SpeciesID id; slot } ->
      Printf.sprintf "Missing_move_slot %d %s" id (string_of_move_slot slot)

(* Loading the starter data *)

let test_species _ =
  match Catalog.species catalog (SpeciesID 25) with
  | None -> assert_failure "Pikachu should be in the starter catalog"
  | Some pikachu ->
      assert_equal ~printer:Fun.id "Pikachu" pikachu.species_name;
      assert_equal (Mono Electric) pikachu.typing;
      assert_equal (HP 95) pikachu.stats.hp;
      assert_equal (Speed 95) pikachu.stats.speed;
      assert_equal
        {
          move1 = MoveID "thunderbolt";
          move2 = MoveID "thunder-wave";
          move3 = MoveID "quick-attack";
          move4 = MoveID "body-slam";
        }
        pikachu.moves

let test_dual_typing _ =
  let venusaur = Option.get (Catalog.species catalog (SpeciesID 3)) in
  assert_equal (Dual (Grass, Poison)) venusaur.typing

let test_damaging_move _ =
  match Catalog.move catalog (MoveID "body-slam") with
  | None -> assert_failure "body-slam should be in the starter catalog"
  | Some move ->
      assert_equal Normal move.element;
      assert_equal
        (Catalog.Damaging { damage_class = Physical; power = MovePower 85 })
        move.kind;
      assert_equal (Catalog.Hit_chance { probability = 1. }) move.accuracy;
      assert_equal (PP 15) move.max_pp;
      assert_equal
        [ Catalog.Inflict { target = Foe; ailment = Paralysis; chance = 0.3 } ]
        move.effects

let test_status_move _ =
  let move = Option.get (Catalog.move catalog (MoveID "sleep-powder")) in
  assert_equal Catalog.Status_move move.kind;
  assert_equal (Catalog.Hit_chance { probability = 0.75 }) move.accuracy

let test_priority _ =
  let move = Option.get (Catalog.move catalog (MoveID "quick-attack")) in
  assert_equal (Catalog.Priority 1) move.priority

(* Each starter item and the effect it should parse to. *)
let item_cases =
  [
    ("potion", Catalog.Restore_hp (HP 20));
    ("super-potion", Restore_hp (HP 50));
    ("ether", Restore_pp (PP 10));
    ( "revive",
      Revive { fraction_of_max_hp = { numerator = 1; denominator = 2 } } );
    ("antidote", Cure Poisoned);
    ("awakening", Cure Sleep);
    ("burn-heal", Cure Burn);
    ("ice-heal", Cure Freeze);
    ("paralyze-heal", Cure Paralysis);
    ("wake-tonic", Cure Drowsiness);
  ]

let item_tests =
  List.map
    (fun (id, expected) ->
      "item " ^ id >:: fun _ ->
      match Catalog.item catalog (ItemID id) with
      | None -> assert_failure (id ^ " should be in the starter catalog")
      | Some item -> assert_equal expected item.item_effect)
    item_cases

let test_all_items _ =
  assert_equal ~printer:string_of_int (List.length item_cases)
    (List.length (Catalog.all_items catalog))

let test_unknown_ids _ =
  assert_equal None (Catalog.species catalog (SpeciesID 999));
  assert_equal None (Catalog.move catalog (MoveID "splash"));
  assert_equal None (Catalog.item catalog (ItemID "rare-candy"))

(* Type effectiveness *)

let effectiveness_cases =
  [
    (Water, Mono Fire, 2.);
    (Fire, Mono Water, 0.5);
    (Normal, Mono Normal, 1.);
    (Electric, Mono Ground, 0.);
    (Normal, Mono Ghost, 0.);
    (Grass, Dual (Water, Ground), 4.);
    (Ice, Dual (Fire, Flying), 1.);
    (Fire, Dual (Grass, Poison), 2.);
    (Ground, Dual (Fire, Flying), 0.);
  ]

let effectiveness_tests =
  List.map
    (fun (attacking, defending, expected) ->
      let name = Printf.sprintf "effectiveness %g" expected in
      name >:: fun _ ->
      let (Catalog.TypeMultiplier actual) =
        Catalog.effectiveness ~attacking ~defending
      in
      assert_equal ~printer:string_of_float expected actual)
    effectiveness_cases

(* An empty accuracy field means the move always hits. *)
let test_always_hits _ =
  let moves =
    replace_once (starter "moves") ~old:"tackle,Tackle,normal,physical,40,1,"
      ~by:"tackle,Tackle,normal,physical,40,,"
  in
  let catalog = catalog_with ~replacing:[ ("moves", moves) ] in
  let tackle = Option.get (Catalog.move catalog (MoveID "tackle")) in
  assert_equal Catalog.Always_hits tackle.accuracy

(* Invalid data: each case replaces one CSV file and expects one error. *)

let species_header =
  "species_id,name,type1,type2,hp,attack,defense,sp_attack,sp_defense,speed\n"

let moves_header =
  "move_id,name,element,kind,power,accuracy,max_pp,priority,effect,target,ailment,chance\n"

let items_header = "item_id,name,effect,amount,ailment,numerator,denominator\n"

let row file row column reason =
  Printf.sprintf "Invalid_row %s.csv row %d column %s: %s" file row column
    reason

let error_cases =
  [
    ( "renamed column",
      [ ("species", replace_once species_header ~old:"species_id" ~by:"id") ],
      "Invalid_header species.csv species_id" );
    ( "missing column",
      [ ("items", "item_id,name,effect,amount,ailment,numerator\n") ],
      "Invalid_header items.csv denominator" );
    ( "extra column",
      [ ("items", String.trim items_header ^ ",price\n") ],
      "Invalid_header items.csv price" );
    ( "wrong number of fields",
      [ ("species", species_header ^ "3,Venusaur,grass\n") ],
      row "species" 2 "-" "wrong number of fields" );
    ( "not an integer",
      [ ("species", species_header ^ "3,Venusaur,grass,,lots,1,1,1,1,1\n") ],
      row "species" 2 "hp" "expected an integer" );
    ( "not positive",
      [ ("species", species_header ^ "3,Venusaur,grass,,0,1,1,1,1,1\n") ],
      row "species" 2 "hp" "expected a positive integer" );
    ( "unknown element",
      [ ("species", species_header ^ "3,Venusaur,plasma,,1,1,1,1,1,1\n") ],
      row "species" 2 "type1" "unknown element" );
    ( "duplicate element",
      [ ("species", species_header ^ "3,Venusaur,grass,grass,1,1,1,1,1,1\n") ],
      row "species" 2 "type2" "duplicate element" );
    ( "missing name",
      [ ("species", species_header ^ "3,,grass,,1,1,1,1,1,1\n") ],
      row "species" 2 "name" "expected a value" );
    ( "duplicate entry",
      [
        ( "species",
          species_header ^ "3,Venusaur,grass,,1,1,1,1,1,1\n"
          ^ "3,Venusaur,grass,,1,1,1,1,1,1\n" );
      ],
      row "species" 3 "-" "duplicate entry" );
    ( "accuracy above one",
      [
        ( "moves",
          moves_header ^ "tackle,Tackle,normal,physical,40,1.5,35,0,,,,\n" );
      ],
      row "moves" 2 "accuracy" "expected a probability between 0 and 1" );
    ( "unknown move kind",
      [ ("moves", moves_header ^ "tackle,Tackle,normal,magic,40,1,35,0,,,,\n") ],
      row "moves" 2 "kind" "unknown move kind or power" );
    ( "invalid move effect",
      [
        ( "moves",
          moves_header ^ "tackle,Tackle,normal,physical,40,1,35,0,heal,foe,,\n"
        );
      ],
      row "moves" 2 "effect" "invalid move effect" );
    ( "unknown ailment",
      [
        ( "moves",
          moves_header
          ^ "tackle,Tackle,normal,physical,40,1,35,0,inflict,foe,confusion,1\n"
        );
      ],
      row "moves" 2 "ailment" "unknown ailment" );
    ( "invalid item effect",
      [ ("items", items_header ^ "potion,Potion,teleport,20,,,\n") ],
      row "items" 2 "effect" "invalid item effect" );
    ( "revive fraction above one",
      [ ("items", items_header ^ "revive,Revive,revive,,,3,2\n") ],
      row "items" 2 "numerator" "expected a fraction of at most one" );
    ( "move slot out of range",
      [ ("species_moves", "species_id,slot,move_id\n3,5,tackle\n") ],
      row "species_moves" 2 "slot" "expected a move slot from 1 to 4" );
    ( "unknown move in a move set",
      [ ("species_moves", "species_id,slot,move_id\n3,1,splash\n") ],
      row "species_moves" 2 "move_id" "unknown move" );
    ( "move set for a missing species",
      [ ("species_moves", "species_id,slot,move_id\n999,1,tackle\n") ],
      "Missing_species 999" );
    ( "incomplete move set",
      [ ("species_moves", "species_id,slot,move_id\n3,1,tackle\n") ],
      "Missing_move_slot 3 MoveSlot2" );
    ( "repeated move",
      [
        ( "species_moves",
          replace_once (starter "species_moves") ~old:"3,2,sleep-powder"
            ~by:"3,2,razor-leaf" );
      ],
      row "species_moves" 3 "move_id" "repeated move" );
  ]

let error_tests =
  List.map
    (fun (name, replacing, expected) ->
      name >:: fun _ ->
      let directory = starter_copy ~replacing in
      match Catalog.load_csv (files_in directory) with
      | Ok _ -> assert_failure "the catalog should not load"
      | Error errors ->
          assert_equal ~printer:(string_of_list Fun.id) [ expected ]
            (List.map string_of_error errors))
    error_cases

let test_missing_file _ =
  let directory = starter_copy ~replacing:[] in
  Sys.remove (Filename.concat directory "items.csv");
  match Catalog.load_csv (files_in directory) with
  | Error [ Cannot_read { path = CsvPath path; _ } ] ->
      assert_equal ~printer:Fun.id "items.csv" (Filename.basename path)
  | Error _ | Ok _ -> assert_failure "expected one Cannot_read error"

let tests =
  "catalog"
  >::: [
         "species" >:: test_species;
         "dual typing" >:: test_dual_typing;
         "damaging move" >:: test_damaging_move;
         "status move" >:: test_status_move;
         "priority" >:: test_priority;
         "all items" >:: test_all_items;
         "unknown ids" >:: test_unknown_ids;
         "always hits" >:: test_always_hits;
         "missing file" >:: test_missing_file;
       ]
       @ item_tests @ effectiveness_tests @ error_tests

let () = run_test_tt_main tests
