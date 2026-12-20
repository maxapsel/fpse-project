module Roster = Team_slots.Roster
module Bag = Team_slots.Bag

type t
(** A starting roster and its initial item bag. *)

type selection = {
  roster : Types.species_id Roster.t;
  bag : Types.item_id Bag.t;
}
(** A selection of a team's starting roster and initial item bag. *)

type error =
  | Unknown_species of { slot : Roster.slot; id : Types.species_id }
  | Repeated_species of {
      id : Types.species_id;
      first_slot : Roster.slot;
      repeated_slot : Roster.slot;
    }
  | Unknown_item of { slot : Bag.slot; id : Types.item_id }
  | Unknown_trainer of Types.trainer_id
      (** A list of possible errors that can occur when creating a team. *)

val create : Catalog.t -> selection -> (t, error) result
(** Check a selection against the catalog: every species and item must exist,
    and the six species must be different. *)

val of_trainer : Catalog.t -> Types.trainer_id -> (t, error) result
(** Create a new team from a trainer. *)

val selection : t -> selection
(** Get the selection that created the team. *)

val member : t -> slot:Roster.slot -> Types.species_id
(** Get the species ID of a member at a given slot. *)

val item : t -> slot:Bag.slot -> Types.item_id
(** Get the item ID of an item at a given slot. *)

val to_json : t -> Yojson.Safe.t
(** Convert a team to JSON for saving. *)

val of_json : Catalog.t -> Yojson.Safe.t -> t option
(** Convert JSON back to a team, returning [None] if the JSON is invalid or
    references unknown species or items. *)
