type t
(** Random state used by game. *)

type seed = Seed of int  (** A seed for the random number generator. *)

type encoded_state =
  | EncodedRngState of string
      (** An encoded representation of the random number generator state. *)

type 'a sample_result = { sampled_value : 'a; next_rng : t }
(** A result of sampling from a random number generator. *)

val of_seed : seed -> t
(** Create a new random number generator from a seed. *)

val sample : t -> 'a Types.weighted_outcome list -> 'a sample_result option
(** Sample a value from a list of weighted outcomes. *)

val encode : t -> encoded_state
(** Encode the current state of the random number generator. *)

val decode : encoded_state -> t option
(** [decode (encode s)] restores the same future sequence of draws.*)
