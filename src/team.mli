type t
(** A starting roster and its initial item bag. *)

val create :
  Catalog.t ->
  species:Types.species_id list ->
  items:Types.item_id list ->
  (t, string list) result
(** Require exactly six distinct species and six item entries. Every ID must
    exist in the catalog. Repeated item types are allowed. Each species receives
    its predefined four-move set. Roster order determines the initial active
    Pokémon. *)

val of_trainer : Catalog.t -> Types.trainer_id -> (t, string list) result
(** Construct the preset team and bag associated with a trainer. *)

val species : t -> Types.species_id list
(** Read the ordered roster. *)

val items : t -> Types.item_id list
(** Read the initial item bag. *)

val to_json : t -> Yojson.Basic.t
(** Serialize identifiers. *)

val of_json : Catalog.t -> Yojson.Basic.t -> (t, string list) result
(** Deserialize a team from JSON, validating the data against the catalog. *)
