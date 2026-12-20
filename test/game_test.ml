(* Tests for Game: starting a game, playing rounds and replacements against the
   AI, and saving and loading games as JSON, including rejecting tampered
   saves. Games are played through the public API by a simple player who
   always attacks and sends in their first healthy Pokémon. *)

open Pokelab
open Types
open OUnit2
open Fixtures

let ok result = get_ok "expected the step to succeed" result

let start ?(difficulty = Easy) ?(player = 25) ?(opponent = 9) () =
  let setup = Setup.create ~difficulty ~first_side:Player in
  let setup = ok (Setup.set_team setup ~side:Player (team player)) in
  let setup = ok (Setup.set_team setup ~side:Opponent (team opponent)) in
  ok (Game.start catalog setup ~seed:(Seed 1))

let battle_view game = (Game.view game).battle_view
let phase_of game = (battle_view game).phase

let round_of game =
  let (RoundNumber round) = (battle_view game).round_number in
  round

let history game = (Game.view game).history

(* The first move the player's active Pokémon has PP for, or Struggle. *)
let attack game =
  let pokemon = Battle.active (battle_view game).player_team in
  let has_pp slot =
    let { Battle.remaining_pp = PP pp; _ } = Moves.get pokemon.moves ~slot in
    pp > 0
  in
  match List.find_opt has_pp Moves.all with
  | Some slot -> Battle.Use_move slot
  | None -> Use_struggle

let first_benched game =
  let team = (battle_view game).player_team in
  List.find
    (fun slot ->
      (not (Team.Roster.equal_slot slot team.active_pokemon))
      && not (Battle.fainted (Team.Roster.get team.members ~slot)))
    Team.Roster.all

(* One step of play: attack, or send in a Pokémon when the player owes one. *)
let step game =
  match phase_of game with
  | Choosing_actions -> ok (Game.submit game ~player_action:(attack game))
  | Replacing (Player_replacement | Both_replacements) ->
      ok (Game.replace game ~replacement_slot:(first_benched game))
  | Replacing Opponent_replacement | Finished _ -> game

let rec play_until ?(limit = 300) stop game =
  if stop game then game
  else if limit = 0 then assert_failure "the game did not get there"
  else play_until ~limit:(limit - 1) stop (step game)

let player_owes_replacement game =
  match phase_of game with
  | Replacing (Player_replacement | Both_replacements) -> true
  | Choosing_actions | Replacing Opponent_replacement | Finished _ -> false

let finished game = match phase_of game with Finished _ -> true | _ -> false

let string_of_game_error : Game.action_error -> string = function
  | Battle_action_failed (Wrong_phase _) -> "Wrong_phase"
  | Battle_action_failed (Illegal_action _) -> "Illegal_action"
  | Battle_action_failed (Illegal_replacement _) -> "Illegal_replacement"
  | Ai_selection_failed _ -> "Ai_selection_failed"

let expect_error name expected = function
  | Ok _ -> assert_failure (name ^ " should fail")
  | Error error ->
      assert_equal ~printer:Fun.id expected (string_of_game_error error)

(* Starting *)

let test_incomplete_setup _ =
  let setup = Setup.create ~difficulty:Easy ~first_side:Player in
  match Game.start catalog setup ~seed:(Seed 1) with
  | Error Teams_incomplete -> ()
  | Ok _ -> assert_failure "a game needs both teams"

let test_new_game _ =
  let game = start ~difficulty:Medium () in
  let view = Game.view game in
  assert_equal Medium view.difficulty;
  assert_equal ~printer:string_of_int 1 (round_of game);
  assert_equal ~printer:string_of_phase Choosing_actions (phase_of game);
  assert_equal ~printer:string_of_int 0 (List.length view.history)

(* Playing *)

(* A round moves the game to the next round and records what happened, all
   under round 1. *)
let test_round _ =
  let game = step (start ()) in
  assert_equal ~printer:string_of_int 2 (round_of game);
  assert_bool "the round is recorded" (history game <> []);
  List.iter
    (fun { Game.round_number = RoundNumber round; _ } ->
      assert_equal ~printer:string_of_int 1 round)
    (history game)

(* When the player's Pokémon faints, they must send in another one before the
   next round: a move is refused, a fainted Pokémon is refused, and a healthy
   one is switched in. *)
let test_player_replacement _ =
  let game = play_until player_owes_replacement (start ()) in
  expect_error "a move while replacing" "Wrong_phase"
    (Game.submit game ~player_action:(attack game));
  let fainted = (battle_view game).player_team.active_pokemon in
  expect_error "a fainted replacement" "Illegal_replacement"
    (Game.replace game ~replacement_slot:fainted);
  let slot = first_benched game in
  let game = ok (Game.replace game ~replacement_slot:slot) in
  assert_bool "the new Pokémon is active"
    (Team.Roster.equal_slot slot (battle_view game).player_team.active_pokemon);
  assert_bool "the switch is recorded"
    (List.exists
       (function
         | { Game.event = Battle.Pokemon_switched { side = Player; _ }; _ } ->
             true
         | _ -> false)
       (history game))

(* The player's choices come from the game itself: moves and switches while
   choosing, only healthy benched Pokémon while replacing, and nothing once the
   battle is over. Every listed action is accepted. *)
let test_legal_choices _ =
  let game = start () in
  let actions = Game.legal_actions game in
  assert_bool "moves are offered" (List.mem (attack game) actions);
  assert_equal [] (Game.legal_replacements game);
  List.iter
    (fun player_action ->
      assert_bool "a listed action is accepted"
        (Result.is_ok (Game.submit game ~player_action)))
    actions;
  let game = play_until player_owes_replacement game in
  assert_equal [] (Game.legal_actions game);
  let slots = Game.legal_replacements game in
  assert_bool "the first healthy benched Pokémon is offered"
    (List.exists (Team.Roster.equal_slot (first_benched game)) slots);
  assert_bool "the fainted active Pokémon is not offered"
    (not
       (List.exists
          (Team.Roster.equal_slot (battle_view game).player_team.active_pokemon)
          slots));
  let game = play_until finished game in
  assert_equal [] (Game.legal_actions game);
  assert_equal [] (Game.legal_replacements game)

let test_replace_when_not_owed _ =
  let game = start () in
  expect_error "a replacement mid-round" "Wrong_phase"
    (Game.replace game ~replacement_slot:(first_benched game))

(* Easy never switches by choice, so when its active Pokémon changes, its last
   one fainted and the AI sent in the next by itself, without waiting for the
   player. *)
let test_opponent_replaces_itself _ =
  let first = (battle_view (start ())).opponent_team.active_pokemon in
  let replaced game =
    not
      (Team.Roster.equal_slot first
         (battle_view game).opponent_team.active_pokemon)
  in
  let game = play_until replaced (start ()) in
  assert_bool "the AI does not leave a replacement pending"
    (phase_of game <> Replacing Opponent_replacement)

(* Saving and loading *)

let round_trip game =
  let json = Game.to_json game in
  match Game.of_json catalog json with
  | Some loaded ->
      assert_equal ~printer:Yojson.Safe.to_string json (Game.to_json loaded)
  | None -> assert_failure "the saved game should load"

let round_trip_tests =
  List.map
    (fun (name, difficulty) ->
      name ^ " game round trip" >:: fun _ ->
      let game = start ~difficulty () in
      round_trip (step (step (step game))))
    [ ("easy", Easy); ("medium", Medium); ("hard", Hard) ]

let test_finished_round_trip _ = round_trip (play_until finished (start ()))

(* A game saved while the player owes a replacement loads in that state. *)
let test_replacing_round_trip _ =
  round_trip (play_until player_owes_replacement (start ()))

(* Tampered saves *)

let set key value = function
  | `Assoc fields -> `Assoc ((key, value) :: List.remove_assoc key fields)
  | json -> json

let history_entries json =
  match Yojson.Safe.Util.member "history" json with
  | `List entries -> entries
  | _ -> assert_failure "a save has a history list"

let rejects name ~from tamper =
  name >:: fun _ ->
  let json = Game.to_json (from ()) in
  assert_bool
    (name ^ " should not load")
    (Option.is_none (Game.of_json catalog (tamper json)))

let three_rounds () = step (step (step (start ())))
let replacing () = play_until player_owes_replacement (start ())
let finished_game () = play_until finished (start ())

let rejection_tests =
  [
    rejects "not an object" ~from:start (fun _ -> `List []);
    rejects "unknown difficulty" ~from:start
      (set "difficulty" (`String "expert"));
    rejects "broken random state" ~from:start (set "rng" (`String "abc"));
    rejects "missing random state" ~from:start (set "rng" `Null);
    rejects "history not a list" ~from:start (set "history" (`String "none"));
    rejects "malformed history entry" ~from:three_rounds (fun json ->
        set "history" (`List [ `String "bad" ]) json);
    rejects "entry from a later round" ~from:three_rounds (fun json ->
        let late = `List [ `Int 99; `Null ] in
        set "history" (`List (history_entries json @ [ late ])) json);
    rejects "rounds missing from history" ~from:three_rounds (fun json ->
        set "history" (`List [ List.hd (history_entries json) ]) json);
    (* The ending must be the last entry. *)
    rejects "events after the ending" ~from:finished_game (fun json ->
        let entries = history_entries json in
        let ending = List.nth entries (List.length entries - 1) in
        set "history" (`List (entries @ [ ending ])) json);
    (* A round in progress has no events yet (a switch into it aside). The
       last entry is from the current round, since a replacement does not
       start a new one. *)
    rejects "events for the round in progress" ~from:three_rounds (fun json ->
        let entries = history_entries json in
        let current =
          match
            (List.nth entries (List.length entries - 1), List.hd entries)
          with
          | `List [ round; _ ], `List [ _; move ] -> `List [ round; move ]
          | _ -> assert_failure "history entries are pairs"
        in
        set "history" (`List (entries @ [ current ])) json);
    (* While a replacement is owed, the next round has not started. *)
    rejects "events while a replacement is owed" ~from:replacing (fun json ->
        let entries = history_entries json in
        let next =
          match
            (List.nth entries (List.length entries - 1), List.hd entries)
          with
          | `List [ `Int round; _ ], `List [ _; move ] ->
              `List [ `Int (round + 1); move ]
          | _ -> assert_failure "history entries are pairs"
        in
        set "history" (`List (entries @ [ next ])) json);
    rejects "finished without its ending" ~from:finished_game (fun json ->
        let entries = history_entries json in
        let without_last =
          List.filteri (fun i _ -> i < List.length entries - 1) entries
        in
        set "history" (`List without_last) json);
  ]

(* The presentation's demo on the full catalog: Hard, Blue chosen first, the
   optimizer's best team, then Surf. Blue switches to Gengar, which survives
   with 29 HP, and a saved and reloaded copy plays the next round the same. *)
let full_dir =
  if Sys.file_exists "../data/full/species.csv" then "../data/full"
  else "data/full"

let string_of_species (SpeciesID id) = string_of_int id

let test_demo_against_blue _ =
  let catalog =
    get_ok "Could not load the full catalog"
      (Catalog.load_csv (files_in full_dir))
  in
  let setup = Setup.create ~difficulty:Hard ~first_side:Opponent in
  let setup =
    ok (Setup.choose_trainer catalog setup (TrainerID "kanto-blue"))
  in
  let best =
    match
      ok
        (Setup.recommend catalog setup ~pool:All_species
           ~beam_width:(BeamWidth 20))
    with
    | best :: _ -> best
    | [] -> assert_failure "expected a recommendation"
  in
  assert_bool "the best team scores 122.79"
    (close ~epsilon:0.005 122.79 best.assessment.total);
  let omastar = SpeciesID 139 in
  assert_equal ~printer:string_of_species omastar
    (Team.member best.team ~slot:Team.Roster.first);
  let setup = ok (Setup.set_team setup ~side:Player best.team) in
  let game = ok (Game.start catalog setup ~seed:(Seed 1)) in
  let moves = (Option.get (Catalog.species catalog omastar)).moves in
  let surf =
    Battle.Use_move
      (List.find (fun slot -> Moves.get moves ~slot = MoveID "surf") Moves.all)
  in
  let game = ok (Game.submit game ~player_action:surf) in
  let blue = Battle.active (battle_view game).opponent_team in
  assert_equal ~printer:string_of_species (SpeciesID 94) blue.species_id;
  assert_equal ~printer:string_of_int 29 (hp_of blue);
  let directory = Save.SaveDirectory (Filename.temp_dir "pokelab-demo" "") in
  ignore
    (ok
       (Lwt_main.run (Save.write_latest ~directory ~opponent_name:"Blue" game)));
  let loaded =
    match ok (Lwt_main.run (Save.read_latest catalog ~directory)) with
    | Some session -> session.game
    | None -> assert_failure "expected the saved game"
  in
  let next game = Game.to_json (ok (Game.submit game ~player_action:surf)) in
  assert_equal ~cmp:Yojson.Safe.equal ~printer:Yojson.Safe.to_string (next game)
    (next loaded)

let tests =
  "game"
  >::: [
         "incomplete setup" >:: test_incomplete_setup;
         "new game" >:: test_new_game;
         "round" >:: test_round;
         "player replacement" >:: test_player_replacement;
         "legal choices" >:: test_legal_choices;
         "replace when not owed" >:: test_replace_when_not_owed;
         "opponent replaces itself" >:: test_opponent_replaces_itself;
         "finished round trip" >:: test_finished_round_trip;
         "replacing round trip" >:: test_replacing_round_trip;
         "demo against Blue" >:: test_demo_against_blue;
       ]
       @ round_trip_tests @ rejection_tests

let () = run_test_tt_main tests
