(** Validated and immutable game data. *)

type t
type target = User | Foe
type move_effect = Inflict of Types.ailment | Heal_fraction of float

type secondary_effect = {
  target : target;
  effect_kind : move_effect;
  probability : float;
}
(** An additional effect applied after a successful move. [probability] is in
    [0, 1]. *)

type move = {
  id : Types.move_id;
  name : string;
  element : Types.element;
  category : Types.category;
  power : int;
  accuracy : float;
  max_pp : int;
  priority : int;
  effects : secondary_effect list;
}

type amount = Fixed of int | Full

type item_effect =
  | Restore_hp of amount
  | Cure of Types.ailment list
  | Revive of float
  | Restore_pp of amount

type item = { id : Types.item_id; name : string; effects : item_effect list }
(** Multiple effects support items that both heal HP and cure status. *)

type species = {
  id : Types.species_id;
  name : string;
  elements : Types.element list;
  stats : Types.stats;
  moves : Types.move_id list;
}

type trainer = {
  id : Types.trainer_id;
  name : string;
  species : Types.species_id list;
  items : Types.item_id list;
}

val of_json : Yojson.Basic.t -> (t, string list) result
(** Validate data including IDs, references, statistics, probabilities,
    type-chart entries, and four-move sets. Return all detected validation
    errors. *)

val fingerprint : t -> string
(** Identify the catalog version used by a saved game. *)

val species : t -> Types.species_id -> species option
(** Look up a specific species. *)

val move : t -> Types.move_id -> move option
(** Look up a specific move. *)

val item : t -> Types.item_id -> item option
(** Look up a specific item. *)

val trainer : t -> Types.trainer_id -> trainer option
(** Look up a specific trainer. *)

val all_species : t -> species list
(** Enumerate all species in a stable order. *)

val all_items : t -> item list
(** Enumerate all items in a stable order. *)

val all_trainers : t -> trainer list
(** Enumerate all trainers in a stable order. *)

val search_species :
  t -> query:string -> element:Types.element option -> species list
(** Case-insensitive name search with an optional type filter. *)

val effectiveness :
  t -> attack:Types.element -> defenders:Types.element list -> float
(** Multiply effectiveness against each defending type. An immunity produces a
    multiplier of zero. *)
