(* Tests for Save: the single save slot on disk. Each test works in a fresh
   temporary directory, writes and reads real files, and checks that broken or
   unreadable saves come back as the right error. *)

open Pokelab
open Types
open OUnit2
open Fixtures

let run = Lwt_main.run
let ok result = get_ok "expected the step to succeed" result

(* A fresh directory for one test; [name] is where the saves go inside it, not
   yet created. *)
let fresh_dir () = Filename.temp_dir "pokelab-save-test" ""
let saves_in dir = Filename.concat dir "saves"
let latest_path dir = Filename.concat dir "latest.json"

let game ?(difficulty = Medium) () =
  let setup = Setup.create ~difficulty ~first_side:Player in
  let setup = ok (Setup.set_team setup ~side:Player (team 25)) in
  let setup = ok (Setup.set_team setup ~side:Opponent (team 9)) in
  let game = ok (Game.start catalog setup ~seed:(Seed 1)) in
  ok (Game.submit game ~player_action:(Use_move (move_slot 1)))

let json_of game = Yojson.Safe.to_string (Game.to_json game)

let string_of_operation : Save.io_operation -> string = function
  | Read_directory -> "Read_directory"
  | Read_save -> "Read_save"
  | Decode_save -> "Decode_save"
  | Write_save -> "Write_save"

let expect_error operation = function
  | Ok _ -> assert_failure ("expected a " ^ string_of_operation operation)
  | Error { Save.operation = actual; _ } ->
      assert_equal ~printer:string_of_operation operation actual

(* No save yet *)

let test_nothing_saved _ =
  let directory = Save.SaveDirectory (saves_in (fresh_dir ())) in
  assert_bool "nothing to read"
    (Option.is_none (ok (run (Save.read_latest catalog ~directory))));
  assert_bool "nothing to load"
    (Option.is_none
       (ok (run (Save.load catalog ~directory Save.(SaveID "latest")))));
  assert_equal ~printer:string_of_int 0
    (List.length (ok (run (Save.list catalog ~directory))))

(* Writing and reading *)

(* The saves directory is created on first save, and the session read back is
   the one written. *)
let test_write_then_read _ =
  let dir = saves_in (fresh_dir ()) in
  let directory = Save.SaveDirectory dir in
  let game = game () in
  let written =
    ok (run (Save.write_latest ~directory ~opponent_name:"Blue" game))
  in
  assert_bool "the save file exists" (Sys.file_exists (latest_path dir));
  match ok (run (Save.read_latest catalog ~directory)) with
  | None -> assert_failure "expected the save"
  | Some session ->
      assert_equal ~printer:Fun.id (json_of game) (json_of session.game);
      assert_equal ~printer:Fun.id "Blue" session.opponent_name;
      assert_equal ~printer:string_of_int written.saved_at_ms
        session.saved_at_ms

(* A new save replaces the old one, and no temporary files are left behind. *)
let test_save_replaces _ =
  let dir = saves_in (fresh_dir ()) in
  let directory = Save.SaveDirectory dir in
  let first = game ~difficulty:Easy () in
  let second = game ~difficulty:Hard () in
  ignore (ok (run (Save.write ~directory first)));
  let id = ok (run (Save.write ~directory second)) in
  assert_equal ~printer:Fun.id "latest" (Save.id_to_string id);
  assert_equal ~printer:(String.concat ", ") [ "latest.json" ]
    (Array.to_list (Sys.readdir dir));
  match ok (run (Save.load catalog ~directory id)) with
  | Some loaded ->
      assert_equal ~printer:Fun.id (json_of second) (json_of loaded)
  | None -> assert_failure "expected the second save"

(* The one summary carries the round, the difficulty, and the save time as an
   ISO 8601 UTC timestamp to the millisecond. *)
let test_summary _ =
  let directory = Save.SaveDirectory (saves_in (fresh_dir ())) in
  let written =
    ok (run (Save.write_latest ~directory ~opponent_name:"Red" (game ())))
  in
  match ok (run (Save.list catalog ~directory)) with
  | [
   {
     id;
     saved_at = UtcTimestamp saved_at;
     round = RoundNumber round;
     difficulty;
   };
  ] ->
      assert_equal ~printer:Fun.id "latest" (Save.id_to_string id);
      assert_equal ~printer:string_of_int 2 round;
      assert_equal Medium difficulty;
      let tm = Unix.gmtime (float_of_int (written.saved_at_ms / 1000)) in
      let expected =
        Printf.sprintf "%04d-%02d-%02dT%02d:%02d:%02d.%03dZ" (tm.tm_year + 1900)
          (tm.tm_mon + 1) tm.tm_mday tm.tm_hour tm.tm_min tm.tm_sec
          (written.saved_at_ms mod 1000)
      in
      assert_equal ~printer:Fun.id expected saved_at
  | summaries ->
      assert_failure
        (Printf.sprintf "expected one summary, got %d" (List.length summaries))

(* Save IDs *)

let test_ids _ =
  assert_equal (Some "latest")
    (Option.map Save.id_to_string (Save.id_of_string "latest"));
  assert_equal None (Save.id_of_string "other")

let test_unknown_id _ =
  let directory = Save.SaveDirectory (saves_in (fresh_dir ())) in
  ignore (ok (run (Save.write ~directory (game ()))));
  assert_bool "only latest loads"
    (Option.is_none (ok (run (Save.load catalog ~directory (SaveID "other")))))

(* Names *)

let test_long_name_refused _ =
  let dir = saves_in (fresh_dir ()) in
  let opponent_name = String.make 129 'x' in
  expect_error Write_save
    (run
       (Save.write_latest ~directory:(SaveDirectory dir) ~opponent_name
          (game ())));
  assert_bool "nothing was written" (not (Sys.file_exists (latest_path dir)))

(* Broken save files *)

(* A valid save, with one field changed. *)
let saved_with field value =
  let saved =
    Game.to_json (game ())
    |> Yojson.Safe.Util.to_assoc
    |> List.cons ("opponentName", `String "Blue")
    |> List.cons ("savedAt", `Int 1_700_000_000_000)
  in
  Yojson.Safe.to_string
    (`Assoc ((field, value) :: List.remove_assoc field saved))

let broken_saves =
  [
    ("not JSON", "{ not json");
    ("missing time", saved_with "savedAt" `Null);
    ("negative time", saved_with "savedAt" (`Int (-1)));
    ("time past year 9999", saved_with "savedAt" (`Int 253_402_300_800_000));
    ("long name", saved_with "opponentName" (`String (String.make 129 'x')));
    ("tampered game", saved_with "difficulty" (`String "expert"));
  ]

let broken_save_tests =
  List.map
    (fun (name, contents) ->
      name >:: fun _ ->
      let dir = fresh_dir () in
      write_file (latest_path dir) contents;
      expect_error Decode_save
        (run (Save.read_latest catalog ~directory:(SaveDirectory dir))))
    broken_saves

(* A file that decodes is fine; this checks the broken saves above fail only
   because of the field they change. *)
let test_valid_file_reads _ =
  let dir = fresh_dir () in
  write_file (latest_path dir) (saved_with "opponentName" (`String "Blue"));
  match ok (run (Save.read_latest catalog ~directory:(SaveDirectory dir))) with
  | Some session -> assert_equal ~printer:Fun.id "Blue" session.opponent_name
  | None -> assert_failure "expected the save"

(* Disk errors *)

(* latest.json is a directory, so it cannot be read. *)
let test_unreadable_save _ =
  let dir = fresh_dir () in
  Sys.mkdir (latest_path dir) 0o700;
  expect_error Read_save
    (run (Save.read_latest catalog ~directory:(SaveDirectory dir)))

(* The save directory is a file, so nothing can be written inside it. *)
let test_directory_is_a_file _ =
  let path = Filename.concat (fresh_dir ()) "saves" in
  write_file path "not a directory";
  expect_error Write_save
    (run (Save.write ~directory:(SaveDirectory path) (game ())))

(* The save directory would sit inside a file, so it cannot be created. *)
let test_parent_is_a_file _ =
  let parent = Filename.concat (fresh_dir ()) "file" in
  write_file parent "not a directory";
  let path = Filename.concat parent "saves" in
  expect_error Write_save
    (run (Save.write ~directory:(SaveDirectory path) (game ())))

(* latest.json is a directory with something in it, so the finished save
   cannot replace it. The temporary file is cleaned up. *)
let test_cannot_replace _ =
  let dir = fresh_dir () in
  Sys.mkdir (latest_path dir) 0o700;
  write_file (Filename.concat (latest_path dir) "keep") "";
  expect_error Write_save
    (run (Save.write ~directory:(SaveDirectory dir) (game ())));
  assert_equal ~printer:(String.concat ", ") [ "latest.json" ]
    (Array.to_list (Sys.readdir dir))

let tests =
  "save"
  >::: [
         "nothing saved" >:: test_nothing_saved;
         "write then read" >:: test_write_then_read;
         "save replaces" >:: test_save_replaces;
         "summary" >:: test_summary;
         "ids" >:: test_ids;
         "unknown id" >:: test_unknown_id;
         "long name refused" >:: test_long_name_refused;
         "valid file reads" >:: test_valid_file_reads;
         "unreadable save" >:: test_unreadable_save;
         "directory is a file" >:: test_directory_is_a_file;
         "parent is a file" >:: test_parent_is_a_file;
         "cannot replace" >:: test_cannot_replace;
       ]
       @ broken_save_tests

let () = run_test_tt_main tests
