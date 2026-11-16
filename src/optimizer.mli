type contribution = { label : string; value : float; explanation : string }
type assessment = { total : float; contributions : contribution list }
type recommendation = { team : Team.t; assessment : assessment }

val assess : Catalog.t -> against:Team.t -> Team.t -> assessment
(** Score a complete team and bag against a fixed opposing team. Contributions
    explain the components of the total score. *)

val recommend :
  Catalog.t ->
  against:Team.t ->
  pool:Types.species_id list ->
  beam_width:int ->
  limit:int ->
  (recommendation list, string list) result
(** Search for strong teams drawn only from [pool]. Deduplicate candidate IDs
    and reject unknown IDs or fewer than six distinct candidates.

    Use bounded beam search for six-species rosters and marginal-benefit item
    selection for six-item bags.

    Return up to [limit] distinct rosters, ordered by score. [limit] must be
    between one and three; [beam_width] is positive. These are the best
    recommendations found by the heuristic, not a claim of globally optimal
    teams. *)
