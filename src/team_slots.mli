module type S = sig
  type slot
  type 'a t

  val size : int
  (** The number of slots in the team. *)

  val first : slot
  (** The first slot in the team. *)

  val all : slot list
  (** A list of all slots in the team. *)

  val of_int : int -> slot option
  (** Convert an integer to a slot, if it is a valid slot. *)

  val to_int : slot -> int
  (** Convert a slot to an integer. *)

  val equal_slot : slot -> slot -> bool
  (** Check if two slots are equal. *)

  val init : (slot -> 'a) -> 'a t
  (** Initialize a team with a function that maps each slot to a value. *)

  val of_list : 'a list -> 'a t option
  (** Initialize a team from a list of values. *)

  val to_list : 'a t -> 'a list
  (** Convert a team to a list of values. *)

  val get : 'a t -> slot:slot -> 'a
  (** Get the value at a specific slot. *)

  val set : 'a t -> slot:slot -> 'a -> 'a t
  (** Set the value at a specific slot. *)

  val map : ('a -> 'b) -> 'a t -> 'b t
  (** Map a function over all values in the team. *)

  val fold_left : ('b -> 'a -> 'b) -> 'b -> 'a t -> 'b
  (** Fold over all values in the team, from left to right. *)
end

module Roster : S
module Bag : S
