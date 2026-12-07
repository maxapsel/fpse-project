type port = Port of int

let app
    ~catalog:(_ : Catalog.t)
    ~save_directory:(_ : Save.directory)
    : Dream.handler =
  failwith "unimplemented"

let run
    ~catalog:(_ : Catalog.t)
    ~save_directory:(_ : Save.directory)
    ~port:(_ : port)
    : unit =
  failwith "unimplemented"
