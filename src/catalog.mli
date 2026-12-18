(** Validated and immutable game data. *)

type t
(** The catalog of all game data. *)

type csv_path = CsvPath of string  (** A path to a CSV file. *)

type csv_files = {
  species_csv : csv_path;
  moves_csv : csv_path;
  species_moves_csv : csv_path;
      (** Each species' four moves, one row per move slot. *)
  items_csv : csv_path;
  trainers_csv : csv_path;
}
(** A collection of paths to CSV files. *)

type csv_location = { path : csv_path; row : int; column : string option }
(** A location in a CSV file. *)

type csv_error =
  | Cannot_read of { path : csv_path; message : string }
  | Invalid_header of { path : csv_path; column : string }
  | Invalid_row of { at : csv_location; reason : string }
  | Missing_species of Types.species_id
  | Missing_move_slot of { species : Types.species_id; slot : Types.Moves.slot }
      (** Errors that can occur when loading CSV files. *)

type damage_class =
  | Physical
  | Special  (** The class of damage a move can deal. *)

type move_power = MovePower of int  (** The base power of a move. *)
type priority = Priority of int  (** The priority of a move. *)

type move_kind =
  | Damaging of { damage_class : damage_class; power : move_power }
  | Status_move  (** The kind of a move. *)

type move_accuracy =
  | Always_hits
  | Hit_chance of { probability : float }
      (** The accuracy of a move (not all moves hit every time). *)

type effect_target = User | Foe  (** The target of a move's effect. *)

type move_effect =
  | Inflict of {
      target : effect_target;
      ailment : Types.ailment;
      chance : float;
    }
  | Heal of { target : effect_target; fraction_of_max_hp : Utils.Fraction.t }
      (** The effect of a move. *)

type move = {
  move_id : Types.move_id;
  move_name : string;
  element : Types.element;
  kind : move_kind;
  accuracy : move_accuracy;
  max_pp : Types.pp;
  priority : priority;
  effects : move_effect list;
}
(** A move in the game. *)

type item_effect =
  | Restore_hp of Types.hp
  | Cure of Types.ailment
  | Revive of { fraction_of_max_hp : Utils.Fraction.t }
  | Restore_pp of Types.pp  (** The effect of an item. *)

type item = {
  item_id : Types.item_id;
  item_name : string;
  item_effect : item_effect;
}
(** An item in the game. *)

type species = {
  species_id : Types.species_id;
  species_name : string;
  typing : Types.elemental_typing;
  stats : Types.stats;
  moves : Types.move_id Types.Moves.t;
}
(** A species in the game. *)

type trainer = {
  trainer_id : Types.trainer_id;
  trainer_name : string;
  roster : Types.species_id Team_slots.Roster.t;
  bag : Types.item_id Team_slots.Bag.t;
}
(** A trainer in the game. *)

val load_csv : csv_files -> (t, csv_error list) result
(** Load a catalog from CSV files. *)

val species : t -> Types.species_id -> species option
(** Look up a species by its ID.

    The lookups return [None] only for IDs the catalog has never seen. Every ID
    a catalog hands out (a species' moves, a trainer's roster and bag) and every
    ID in a [Team.t] made from it was checked when it was loaded or created, so
    looking those up always succeeds; the battle engine and optimizer rely on
    this. *)

val move : t -> Types.move_id -> move option
(** Look up a move by its ID. *)

val item : t -> Types.item_id -> item option
(** Look up an item by its ID. *)

val trainer : t -> Types.trainer_id -> trainer option
(** Look up a trainer by its ID. *)

val all_species : t -> species list
(** Return all species in the catalog. *)

val all_items : t -> item list
(** Return all items in the catalog. *)

val all_trainers : t -> trainer list
(** Return all trainers in the catalog. *)

type type_multiplier =
  | TypeMultiplier of float
      (** A multiplier for the effectiveness of a move against a particular
          type. *)

val effectiveness :
  attacking:Types.element -> defending:Types.elemental_typing -> type_multiplier
(** Uses the fixed type chart, multiplying both factors for a dual type. *)
