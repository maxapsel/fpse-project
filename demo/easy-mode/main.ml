open Pokelab
open Types

let get message = function Ok value -> value | Error _ -> failwith message

let load_catalog () =
  let csv name = Catalog.CsvPath (Filename.concat "data/starter" name) in
  Catalog.load_csv
    {
      species_csv = csv "species.csv";
      moves_csv = csv "moves.csv";
      species_moves_csv = csv "species_moves.csv";
      items_csv = csv "items.csv";
      trainers_csv = csv "trainers.csv";
    }
  |> get "Could not load the starter catalog. Run from the repository root."

let make_team catalog ids =
  let roster =
    match Team.Roster.of_list (List.map (fun id -> SpeciesID id) ids) with
    | Some roster -> roster
    | None -> failwith "Invalid starter roster size"
  in
  let bag = Team.Bag.init (fun _ -> ItemID "potion") in
  Team.create catalog { roster; bag } |> get "Invalid starter team"

let choose describe choices =
  List.iteri
    (fun i choice -> Printf.printf "%d. %s\n" (i + 1) (describe choice))
    choices;
  let rec read () =
    Printf.printf "> %!";
    match int_of_string_opt (String.trim (read_line ())) with
    | Some n when n > 0 && n <= List.length choices -> List.nth choices (n - 1)
    | _ ->
        print_endline "Enter a number from the menu.";
        read ()
  in
  read ()

let pokemon_name battle pokemon =
  (Battle.species_of battle pokemon).species_name

let describe_status : sleep_turns status -> string = function
  | Burn -> "burned"
  | Freeze -> "frozen"
  | Paralysis -> "paralyzed"
  | Poisoned -> "poisoned"
  | Drowsiness -> "drowsy"
  | Sleep Sleep1 -> "asleep (1 move attempt left)"
  | Sleep Sleep2 -> "asleep (2 move attempts left)"
  | Sleep Sleep3 -> "asleep (3 move attempts left)"

let describe_condition : Battle.condition -> string = function
  | None -> "healthy"
  | Some status -> describe_status status

let describe_pokemon battle (pokemon : Battle.combatant) =
  let (HP hp) = pokemon.current_hp in
  let (HP max_hp) = pokemon.maximum_hp in
  let status =
    match pokemon.condition with
    | None -> ""
    | Some status -> ", " ^ describe_status status
  in
  Printf.sprintf "%s (%d/%d HP%s)"
    (pokemon_name battle pokemon)
    hp max_hp status

let item_name catalog id = (Option.get (Catalog.item catalog id)).item_name
let bag_slot_number = Team.Bag.to_int

let describe_item_target battle (team : Battle.team_view) = function
  | Battle.Pokemon_target slot ->
      pokemon_name battle (Team.Roster.get team.members ~slot)
  | Move_target { pokemon_slot; move_slot } ->
      let pokemon = Team.Roster.get team.members ~slot:pokemon_slot in
      let move = Battle.catalog_move battle pokemon move_slot in
      Printf.sprintf "%s's %s" (pokemon_name battle pokemon) move.move_name

let describe_action catalog battle team = function
  | Battle.Use_move slot ->
      let pokemon = Battle.active team in
      let move = Battle.catalog_move battle pokemon slot in
      let (PP pp) = (Types.Moves.get pokemon.moves ~slot).remaining_pp in
      Printf.sprintf "%s (%d PP)" move.move_name pp
  | Battle.Switch_to slot ->
      "Switch to "
      ^ describe_pokemon battle (Team.Roster.get team.members ~slot)
  | Battle.Use_struggle -> "Struggle"
  | Battle.Use_item { bag_slot; target } ->
      let id =
        match Team.Bag.get team.bag ~slot:bag_slot with
        | Battle.Available id | Used id -> id
      in
      Printf.sprintf "Use %s (bag slot %d) on %s" (item_name catalog id)
        (bag_slot_number bag_slot)
        (describe_item_target battle team target)

let side_name = function Player -> "Player" | Opponent -> "Opponent"

let used_move_name catalog = function
  | Battle.Catalog_move id -> (Option.get (Catalog.move catalog id)).move_name
  | Battle.Struggle_move -> "Struggle"

let describe_pokemon_ref battle ({ side; slot } : Battle.pokemon_ref) =
  let team = Battle.team_for battle side in
  let pokemon = Team.Roster.get team.members ~slot in
  Printf.sprintf "%s's %s" (side_name side) (pokemon_name battle pokemon)

let describe_skip = function
  | Battle.Frozen_solid -> "is frozen solid"
  | Fully_paralyzed -> "is fully paralyzed"
  | Fast_asleep -> "is fast asleep"
  | User_fainted -> "has fainted"

(* A damaging move does nothing to a type immune to it (Normal moves against a
   Ghost, for example). The battle then reports no HP change, so say why. *)
let had_no_effect catalog battle (user : Battle.pokemon_ref) = function
  | Battle.Struggle_move -> false
  | Catalog_move id -> (
      let move = Option.get (Catalog.move catalog id) in
      match move.kind with
      | Status_move -> false
      | Damaging _ ->
          let defender =
            Battle.active (Battle.team_for battle (Battle.other_side user.side))
          in
          let (TypeMultiplier multiplier) =
            Catalog.effectiveness ~attacking:move.element
              ~defending:(Battle.species_of battle defender).typing
          in
          multiplier = 0.)

let print_event catalog battle = function
  | Battle.Move_used { user; move } ->
      Printf.printf "%s used %s.\n" (side_name user.side)
        (used_move_name catalog move);
      if had_no_effect catalog battle user move then
        print_endline "It had no effect."
  | Battle.Move_missed { user; move } ->
      Printf.printf "%s's %s missed.\n" (side_name user.side)
        (used_move_name catalog move)
  | Battle.Pokemon_switched { side; _ } ->
      Printf.printf "%s sent out a teammate.\n" (side_name side)
  | Battle.Item_used { user_side; bag_slot; item; target } ->
      let team = Battle.team_for battle user_side in
      Printf.printf "%s used %s (bag slot %d) on %s.\n" (side_name user_side)
        (item_name catalog item) (bag_slot_number bag_slot)
        (describe_item_target battle team target)
  | Battle.Condition_changed { pokemon; new_condition } ->
      Printf.printf "%s is now %s.\n"
        (describe_pokemon_ref battle pokemon)
        (describe_condition new_condition)
  | Battle.Action_skipped { pokemon; reason } ->
      Printf.printf "%s skipped its action because it %s.\n"
        (describe_pokemon_ref battle pokemon)
        (describe_skip reason)
  | Battle.Pokemon_fainted pokemon ->
      Printf.printf "%s's Pokémon fainted.\n" (side_name pokemon.side)
  | _ -> ()

let choose_opponent battle =
  Rng.map (Ai.choose ~difficulty:Easy battle) (get "Easy AI failed")

let play catalog initial_battle initial_rng =
  let rec turn battle rng =
    let view = Battle.view battle in
    let continue (resolution : Battle.resolution) next_rng =
      List.iter
        (print_event catalog resolution.resulting_battle)
        resolution.events;
      turn resolution.resulting_battle next_rng
    in
    match view.phase with
    | Battle.Choosing_actions ->
        let (RoundNumber round) = view.round_number in
        Printf.printf "\nRound %d\nPlayer: %s\nOpponent: %s\n" round
          (describe_pokemon battle (Battle.active view.player_team))
          (describe_pokemon battle (Battle.active view.opponent_team));
        let player_action =
          choose
            (describe_action catalog battle view.player_team)
            (Battle.legal_actions battle ~side:Player)
        in
        (* The AI's choice and the round's random outcome, drawn in order. *)
        let round =
          let open Rng.Syntax in
          let* choice = choose_opponent battle in
          let opponent_action =
            match choice with
            | Ai.Chosen_action action -> action
            | _ -> failwith "Expected an opponent move"
          in
          let outcomes =
            Battle.round_outcomes battle { player_action; opponent_action }
            |> get "Round resolution failed"
          in
          let+ resolution = Rng.sample outcomes in
          Option.get resolution
        in
        let resolution, next_rng = Rng.run round rng in
        continue resolution next_rng
    | Battle.Replacing (Player_replacement | Both_replacements) ->
        print_endline "Choose a replacement.";
        let replacement_slot =
          choose
            (fun slot ->
              describe_pokemon battle
                (Team.Roster.get view.player_team.members ~slot))
            (Battle.legal_replacements battle ~side:Player)
        in
        let resolution =
          Battle.replace battle ~side:Player ~replacement_slot
          |> get "Player replacement failed"
        in
        continue resolution rng
    | Battle.Replacing Opponent_replacement ->
        let choice, next_rng = Rng.run (choose_opponent battle) rng in
        let replacement_slot =
          match choice with
          | Ai.Chosen_replacement slot -> slot
          | _ -> failwith "Expected an opponent replacement"
        in
        let resolution =
          Battle.replace battle ~side:Opponent ~replacement_slot
          |> get "Opponent replacement failed"
        in
        continue resolution next_rng
    | Battle.Finished (Winner side) ->
        Printf.printf "\n%s wins.\n" (side_name side)
    | Battle.Finished (Draw _) -> print_endline "\nDraw."
  in
  turn initial_battle initial_rng

let () =
  let catalog = load_catalog () in
  let player = make_team catalog [ 25; 6; 9; 3; 94; 143 ] in
  let opponent = make_team catalog [ 54; 3; 59; 9; 94; 143 ] in
  let battle = Battle.create catalog ~player ~opponent in
  let seed = Random.State.bits (Random.State.make_self_init ()) in
  let rng = Rng.of_seed (Rng.Seed seed) in
  try play catalog battle rng
  with End_of_file -> print_endline "\nInput closed."
