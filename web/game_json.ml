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

let move_index = function
  | MoveSlot1 -> 1
  | MoveSlot2 -> 2
  | MoveSlot3 -> 3
  | MoveSlot4 -> 4

(* Game.t keeps Battle.t private. Recover it through the public codec, so
   the engine itself supplies and validates all commands, including targets. *)
let commands catalog data =
  let battle =
    Battle.of_json catalog (member "battle" data)
    |> require "Invalid battle state."
  in
  let slot kind n = [ ("type", `String kind); ("slot", `Int n) ] in
  let roster = Team.Roster.to_int in
  let action (a : Battle.action) =
    let fields =
      match a with
      | Use_move move -> slot "move" (move_index move)
      | Switch_to s -> slot "switch" (roster s)
      | Use_struggle -> [ ("type", `String "struggle") ]
      | Use_item { bag_slot; target } ->
          let target =
            match target with
            | Pokemon_target s -> [ ("target", `Int (roster s)) ]
            | Move_target { pokemon_slot; move_slot } ->
                [
                  ("target", `Int (roster pokemon_slot));
                  ("move", `Int (move_index move_slot));
                ]
          in
          slot "item" (Team.Bag.to_int bag_slot) @ target
    in
    (`Assoc fields, Game.submit ~player_action:a)
  in
  let replace s =
    (`Assoc (slot "replace" (roster s)), Game.replace ~replacement_slot:s)
  in
  List.map action (Battle.legal_actions battle ~side:Player)
  @ List.map replace (Battle.legal_replacements battle ~side:Player)

let view catalog session =
  let data = encode session in
  let actions = List.map fst (commands catalog data) in
  `Assoc (("actions", `List actions) :: to_assoc data)

let act catalog body =
  let data = member "game" body in
  let name, game = decode catalog data in
  let action = member "action" body in
  let _, play =
    List.find_opt
      (fun (command, _) -> Yojson.Safe.equal command action)
      (commands catalog data)
    |> require "That action is not available."
  in
  match play game with
  | Ok next -> (name, next)
  | Error _ -> raise (Invalid "Could not resolve this turn.")
