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

type damage_class = Physical | Special
type move_power = MovePower of int
type priority = Priority of int

type move_kind =
  | Damaging of { damage_class : damage_class; power : move_power }
  | Status_move

type move_accuracy = Always_hits | Hit_chance of { probability : float }
type effect_target = User | Foe

type move_effect =
  | Inflict of {
      target : effect_target;
      ailment : Types.ailment;
      chance : float;
    }
  | Heal of { target : effect_target; fraction_of_max_hp : Utils.Fraction.t }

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
  | Revive of { fraction_of_max_hp : Utils.Fraction.t }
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

type t = {
  species_by_id : (Types.species_id * species) list;
  moves_by_id : (Types.move_id * move) list;
  items_by_id : (Types.item_id * item) list;
  trainers_by_id : (Types.trainer_id * trainer) list;
}

exception Csv_error of csv_error

let invalid_row at reason = raise (Csv_error (Invalid_row { at; reason }))

let invalid_field at column reason =
  invalid_row { at with column = Some column } reason

let read_rows (CsvPath filename as path) columns parse_row =
  let split = String.split_on_char ',' in
  try
    In_channel.with_open_text filename (fun channel ->
        let header = Option.value (In_channel.input_line channel) ~default:"" in
        let rec check_header expected actual =
          match (expected, actual) with
          | name :: rest, field :: fields when name = field ->
              check_header rest fields
          | column :: _, _ | [], column :: _ ->
              raise (Csv_error (Invalid_header { path; column }))
          | [], [] -> ()
        in
        check_header columns (split (String.trim header));
        let rec read row entries =
          match In_channel.input_line channel with
          | None -> List.rev entries
          | Some line when String.trim line = "" -> read (row + 1) entries
          | Some line ->
              let at = { path; row; column = None } in
              let fields = List.map String.trim (split line) in
              let key, value = parse_row at fields in
              if List.mem_assoc key entries then
                invalid_row at "duplicate entry";
              read (row + 1) ((key, value) :: entries)
        in
        read 2 [])
  with Sys_error message -> raise (Csv_error (Cannot_read { path; message }))

let required at column = function
  | "" -> invalid_field at column "expected a value"
  | value -> value

let integer at column value =
  match int_of_string_opt value with
  | Some number -> number
  | None -> invalid_field at column "expected an integer"

let positive at column value =
  let number = integer at column value in
  if number <= 0 then invalid_field at column "expected a positive integer"
  else number

let probability at column value =
  match float_of_string_opt value with
  | Some number when number >= 0. && number <= 1. -> number
  | _ -> invalid_field at column "expected a probability between 0 and 1"

let element at column value : Types.element =
  match value with
  | "normal" -> Normal
  | "fire" -> Fire
  | "water" -> Water
  | "electric" -> Electric
  | "grass" -> Grass
  | "ice" -> Ice
  | "fighting" -> Fighting
  | "poison" -> Poison
  | "ground" -> Ground
  | "flying" -> Flying
  | "psychic" -> Psychic
  | "bug" -> Bug
  | "rock" -> Rock
  | "ghost" -> Ghost
  | "dragon" -> Dragon
  | _ -> invalid_field at column "unknown element"

let ailment at value : Types.ailment =
  match value with
  | "burn" -> Burn
  | "freeze" -> Freeze
  | "paralysis" -> Paralysis
  | "poison" | "poisoned" -> Poisoned
  | "sleep" -> Sleep ()
  | "drowsiness" -> Drowsiness
  | _ -> invalid_field at "ailment" "unknown ailment"

let read_moves path =
  let columns =
    [
      "move_id";
      "name";
      "element";
      "kind";
      "power";
      "accuracy";
      "max_pp";
      "priority";
      "effect";
      "target";
      "ailment";
      "chance";
    ]
  in
  read_rows path columns (fun at -> function
    | [
        id;
        name;
        typ;
        kind;
        power;
        accuracy;
        pp;
        priority;
        effect_name;
        target;
        condition;
        chance;
      ] ->
        let move_id = Types.MoveID (required at "move_id" id) in
        let kind =
          match kind with
          | "status" when power = "" -> Status_move
          | "physical" | "special" ->
              let damage_class =
                if kind = "physical" then Physical else Special
              in
              Damaging
                { damage_class; power = MovePower (positive at "power" power) }
          | _ -> invalid_field at "kind" "unknown move kind or power"
        in
        let accuracy =
          if accuracy = "" then Always_hits
          else Hit_chance { probability = probability at "accuracy" accuracy }
        in
        let effects =
          match (effect_name, target, condition, chance) with
          | "", "", "", "" -> []
          | "inflict", ("user" | "foe"), _, _ ->
              let target = if target = "user" then User else Foe in
              [
                Inflict
                  {
                    target;
                    ailment = ailment at condition;
                    chance = probability at "chance" chance;
                  };
              ]
          | _ -> invalid_field at "effect" "invalid move effect"
        in
        ( move_id,
          {
            move_id;
            move_name = required at "name" name;
            element = element at "element" typ;
            kind;
            accuracy;
            max_pp = PP (positive at "max_pp" pp);
            priority = Priority (integer at "priority" priority);
            effects;
          } )
    | _ -> invalid_row at "wrong number of fields")

let read_items path =
  let columns =
    [
      "item_id";
      "name";
      "effect";
      "amount";
      "ailment";
      "numerator";
      "denominator";
    ]
  in
  read_rows path columns (fun at -> function
    | [ id; name; effect_name; amount; condition; numerator; denominator ] ->
        let item_id = Types.ItemID (required at "item_id" id) in
        let item_effect =
          match (effect_name, amount, condition, numerator, denominator) with
          | "restore_hp", _, "", "", "" ->
              Restore_hp (HP (positive at "amount" amount))
          | "restore_pp", _, "", "", "" ->
              Restore_pp (PP (positive at "amount" amount))
          | "cure", "", _, "", "" -> Cure (ailment at condition)
          | "revive", "", "", _, _ ->
              let numerator = positive at "numerator" numerator in
              let denominator = positive at "denominator" denominator in
              (* Both parts are positive, so [make] cannot fail here. *)
              let fraction =
                Option.get (Utils.Fraction.make ~numerator ~denominator)
              in
              if Utils.Fraction.compare fraction Utils.Fraction.one > 0 then
                invalid_field at "numerator"
                  "expected a fraction of at most one";
              Revive { fraction_of_max_hp = fraction }
          | _ -> invalid_field at "effect" "invalid item effect"
        in
        (item_id, { item_id; item_name = required at "name" name; item_effect })
    | _ -> invalid_row at "wrong number of fields")

let read_species path =
  let columns =
    [
      "species_id";
      "name";
      "type1";
      "type2";
      "hp";
      "attack";
      "defense";
      "sp_attack";
      "sp_defense";
      "speed";
    ]
  in
  read_rows path columns (fun at -> function
    | [
        id;
        name;
        type1;
        type2;
        hp;
        attack;
        defense;
        sp_attack;
        sp_defense;
        speed;
      ] ->
        let species_id = Types.SpeciesID (positive at "species_id" id) in
        let name = required at "name" name in
        let primary = element at "type1" type1 in
        let typing =
          if type2 = "" then Types.Mono primary
          else
            let secondary = element at "type2" type2 in
            if primary = secondary then
              invalid_field at "type2" "duplicate element";
            Types.Dual (primary, secondary)
        in
        let stats : Types.stats =
          {
            hp = HP (positive at "hp" hp);
            attack = Attack (positive at "attack" attack);
            defense = Defense (positive at "defense" defense);
            sp_attack = SpAttack (positive at "sp_attack" sp_attack);
            sp_defense = SpDefense (positive at "sp_defense" sp_defense);
            speed = Speed (positive at "speed" speed);
          }
        in
        (species_id, (name, typing, stats))
    | _ -> invalid_row at "wrong number of fields")

let read_move_slots path species moves =
  read_rows path [ "species_id"; "slot"; "move_id" ] (fun at -> function
    | [ id; slot; move_id ] ->
        let species_id = Types.SpeciesID (positive at "species_id" id) in
        if not (List.mem_assoc species_id species) then
          raise (Csv_error (Missing_species species_id));
        let slot : Types.move_slot =
          match slot with
          | "1" -> MoveSlot1
          | "2" -> MoveSlot2
          | "3" -> MoveSlot3
          | "4" -> MoveSlot4
          | _ -> invalid_field at "slot" "expected a move slot from 1 to 4"
        in
        let move_id = Types.MoveID move_id in
        if not (List.mem_assoc move_id moves) then
          invalid_field at "move_id" "unknown move";
        ((species_id, slot), (at, move_id))
    | _ -> invalid_row at "wrong number of fields")

let read_trainers path species items =
  let slots prefix = List.init 6 (fun i -> prefix ^ string_of_int (i + 1)) in
  let columns = [ "trainer_id"; "name" ] @ slots "member" @ slots "item" in
  read_rows path columns (fun at -> function
    | [ id; name; a; b; c; d; e; f; u; v; w; x; y; z ] ->
        let trainer_id = Types.TrainerID (required at "trainer_id" id) in
        let trainer_name = required at "name" name in
        let member n raw earlier =
          let column = "member" ^ string_of_int n in
          let id = Types.SpeciesID (positive at column raw) in
          if not (List.mem_assoc id species) then
            invalid_field at column "unknown species";
          if List.mem id earlier then invalid_field at column "repeated species";
          id
        in
        let item n raw =
          let column = "item" ^ string_of_int n in
          let id = Types.ItemID (required at column raw) in
          if not (List.mem_assoc id items) then
            invalid_field at column "unknown item";
          id
        in
        let member1 = member 1 a [] in
        let member2 = member 2 b [ member1 ] in
        let member3 = member 3 c [ member1; member2 ] in
        let member4 = member 4 d [ member1; member2; member3 ] in
        let member5 = member 5 e [ member1; member2; member3; member4 ] in
        let member6 =
          member 6 f [ member1; member2; member3; member4; member5 ]
        in
        let roster : Types.species_id Types.team_slots =
          { member1; member2; member3; member4; member5; member6 }
        in
        let bag : Types.item_id Types.bag_slots =
          {
            item1 = item 1 u;
            item2 = item 2 v;
            item3 = item 3 w;
            item4 = item 4 x;
            item5 = item 5 y;
            item6 = item 6 z;
          }
        in
        (trainer_id, { trainer_id; trainer_name; roster; bag })
    | _ -> invalid_row at "wrong number of fields")

let load_csv (files : csv_files) : (t, csv_error list) result =
  try
    let moves_by_id = read_moves files.moves_csv in
    let items_by_id = read_items files.items_csv in
    let species = read_species files.species_csv in
    let move_slots =
      read_move_slots files.species_moves_csv species moves_by_id
    in
    let complete_species (species_id, (species_name, typing, stats)) =
      let get_move slot =
        match List.assoc_opt (species_id, slot) move_slots with
        | Some entry -> entry
        | None ->
            raise (Csv_error (Missing_move_slot { species = species_id; slot }))
      in
      let _, move1 = get_move Types.MoveSlot1 in
      let at2, move2 = get_move Types.MoveSlot2 in
      let at3, move3 = get_move Types.MoveSlot3 in
      let at4, move4 = get_move Types.MoveSlot4 in
      let check_distinct at move earlier =
        if List.mem move earlier then invalid_field at "move_id" "repeated move"
      in
      check_distinct at2 move2 [ move1 ];
      check_distinct at3 move3 [ move1; move2 ];
      check_distinct at4 move4 [ move1; move2; move3 ];
      let moves : Types.move_id Types.move_slots =
        { move1; move2; move3; move4 }
      in
      (species_id, { species_id; species_name; typing; stats; moves })
    in
    let species_by_id = List.map complete_species species in
    let trainers_by_id =
      read_trainers files.trainers_csv species_by_id items_by_id
    in
    Ok { species_by_id; moves_by_id; items_by_id; trainers_by_id }
  with Csv_error error -> Error [ error ]

let species (catalog : t) (id : Types.species_id) : species option =
  List.assoc_opt id catalog.species_by_id

let move (catalog : t) (id : Types.move_id) : move option =
  List.assoc_opt id catalog.moves_by_id

let item (catalog : t) (id : Types.item_id) : item option =
  List.assoc_opt id catalog.items_by_id

let trainer (_ : t) (_ : Types.trainer_id) : trainer option =
  List.assoc_opt id catalog.trainers_by_id

let all_species (_ : t) : species list = 
  List.map snd catalog.species_by_id
let all_moves (_ : t) : move list = failwith "unimplemented"
let all_items (catalog : t) : item list = List.map snd catalog.items_by_id
let all_trainers (_ : t) : trainer list = 
  List.map snd catalog.trainers_by_id

let search_species (_ : t) ~name_query:(_ : string) : species list =
  failwith "unimplemented"

type type_multiplier = TypeMultiplier of float

let effectiveness ~(attacking : Types.element)
    ~(defending : Types.elemental_typing) : type_multiplier =
  let open Types in
  let strong, resisted, immune =
    match attacking with
    | Normal -> ([], [ Rock ], [ Ghost ])
    | Fire -> ([ Grass; Ice; Bug ], [ Fire; Water; Rock; Dragon ], [])
    | Water -> ([ Fire; Ground; Rock ], [ Water; Grass; Dragon ], [])
    | Electric -> ([ Water; Flying ], [ Electric; Grass; Dragon ], [ Ground ])
    | Grass ->
        ( [ Water; Ground; Rock ],
          [ Fire; Grass; Poison; Flying; Bug; Dragon ],
          [] )
    | Ice -> ([ Grass; Ground; Flying; Dragon ], [ Fire; Water; Ice ], [])
    | Fighting ->
        ([ Normal; Ice; Rock ], [ Poison; Flying; Psychic; Bug ], [ Ghost ])
    | Poison -> ([ Grass ], [ Poison; Ground; Rock; Ghost ], [])
    | Ground -> ([ Fire; Electric; Poison; Rock ], [ Grass; Bug ], [ Flying ])
    | Flying -> ([ Grass; Fighting; Bug ], [ Electric; Rock ], [])
    | Psychic -> ([ Fighting; Poison ], [ Psychic ], [])
    | Bug -> ([ Grass; Psychic ], [ Fire; Fighting; Poison; Flying; Ghost ], [])
    | Rock -> ([ Fire; Ice; Flying; Bug ], [ Fighting; Ground ], [])
    | Ghost -> ([ Psychic; Ghost ], [], [ Normal ])
    | Dragon -> ([ Dragon ], [], [])
  in
  let multiplier element =
    if List.mem element immune then 0.
    else if List.mem element resisted then 0.5
    else if List.mem element strong then 2.
    else 1.
  in
  TypeMultiplier
    (match defending with
    | Mono element -> multiplier element
    | Dual (first, second) -> multiplier first *. multiplier second)
