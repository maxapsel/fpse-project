(** Randomness as a state monad.

    A value of type ['a t] is a computation that draws random numbers and
    produces an ['a]. Computations are combined with [bind] (or [let*]), which
    passes the random state from one draw to the next, so no caller handles the
    state by hand or can reuse an old one by mistake. Only [run] supplies a
    state, at the top of the program.

    Running the same computation from the same state always gives the same
    result: a draw never changes the state it was given. *)

type state
(** The random state: where the sequence of draws currently is. *)

type seed = Seed of int  (** A seed for the random number generator. *)

type encoded_state =
  | EncodedRngState of string
      (** An encoded representation of the random number generator state. *)

type 'a t
(** A computation that uses randomness to produce an ['a]. *)

val of_seed : seed -> state
(** The starting state for a seed. Equal seeds give equal sequences of draws. *)

val run : 'a t -> state -> 'a * state
(** Run a computation from a state, returning its result and the state after its
    last draw. *)

val return : 'a -> 'a t
(** A computation that draws nothing and produces the given value. *)

val bind : 'a t -> ('a -> 'b t) -> 'b t
(** [bind m f] runs [m], then runs [f] on its result from the state [m] left. *)

val map : 'a t -> ('a -> 'b) -> 'b t
(** [map m f] runs [m] and applies [f] to its result. *)

module Syntax : sig
  val ( let* ) : 'a t -> ('a -> 'b t) -> 'b t
  val ( let+ ) : 'a t -> ('a -> 'b) -> 'b t
end

val sample : 'a Types.weighted_outcome list -> 'a option t
(** Draw one outcome with probability proportional to its weight. Weights need
    not sum to 1, and zero weights are never drawn. Produces [None], without
    drawing, if there are no outcomes, a weight is negative or not finite, or
    all weights are zero. *)

val encode : state -> encoded_state
(** Encode the current state of the random number generator. *)

val decode : encoded_state -> state option
(** [decode (encode s)] restores the same future sequence of draws.*)
