type candidate_pool = All_species | Only_species of Types.species_id list
type beam_width = BeamWidth of int
type score = Score of float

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

let members team = Team.Roster.to_list (Team.selection team).roster
let count p xs = List.length (List.filter p xs)

let lookup catalog id =
  let pokemon = Option.get (Catalog.species catalog id) in
  let { Types.move1; move2; move3; move4 } = pokemon.moves in
  let moves =
    List.map
      (fun id -> Option.get (Catalog.move catalog id))
      [ move1; move2; move3; move4 ]
  in
  (pokemon, moves)

let threats moves =
  let open Catalog in
  let attacks =
    moves
    |> List.filter_map (fun m ->
        match m.kind with Damaging _ -> Some m.element | Status_move -> None)
    |> List.sort_uniq compare
  in
  let ailments =
    List.concat_map (fun m -> m.effects) moves
    |> List.filter_map (function
      | Inflict { target = Foe; ailment; chance } when chance > 0. ->
          Some ailment
      | _ -> None)
    |> List.sort_uniq compare
  in
  (attacks, ailments)

let utility ailments bag (item : Catalog.item) =
  let value =
    match item.item_effect with
    | Cure ailment -> if List.mem ailment ailments then 1. else 0.
    | Revive { fraction_of_max_hp } ->
        1.
        +. float_of_int (Battle.hp_fraction (HP 100) fraction_of_max_hp)
           /. 100.
    | Restore_hp (HP n) -> min 1. (float_of_int n /. 50.)
    | Restore_pp (PP n) -> min 0.5 (float_of_int n /. 20.)
  in
  value /. float_of_int (1 + count (( = ) item.item_id) bag)

let choose_bag catalog ailments =
  let items = Catalog.all_items catalog in
  let rec fill bag =
    if List.length bag = Team.Bag.size then bag
    else
      let value = utility ailments bag in
      let better a b = if value a >= value b then a else b in
      let best = List.fold_left better (List.hd items) items in
      fill (best.item_id :: bag)
  in
  Option.get (Team.Bag.of_list (fill []))

let hit (attacker, moves) (defender, _) =
  let open Catalog in
  let (Types.HP hp) = defender.stats.hp in
  let damage m =
    match m.kind with
    | Status_move -> 0.
    | Damaging { damage_class; power = MovePower power } ->
        let amount =
          Battle.damage attacker defender ~damage_class ~power
            ~element:(Some m.element)
        in
        let accuracy =
          match m.accuracy with
          | Always_hits -> 1.
          | Hit_chance { probability } -> probability
        in
        accuracy *. min 1. (amount /. float_of_int hp)
  in
  List.fold_left (fun best m -> max best (damage m)) 0. moves

let build_matchups foes candidates =
  List.map
    (fun foe ->
      List.map
        (fun (id, ally) -> (id, (hit ally foe, 1. -. hit foe ally)))
        candidates)
    foes

let explain factor points format =
  Printf.ksprintf
    (fun explanation -> { factor; points = Score points; explanation })
    format

let score_coverage matchups roster =
  let coverage select =
    let best row =
      List.fold_left
        (fun best id -> max best (select (List.assoc id row)))
        0. roster
    in
    List.fold_left (fun total row -> total +. best row) 0. matchups
  in
  let offense = coverage fst and defense = coverage snd in
  let foe_count = float_of_int (List.length matchups) in
  ( explain Offensive_coverage (10. *. offense)
      "Best attacks remove %.0f%% HP on average"
      (100. *. offense /. foe_count),
    explain Defensive_coverage (10. *. defense)
      "Best defenders retain %.0f%% HP on average"
      (100. *. defense /. foe_count) )

let score_weaknesses attacks allies =
  let shared attacking =
    let weak (ally, _) =
      let (Catalog.TypeMultiplier factor) =
        Catalog.effectiveness ~attacking ~defending:ally.Catalog.typing
      in
      factor > 1.
    in
    max 0 (count weak allies - 1)
  in
  let weaknesses = List.fold_left (fun n typ -> n + shared typ) 0 attacks in
  explain Shared_weaknesses
    (-.float_of_int weaknesses)
    "%d repeated weaknesses to opposing attack types" weaknesses

let score_speed foes allies =
  let faster (ally, _) =
    count
      (fun (foe, _) -> ally.Catalog.stats.speed > foe.Catalog.stats.speed)
      foes
  in
  let wins = List.fold_left (fun n ally -> n + faster ally) 0 allies in
  let foe_count = List.length foes in
  explain Speed
    (float_of_int wins /. float_of_int foe_count)
    "Faster in %d of %d matchups" wins
    (foe_count * List.length allies)

let score_roles allies =
  let open Catalog in
  let role (ally, moves) =
    let (Types.Attack attack) = ally.stats.attack
    and (Types.SpAttack special) = ally.stats.sp_attack in
    let (Types.Defense defense) = ally.stats.defense
    and (Types.SpDefense resistance) = ally.stats.sp_defense in
    if List.exists (fun m -> m.kind = Status_move) moves then `Support
    else if max defense resistance > max attack special then `Defender
    else if attack > special then `Physical
    else `Special
  in
  let roles = List.length (List.sort_uniq compare (List.map role allies)) in
  explain Role_diversity
    (2. *. float_of_int roles)
    "%d of 4 combat roles covered" roles

let score_bag catalog ailments bag =
  let items = Team.Bag.to_list bag in
  let item id = Option.get (Catalog.item catalog id) in
  let rec item_score seen = function
    | [] -> 0.
    | id :: rest ->
        utility ailments seen (item id) +. item_score (id :: seen) rest
  in
  let covered ailment =
    List.exists (fun id -> (item id).item_effect = Catalog.Cure ailment) items
  in
  explain Item_utility (item_score [] items)
    "Recovery and cures for %d of %d opposing ailments" (count covered ailments)
    (List.length ailments)

let prepare catalog ~against candidates =
  let foes = List.map (lookup catalog) (members against) in
  let attacks, ailments = threats (List.concat_map snd foes) in
  let bag = choose_bag catalog ailments in
  let candidates = List.map (fun id -> (id, lookup catalog id)) candidates in
  let matchups = build_matchups foes candidates in
  let assess roster bag =
    let allies = List.map (fun id -> List.assoc id candidates) roster in
    let offense, defense = score_coverage matchups roster in
    let contributions =
      [
        offense;
        defense;
        score_weaknesses attacks allies;
        score_speed foes allies;
        score_roles allies;
        score_bag catalog ailments bag;
      ]
    in
    let sum total { points = Score n; _ } = total +. n in
    { total = Score (List.fold_left sum 0. contributions); contributions }
  in
  (assess, bag, matchups)

let assess catalog ~candidate ~against =
  let roster = members candidate in
  let assess, _, _ = prepare catalog ~against roster in
  assess roster (Team.selection candidate).bag

let take n xs = List.of_seq (Seq.take n (List.to_seq xs))
let recommendation_count = 3

(* Each recommended team after the first must differ from every team above it
   by at least [min_changes] members, so the alternatives are real choices and
   not the best team with one swap. [ranked] is best first. When the pool is
   too small for that, the best remaining teams fill the list. *)
let min_changes = 2

let distinct_teams ranked =
  let differs a b =
    Team.Roster.size - count (fun id -> List.mem id b) a >= min_changes
  in
  let picked =
    List.fold_left
      (fun picked roster ->
        if
          List.length picked < recommendation_count
          && List.for_all (differs roster) picked
        then picked @ [ roster ]
        else picked)
      [] ranked
  in
  let rest = List.filter (fun roster -> not (List.mem roster picked)) ranked in
  take recommendation_count (picked @ rest)

(* Slot 01 starts the battle, so the member with the best matchup against the
   opponent's lead (the share of its HP it can remove plus the share of its own
   HP it keeps) goes first. Ties go to the lower Pokédex number, and the rest
   stay in Pokédex order. [matchups] has a row per opponent, lead first. *)
let with_lead matchups roster =
  match (matchups, roster) with
  | [], _ | _, [] -> roster
  | lead_row :: _, first :: _ ->
      let value id =
        let offense, defense = List.assoc id lead_row in
        offense +. defense
      in
      let lead =
        List.fold_left
          (fun best id -> if value id > value best then id else best)
          first roster
      in
      lead :: List.filter (fun id -> id <> lead) roster

let recommend catalog ~against ~pool ~beam_width:(BeamWidth width as beam_width)
    =
  if width <= 0 then Error (Invalid_beam_width beam_width)
  else
    let ids =
      match pool with
      | All_species ->
          List.map (fun s -> s.Catalog.species_id) (Catalog.all_species catalog)
      | Only_species ids -> ids
    in
    match
      List.find_opt (fun id -> Option.is_none (Catalog.species catalog id)) ids
    with
    | Some id -> Error (Unknown_candidate id)
    | None ->
        let ids = List.sort_uniq compare ids in
        let available = List.length ids in
        if available < Team.Roster.size then
          Error (Too_few_distinct_candidates { available })
        else
          let assess, bag, matchups = prepare catalog ~against ids in
          let expand roster =
            List.filter_map
              (fun id ->
                if List.mem id roster then None
                else Some (List.sort compare (id :: roster)))
              ids
          in
          (* Each step keeps the [width] best partial teams. The last step
             keeps every full team, so the alternatives can be chosen from all
             of them. *)
          let rec search n beam =
            let ranked =
              List.concat_map expand beam
              |> List.sort_uniq compare
              |> List.map (fun roster -> (roster, (assess roster bag).total))
              |> List.stable_sort (fun (_, a) (_, b) -> compare b a)
              |> List.map fst
            in
            if n + 1 = Team.Roster.size then distinct_teams ranked
            else search (n + 1) (take width ranked)
          in
          let result ids =
            let roster =
              Option.get (Team.Roster.of_list (with_lead matchups ids))
            in
            let team = Result.get_ok (Team.create catalog { roster; bag }) in
            { team; assessment = assess ids bag }
          in
          Ok (List.map result (search 0 [ [] ]))
