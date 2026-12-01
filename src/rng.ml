type t = unit

type seed = Seed of int

type encoded_state =
  | EncodedRngState of string

type 'a sample_result = { sampled_value : 'a; next_rng : t }

let of_seed (_ : seed) : t =
  failwith "unimplemented"

let sample (_ : t) (_ : 'a Types.weighted_outcome list) : 'a sample_result option =
  failwith "unimplemented"

let encode (_ : t) : encoded_state =
  failwith "unimplemented"

let decode (_ : encoded_state) : t option =
  failwith "unimplemented"
