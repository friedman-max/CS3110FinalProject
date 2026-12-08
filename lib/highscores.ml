type entry = {
  player : string;
  score : int;
  correct : int;
  rounds : int;
  time_seconds : int;
  played_at : float;
}

let filename_for_user username =
  match Personalized_data.filename_for_user username with
  | Error _ as error -> error
  | Ok _ ->
      let normalized = String.lowercase_ascii (String.trim username) in
      Ok ("data/player_highscores_" ^ normalized ^ ".tsv")

let of_game ~player ~settings ~played_at (game : Game.state) =
  if not (Game.is_over game) then
    invalid_arg "Highscores.of_game: game must be finished";
  {
    player;
    score = game.score;
    correct = Game.correct_count game;
    rounds = settings.Settings.rounds;
    time_seconds = settings.time_seconds;
    played_at;
  }

let best ~rounds ~time_seconds entries =
  List.fold_left
    (fun current entry ->
      if entry.rounds <> rounds || entry.time_seconds <> time_seconds then
        current
      else
        match current with
        | None -> Some entry
        | Some previous ->
            if
              entry.score > previous.score
              || entry.score = previous.score
                 && entry.played_at < previous.played_at
            then Some entry
            else current)
    None entries

let is_new_best entry entries =
  match best ~rounds:entry.rounds ~time_seconds:entry.time_seconds entries with
  | None -> true
  | Some previous -> entry.score > previous.score

let clean_player player =
  String.to_seq player
  |> Seq.filter (fun character ->
      character <> '\t' && character <> '\n' && character <> '\r')
  |> String.of_seq

let to_line entry =
  Printf.sprintf "%s\t%d\t%d\t%d\t%d\t%.17g"
    (clean_player entry.player)
    entry.score entry.correct entry.rounds entry.time_seconds entry.played_at

let nonnegative_int text =
  match int_of_string_opt text with
  | Some value when value >= 0 -> Some value
  | _ -> None

let of_line line =
  let line =
    if String.ends_with ~suffix:"\r" line then
      String.sub line 0 (String.length line - 1)
    else line
  in
  match String.split_on_char '\t' line with
  | [ player; score_text; correct_text; rounds_text; time_text; played_text ]
    -> (
      match
        ( nonnegative_int score_text,
          nonnegative_int correct_text,
          nonnegative_int rounds_text,
          nonnegative_int time_text,
          float_of_string_opt played_text )
      with
      | Some score, Some correct, Some rounds, Some time_seconds, Some played_at
        when rounds > 0 && correct <= rounds && Float.is_finite played_at
             && played_at >= 0. ->
          Some { player; score; correct; rounds; time_seconds; played_at }
      | _ -> None)
  | _ -> None

let parse contents =
  let lines = String.split_on_char '\n' contents in
  List.fold_left
    (fun (entries, skipped) line ->
      let trimmed = String.trim line in
      if trimmed = "" || String.starts_with ~prefix:"#" trimmed then
        (entries, skipped)
      else
        match of_line line with
        | Some entry -> (entry :: entries, skipped)
        | None -> (entries, skipped + 1))
    ([], 0) lines
  |> fun (entries, skipped) -> (List.rev entries, skipped)

let serialize entries =
  "# quicksketch scores v1\n"
  ^ String.concat "\n" (List.map to_line entries)
  ^ if entries = [] then "" else "\n"

let load filename =
  try
    let input = open_in_bin filename in
    Fun.protect
      ~finally:(fun () -> close_in_noerr input)
      (fun () -> parse (really_input_string input (in_channel_length input)))
  with Sys_error _ | Unix.Unix_error _ -> ([], 0)

(** [ensure_directory directory] creates [directory] and any missing parents. It
    raises [Failure] if an existing path is not a directory. *)
let rec ensure_directory directory =
  if Sys.file_exists directory then (
    if not (Sys.is_directory directory) then
      failwith (directory ^ " is not a directory"))
  else
    let parent = Filename.dirname directory in
    if parent <> directory then ensure_directory parent;
    try Unix.mkdir directory 0o755
    with Unix.Unix_error (Unix.EEXIST, _, _) ->
      if not (Sys.is_directory directory) then
        failwith (directory ^ " is not a directory")

let save filename entries =
  let directory = Filename.dirname filename in
  let temporary = ref None in
  try
    ensure_directory directory;
    let temp =
      Filename.temp_file ~temp_dir:directory ".quicksketch_scores_" ".tmp"
    in
    temporary := Some temp;
    let output = open_out_bin temp in
    Fun.protect
      ~finally:(fun () -> close_out_noerr output)
      (fun () -> output_string output (serialize entries));
    Unix.rename temp filename;
    temporary := None;
    Ok ()
  with
  | Sys_error message ->
      Option.iter
        (fun path -> try Sys.remove path with Sys_error _ -> ())
        !temporary;
      Error message
  | Unix.Unix_error (error, operation, path) ->
      Option.iter
        (fun path -> try Sys.remove path with Sys_error _ -> ())
        !temporary;
      Error
        (Printf.sprintf "%s: %s (%s)" operation path (Unix.error_message error))
  | Failure message ->
      Option.iter
        (fun path -> try Sys.remove path with Sys_error _ -> ())
        !temporary;
      Error message

let reset filename =
  try
    if Sys.file_exists filename then Sys.remove filename;
    Ok ()
  with Sys_error message -> Error message
