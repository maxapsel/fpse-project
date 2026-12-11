type port = Port of int  (** A port number for the server to listen on. *)

val app : catalog:Catalog.t -> save_directory:Save.directory -> Dream.handler
(** Create a Dream handler for the application. *)

val run :
  catalog:Catalog.t -> save_directory:Save.directory -> port:port -> unit
(** Start the local application server on the requested port. *)
