type choice =
  | No_action_required
  | Chosen_action of Battle.action
  | Chosen_replacement of Types.team_slot

type selection = { choice : choice; next_rng : Rng.t }

type error =
  | Search_failed of Search.error
  | Battle_model_failed of Battle.action_error

let choose ~(difficulty : Types.difficulty) ~limits:(_ : Search.limits)
    ~(rng : Rng.t) (battle : Battle.t) : (selection, error) result =
  match difficulty with
  | Medium | Hard -> failwith "unimplemented"
  | Easy -> (
      let choices =
        match Battle.legal_replacements battle ~side:Opponent with
        | [] ->
            Battle.legal_actions battle ~side:Opponent
            |> List.filter_map (function
              | (Battle.Use_move _ | Use_struggle) as action ->
                  Some (Chosen_action action)
              | Switch_to _ | Use_item _ -> None)
        | slots -> List.map (fun slot -> Chosen_replacement slot) slots
      in
      match choices with
      | [] -> Ok { choice = No_action_required; next_rng = rng }
      | choices -> (
          let probability = 1. /. float_of_int (List.length choices) in
          let outcomes =
            List.map (fun outcome -> { Types.outcome; probability }) choices
          in
          match Rng.sample rng outcomes with
          | Some { sampled_value; next_rng } ->
              Ok { choice = sampled_value; next_rng }
          | None -> Error (Search_failed Search.No_legal_action)))
