type t = { numerator : int; denominator : int }

let rec gcd a b = if b = 0 then a else gcd b (a mod b)

(* Callers guarantee numerator >= 0 and denominator > 0. *)
let reduce numerator denominator =
  let divisor = gcd numerator denominator in
  { numerator = numerator / divisor; denominator = denominator / divisor }

let make ~numerator ~denominator =
  if numerator < 0 || denominator <= 0 then None
  else Some (reduce numerator denominator)

let of_int n = make ~numerator:n ~denominator:1
let zero = { numerator = 0; denominator = 1 }
let one = { numerator = 1; denominator = 1 }
let numerator fraction = fraction.numerator
let denominator fraction = fraction.denominator

(* a/b + c/d over the least common denominator. *)
let plus left right =
  let common = gcd left.denominator right.denominator in
  let left_factor = right.denominator / common in
  let right_factor = left.denominator / common in
  reduce
    ((left.numerator * left_factor) + (right.numerator * right_factor))
    (left.denominator * left_factor)

(* Cancel across before multiplying so intermediate products stay small. Both
   divisors are positive because every denominator is. *)
let times left right =
  let cross_left = gcd left.numerator right.denominator in
  let cross_right = gcd right.numerator left.denominator in
  reduce
    (left.numerator / cross_left * (right.numerator / cross_right))
    (left.denominator / cross_right * (right.denominator / cross_left))

(* Write n = q * d + r. Then n * a / d = q * a + r * a / d, and r * a < d * a,
   so neither product overflows unless the answer itself does. *)
let scale n { numerator; denominator } =
  let quotient = n / denominator in
  let remainder = n mod denominator in
  (quotient * numerator) + (remainder * numerator / denominator)

let compare left right =
  Int.compare
    (left.numerator * right.denominator)
    (right.numerator * left.denominator)

let equal left right = left = right

let to_string { numerator; denominator } =
  if denominator = 1 then string_of_int numerator
  else Printf.sprintf "%d/%d" numerator denominator
