type t = unit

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

let create ~difficulty:(_ : Types.difficulty) ~first_side:(_ : Types.side) : t =
  failwith "unimplemented"

let difficulty (_ : t) : Types.difficulty =
  failwith "unimplemented"

let stage (_ : t) : stage =
  failwith "unimplemented"

let set_team (_ : t) ~side:(_ : Types.side) (_ : Team.t) : (t, error) result =
  failwith "unimplemented"

let choose_trainer
    (_ : Catalog.t)
    (_ : t)
    (_ : Types.trainer_id)
    : (t, error) result =
  failwith "unimplemented"

let optimization_target (_ : t) : Types.side option =
  failwith "unimplemented"

let recommend
    (_ : Catalog.t)
    (_ : t)
    ~pool:(_ : Optimizer.candidate_pool)
    ~beam_width:(_ : Optimizer.beam_width)
    : (Optimizer.recommendation list, error) result =
  failwith "unimplemented"

let teams (_ : t) : teams option =
  failwith "unimplemented"
