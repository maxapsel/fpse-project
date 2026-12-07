type t

type selection = {
  roster : Types.species_id Types.team_slots;
  bag : Types.item_id Types.bag_slots;
}

type error =
  | Unknown_species of { slot : Types.team_slot; id : Types.species_id }
  | Repeated_species of {
      id : Types.species_id; first_slot : Types.team_slot; repeated_slot : Types.team_slot;
    }
  | Unknown_item of { slot : Types.bag_slot; id : Types.item_id }
  | Unknown_trainer of Types.trainer_id

let create (catalog : Catalog.t) (selection : selection) : (t, error) result =
  failwith "unimplemented"

let of_trainer (catalog : Catalog.t) (trainer_id : Types.trainer_id) : (t, error) result =
  failwith "unimplemented"

let selection (team : t) : selection = 
  failwith "unimplemented"

let member (team : t) ~slot:(slot : Types.team_slot) : Types.species_id =
  failwith "unimplemented"

let item (team : t) ~slot:(slot : Types.bag_slot) : Types.item_id =
  failwith "unimplemented"

type fingerprint = TeamFingerprint of string

let fingerprint (team : t) : fingerprint = 
  failwith "unimplemented"

let to_json (team : t) : Yojson.Safe.t =
  failwith "unimplemented"

let of_json (catalog : Catalog.t) (json : Yojson.Safe.t) : t option =
  failwith "unimplemented"