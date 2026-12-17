open Pokelab
open Lwt.Syntax
module Json = Yojson.Safe

let env key default = Option.value ~default (Sys.getenv_opt key)
let data_dir = env "POKELAB_DATA" "data/full"
let save_dir = Save.SaveDirectory (env "POKELAB_SAVES" "web/saves")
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

let unwrap = function
  | Ok value -> value
  | Error { Save.operation = Decode_save; message } ->
      raise (Game_json.Invalid message)
  | Error { message; _ } -> raise (Sys_error message)

let saved_view catalog ~preview { Save.game; opponent_name; saved_at_ms } =
  let view = Game.view game in
  let difficulty, _ =
    List.find_opt (fun (_, d) -> d = view.difficulty) Catalog_json.difficulties
    |> Game_json.require "That difficulty is unavailable."
  in
  if not preview then Game_json.view catalog (opponent_name, game)
  else
    let (Types.RoundNumber round) = view.battle_view.round_number in
    let roster =
      Team.Roster.to_list view.battle_view.player_team.members
      |> List.map (fun (member : Battle.combatant) ->
          let (Types.SpeciesID id) = member.species_id in
          `Int id)
    in
    `Assoc
      [
        ("roster", `List roster);
        ("round", `Int round);
        ("difficulty", `String difficulty);
        ("opponentName", `String opponent_name);
        ("savedAt", `Int saved_at_ms);
      ]

let save catalog body =
  let opponent_name, game =
    Json.Util.member "game" body |> Game_json.decode catalog
  in
  let+ result = Save.write_latest ~directory:save_dir ~opponent_name game in
  saved_view catalog ~preview:true (unwrap result)

let load catalog ~preview =
  let+ result = Save.read_latest catalog ~directory:save_dir in
  match unwrap result with
  | Some session -> saved_view catalog ~preview session
  | None when preview -> `Null
  | None -> raise (Game_json.Invalid "No saved battle found.")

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
  let art_dir = Filename.concat public_dir "art" in
  let pokemon_dir = Filename.concat art_dir "pokemon" in
  let has_art file = Sys.file_exists (Filename.concat pokemon_dir file) in
  let item_art_dir = Filename.concat art_dir "items" in
  let has_item_art id extension =
    String.for_all (function 'a' .. 'z' | '-' -> true | _ -> false) id
    && (extension = ".png" || extension = ".svg")
    && Sys.file_exists (Filename.concat item_art_dir (id ^ extension))
  in
  let catalog_data = Catalog_json.to_json ~has_art ~has_item_art catalog in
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
