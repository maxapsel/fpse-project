type candidate_pool =
  | All_species
  | Only_species of Types.species_id list
      (** A pool of candidate species to consider for team building. *)

type beam_width = BeamWidth of int  (** The width of the beam search. *)

type factor =
  | Offensive_coverage
  | Defensive_coverage
  | Shared_weaknesses
  | Speed
  | Role_diversity
  | Item_utility
      (** The factors that contribute to the score of a team or individual
          contribution. *)

type contribution = { factor : factor; points : float; explanation : string }
(** What one factor adds to a team's score: [points] is negative for a penalty,
    and [explanation] says why in words. *)

type assessment = { total : float; contributions : contribution list }
(** A team's score: [total] is the sum of its contributions' points, and a
    higher total is a better team. *)

type recommendation = { team : Team.t; assessment : assessment }
(** A recommended team and its score. *)

type error =
  | Invalid_beam_width of beam_width
  | Unknown_candidate of Types.species_id
  | Too_few_distinct_candidates of { available : int }
      (** The possible errors that can occur during the optimization process. *)

val assess : Catalog.t -> candidate:Team.t -> against:Team.t -> assessment
(** Assess the quality of a team against a reference team. *)

val recommend :
  Catalog.t ->
  against:Team.t ->
  pool:candidate_pool ->
  beam_width:beam_width ->
  (recommendation list, error) result
(** Up to three teams of six distinct species from [pool], best first, each with
    an item bag and its score breakdown. Alternatives differ by at least two
    members when the pool allows. Errors on a nonpositive beam width, an unknown
    species or fewer than six candidates. *)
