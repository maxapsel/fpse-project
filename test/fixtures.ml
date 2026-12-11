(* Shared helpers for the test suites: loading the starter catalog, building
   teams and battles, and printers for [assert_equal]. *)

open Pokelab
open Types

(* Tests run from _build/default/test under `dune test`, but from the project
   root under `dune exec`. *)
let starter_dir =
  if Sys.file_exists "../data/starter/species.csv" then "../data/starter"
  else "data/starter"

let csv_names = [ "species"; "moves"; "species_moves"; "items"; "trainers" ]

let files_in directory : Catalog.csv_files =
  let csv name = Catalog.CsvPath (Filename.concat directory (name ^ ".csv")) in
  {
    species_csv = csv "species";
    moves_csv = csv "moves";
    species_moves_csv = csv "species_moves";
    items_csv = csv "items";
    trainers_csv = csv "trainers";
  }

let read_file path = In_channel.with_open_text path In_channel.input_all

let write_file path contents =
  Out_channel.with_open_text path (fun channel ->
      Out_channel.output_string channel contents)

let starter name = read_file (Filename.concat starter_dir (name ^ ".csv"))

(* Replace the first occurrence of [old] in [text]. Fails if there is none, so
   a test cannot silently stop changing the data it means to change. *)
let replace_once text ~old ~by =
  let length = String.length old in
  let rec find index =
    if index + length > String.length text then
      failwith ("replace_once: not found: " ^ old)
    else if String.sub text index length = old then index
    else find (index + 1)
  in
  let index = find 0 in
  String.sub text 0 index ^ by
  ^ String.sub text (index + length) (String.length text - index - length)

(* A fresh copy of the starter data in a temporary folder, with the named CSV
   files replaced by the given contents. Returns the folder. *)
let starter_copy ~replacing =
  let directory = Filename.temp_dir "pokelab-test-" "" in
  List.iter
    (fun name ->
      let contents =
        match List.assoc_opt name replacing with
        | Some contents -> contents
        | None -> read_file (Filename.concat starter_dir (name ^ ".csv"))
      in
      write_file (Filename.concat directory (name ^ ".csv")) contents)
    csv_names;
  directory

(* A fraction the test knows is valid. *)
let fraction numerator denominator =
  Option.get (Utils.Fraction.make ~numerator ~denominator)

let get_ok message = function Ok value -> value | Error _ -> failwith message

let catalog =
  get_ok "Could not load the starter catalog"
    (Catalog.load_csv (files_in starter_dir))

(* A catalog with the starter data, except for the given CSV contents. *)
let catalog_with ~replacing =
  get_ok "Could not load the modified catalog"
    (Catalog.load_csv (files_in (starter_copy ~replacing)))

let roster a b c d e f =
  {
    member1 = SpeciesID a;
    member2 = SpeciesID b;
    member3 = SpeciesID c;
    member4 = SpeciesID d;
    member5 = SpeciesID e;
    member6 = SpeciesID f;
  }

let default_bag =
  {
    item1 = ItemID "potion";
    item2 = ItemID "super-potion";
    item3 = ItemID "revive";
    item4 = ItemID "ether";
    item5 = ItemID "antidote";
    item6 = ItemID "awakening";
  }

(* A team led by [lead]; the other five slots hold the remaining starter
   species in a fixed order. *)
let team ?(catalog = catalog) ?(bag = default_bag) lead =
  let others = [ 3; 6; 9; 25; 54; 59; 94; 143 ] |> List.filter (( <> ) lead) in
  let pick index = List.nth others index in
  get_ok "Could not create a test team"
    (Team.create catalog
       {
         roster = roster lead (pick 0) (pick 1) (pick 2) (pick 3) (pick 4);
         bag;
       })

let battle ?(catalog = catalog) player_lead opponent_lead =
  Battle.create catalog
    ~player:(team ~catalog player_lead)
    ~opponent:(team ~catalog opponent_lead)

let active_on battle side = Battle.active (Battle.team_for battle side)
let phase battle = (Battle.view battle).phase

let hp_of (pokemon : Battle.combatant) =
  let (HP hp) = pokemon.current_hp in
  hp

let set_hp hp battle side =
  Battle.update_active battle side (fun pokemon ->
      { pokemon with current_hp = HP hp })

let set_condition condition battle side =
  Battle.update_active battle side (fun pokemon -> { pokemon with condition })

(* Faint every member of a side's team. *)
let faint_all battle side =
  let team = Battle.team_for battle side in
  let faint (pokemon : Battle.combatant) = { pokemon with current_hp = HP 0 } in
  let members =
    {
      member1 = faint team.members.member1;
      member2 = faint team.members.member2;
      member3 = faint team.members.member3;
      member4 = faint team.members.member4;
      member5 = faint team.members.member5;
      member6 = faint team.members.member6;
    }
  in
  Battle.with_team battle side { team with members }

let total_probability outcomes =
  List.fold_left (fun sum { probability; _ } -> sum +. probability) 0. outcomes

let close ?(epsilon = 1e-9) a b = Float.abs (a -. b) < epsilon

(* Printers for assert_equal. *)

let string_of_side = function Player -> "Player" | Opponent -> "Opponent"

let string_of_team_slot = function
  | TeamSlot1 -> "TeamSlot1"
  | TeamSlot2 -> "TeamSlot2"
  | TeamSlot3 -> "TeamSlot3"
  | TeamSlot4 -> "TeamSlot4"
  | TeamSlot5 -> "TeamSlot5"
  | TeamSlot6 -> "TeamSlot6"

let string_of_bag_slot = function
  | BagSlot1 -> "BagSlot1"
  | BagSlot2 -> "BagSlot2"
  | BagSlot3 -> "BagSlot3"
  | BagSlot4 -> "BagSlot4"
  | BagSlot5 -> "BagSlot5"
  | BagSlot6 -> "BagSlot6"

let string_of_move_slot = function
  | MoveSlot1 -> "MoveSlot1"
  | MoveSlot2 -> "MoveSlot2"
  | MoveSlot3 -> "MoveSlot3"
  | MoveSlot4 -> "MoveSlot4"

let string_of_status (to_string : 'sleep -> string) : 'sleep status -> string =
  function
  | Burn -> "Burn"
  | Freeze -> "Freeze"
  | Paralysis -> "Paralysis"
  | Poisoned -> "Poisoned"
  | Drowsiness -> "Drowsiness"
  | Sleep turns -> "Sleep " ^ to_string turns

let string_of_sleep_turns = function
  | Sleep1 -> "1"
  | Sleep2 -> "2"
  | Sleep3 -> "3"

let string_of_condition : Battle.condition -> string = function
  | None -> "Healthy"
  | Some status -> string_of_status string_of_sleep_turns status

let string_of_action : Battle.action -> string = function
  | Use_move slot -> "Use_move " ^ string_of_move_slot slot
  | Switch_to slot -> "Switch_to " ^ string_of_team_slot slot
  | Use_item { bag_slot; target = Pokemon_target slot } ->
      Printf.sprintf "Use_item %s on %s"
        (string_of_bag_slot bag_slot)
        (string_of_team_slot slot)
  | Use_item { bag_slot; target = Move_target { pokemon_slot; move_slot } } ->
      Printf.sprintf "Use_item %s on %s %s"
        (string_of_bag_slot bag_slot)
        (string_of_team_slot pokemon_slot)
        (string_of_move_slot move_slot)
  | Use_struggle -> "Use_struggle"

let string_of_list to_string values =
  "[" ^ String.concat "; " (List.map to_string values) ^ "]"

let string_of_outcome : Battle.outcome -> string = function
  | Winner side -> "Winner " ^ string_of_side side
  | Draw Both_teams_fainted -> "Draw Both_teams_fainted"
  | Draw Round_limit_reached -> "Draw Round_limit_reached"

let string_of_phase : Battle.phase -> string = function
  | Choosing_actions -> "Choosing_actions"
  | Replacing Player_replacement -> "Replacing Player"
  | Replacing Opponent_replacement -> "Replacing Opponent"
  | Replacing Both_replacements -> "Replacing Both"
  | Finished outcome -> "Finished (" ^ string_of_outcome outcome ^ ")"

let string_of_option to_string = function
  | None -> "None"
  | Some value -> "Some (" ^ to_string value ^ ")"
