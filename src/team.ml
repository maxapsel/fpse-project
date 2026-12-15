module Roster = Team_slots.Roster
module Bag = Team_slots.Bag

type selection = {
  roster : Types.species_id Roster.t;
  bag : Types.item_id Bag.t;
}

type t = selection

type error =
  | Unknown_species of { slot : Roster.slot; id : Types.species_id }
  | Repeated_species of {
      id : Types.species_id;
      first_slot : Roster.slot;
      repeated_slot : Roster.slot;
    }
  | Unknown_item of { slot : Bag.slot; id : Types.item_id }
  | Unknown_trainer of Types.trainer_id

let create (catalog : Catalog.t) (selection : selection) : (t, error) result =
  let rec check_bag = function
    | [] -> Ok selection
    | slot :: rest ->
        let id = Bag.get selection.bag ~slot in
        if Option.is_some (Catalog.item catalog id) then check_bag rest
        else Error (Unknown_item { slot; id })
  in
  let rec check_roster seen = function
    | [] -> check_bag Bag.all
    | slot :: rest -> (
        let id = Roster.get selection.roster ~slot in
        if Option.is_none (Catalog.species catalog id) then
          Error (Unknown_species { slot; id })
        else
          match List.assoc_opt id seen with
          | Some first_slot ->
              Error (Repeated_species { id; first_slot; repeated_slot = slot })
          | None -> check_roster ((id, slot) :: seen) rest)
  in
  check_roster [] Roster.all

let of_trainer (catalog : Catalog.t) (trainer_id : Types.trainer_id) :
    (t, error) result =
  match Catalog.trainer catalog trainer_id with
  | None -> Error (Unknown_trainer trainer_id)
  | Some { roster; bag; _ } -> create catalog { roster; bag }

let selection (team : t) : selection = team

let member (team : t) ~(slot : Roster.slot) : Types.species_id =
  Roster.get team.roster ~slot

let item (team : t) ~(slot : Bag.slot) : Types.item_id = Bag.get team.bag ~slot

let to_json (team : t) : Yojson.Safe.t =
  let roster =
    List.map (fun (Types.SpeciesID id) -> `Int id) (Roster.to_list team.roster)
  in
  let bag =
    List.map (fun (Types.ItemID id) -> `String id) (Bag.to_list team.bag)
  in
  `Assoc [ ("roster", `List roster); ("bag", `List bag) ]

let of_json (catalog : Catalog.t) (json : Yojson.Safe.t) : t option =
  let open Yojson.Safe.Util in
  let ( let* ) = Option.bind in
  try
    let* members = member "roster" json |> to_list |> Roster.of_list in
    let* items = member "bag" json |> to_list |> Bag.of_list in
    let roster = Roster.map (fun id -> Types.SpeciesID (to_int id)) members in
    let bag = Bag.map (fun id -> Types.ItemID (to_string id)) items in
    Result.to_option (create catalog { roster; bag })
  with Type_error _ -> None
