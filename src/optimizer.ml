type candidate_pool =
  | All_species
  | Only_species of Types.species_id list

type beam_width = BeamWidth of int

type score =
  | Score of float

type factor =
  | Offensive_coverage
  | Defensive_coverage
  | Shared_weaknesses
  | Speed
  | Role_diversity
  | Item_utility

type contribution = { factor : factor; points : score; explanation : string }

type assessment = { total : score; contributions : contribution list }

type recommendation = { team : Team.t; assessment : assessment }

type error =
  | Invalid_beam_width of beam_width
  | Unknown_candidate of Types.species_id
  | Too_few_distinct_candidates of { available : int }

let assess
    (_ : Catalog.t)
    ~candidate:(_ : Team.t)
    ~against:(_ : Team.t)
    : assessment =
  failwith "unimplemented"

let recommend
    (_ : Catalog.t)
    ~against:(_ : Team.t)
    ~pool:(_ : candidate_pool)
    ~beam_width:(_ : beam_width)
    : (recommendation list, error) result =
  failwith "unimplemented"
