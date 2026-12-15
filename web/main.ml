open Pokelab
open Lwt.Syntax
module Json = Yojson.Safe

let env key default = Option.value ~default (Sys.getenv_opt key)
let data_dir = env "POKELAB_DATA" "data/starter"
let save_dir = env "POKELAB_SAVES" "web/saves"
let save_path = Filename.concat save_dir "latest.json"
let public_dir = "web/public"

let load_catalog () =
  let csv name = Catalog.CsvPath (Filename.concat data_dir name) in
  match
    Catalog.load_csv
      {
        species_csv = csv "species.csv";
        moves_csv = csv "moves.csv";
        species_moves_csv = csv "species_moves.csv";
        items_csv = csv "items.csv";
        trainers_csv = csv "trainers.csv";
      }
  with
  | Ok catalog -> catalog
  | Error _ -> failwith ("Could not load the Pokélab CSV files from " ^ data_dir)

let summary saved =
  let open Json.Util in
  `Assoc
    [
      ("round", member "round" (member "battle" saved));
      ("difficulty", member "difficulty" saved);
      ("opponentName", member "opponentName" saved);
      ("savedAt", `Int (member "savedAt" saved |> to_int));
    ]

(* Validate and re-encode before writing. Replace the previous save only once
   the new file has been closed successfully. *)
let save catalog body =
  let session = Json.Util.member "game" body |> Game_json.decode catalog in
  let now = int_of_float (Unix.gettimeofday () *. 1000.) in
  let data =
    `Assoc
      (("savedAt", `Int now) :: Json.Util.to_assoc (Game_json.encode session))
  in
  if not (Sys.file_exists save_dir) then Sys.mkdir save_dir 0o700;
  let temp = Filename.temp_file ~temp_dir:save_dir "battle" ".tmp" in
  let* () =
    Lwt.finalize
      (fun () ->
        let* () =
          Lwt_io.with_file ~mode:Lwt_io.Output temp (fun out ->
              Lwt_io.write out (Json.to_string data))
        in
        Lwt_unix.rename temp save_path)
      (fun () ->
        if Sys.file_exists temp then Lwt_unix.unlink temp else Lwt.return_unit)
  in
  Lwt.return (summary data)

let load catalog ~preview =
  if not (Sys.file_exists save_path) then
    if preview then Lwt.return `Null
    else raise (Game_json.Invalid "No saved battle found.")
  else
    let* contents = Lwt_io.with_file ~mode:Lwt_io.Input save_path Lwt_io.read in
    let data = Json.from_string contents in
    let game = Game_json.decode catalog data in
    Lwt.return (if preview then summary data else Game_json.view catalog game)

let api handler request =
  let respond status data =
    Dream.json ~status
      ~headers:[ ("Cache-Control", "no-store") ]
      (Json.to_string data)
  in
  let error status message =
    respond status (`Assoc [ ("error", `String message) ])
  in
  Lwt.catch
    (fun () ->
      let* json = handler request in
      respond `OK json)
    (function
      | Game_json.Invalid message -> error `Bad_Request message
      | Yojson.Json_error _ | Json.Util.Type_error _ ->
          error `Bad_Request "Invalid JSON data."
      | Sys_error _ | Unix.Unix_error _ ->
          error `Internal_Server_Error "Could not access the save directory."
      | exn -> Lwt.fail exn)

let post path handler =
  Dream.post path
    (api (fun request ->
         let content_type =
           Dream.header request "Content-Type" |> Option.value ~default:""
         in
         let mime =
           String.split_on_char ';' content_type
           |> List.hd |> String.trim |> String.lowercase_ascii
         in
         if mime <> "application/json" then
           raise (Game_json.Invalid "Expected application/json.");
         let* body = Dream.body request in
         handler (Json.from_string body)))

let () =
  Random.self_init ();
  let catalog = load_catalog () in
  let catalog_data = Catalog_json.to_json catalog in
  let play f body = Lwt.return (Game_json.view catalog (f catalog body)) in
  Dream.run ~interface:"127.0.0.1" ~port:(int_of_string (env "PORT" "8080"))
  @@ Dream.router
       [
         Dream.get "/api/catalog" (api (fun _ -> Lwt.return catalog_data));
         post "/api/recommend" (fun body ->
             Lwt.return (Game_json.recommend catalog body));
         post "/api/start" (play Game_json.start);
         post "/api/action" (play Game_json.act);
         post "/api/save" (save catalog);
         Dream.get "/api/save" (api (fun _ -> load catalog ~preview:true));
         Dream.get "/api/load" (api (fun _ -> load catalog ~preview:false));
         Dream.get "/" (Dream.from_filesystem public_dir "index.html");
         Dream.get "/**" (Dream.static public_dir);
       ]
