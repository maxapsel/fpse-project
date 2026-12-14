type selection = {
  roster : Types.species_id Types.team_slots;
  bag : Types.item_id Types.bag_slots;
}

type t = selection

type error =
  | Unknown_species of { slot : Types.team_slot; id : Types.species_id }
  | Repeated_species of {
      id : Types.species_id;
      first_slot : Types.team_slot;
      repeated_slot : Types.team_slot;
    }
  | Unknown_item of { slot : Types.bag_slot; id : Types.item_id }
  | Unknown_trainer of Types.trainer_id

let create (catalog : Catalog.t) (selection : selection) : (t, error) result =
  let open Types in
  let rec check_bag = function
    | [] -> Ok selection
    | slot :: rest ->
        let id = bag_at selection.bag ~slot in
        if Option.is_some (Catalog.item catalog id) then check_bag rest
        else Error (Unknown_item { slot; id })
  in
  let rec check_roster seen = function
    | [] ->
        check_bag [ BagSlot1; BagSlot2; BagSlot3; BagSlot4; BagSlot5; BagSlot6 ]
    | slot :: rest -> (
        let id = team_at selection.roster ~slot in
        if Option.is_none (Catalog.species catalog id) then
          Error (Unknown_species { slot; id })
        else
          match List.assoc_opt id seen with
          | Some first_slot ->
              Error (Repeated_species { id; first_slot; repeated_slot = slot })
          | None -> check_roster ((id, slot) :: seen) rest)
  in
  check_roster []
    [ TeamSlot1; TeamSlot2; TeamSlot3; TeamSlot4; TeamSlot5; TeamSlot6 ]

let of_trainer (catalog : Catalog.t) (trainer_id : Types.trainer_id) :
    (t, error) result =
  match Catalog.trainer catalog trainer_id with
  | None -> Error (Unknown_trainer trainer_id)
  | Some { roster; bag; _ } -> create catalog { roster; bag }

let selection (team : t) : selection = team

let member (team : t) ~(slot : Types.team_slot) : Types.species_id =
  Types.team_at team.roster ~slot

let item (team : t) ~(slot : Types.bag_slot) : Types.item_id =
  Types.bag_at team.bag ~slot

let to_json (team : t) : Yojson.Safe.t = 
  let open Types in
  let roster =
    List.map
      (fun slot -> let (SpeciesID id) = member team ~slot in `Int id)
      [ TeamSlot1; TeamSlot2; TeamSlot3; TeamSlot4; TeamSlot5; TeamSlot6 ]
  in
  let bag = 
    List.map
      (fun slot -> let (ItemID id) = item team ~slot in `String id)
      [ BagSlot1; BagSlot2; BagSlot3; BagSlot4; BagSlot5; BagSlot6 ]
  in
  `Assoc [ ("roster", `List roster); ("bag", `List bag) ]

let of_json (catalog : Catalog.t) (json : Yojson.Safe.t) : t option =
  let open Types in
  match json with
  | `Assoc fields ->
      begin
        match (List.assoc_opt "roster" fields, List.assoc_opt "bag" fields) with
        | ( Some (`List [ `Int a; `Int b; `Int c; `Int d; `Int e; `Int f]),
            Some (`List [ `String u; `String v; `String w; `String x; `String y; `String z])) ->
              let roster = { member1 = SpeciesID a; member2 = SpeciesID b; member3 = SpeciesID c; member4 = SpeciesID d; member5 = SpeciesID e; member6 = SpeciesID f } in
              let bag = { item1 = ItemID u; item2 = ItemID v; item3 = ItemID w; item4 = ItemID x; item5 = ItemID y; item6 = ItemID z } in
              Result.to_option (create catalog { roster; bag })
        | _ -> None
      end
  | _ -> None
