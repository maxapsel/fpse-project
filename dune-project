(lang dune 3.24)

(generate_opam_files true)

(name pokelab)

(authors "Kadin Khalloufi" "Max Apsel")

(maintainers
 "Kadin Khalloufi <kkhallo1@jh.edu>"
 "Max Apsel <mapsel1@jh.edu>")

(source
 (github maxapsel/fpse-project))

(package
 (name pokelab)
 (allow_empty)
 (synopsis "A Pokémon-style battle simulator with expectimax AI opponents")
 (description
  "Pokélab is a turn-based battle simulator with Easy, Medium and Hard AI opponents built on a reusable depth-limited expectimax library, a team optimizer that recommends rosters against an opponent, saved games, and a browser UI served by Dream.")
 (depends
  (ocaml
   (>= 5.5.0))
  (dune
   (>= 3.24))
  (yojson
   (>= 3.0.0))
  (dream
   (>= 1.0.0~alpha8))
  lwt
  (ounit2
   (and
    (>= 2.2.7)
    :with-test))
  (qcheck-core
   (and
    (>= 0.91)
    :with-test))
  (qcheck-ounit
   (and
    (>= 0.91)
    :with-test))
  (bisect_ppx_ng :with-test)))
