open OUnit2
open Pokelab
open Types
open Fixtures

(* The same checks for every slot collection, whatever its size: slots are
   numbered 1 to size, out-of-range numbers and wrong-length lists are refused,
   and setting one slot changes only that slot and leaves the original alone. *)
let check_slots ~size (module S : Team_slots.S) _ =
  let numbers = List.init size (fun i -> i + 1) in
  assert_equal ~printer:string_of_int size S.size;
  assert_equal 1 (S.to_int S.first);
  assert_equal numbers (List.map S.to_int S.all);
  assert_equal None (S.of_int 0);
  assert_equal None (S.of_int (size + 1));
  assert_equal None (S.of_list (List.tl numbers));
  assert_equal None (S.of_list (0 :: numbers));
  let original = Option.get (S.of_list numbers) in
  List.iter
    (fun slot ->
      let n = S.to_int slot in
      assert_bool "slot round trip"
        (S.equal_slot slot (Option.get (S.of_int n)));
      let updated = S.set original ~slot 0 in
      assert_equal
        (List.map (fun i -> if i = n then 0 else i) numbers)
        (S.to_list updated);
      assert_equal numbers (S.to_list original))
    S.all

let test_empty_size _ =
  let make size () =
    let module Empty =
      Team_slots.Make
        (struct
          let size = size
        end)
        ()
    in
    ignore Empty.first
  in
  List.iter
    (fun size ->
      assert_raises (Invalid_argument "Team_slots.Make: size must be positive")
        (make size))
    [ 0; -1 ]

let test_trainer_json _ =
  let red = Result.get_ok (Team.of_trainer catalog (TrainerID "kanto-red")) in
  let json : Yojson.Safe.t =
    `Assoc
      [
        ("roster", `List (List.map (fun id -> `Int id) [ 25; 3; 6; 9; 143; 54 ]));
        ( "bag",
          `List
            (List.map
               (fun id -> `String id)
               [
                 "potion"; "potion"; "ether"; "revive"; "antidote"; "awakening";
               ]) );
      ]
  in
  assert_equal json (Team.to_json red);
  assert_equal (Some json) (Option.map Team.to_json (Team.of_json catalog json))

let test_bad_trainer_columns _ =
  let check old by column =
    let csv = replace_once (starter "trainers") ~old ~by in
    let directory = starter_copy ~replacing:[ ("trainers", csv) ] in
    match Catalog.load_csv (files_in directory) with
    | Error [ Invalid_row { at; _ } ] ->
        assert_equal 2 at.row;
        assert_equal (Some column) at.column
    | _ -> assert_failure "expected a trainer field error"
  in
  check "143,54,potion" "143,25,potion" "member6";
  check "antidote,awakening" "antidote,missing" "item6"

(* Each choice uses the same starting state, as sibling branches in search do. *)
let test_bag_branches _ =
  let potion = ItemID "potion" in
  let bag = Team.Bag.init (fun _ -> potion) in
  let before =
    Battle.create catalog ~player:(team ~bag 25) ~opponent:(team 9)
  in
  let before = set_hp 1 before Player in
  let entries battle = Team.Bag.to_list (Battle.team_for battle Player).bag in
  let branches =
    List.map
      (fun slot ->
        let after, _ =
          Battle.For_testing.use_item before Player slot
            (Pokemon_target Team.Roster.first)
        in
        (slot, after))
      Team.Bag.all
  in
  List.iter
    (fun (chosen, after) ->
      let expected =
        List.map
          (fun slot ->
            if Team.Bag.equal_slot chosen slot then Battle.Used potion
            else Available potion)
          Team.Bag.all
      in
      assert_equal expected (entries after);
      assert_equal 21 (hp_of (active_on after Player)))
    branches;
  assert_equal
    (List.map (fun _ -> Battle.Available potion) Team.Bag.all)
    (entries before);
  assert_equal 1 (hp_of (active_on before Player))

let test_saved_slots _ =
  let bag = Team.Bag.init (fun _ -> ItemID "potion") in
  let before =
    Battle.create catalog ~player:(team ~bag 25) ~opponent:(team 9)
  in
  let switched, switches =
    Battle.For_testing.switch before Player (team_slot 2)
  in
  let after, items =
    Battle.For_testing.use_item (set_hp 1 switched Player) Player (bag_slot 6)
      (Pokemon_target (team_slot 2))
  in
  let json = Battle.to_json after in
  let open Yojson.Safe.Util in
  let player = member "player" json in
  assert_equal (`Int 2) (member "active" player);
  assert_equal (`List [ `Int 6 ]) (member "used" player);
  let restored = Option.get (Battle.of_json catalog json) in
  assert_equal json (Battle.to_json restored);
  List.iter
    (fun event ->
      assert_equal (Some event)
        (Battle.event_of_json restored (Battle.event_to_json event)))
    (switches @ items);
  let reject field value =
    let replace key value obj =
      `Assoc ((key, value) :: List.remove_assoc key (to_assoc obj))
    in
    let invalid = replace "player" (replace field value player) json in
    assert_equal None (Battle.of_json catalog invalid)
  in
  reject "active" (`Int 0);
  reject "used" (`List [ `Int 7 ]);
  reject "used" (`List [ `Int 6; `Int 6 ]);
  reject "members" (`List []);
  reject "roster" (`List []);
  reject "bag" (`List [])

let test_game_history _ =
  let bag = Team.Bag.init (fun _ -> ItemID "potion") in
  let setup = Setup.create ~difficulty:Easy ~first_side:Player in
  let setup =
    Result.get_ok (Setup.set_team setup ~side:Player (team ~bag 25))
  in
  let setup = Result.get_ok (Setup.set_team setup ~side:Opponent (team 143)) in
  let game = Result.get_ok (Game.start catalog setup ~seed:(Seed 1)) in
  let submit game player_action =
    Result.get_ok (Game.submit game ~player_action)
  in
  let slot = team_slot 6 in
  let switched = submit game (Switch_to slot) in
  let healed =
    submit switched
      (Use_item { bag_slot = bag_slot 6; target = Pokemon_target slot })
  in
  let json = Game.to_json healed in
  assert_equal (Some json) (Option.map Game.to_json (Game.of_json catalog json))

let test_optimizer_roster _ =
  let recommend ids =
    let pool = Optimizer.Only_species (List.map (fun id -> SpeciesID id) ids) in
    Optimizer.recommend catalog ~against:(team 9) ~pool
      ~beam_width:(BeamWidth 8)
  in
  assert_equal
    (Error (Optimizer.Too_few_distinct_candidates { available = 5 }))
    (recommend [ 3; 6; 9; 25; 54; 54 ]);
  (* The best answer to the opponent's Blastoise leads; the rest keep
     Pokédex order. *)
  match recommend [ 54; 25; 9; 6; 3; 59 ] with
  | Ok [ { team; _ } ] ->
      let selected = Team.selection team in
      assert_equal [ 9; 3; 6; 25; 54; 59 ]
        (List.map
           (fun (SpeciesID n) -> n)
           (Team.Roster.to_list selected.roster));
      assert_equal Team.Bag.size (List.length (Team.Bag.to_list selected.bag))
  | _ -> assert_failure "expected the single complete roster"

let () =
  run_test_tt_main
    ("team slots"
    >::: [
           "roster bounds and updates"
           >:: check_slots ~size:6 (module Team.Roster);
           "bag bounds and updates" >:: check_slots ~size:6 (module Team.Bag);
           "move bounds and updates" >:: check_slots ~size:4 (module Moves);
           "sizes below 1 are rejected" >:: test_empty_size;
           "trainer CSV and team JSON order" >:: test_trainer_json;
           "trainer error columns" >:: test_bad_trainer_columns;
           "independent item branches" >:: test_bag_branches;
           "battle and event slot encoding" >:: test_saved_slots;
           "game history with switch and item" >:: test_game_history;
           "optimizer requires a full roster" >:: test_optimizer_roster;
         ])
