(** Save normalized, confirmed player references in a simple local TSV. We store
    decimal floats rather than rounded bytes so exact feature values survive a
    restart. The 50-per-label cap bounds lookup and file size. *)

let max_per_category = 50

(* Convert a player-entered username to a safe, deterministic local filename.
   Equal usernames (ignoring case and outer spaces) share one reference set;
   different usernames never need to edit the Google dataset. We deliberately
   disallow path separators and dots so a username cannot select another file. *)
let filename_for_user username =
  let user = String.lowercase_ascii (String.trim username) in
  let len = String.length user in
  let allowed = function
    | 'a' .. 'z' | '0' .. '9' | '_' | '-' -> true
    | _ -> false
  in
  if len = 0 then Error "Please enter a username"
  else if len > 24 then Error "Username must be 24 characters or fewer"
  else if not (String.for_all allowed user) then
    Error "Username can only use letters, numbers, underscore, and hyphen"
  else Ok ("data/player_drawings_" ^ user ^ ".tsv")

type save_info = { added : bool; total : int; category_count : int }

let validate_label label =
  let label = String.trim label in
  if label = "" then Error "The category label is blank"
  else if
    String.contains label '\t' || String.contains label '\n'
    || String.contains label '\r'
  then Error "A category label must not contain tabs or newlines"
  else Ok label

let validate_features features =
  if Array.length features <> 784 then
    Error
      (Printf.sprintf "Expected 784 features, got %d" (Array.length features))
  else if
    Array.exists
      (fun x -> (not (Float.is_finite x)) || x < 0. || x > 1.)
      features
  then Error "Features must be finite grayscale values in 0..1"
  else Ok ()

let parse_row line text =
  match String.split_on_char '\t' text with
  | [ label; pixels ] -> (
      match validate_label label with
      | Error message -> Error message
      | Ok label -> (
          let values = String.split_on_char ',' pixels in
          if List.length values <> 784 then Error "Expected 784 pixel values"
          else
            let rec floats acc = function
              | [] -> Ok (Array.of_list (List.rev acc))
              | value :: rest -> (
                  match float_of_string_opt value with
                  | Some x -> floats (x :: acc) rest
                  | None -> Error "Invalid floating-point pixel")
            in
            match floats [] values with
            | Error error -> Error error
            | Ok features -> (
                match validate_features features with
                | Error error -> Error error
                | Ok () ->
                    let sample : Knn.sample = { label; features } in
                    Ok sample)))
  | _ -> Error "Expected two tab-separated fields"

let load filename =
  if not (Sys.file_exists filename) then Ok []
  else
    try
      let input = open_in filename in
      Fun.protect
        ~finally:(fun () -> close_in_noerr input)
        (fun () ->
          let rec read line acc =
            match input_line input with
            | exception End_of_file -> Ok (List.rev acc)
            | row -> (
                match parse_row line row with
                | Ok sample -> read (line + 1) (sample :: acc)
                | Error why ->
                    Error (Printf.sprintf "%s:%d: %s" filename line why))
          in
          read 1 [])
    with Sys_error message -> Error message

let rec take n xs =
  if n <= 0 then []
  else match xs with [] -> [] | x :: rest -> x :: take (n - 1) rest

let ensure_directory filename =
  let directory = Filename.dirname filename in
  if not (Sys.file_exists directory) then Unix.mkdir directory 0o755;
  directory

let write_file filename samples =
  let tmp = ref None in
  let remove_tmp () =
    match !tmp with
    | None -> ()
    | Some path -> ( try Sys.remove path with Sys_error _ -> ())
  in
  try
    let directory = ensure_directory filename in
    let path = Filename.temp_file ~temp_dir:directory ".quicksketch_" ".tmp" in
    tmp := Some path;
    let output = open_out path in
    (try
       List.iter
         (fun (sample : Knn.sample) ->
           output_string output sample.label;
           output_char output '\t';
           Array.iteri
             (fun i value ->
               if i <> 0 then output_char output ',';
               Printf.fprintf output "%.17g" value)
             sample.features;
           output_char output '\n')
         samples;
       close_out output
     with exn ->
       close_out_noerr output;
       raise exn);
    Sys.rename path filename;
    tmp := None;
    Ok ()
  with
  | Sys_error message ->
      remove_tmp ();
      Error message
  | Unix.Unix_error (code, operation, item) ->
      remove_tmp ();
      Error
        (Printf.sprintf "%s (%s %s)" (Unix.error_message code) operation item)

let save ~filename ~label ~features =
  match validate_label label with
  | Error error -> Error error
  | Ok label -> (
      match validate_features features with
      | Error error -> Error error
      | Ok () -> (
          match load filename with
          | Error error -> Error error
          | Ok existing ->
              let is_same (sample : Knn.sample) =
                sample.label = label && sample.features = features
              in
              let already_saved = List.exists is_same existing in
              let samples =
                if already_saved then existing
                else
                  let current =
                    List.filter
                      (fun (s : Knn.sample) -> s.label = label)
                      existing
                  in
                  let others =
                    List.filter
                      (fun (s : Knn.sample) -> s.label <> label)
                      existing
                  in
                  let recent =
                    current |> List.rev
                    |> take (max_per_category - 1)
                    |> List.rev
                  in
                  let sample : Knn.sample =
                    { label; features = Array.copy features }
                  in
                  others @ recent @ [ sample ]
              in
              let total = List.length samples in
              let category_count =
                List.length
                  (List.filter
                     (fun (s : Knn.sample) -> s.label = label)
                     samples)
              in
              let info = { added = not already_saved; total; category_count } in
              if already_saved then Ok info
              else Result.map (fun () -> info) (write_file filename samples)))
