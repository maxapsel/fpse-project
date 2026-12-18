(** Exact non-negative fractions.

    A value is always kept in lowest terms with a positive denominator, so two
    equal fractions have the same representation and can be compared with
    [equal] or [compare].

    Limit: the operations multiply numerators and denominators together, so they
    are exact only while those stay below [2{^30}] (about a billion). Larger
    values can overflow. The game only uses small fractions such as [1/2]. *)

type t

val make : num:int -> den:int -> t option
(** [make ~num ~den] is the fraction [num / den] in lowest terms, or [None] if
    the numerator [num] is negative or the denominator [den] is not positive. *)

val of_int : int -> t option
(** [of_int n] is [n / 1], or [None] if [n] is negative. *)

val zero : t
val one : t

val num : t -> int
(** The numerator in lowest terms. *)

val den : t -> int
(** The denominator in lowest terms, always positive. *)

val plus : t -> t -> t
(** The sum of two fractions. *)

val times : t -> t -> t
(** The product of two fractions. *)

val scale : int -> t -> int
(** [scale n fraction] is [n * fraction] rounded down, for a non-negative [n].
    [n] itself can be any size, even where [n * num] would overflow (for example
    [max_int]), as long as the fraction is within the limit above and the result
    fits in an [int]. *)

val compare : t -> t -> int
val equal : t -> t -> bool

val to_string : t -> string
(** For example ["1/2"], or ["3"] for a whole number. *)
