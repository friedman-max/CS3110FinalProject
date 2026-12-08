(** Local persistence for a player's last and best completed-game scores. *)

type record = {
  games_played : int;
  last_score : int option;
  best_score : int option;
}

type update = { previous : record; current : record; is_new_best : bool }

let empty = { games_played = 0; last_score = None; best_score = None }

(** [filename_for_user name] is the local score-history path for a valid
    QuickSketch username. *)
let filename_for_user name =
  match Personalized_data.filename_for_user name with
  | Error _ as error -> error
  | Ok _ ->
      let normalized = String.lowercase_ascii (String.trim name) in
      Ok ("data/player_scores_" ^ normalized ^ ".tsv")

(** [parse_score text] reads a nonnegative score or the marker for no score. *)
let parse_score text =
  if text = "-" then Ok None
  else
    match int_of_string_opt text with
    | Some score when score >= 0 -> Ok (Some score)
    | _ -> Error "score must be a nonnegative integer or '-'"

(** [parse_record line] reads one validated score-history row. *)
let parse_record line =
  match String.split_on_char '\t' line with
  | [ games_text; last_text; best_text ] -> (
      match
        ( int_of_string_opt games_text,
          parse_score last_text,
          parse_score best_text )
      with
      | Some games_played, Ok last_score, Ok best_score when games_played >= 0
        -> (
          match (games_played, last_score, best_score) with
          | 0, None, None -> Ok empty
          | count, Some last, Some best when count > 0 && best >= last ->
              Ok { games_played; last_score; best_score }
          | _ -> Error "inconsistent game count, last score, or best score")
      | _ -> Error "malformed score-history values")
  | _ -> Error "expected one tab-separated score-history row"

(** [load filename] reads a score history, treating a missing file as new. *)
let load filename =
  if not (Sys.file_exists filename) then Ok empty
  else
    try
      let input = open_in filename in
      Fun.protect
        ~finally:(fun () -> close_in_noerr input)
        (fun () ->
          match input_line input with
          | exception End_of_file -> Error "score-history file is empty"
          | line -> (
              match input_line input with
              | _ -> Error "score-history file must contain exactly one row"
              | exception End_of_file -> parse_record line))
    with Sys_error message -> Error message

(** [write filename record] atomically replaces the score history. *)
let write filename record =
  let directory = Filename.dirname filename in
  try
    if not (Sys.file_exists directory) then Unix.mkdir directory 0o755;
    let temporary =
      Filename.temp_file ~temp_dir:directory ".quicksketch_score_" ".tmp"
    in
    let output = open_out temporary in
    try
      let score_text = function
        | None -> "-"
        | Some score -> string_of_int score
      in
      Printf.fprintf output "%d\t%s\t%s\n" record.games_played
        (score_text record.last_score)
        (score_text record.best_score);
      close_out output;
      Unix.rename temporary filename;
      Ok ()
    with exn ->
      close_out_noerr output;
      (try Sys.remove temporary with Sys_error _ -> ());
      Error (Printexc.to_string exn)
  with
  | Sys_error message -> Error message
  | Unix.Unix_error (error, operation, path) ->
      Error
        (Printf.sprintf "%s: %s (%s)" operation path (Unix.error_message error))

(** [finish_game ~filename ~score] records a completed game and reports whether
    it set a new personal best. *)
let finish_game ~filename ~score =
  if score < 0 then Error "score must be nonnegative"
  else
    match load filename with
    | Error _ as error -> error
    | Ok previous -> (
        let is_new_best =
          match previous.best_score with
          | None -> true
          | Some best -> score > best
        in
        let best_score =
          match previous.best_score with
          | None -> Some score
          | Some best -> Some (max best score)
        in
        let current =
          {
            games_played = previous.games_played + 1;
            last_score = Some score;
            best_score;
          }
        in
        match write filename current with
        | Error _ as error -> error
        | Ok () -> Ok { previous; current; is_new_best })

(** [reset filename] removes a score history if it exists. *)
let reset filename =
  try
    if Sys.file_exists filename then Sys.remove filename;
    Ok ()
  with Sys_error message -> Error message
