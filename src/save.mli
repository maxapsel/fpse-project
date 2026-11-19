type directory =
  | SaveDirectory of string  (** A directory for storing save files. *)

type save_id =
  | SaveID of string  (** An application-generated save identifier. *)

type timestamp = UtcTimestamp of string  (** A timestamp in UTC. *)

type summary = {
  id : save_id;
  saved_at : timestamp;
  round : Types.round_number;
  difficulty : Types.difficulty;
}
(** A summary of a saved game. *)

type io_operation =
  | Read_directory
  | Read_save
  | Write_save  (** The different I/O operations that can fail. *)

type io_error = { operation : io_operation; message : string }
(** An error that occurred during an I/O operation. *)

val id_to_string : save_id -> string
(** Convert a save ID to a string. *)

val id_of_string : string -> save_id option
(** Convert a string to a save ID, returning [None] if the string is not a valid
    save ID. *)

val write : directory:directory -> Game.t -> (save_id, io_error) result Lwt.t
(** Write a game to a save file. *)

val load :
  Catalog.t ->
  directory:directory ->
  save_id ->
  (Game.t option, io_error) result Lwt.t
(** Load a game from a save file. *)

val list :
  Catalog.t -> directory:directory -> (summary list, io_error) result Lwt.t
(** List all saved games in a directory. *)
