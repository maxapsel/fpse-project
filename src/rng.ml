type t = Random.State.t
type seed = Seed of int
type encoded_state = EncodedRngState of string
type 'a sample_result = { sampled_value : 'a; next_rng : t }

let of_seed (Seed seed) : t = Random.State.make [| seed |]

let sample (rng : t) (outcomes : 'a Types.weighted_outcome list) :
    'a sample_result option =
  let weight entry = entry.Types.probability in
  if
    List.exists
      (fun entry -> weight entry < 0. || not (Float.is_finite (weight entry)))
      outcomes
  then None
  else
    let outcomes = List.filter (fun entry -> weight entry > 0.) outcomes in
    let total =
      List.fold_left (fun sum entry -> sum +. weight entry) 0. outcomes
    in
    if total = 0. || not (Float.is_finite total) then None
    else
      let next_rng = Random.State.copy rng in
      let selected entry =
        Some { sampled_value = entry.Types.outcome; next_rng }
      in
      let rec pick draw = function
        | [] -> None
        | [ entry ] -> selected entry
        | entry :: rest ->
            if draw < weight entry then selected entry
            else pick (draw -. weight entry) rest
      in
      pick (Random.State.float next_rng total) outcomes

let encode (_ : t) : encoded_state = failwith "unimplemented"
let decode (_ : encoded_state) : t option = failwith "unimplemented"
