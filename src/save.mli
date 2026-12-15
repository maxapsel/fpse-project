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
  | Decode_save
  | Write_save  (** The different I/O operations that can fail. *)

type io_error = { operation : io_operation; message : string }
(** An error that occurred during an I/O operation. *)

type session = { game : Game.t; opponent_name : string; saved_at_ms : int }
(** The battle and its web metadata. *)

val write_latest :
  directory:directory ->
  opponent_name:string ->
  Game.t ->
  (session, io_error) result Lwt.t
(** Atomically replace [latest.json] and return the exact session written. *)

val read_latest :
  Catalog.t -> directory:directory -> (session option, io_error) result Lwt.t
(** Read and validate [latest.json]. A missing file gives [Ok None], and a
    malformed or incompatible save gives a [Decode_save] error. *)

val id_to_string : save_id -> string
(** Convert a save ID to a string. *)

val id_of_string : string -> save_id option
(** The only valid ID is ["latest"]. *)

val write : directory:directory -> Game.t -> (save_id, io_error) result Lwt.t
(** Write the single save with the default opponent name ["Opponent"]. *)

val load :
  Catalog.t ->
  directory:directory ->
  save_id ->
  (Game.t option, io_error) result Lwt.t
(** Return [Ok None] for an unknown ID or absent save. *)

val list :
  Catalog.t -> directory:directory -> (summary list, io_error) result Lwt.t
(** Return zero or one summary, with an ISO 8601 UTC timestamp. *)
