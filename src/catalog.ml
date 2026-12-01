

type t = unit

type csv_path = CsvPath of string

type csv_files = {
  species_csv : csv_path;
  moves_csv : csv_path;
  species_moves_csv : csv_path;

  items_csv : csv_path;
  trainers_csv : csv_path;
}

type csv_location = { path : csv_path; row : int; column : string option }

type csv_error =
  | Cannot_read of { path : csv_path; message : string }
  | Invalid_header of { path : csv_path; column : string }
  | Invalid_row of { at : csv_location; reason : string }
  | Missing_species of Types.species_id
  | Missing_move_slot of { species : Types.species_id; slot : Types.move_slot }

type damage_class =
  | Physical
  | Special

type move_power = MovePower of int
type priority = Priority of int

type move_kind =
  | Damaging of { damage_class : damage_class; power : move_power }
  | Status_move

type move_accuracy =
  | Always_hits
  | Hit_chance of { probability : float }

type hp_fraction = { numerator : int; denominator : int }

type effect_target = User | Foe

type move_effect =
  | Inflict of {
      target : effect_target;
      ailment : Types.ailment;
      chance : float;
    }
  | Heal of { target : effect_target; fraction_of_max_hp : hp_fraction }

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

type item_effect =
  | Restore_hp of Types.hp
  | Cure of Types.ailment
  | Revive of { fraction_of_max_hp : hp_fraction }
  | Restore_pp of Types.pp

type item = {
  item_id : Types.item_id;
  item_name : string;
  item_effect : item_effect;
}

type species = {
  species_id : Types.species_id;
  species_name : string;
  typing : Types.elemental_typing;
  stats : Types.stats;
  moves : Types.move_id Types.move_slots;
}

type trainer = {
  trainer_id : Types.trainer_id;
  trainer_name : string;
  roster : Types.species_id Types.team_slots;
  bag : Types.item_id Types.bag_slots;
}

let load_csv (_ : csv_files) : (t, csv_error list) result =
  failwith "unimplemented"

let species (_ : t) (_ : Types.species_id) : species option =
  failwith "unimplemented"

let move (_ : t) (_ : Types.move_id) : move option =
  failwith "unimplemented"

let item (_ : t) (_ : Types.item_id) : item option =
  failwith "unimplemented"

let trainer (_ : t) (_ : Types.trainer_id) : trainer option =
  failwith "unimplemented"

let all_species (_ : t) : species list =
  failwith "unimplemented"

let all_moves (_ : t) : move list =
  failwith "unimplemented"

let all_items (_ : t) : item list =
  failwith "unimplemented"

let all_trainers (_ : t) : trainer list =
  failwith "unimplemented"

let search_species (_ : t) ~name_query:(_ : string) : species list =
  failwith "unimplemented"

type type_multiplier =
  | TypeMultiplier of float

let effectiveness
    ~attacking:(_ : Types.element)
    ~defending:(_ : Types.elemental_typing)
    : type_multiplier =
  failwith "unimplemented"
