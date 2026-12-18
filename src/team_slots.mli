(** Fixed-size collections of slots: a team's roster, its item bag and a
    Pokémon's move set all share one implementation, so no code outside this
    module spells out its slots one by one. *)

module type S = sig
  type slot
  (** A position in the collection. Slots are abstract, so code outside can only
      get one from [first], [all] or a range-checked [of_int]. *)

  type 'a t
  (** One value per slot. Updates return a new collection. *)

  val size : int
  (** The number of slots. *)

  val first : slot
  (** The first slot. *)

  val all : slot list
  (** Every slot, in order. *)

  val of_int : int -> slot option
  (** The slot numbered [n], counting from 1, or [None] if [n] is not between 1
      and [size]. *)

  val to_int : slot -> int
  (** The slot's number, counting from 1. *)

  val equal_slot : slot -> slot -> bool
  (** Whether two slots are the same. *)

  val init : (slot -> 'a) -> 'a t
  (** A collection with [f slot] in each slot, computed in slot order. *)

  val of_list : 'a list -> 'a t option
  (** A collection from exactly [size] values in slot order, or [None]. *)

  val to_list : 'a t -> 'a list
  (** The values in slot order. *)

  val get : 'a t -> slot:slot -> 'a
  (** The value in a slot. *)

  val set : 'a t -> slot:slot -> 'a -> 'a t
  (** A copy with one slot's value replaced. *)

  val map : ('a -> 'b) -> 'a t -> 'b t
  (** Apply a function to every value. *)

  val fold_left : ('b -> 'a -> 'b) -> 'b -> 'a t -> 'b
  (** Fold over the values in slot order. *)
end

(** Builds a collection of [Size.size] slots. Each application makes new
    abstract types, so slots of different collections cannot be mixed up.

    @raise Invalid_argument
      if [Size.size] is less than 1, since [first] must be a real slot. *)
module Make
    (Size : sig
      val size : int
    end)
    () : S

module Roster : S
(** The six Pokémon in a team. *)

module Bag : S
(** The six items in a team's bag. *)

module Moves : S
(** The four moves in a Pokémon's move set. *)
