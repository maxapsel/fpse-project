open Pokelab
open Types
open Yojson.Safe.Util

exception Invalid of string

let require message = function
  | None -> raise (Invalid message)
  | Some value -> value

let team catalog data =
  Team.of_json catalog data
  |> require "Choose six different Pokémon and six items from the catalog."

let recommend catalog data =
  let against = team catalog (member "against" data) in
  let pool =
    match member "pool" data with
    | `Null -> Optimizer.All_species
    | ids ->
        Only_species (List.map (fun n -> SpeciesID (to_int n)) (to_list ids))
  in
  match
    Optimizer.recommend catalog ~against ~pool ~beam_width:(BeamWidth 20)
  with
  | Ok results ->
      `Assoc
        [
          ( "recommendations",
            `List (List.map Catalog_json.recommendation_json results) );
        ]
  | Error (Too_few_distinct_candidates _) ->
      raise (Invalid "Choose at least six different Pokémon for the optimizer.")
  | Error _ -> raise (Invalid "Could not optimize this pool of Pokémon.")

let difficulty data =
  List.assoc_opt
    (member "difficulty" data |> to_string)
    Catalog_json.difficulties
  |> require "That difficulty is unavailable."

let opponent_name data =
  match member "opponentName" data with
  | `Null -> "Opponent"
  | `String name when String.length name <= 128 -> name
  | _ -> raise (Invalid "Invalid opponent name.")

let start catalog data =
  let setup = Setup.create ~difficulty:(difficulty data) ~first_side:Player in
  let set side key setup =
    match Setup.set_team setup ~side (team catalog (member key data)) with
    | Ok setup -> setup
    | Error _ -> raise (Invalid "Could not set up both teams.")
  in
  let setup = setup |> set Player "player" |> set Opponent "opponent" in
  match Game.start catalog setup ~seed:(Seed (Random.bits ())) with
  | Ok game -> (opponent_name data, game)
  | Error _ -> raise (Invalid "The teams are incomplete.")

let decode catalog data =
  ignore (difficulty data);
  let game =
    Game.of_json catalog data
    |> require "This battle is invalid or incompatible with the catalog."
  in
  (opponent_name data, game)

let encode (name, game) =
  `Assoc (("opponentName", `String name) :: to_assoc (Game.to_json game))

(* The player's commands, each with the step it plays. The engine supplies
   every legal choice, including item targets, so the browser can only send one
   of these. *)
let commands game =
  let slot kind n = [ ("type", `String kind); ("slot", `Int n) ] in
  let roster = Team.Roster.to_int in
  let action (a : Battle.action) =
    let fields =
      match a with
      | Use_move move -> slot "move" (Moves.to_int move)
      | Switch_to s -> slot "switch" (roster s)
      | Use_struggle -> [ ("type", `String "struggle") ]
      | Use_item { bag_slot; target } ->
          let target =
            match target with
            | Pokemon_target s -> [ ("target", `Int (roster s)) ]
            | Move_target { pokemon_slot; move_slot } ->
                [
                  ("target", `Int (roster pokemon_slot));
                  ("move", `Int (Moves.to_int move_slot));
                ]
          in
          slot "item" (Team.Bag.to_int bag_slot) @ target
    in
    (`Assoc fields, Game.submit ~player_action:a)
  in
  let replace s =
    (`Assoc (slot "replace" (roster s)), Game.replace ~replacement_slot:s)
  in
  List.map action (Game.legal_actions game)
  @ List.map replace (Game.legal_replacements game)

let view ((_, game) as session) =
  let actions = List.map fst (commands game) in
  `Assoc (("actions", `List actions) :: to_assoc (encode session))

let act catalog body =
  let data = member "game" body in
  let name, game = decode catalog data in
  let action = member "action" body in
  let _, play =
    List.find_opt
      (fun (command, _) -> Yojson.Safe.equal command action)
      (commands game)
    |> require "That action is not available."
  in
  match play game with
  | Ok next -> (name, next)
  | Error _ -> raise (Invalid "Could not resolve this turn.")
