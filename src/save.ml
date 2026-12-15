type directory = SaveDirectory of string
type save_id = SaveID of string
type timestamp = UtcTimestamp of string

type summary = {
  id : save_id;
  saved_at : timestamp;
  round : Types.round_number;
  difficulty : Types.difficulty;
}

type io_operation = Read_directory | Read_save | Decode_save | Write_save
type io_error = { operation : io_operation; message : string }
type session = { game : Game.t; opponent_name : string; saved_at_ms : int }

open Lwt.Syntax
module Json = Yojson.Safe

let latest = SaveID "latest"
let id_to_string (SaveID id) = id
let id_of_string = function "latest" -> Some latest | _ -> None
let path dir = Filename.concat dir "latest.json"

let io_error operation = function
  | Unix.Unix_error (code, _, _) ->
      Lwt.return_error { operation; message = Unix.error_message code }
  | Sys_error message -> Lwt.return_error { operation; message }
  | exn -> Lwt.fail exn

let replace dir contents =
  let* () =
    Lwt.catch
      (fun () -> Lwt_unix.mkdir dir 0o700)
      (function
        | Unix.Unix_error (Unix.EEXIST, _, _) -> Lwt.return_unit
        | exn -> Lwt.fail exn)
  in
  let* temp, out = Lwt_io.open_temp_file ~temp_dir:dir ~perm:0o600 () in
  Lwt.catch
    (fun () ->
      let* () =
        Lwt.finalize
          (fun () ->
            let* () = Lwt_io.write out contents in
            Lwt_io.flush out)
          (fun () -> Lwt_io.close out)
      in
      Lwt_unix.rename temp (path dir))
    (fun exn ->
      let* () = Lwt_unix.unlink temp in
      Lwt.fail exn)

let write_latest ~directory:(SaveDirectory dir) ~opponent_name game =
  if String.length opponent_name > 128 then
    Lwt.return_error
      {
        operation = Write_save;
        message = "Opponent name exceeds 128 characters";
      }
  else
    let saved_at_ms = int_of_float (Unix.gettimeofday () *. 1000.) in
    let data =
      `Assoc
        (("savedAt", `Int saved_at_ms)
        :: ("opponentName", `String opponent_name)
        :: Json.Util.to_assoc (Game.to_json game))
    in
    Lwt.catch
      (fun () ->
        let* () = replace dir (Json.to_string data) in
        Lwt.return_ok { game; opponent_name; saved_at_ms })
      (io_error Write_save)

let decode catalog contents =
  let invalid =
    Error
      {
        operation = Decode_save;
        message = "Save file incompatible with catalog";
      }
  in
  let max_ms = 253_402_300_799_999 in
  try
    let data = Json.from_string contents in
    let open Json.Util in
    let saved_at_ms = member "savedAt" data |> to_int in
    let opponent_name = member "opponentName" data |> to_string in
    match Game.of_json catalog data with
    | Some game
      when saved_at_ms >= 0 && saved_at_ms <= max_ms
           && String.length opponent_name <= 128 ->
        Ok (Some { game; opponent_name; saved_at_ms })
    | _ -> invalid
  with Yojson.Json_error _ | Json.Util.Type_error _ -> invalid

let read_latest catalog ~directory:(SaveDirectory dir) =
  Lwt.catch
    (fun () ->
      let* contents =
        Lwt_io.with_file ~mode:Lwt_io.Input (path dir) Lwt_io.read
      in
      Lwt.return (decode catalog contents))
    (function
      | Unix.Unix_error (Unix.ENOENT, _, _) -> Lwt.return_ok None
      | exn -> io_error Read_save exn)

let write ~directory game =
  let+ result = write_latest ~directory ~opponent_name:"Opponent" game in
  Result.map (fun _ -> latest) result

let load catalog ~directory id =
  if id <> latest then Lwt.return_ok None
  else
    let+ result = read_latest catalog ~directory in
    Result.map (Option.map (fun session -> session.game)) result

let summary { game; saved_at_ms; _ } =
  let view = Game.view game in
  let tm = Unix.gmtime (float_of_int (saved_at_ms / 1000)) in
  let saved_at =
    UtcTimestamp
      (Printf.sprintf "%04d-%02d-%02dT%02d:%02d:%02d.%03dZ" (tm.tm_year + 1900)
         (tm.tm_mon + 1) tm.tm_mday tm.tm_hour tm.tm_min tm.tm_sec
         (saved_at_ms mod 1000))
  in
  {
    id = latest;
    saved_at;
    round = view.battle_view.round_number;
    difficulty = view.difficulty;
  }

let list catalog ~directory =
  let+ result = read_latest catalog ~directory in
  Result.map
    (function None -> [] | Some session -> [ summary session ])
    result
