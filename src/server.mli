val app : catalog:Catalog.t -> save_directory:string -> Dream.handler
(** Serve frontend assets and endpoints for:
    - catalog searches and trainer lists
    - setup creation and team selection
    - optimization and recommendation selection
    - game creation, views, actions, and replacements
    - save listing, saving, and loading

    Decode and validate requests before calling domain modules. Encode views and
    structured errors as JSON. Serialize updates per game and reject stale
    revisions. *)

val run : catalog:Catalog.t -> save_directory:string -> port:int -> unit
(** Start the local application server on the requested port. *)
