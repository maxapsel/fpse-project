type t
(** Immutable pseudorandom-generator state. *)

val of_seed : int -> t
(** Construct a reproducible random stream. *)

val next_float : t -> float * t
(** Return a value in [0, 1) and the updated generator state.
    The input state is unchanged. *)

val encode : t -> string
(** Encode the generator for reproducible saved games. *)

val decode : string -> (t, string) result
(** Restore the generator for reproducible saved games. *)