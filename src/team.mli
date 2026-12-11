type t
(** A starting roster and its initial item bag. *)

type selection = {
  roster : Types.species_id Types.team_slots;
  bag : Types.item_id Types.bag_slots;
}
(** A selection of a team's starting roster and initial item bag. *)

type error =
  | Unknown_species of { slot : Types.team_slot; id : Types.species_id }
  | Repeated_species of {
      id : Types.species_id;
      first_slot : Types.team_slot;
      repeated_slot : Types.team_slot;
    }
  | Unknown_item of { slot : Types.bag_slot; id : Types.item_id }
  | Unknown_trainer of Types.trainer_id
      (** A list of possible errors that can occur when creating a team. *)

val create : Catalog.t -> selection -> (t, error) result
(** Create a new team from a selection. *)

val of_trainer : Catalog.t -> Types.trainer_id -> (t, error) result
(** Create a new team from a trainer. *)

val selection : t -> selection
(** Get the selection that created the team. *)

val member : t -> slot:Types.team_slot -> Types.species_id
(** Get the species ID of a member at a given slot. *)

val item : t -> slot:Types.bag_slot -> Types.item_id
(** Get the item ID of an item at a given slot. *)

type fingerprint =
  | TeamFingerprint of string
      (** A stable identity for a team based on its roster and bag. *)

val fingerprint : t -> fingerprint
(** Stable identity of the ordered roster and bag for comparing team choices. *)

val to_json : t -> Yojson.Safe.t
(** Convert a team to JSON for saving. *)

val of_json : Catalog.t -> Yojson.Safe.t -> t option
(** Convert JSON back to a team, returning [None] if the JSON is invalid or
    references unknown species or items. *)
