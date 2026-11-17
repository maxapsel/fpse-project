type id
(** An application-generated save identifier. *)

type summary = {
  id : id;
  saved_at : string;
  round : int;
  difficulty : Types.difficulty;
}

val id_to_string : id -> string
(** Convert an identifier to a string. *)

val id_of_string : string -> (id, string) result
(** Validate an identifier. Arbitrary filesystem paths are rejected. *)

val list : directory:string -> (summary list, string) result Lwt.t
(** List saved games for the load-game interface. *)

val write : directory:string -> Game.t -> (id, string) result Lwt.t
(** Write a new save using a temporary file and atomic rename. A failed write
    must not damage an existing save. *)

val load : Catalog.t -> directory:string -> id -> (Game.t, string) result Lwt.t
(** Read and validate a saved game, including version compatibility. *)
