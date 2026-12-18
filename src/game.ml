type history_entry = { round_number : Types.round_number; event : Battle.event }

type game_view = {
  difficulty : Types.difficulty;
  battle_view : Battle.battle_view;
  history : history_entry list;
}

type start_error = Teams_incomplete

type action_error =
  | Battle_action_failed of Battle.action_error
  | Ai_selection_failed of Ai.error

type t = {
  difficulty : Types.difficulty;
  battle : Battle.t;
  rev_history : history_entry list;
  rng : Rng.state;
}

let start catalog setup ~seed =
  match Setup.teams setup with
  | None -> Error Teams_incomplete
  | Some { player_team; opponent_team } ->
      Ok
        {
          difficulty = Setup.difficulty setup;
          battle =
            Battle.create catalog ~player:player_team ~opponent:opponent_team;
          rev_history = [];
          rng = Rng.of_seed seed;
        }

let view game =
  {
    difficulty = game.difficulty;
    battle_view = Battle.view game.battle;
    history = List.rev game.rev_history;
  }

let legal_actions game = Battle.legal_actions game.battle ~side:Types.Player

let legal_replacements game =
  Battle.legal_replacements game.battle ~side:Types.Player

let ( let* ) = Result.bind
let no_choice = Ai_selection_failed (Ai.Search_failed Search.No_legal_action)

let choose game =
  let choice, rng =
    Rng.run (Ai.choose ~difficulty:game.difficulty game.battle) game.rng
  in
  match choice with
  | Ok choice -> Ok (choice, { game with rng })
  | Error err -> Error (Ai_selection_failed err)

let on_battle_error error = Battle_action_failed error

let rec advance game (resolution : Battle.resolution) =
  let round_number = (Battle.view game.battle).round_number in
  let rev_history =
    List.fold_left
      (fun history event -> { round_number; event } :: history)
      game.rev_history resolution.events
  in
  let game = { game with battle = resolution.resulting_battle; rev_history } in
  match (Battle.view game.battle).phase with
  | Replacing Opponent_replacement -> begin
      let* choice, game = choose game in
      match choice with
      | Chosen_replacement replacement_slot ->
          let* replacement =
            Battle.replace game.battle ~side:Opponent ~replacement_slot
            |> Result.map_error on_battle_error
          in
          advance game replacement
      | _ -> Error no_choice
    end
  | _ -> Ok game

let submit game ~player_action =
  match (Battle.view game.battle).phase with
  | Choosing_actions -> begin
      let* choice, game = choose game in
      match choice with
      | Chosen_action opponent_action -> begin
          let* outcomes =
            Battle.round_outcomes game.battle { player_action; opponent_action }
            |> Result.map_error on_battle_error
          in
          match Rng.run (Rng.sample outcomes) game.rng with
          | Some resolution, rng -> advance { game with rng } resolution
          | None, _ -> Error no_choice
        end
      | _ -> Error no_choice
    end
  | actual_phase -> Error (Battle_action_failed (Wrong_phase { actual_phase }))

let replace game ~replacement_slot =
  let* replacement =
    Battle.replace game.battle ~side:Player ~replacement_slot
    |> Result.map_error on_battle_error
  in
  advance game replacement

let to_json game : Yojson.Safe.t =
  let (Rng.EncodedRngState rng) = Rng.encode game.rng in
  let difficulty =
    match game.difficulty with
    | Easy -> "easy"
    | Medium -> "medium"
    | Hard -> "hard"
  in
  let entry { round_number = Types.RoundNumber round; event } =
    `List [ `Int round; Battle.event_to_json event ]
  in
  `Assoc
    [
      ("difficulty", `String difficulty);
      ("battle", Battle.to_json game.battle);
      ("rng", `String rng);
      ("history", `List (List.rev_map entry game.rev_history));
    ]

let of_json catalog json =
  let open Yojson.Safe.Util in
  let ( let* ) = Option.bind in
  match json with
  | `Assoc _ -> begin
      let* difficulty =
        match member "difficulty" json with
        | `String "easy" -> Some Types.Easy
        | `String "medium" -> Some Types.Medium
        | `String "hard" -> Some Types.Hard
        | _ -> None
      in
      let* battle = Battle.of_json catalog (member "battle" json) in
      let* rng =
        match member "rng" json with
        | `String state -> Rng.decode (Rng.EncodedRngState state)
        | _ -> None
      in
      let { Battle.round_number = Types.RoundNumber current; phase; _ } =
        Battle.view battle
      in
      let saved rev_history = Some { difficulty; battle; rng; rev_history } in
      let rec load previous rev_history = function
        | [] ->
            begin match phase with
            | Finished _ -> None
            | _ when previous >= current - 1 -> saved rev_history
            | _ -> None
            end
        | `List [ `Int round; data ] :: rest
          when round > 0 && previous <= round
               && round <= previous + 1
               && round <= current -> begin
            let* event = Battle.event_of_json battle data in
            let rev_history =
              { round_number = Types.RoundNumber round; event } :: rev_history
            in
            match (event, phase) with
            | Battle_ended _, Finished _
              when rest = [] && previous = round && round = current ->
                saved rev_history
            | Battle_ended _, _ -> None
            | Pokemon_switched _, Choosing_actions when current > 1 ->
                load round rev_history rest
            | _, (Choosing_actions | Replacing _) when round = current -> None
            | _ -> load round rev_history rest
          end
        | _ -> None
      in
      match (phase, member "history" json) with
      | Replacing Opponent_replacement, _ -> None
      | _, `List entries -> load 0 [] entries
      | _ -> None
    end
  | _ -> None
