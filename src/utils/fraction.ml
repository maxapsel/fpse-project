type t = { num : int; den : int }

let rec gcd a b = if b = 0 then a else gcd b (a mod b)

(* Callers guarantee num >= 0 and den > 0. *)
let reduce num den =
  let divisor = gcd num den in
  { num = num / divisor; den = den / divisor }

let make ~num ~den = if num < 0 || den <= 0 then None else Some (reduce num den)
let of_int n = make ~num:n ~den:1
let zero = { num = 0; den = 1 }
let one = { num = 1; den = 1 }
let num fraction = fraction.num
let den fraction = fraction.den

(* a/b + c/d over the least common denominator. *)
let plus left right =
  let common = gcd left.den right.den in
  let left_factor = right.den / common in
  let right_factor = left.den / common in
  reduce
    ((left.num * left_factor) + (right.num * right_factor))
    (left.den * left_factor)

(* Cancel across before multiplying so intermediate products stay small. Both
   divisors are positive because every denominator is. *)
let times left right =
  let cross_left = gcd left.num right.den in
  let cross_right = gcd right.num left.den in
  reduce
    (left.num / cross_left * (right.num / cross_right))
    (left.den / cross_right * (right.den / cross_left))

(* Write n = q * d + r. Then n * a / d = q * a + r * a / d, and r * a < d * a,
   so neither product overflows unless the answer itself does. *)
let scale n { num; den } =
  let quotient = n / den in
  let remainder = n mod den in
  (quotient * num) + (remainder * num / den)

let compare left right =
  Int.compare (left.num * right.den) (right.num * left.den)

let equal left right = left = right

let to_string { num; den } =
  if den = 1 then string_of_int num else Printf.sprintf "%d/%d" num den
