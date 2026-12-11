type state = Random.State.t
type seed = Seed of int
type encoded_state = EncodedRngState of string
type 'a t = state -> 'a * state

let of_seed (Seed seed) : state = Random.State.make [| seed |]
let run (computation : 'a t) (state : state) = computation state
let return value : 'a t = fun state -> (value, state)

let bind (computation : 'a t) (next : 'a -> 'b t) : 'b t =
 fun state ->
  let value, state = computation state in
  next value state

let map computation f = bind computation (fun value -> return (f value))

module Syntax = struct
  let ( let* ) = bind
  let ( let+ ) = map
end

let sample (outcomes : 'a Types.weighted_outcome list) : 'a option t =
 fun state ->
  let weight entry = entry.Types.probability in
  if
    List.exists
      (fun entry -> weight entry < 0. || not (Float.is_finite (weight entry)))
      outcomes
  then (None, state)
  else
    let outcomes = List.filter (fun entry -> weight entry > 0.) outcomes in
    let total =
      List.fold_left (fun sum entry -> sum +. weight entry) 0. outcomes
    in
    if total = 0. || not (Float.is_finite total) then (None, state)
    else
      (* Random.State is mutable, so draw from a copy: the state passed in is
         never changed, which keeps every computation repeatable. *)
      let next = Random.State.copy state in
      let rec pick draw = function
        | [] -> None
        | [ entry ] -> Some entry.Types.outcome
        | entry :: rest ->
            if draw < weight entry then Some entry.Types.outcome
            else pick (draw -. weight entry) rest
      in
      (pick (Random.State.float next total) outcomes, next)

let encode (_ : state) : encoded_state = failwith "unimplemented"
let decode (_ : encoded_state) : state option = failwith "unimplemented"
