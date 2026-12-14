type teams = { player_team : Team.t; opponent_team : Team.t }

type stage =
  | Choosing_first of Types.side
  | Choosing_second of { choosing : Types.side; first_team : Team.t }
  | Ready of teams

type error =
  | Wrong_side of { expected : Types.side; received : Types.side }
  | Already_complete
  | Trainer_unavailable of Types.trainer_id
  | Optimization_unavailable
  | Optimization_failed of Optimizer.error

type t = { difficulty : Types.difficulty; stage : stage }

let create ~difficulty ~first_side =
  { difficulty; stage = Choosing_first first_side }

let difficulty setup = setup.difficulty
let stage setup = setup.stage

let set_team setup ~side team =
  let wrong expected = Error (Wrong_side { expected; received = side }) in
  match setup.stage with
  | Ready _ -> Error Already_complete
  | Choosing_first expected when side <> expected -> wrong expected
  | Choosing_first _ ->
      let choosing = Battle.other_side side in
      Ok { setup with stage = Choosing_second { choosing; first_team = team } }
  | Choosing_second { choosing; _ } when side <> choosing -> wrong choosing
  | Choosing_second { first_team; _ } ->
      begin
        let teams =
          match side with
          | Types.Player -> { player_team = team; opponent_team = first_team }
          | Opponent -> { player_team = first_team; opponent_team = team }
        in
        Ok { setup with stage = Ready teams }
      end

let choose_trainer catalog setup id =
  match setup.stage with
  | Ready _ -> Error Already_complete
  | Choosing_first Player | Choosing_second { choosing = Player; _ } ->
      Error (Wrong_side { expected = Player; received = Opponent })
  | Choosing_first Opponent | Choosing_second { choosing = Opponent; _ } ->
      begin
        match Team.of_trainer catalog id with
        | Ok team -> set_team setup ~side:Opponent team
        | Error _ -> Error (Trainer_unavailable id)
      end

let optimization_target setup =
  match setup.stage with
  | Choosing_second { choosing; _ } -> Some choosing
  | Choosing_first _ | Ready _ -> None

let recommend catalog setup ~pool ~beam_width =
  match setup.stage with
  | Choosing_first _ | Ready _ -> Error Optimization_unavailable
  | Choosing_second { first_team; _ } ->
      Optimizer.recommend catalog ~against:first_team ~pool ~beam_width
      |> Result.map_error (fun err -> Optimization_failed err)

let teams setup =
  match setup.stage with
  | Ready teams -> Some teams
  | Choosing_first _ | Choosing_second _ -> None
