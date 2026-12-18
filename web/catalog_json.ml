open Pokelab
open Types
open Catalog

(* Only expose the choices supported by Ai.choose. *)
let difficulties = [ ("easy", Easy); ("medium", Medium); ("hard", Hard) ]
let list f entries = `List (List.map f entries)

let element = function
  | Normal -> "normal"
  | Fire -> "fire"
  | Water -> "water"
  | Electric -> "electric"
  | Grass -> "grass"
  | Ice -> "ice"
  | Fighting -> "fighting"
  | Poison -> "poison"
  | Ground -> "ground"
  | Flying -> "flying"
  | Psychic -> "psychic"
  | Bug -> "bug"
  | Rock -> "rock"
  | Ghost -> "ghost"
  | Dragon -> "dragon"

let ailment = function
  | Burn -> "burn"
  | Freeze -> "freeze"
  | Paralysis -> "paralysis"
  | Poisoned -> "poison"
  | Drowsiness -> "drowsiness"
  | Sleep () -> "sleep"

let describe_effect = function
  | Inflict { ailment = status; chance; _ } ->
      Printf.sprintf "%.0f%% chance of %s" (100. *. chance) (ailment status)
  | Heal { fraction_of_max_hp; _ } ->
      "Restore " ^ Utils.Fraction.to_string fraction_of_max_hp ^ " of max HP"

let move_json catalog (MoveID id as move_id) =
  let m = Option.get (move catalog move_id) in
  let (PP pp) = m.max_pp in
  let accuracy =
    match m.accuracy with
    | Always_hits -> 1.
    | Hit_chance { probability } -> probability
  in
  let power =
    match m.kind with
    | Damaging { power = MovePower n; _ } -> `Int n
    | Status_move -> `Null
  in
  `Assoc
    [
      ("id", `String id);
      ("name", `String m.move_name);
      ("element", `String (element m.element));
      ("accuracy", `Float accuracy);
      ("power", power);
      ("maxPp", `Int pp);
      ( "description",
        `String (String.concat " · " (List.map describe_effect m.effects)) );
    ]

let species_json ~has_art catalog s =
  let (SpeciesID id) = s.species_id in
  let portrait =
    let name = String.lowercase_ascii s.species_name in
    let number = string_of_int id in
    if has_art (number ^ ".png") then `String number
    else if
      String.for_all (function 'a' .. 'z' -> true | _ -> false) name
      && has_art (name ^ ".png")
    then `String name
    else `Null
  in
  let types = match s.typing with Mono a -> [ a ] | Dual (a, b) -> [ a; b ] in
  let multiplier attacking =
    let (TypeMultiplier n) = effectiveness ~attacking ~defending:s.typing in
    (element attacking, `Float n)
  in
  let {
    hp = HP hp;
    attack = Attack atk;
    defense = Defense def;
    sp_attack = SpAttack spa;
    sp_defense = SpDefense spd;
    speed = Speed speed;
  } =
    s.stats
  in
  let { move1; move2; move3; move4 } = s.moves in
  `Assoc
    [
      ("id", `Int id);
      ("name", `String s.species_name);
      ("portrait", portrait);
      ("types", list (fun t -> `String (element t)) types);
      ( "multipliers",
        `Assoc
          (List.map multiplier
             [
               Normal;
               Fire;
               Water;
               Electric;
               Grass;
               Ice;
               Fighting;
               Poison;
               Ground;
               Flying;
               Psychic;
               Bug;
               Rock;
               Ghost;
               Dragon;
             ]) );
      ( "stats",
        `Assoc
          [
            ("hp", `Int hp);
            ("attack", `Int atk);
            ("defense", `Int def);
            ("spAttack", `Int spa);
            ("spDefense", `Int spd);
            ("speed", `Int speed);
          ] );
      ("moves", list (move_json catalog) [ move1; move2; move3; move4 ]);
    ]

let item_json ~has_item_art item =
  let (ItemID id) = item.item_id in
  let sprite =
    if has_item_art id ".png" then `String (id ^ ".png")
    else if has_item_art id ".svg" then `String (id ^ ".svg")
    else `Null
  in
  let description =
    match item.item_effect with
    | Restore_hp (HP n) -> Printf.sprintf "+%d HP" n
    | Restore_pp (PP n) -> Printf.sprintf "+%d PP" n
    | Cure status -> "Cure " ^ ailment status
    | Revive { fraction_of_max_hp } ->
        "Restore " ^ Utils.Fraction.to_string fraction_of_max_hp ^ " HP"
  in
  `Assoc
    [
      ("id", `String id);
      ("name", `String item.item_name);
      ("description", `String description);
      ("sprite", sprite);
    ]

let trainer_json catalog trainer =
  let (TrainerID id) = trainer.trainer_id in
  let team = Result.get_ok (Team.of_trainer catalog trainer.trainer_id) in
  `Assoc
    (("id", `String id)
    :: ("name", `String trainer.trainer_name)
    :: Yojson.Safe.Util.to_assoc (Team.to_json team))

let to_json ~has_art ~has_item_art catalog : Yojson.Safe.t =
  `Assoc
    [
      ("difficulties", list (fun (name, _) -> `String name) difficulties);
      ("species", list (species_json ~has_art catalog) (all_species catalog));
      ("items", list (item_json ~has_item_art) (all_items catalog));
      ("trainers", list (trainer_json catalog) (all_trainers catalog));
    ]

let recommendation_json (rec_team : Optimizer.recommendation) =
  let open Optimizer in
  let contribution { factor; points = Score n; explanation } =
    let name =
      match factor with
      | Offensive_coverage -> "Offensive coverage"
      | Defensive_coverage -> "Defensive coverage"
      | Shared_weaknesses -> "Shared weaknesses"
      | Speed -> "Speed"
      | Role_diversity -> "Role diversity"
      | Item_utility -> "Item utility"
    in
    `Assoc
      [
        ("factor", `String name);
        ("points", `Float n);
        ("explanation", `String explanation);
      ]
  in
  let { total = Score total; contributions } = rec_team.assessment in
  `Assoc
    (("score", `Float total)
    :: ("contributions", list contribution contributions)
    :: Yojson.Safe.Util.to_assoc (Team.to_json rec_team.team))
