type directory =
  | SaveDirectory of string

type save_id =
  | SaveID of string

type timestamp = UtcTimestamp of string

type summary = {
  id : save_id;
  saved_at : timestamp;
  round : Types.round_number;
  difficulty : Types.difficulty;
}

type io_operation =
  | Read_directory
  | Read_save
  | Write_save

type io_error = { operation : io_operation; message : string }

let id_to_string (_ : save_id) : string =
  failwith "unimplemented"

let id_of_string (_ : string) : save_id option =
  failwith "unimplemented"

let write
    ~directory:(_ : directory)
    (_ : Game.t)
    : (save_id, io_error) result Lwt.t =
  failwith "unimplemented"

let load
    (_ : Catalog.t)
    ~directory:(_ : directory)
    (_ : save_id)
    : (Game.t option, io_error) result Lwt.t =
  failwith "unimplemented"

let list
    (_ : Catalog.t)
    ~directory:(_ : directory)
    : (summary list, io_error) result Lwt.t =
  failwith "unimplemented"
