open Pokelab
open Types

let get message = function
  | Ok value -> value
  | Error _ -> failwith message

let load_catalog () =
  let csv name = Catalog.CsvPath (Filename.concat "data/starter" name) in
  Catalog.load_csv
    { species_csv = csv "species.csv";
      moves_csv = csv "moves.csv";
      species_moves_csv = csv "species_moves.csv";
      items_csv = csv "items.csv";
      trainers_csv = csv "trainers.csv" }
  |> get "Could not load the starter catalog. Run from the repository root."

let make_team catalog (a, b, c, d, e, f) =
  let potion = ItemID "potion" in
  Team.create catalog
    { roster = { member1 = SpeciesID a; member2 = SpeciesID b;
                 member3 = SpeciesID c; member4 = SpeciesID d;
                 member5 = SpeciesID e; member6 = SpeciesID f };
      bag = { item1 = potion; item2 = potion; item3 = potion;
              item4 = potion; item5 = potion; item6 = potion } }
  |> get "Invalid starter team"

let choose describe choices =
  List.iteri
    (fun i choice -> Printf.printf "%d. %s\n" (i + 1) (describe choice))
    choices;
  let rec read () =
    Printf.printf "> %!";
    match int_of_string_opt (String.trim (read_line ())) with
    | Some n when n > 0 && n <= List.length choices ->
        List.nth choices (n - 1)
    | _ ->
        print_endline "Enter a number from the menu.";
        read ()
  in
  read ()

let member (team : Battle.team_view) slot = team_at team.members ~slot
let active (team : Battle.team_view) = member team team.active_pokemon

let pokemon_name catalog (pokemon : Battle.combatant) =
  (Option.get (Catalog.species catalog pokemon.species_id)).species_name

let move_name catalog id =
  (Option.get (Catalog.move catalog id)).move_name

let describe_pokemon catalog (pokemon : Battle.combatant) =
  let HP hp = pokemon.current_hp in
  let HP max_hp = pokemon.maximum_hp in
  Printf.sprintf "%s (%d/%d HP)" (pokemon_name catalog pokemon) hp max_hp

let describe_action catalog team = function
  | Battle.Use_move slot ->
      let move = move_at (active team).moves ~slot in
      let PP pp = move.remaining_pp in
      Printf.sprintf "%s (%d PP)" (move_name catalog move.move_id) pp
  | Battle.Switch_to slot ->
      "Switch to " ^ describe_pokemon catalog (member team slot)
  | Battle.Use_struggle -> "Struggle"
  | Battle.Use_item _ -> "Use item"

let side_name = function Player -> "Player" | Opponent -> "Opponent"

let used_move_name catalog = function
  | Battle.Catalog_move id -> move_name catalog id
  | Battle.Struggle_move -> "Struggle"

let print_event catalog = function
  | Battle.Move_used { user; move } ->
      Printf.printf "%s used %s.\n" (side_name user.side)
        (used_move_name catalog move)
  | Battle.Move_missed { user; move } ->
      Printf.printf "%s's %s missed.\n" (side_name user.side)
        (used_move_name catalog move)
  | Battle.Pokemon_switched { side; _ } ->
      Printf.printf "%s sent out a teammate.\n" (side_name side)
  | Battle.Pokemon_fainted pokemon ->
      Printf.printf "%s's Pokémon fainted.\n" (side_name pokemon.side)
  | _ -> ()

let choose_opponent battle rng =
  let limits : Search.limits = { max_depth = Depth 0; max_nodes = NodeBudget 0 } in
  Ai.choose ~difficulty:Easy ~limits ~rng battle |> get "Easy AI failed"

let play catalog initial_battle initial_rng =
  let rec turn battle rng =
    let view = Battle.view battle in
    let continue (resolution : Battle.resolution) next_rng =
      List.iter (print_event catalog) resolution.events;
      turn resolution.resulting_battle next_rng
    in
    match view.phase with
    | Battle.Choosing_actions ->
        let RoundNumber round = view.round_number in
        Printf.printf "\nRound %d\nPlayer: %s\nOpponent: %s\n" round
          (describe_pokemon catalog (active view.player_team))
          (describe_pokemon catalog (active view.opponent_team));
        let player_action =
          choose (describe_action catalog view.player_team)
            (Battle.legal_actions battle ~side:Player)
        in
        let ai = choose_opponent battle rng in
        let opponent_action =
          match ai.choice with
          | Ai.Chosen_action action -> action
          | _ -> failwith "Expected an opponent move"
        in
        let outcomes =
          Battle.round_outcomes battle { player_action; opponent_action }
          |> get "Round resolution failed"
        in
        let sample = Option.get (Rng.sample ai.next_rng outcomes) in
        continue sample.sampled_value sample.next_rng
    | Battle.Replacing (Player_replacement | Both_replacements) ->
        print_endline "Choose a replacement.";
        let replacement_slot =
          choose
            (fun slot -> describe_pokemon catalog (member view.player_team slot))
            (Battle.legal_replacements battle ~side:Player)
        in
        let resolution =
          Battle.replace battle ~side:Player ~replacement_slot
          |> get "Player replacement failed"
        in
        continue resolution rng
    | Battle.Replacing Opponent_replacement ->
        let ai = choose_opponent battle rng in
        let replacement_slot =
          match ai.choice with
          | Ai.Chosen_replacement slot -> slot
          | _ -> failwith "Expected an opponent replacement"
        in
        let resolution =
          Battle.replace battle ~side:Opponent ~replacement_slot
          |> get "Opponent replacement failed"
        in
        continue resolution ai.next_rng
    | Battle.Finished (Winner side) ->
        Printf.printf "\n%s wins.\n" (side_name side)
    | Battle.Finished (Draw _) ->
        print_endline "\nDraw."
  in
  turn initial_battle initial_rng

let () =
  let catalog = load_catalog () in
  let player = make_team catalog (25, 6, 9, 3, 94, 143) in
  let opponent = make_team catalog (54, 3, 59, 9, 94, 143) in
  let battle = Battle.create catalog ~player ~opponent in
  let seed = Random.State.bits (Random.State.make_self_init ()) in
  let rng = Rng.of_seed (Rng.Seed seed) in
  try play catalog battle rng with End_of_file -> print_endline "\nInput closed."