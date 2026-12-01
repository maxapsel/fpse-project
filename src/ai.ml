type choice =
  | No_action_required
  | Chosen_action of Battle.action
  | Chosen_replacement of Types.team_slot  

type selection = { choice : choice; next_rng : Rng.t }

type error =
  | Search_failed of Search.error
  | Battle_model_failed of Battle.action_error

let choose ~difficulty:(_ : Types.difficulty) ~limits:(_ : Search.limits)
    ~rng:(_ : Rng.t) (_ : Battle.t) : (selection, error) result =
  failwith "unimplemented"
