module type S = sig
  type slot
  type 'a t

  val size : int
  val first : slot
  val all : slot list
  val of_int : int -> slot option
  val to_int : slot -> int
  val equal_slot : slot -> slot -> bool
  val init : (slot -> 'a) -> 'a t
  val of_list : 'a list -> 'a t option
  val to_list : 'a t -> 'a list
  val get : 'a t -> slot:slot -> 'a
  val set : 'a t -> slot:slot -> 'a -> 'a t
  val map : ('a -> 'b) -> 'a t -> 'b t
  val fold_left : ('b -> 'a -> 'b) -> 'b -> 'a t -> 'b
end

module Make () : S = struct
  type slot = int
  type 'a t = 'a array

  let size = 6
  let first = 0
  let all = List.init size Fun.id
  let of_int n = if n >= 1 && n <= size then Some (n - 1) else None
  let to_int slot = slot + 1
  let equal_slot = Int.equal
  let init f = Array.init size f

  let of_list values =
    if List.compare_length_with values size = 0 then Some (Array.of_list values)
    else None

  let to_list = Array.to_list
  let get entries ~slot = entries.(slot)

  let set entries ~slot value =
    let updated = Array.copy entries in
    updated.(slot) <- value;
    updated

  let map = Array.map
  let fold_left = Array.fold_left
end

module Roster = Make ()
module Bag = Make ()
