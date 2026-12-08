open Quicksketch

type runtime = {
  general : Knn.sample list;
  categories : string list;
  mutable personal : Knn.sample list;
  personal_file : string;
  score_file : string;
  highscore_file : string;
  username : string;
  mutable highscores : Highscores.entry list;
  random : Random.State.t;
  mutable personalization_enabled : bool;
}

type final_action = Replay | Settings | Close

let personal_weight = 2.0
let color_weight = 0.25

let game_words =
  [
    "cat";
    "tree";
    "house";
    "bicycle";
    "airplane";
    "dog";
    "fish";
    "flower";
    "apple";
    "clock";
    "chair";
    "star";
    "umbrella";
    "guitar";
    "car";
  ]

(** [choose_profile_files ()] asks for a username and returns its local drawing,
    score-history, and settings-specific high-score paths. *)
let rec choose_profile_files () =
  print_string "QuickSketch username (Enter for guest): ";
  flush stdout;
  let name =
    match read_line () with
    | exception End_of_file -> "guest"
    | name -> (
        match String.lowercase_ascii (String.trim name) with
        | "" -> "guest"
        | name -> name)
  in
  match
    ( Personalized_data.filename_for_user name,
      Score_store.filename_for_user name,
      Highscores.filename_for_user name )
  with
  | Ok personal_file, Ok score_file, Ok highscore_file ->
      Printf.printf "Using player profile: %s\n%!" name;
      (name, personal_file, score_file, highscore_file)
  | Error message, _, _ | _, Error message, _ | _, _, Error message ->
      Printf.printf "%s. Try again.\n%!" message;
      choose_profile_files ()

(** [load_personal filename] loads saved sketches, reporting a recoverable error
    and returning no personalized examples if the file is malformed. *)
let load_personal filename =
  match Personalized_data.load filename with
  | Ok saved ->
      Printf.printf "Loaded %d personal drawing references\n%!"
        (List.length saved);
      saved
  | Error message ->
      prerr_endline ("Warning: personal references disabled: " ^ message);
      []

(** [toggle_personalization runtime] changes whether the game uses and saves
    player-specific examples. *)
let toggle_personalization runtime =
  runtime.personalization_enabled <- not runtime.personalization_enabled

(** [personalization_status runtime] describes the active recognition mode. *)
let personalization_status runtime =
  if runtime.personalization_enabled then
    Printf.sprintf "ON (%d saved, %.0fx weight)"
      (List.length runtime.personal)
      personal_weight
  else "OFF (general k-NN)"

(** [load_highscores filename] loads a player's scores and reports malformed
    rows without preventing the player from starting a game. *)
let load_highscores filename =
  let entries, skipped = Highscores.load filename in
  if skipped > 0 then
    Printf.eprintf "Warning: skipped %d malformed high-score row%s.\n%!" skipped
      (if skipped = 1 then "" else "s");
  entries

(** [best_for runtime settings] is a display line for the best score at the
    selected settings. *)
let best_for runtime (settings : Settings.t) =
  match
    Highscores.best ~rounds:settings.rounds ~time_seconds:settings.time_seconds
      runtime.highscores
  with
  | None -> "No best yet"
  | Some entry -> Printf.sprintf "%d points" entry.score

(** [wait_for_settings runtime ~word_count settings] lets the player choose a
    round count and time limit before starting a game. *)
let rec wait_for_settings runtime ~word_count (settings : Settings.t) =
  Canvas.show_screen ~title:"Game settings"
    [
      (Printf.sprintf "Rounds: %d (R)" settings.rounds, true);
      (Printf.sprintf "Time per round: %ds (T)" settings.time_seconds, true);
      ( Printf.sprintf "Best for %s: %s"
          (Settings.describe settings)
          (best_for runtime settings),
        false );
      ( Printf.sprintf "Personalization: %s (P)" (personalization_status runtime),
        false );
      ("Enter start  Q quit", false);
    ];
  match Canvas.read_screen_key () with
  | '\r' | '\n' -> Some settings
  | '\027' | 'q' | 'Q' -> None
  | 'r' | 'R' ->
      wait_for_settings runtime ~word_count
        (Settings.next_rounds ~word_count settings)
  | 't' | 'T' ->
      wait_for_settings runtime ~word_count (Settings.next_time settings)
  | 'p' | 'P' ->
      toggle_personalization runtime;
      wait_for_settings runtime ~word_count settings
  | _ -> wait_for_settings runtime ~word_count settings

(** [wait_for_round runtime ~prompt] displays the prompt and lets the player
    start, quit, or toggle personalization before drawing. *)
let rec wait_for_round runtime ~prompt =
  Canvas.show_screen ~title:prompt
    [
      ( Printf.sprintf "Personalization: %s" (personalization_status runtime),
        true );
      ("Enter to start  P toggle  Q to quit", false);
    ];
  match Canvas.read_screen_key () with
  | '\r' | '\n' -> true
  | '\027' | 'q' | 'Q' -> false
  | 'p' | 'P' ->
      toggle_personalization runtime;
      wait_for_round runtime ~prompt
  | _ -> wait_for_round runtime ~prompt

(** [wait_for_result runtime ~message] displays the round result and lets the
    player set recognition mode for the next round. *)
let rec wait_for_result runtime ~emphasis ~message =
  let details =
    List.map (fun line -> (line, false)) (String.split_on_char '\n' message)
  in
  Canvas.show_screen ~title:"Round result" ~emphasis
    (details
    @ [
        ( Printf.sprintf "Personalization: %s" (personalization_status runtime),
          true );
        ("Enter for next round  P toggle  Q to quit", false);
      ]);
  match Canvas.read_screen_key () with
  | '\r' | '\n' -> true
  | '\027' | 'q' | 'Q' -> false
  | 'p' | 'P' ->
      toggle_personalization runtime;
      wait_for_result runtime ~emphasis ~message
  | _ -> wait_for_result runtime ~emphasis ~message

(** [guess runtime drawing] classifies [drawing] using the active recognition
    mode, falling back to the original classifier when no personal examples have
    been saved. *)
let top_guess runtime drawing =
  let shape_guesses =
    if runtime.personalization_enabled && runtime.personal <> [] then
      Classifier.guess_personalized ~k:3 ~personal_weight
        ~general:runtime.general ~personal:runtime.personal drawing
    else Classifier.guess ~k:3 ~training:runtime.general drawing
  in
  match
    Hybrid_color.rank ~color_weight ~labels:runtime.categories ~drawing
      ~stroke_colors:(Canvas.last_stroke_colors ())
      shape_guesses
  with
  | best :: _ -> [ best ]
  | [] -> []

let guess_label = function (label, _) :: _ -> label | [] -> "(none)"

(** [save_round runtime ~word ~outcome drawing] stores a completed drawing under
    its prompted label when personalization is enabled. *)
let save_round runtime ~word ~outcome drawing =
  if
    runtime.personalization_enabled
    && (not (Drawing.is_empty drawing))
    && outcome <> Game.Skipped
  then
    let features = Classifier.features drawing in
    match
      Personalized_data.save ~filename:runtime.personal_file ~label:word
        ~features
    with
    | Error message -> prerr_endline ("Could not save drawing: " ^ message)
    | Ok _ -> (
        match Personalized_data.load runtime.personal_file with
        | Error message ->
            prerr_endline ("Could not reload drawings: " ^ message)
        | Ok references -> runtime.personal <- references)

(** [wait_for_final runtime ~message] displays the final score and lets the
    player replay, adjust settings, or reset saved score history. *)
let wait_for_final runtime ~message =
  let display title lines =
    Canvas.show_screen ~title
      (List.map (fun line -> (line, false)) lines
      @ [ ("N replay  Enter settings  R reset scores  Q quit", true) ])
  in
  display "Game over" (String.split_on_char '\n' message);
  let rec wait () =
    match Canvas.read_screen_key () with
    | '\r' | '\n' -> Settings
    | '\027' | 'q' | 'Q' -> Close
    | 'n' | 'N' -> Replay
    | 'r' | 'R' ->
        let reset_results =
          [
            Score_store.reset runtime.score_file;
            Highscores.reset runtime.highscore_file;
          ]
        in
        let errors =
          List.filter_map
            (function Ok () -> None | Error message -> Some message)
            reset_results
        in
        runtime.highscores <- [];
        if errors = [] then
          display "Scores reset" [ "Saved game scores were cleared." ]
        else display "Could not reset all scores" errors;
        wait_after_reset ()
    | _ -> wait ()
  and wait_after_reset () =
    match Canvas.read_screen_key () with
    | '\r' | '\n' -> Settings
    | '\027' | 'q' | 'Q' -> Close
    | 'n' | 'N' -> Replay
    | _ -> wait_after_reset ()
  in
  wait ()

(** [finish_game runtime settings state] records and displays the final score,
    its comparison with this player's score history, and the best for
    [settings]. *)
let finish_game runtime (settings : Settings.t) (state : Game.state) =
  let outcomes =
    List.map (fun (round : Game.round_record) -> round.outcome) state.history
  in
  let accuracy = 100. *. Scoring.accuracy outcomes in
  let round_count = Game.rounds_played state in
  let correct_count = Game.correct_count state in
  let overall_score_lines =
    match
      Score_store.finish_game ~filename:runtime.score_file ~score:state.score
    with
    | Error error -> [ "Could not save overall score: " ^ error ]
    | Ok update ->
        let previous_score =
          Option.fold ~none:"none" ~some:string_of_int
            update.previous.last_score
        in
        let overall_best =
          Option.fold ~none:"none" ~some:string_of_int update.current.best_score
        in
        let status =
          if update.is_new_best then "New overall personal best!"
          else "Overall best unchanged."
        in
        [
          Printf.sprintf "Previous game: %s | Overall best: %s" previous_score
            overall_best;
          status;
        ]
  in
  let entry =
    Highscores.of_game ~player:runtime.username ~settings
      ~played_at:(Unix.gettimeofday ()) state
  in
  let is_new_best = Highscores.is_new_best entry runtime.highscores in
  let highscores = runtime.highscores @ [ entry ] in
  let setting_score_lines =
    match Highscores.save runtime.highscore_file highscores with
    | Ok () ->
        runtime.highscores <- highscores;
        let best = best_for runtime settings in
        let notice =
          if is_new_best then "New personal best for these settings!"
          else "Best for these settings unchanged."
        in
        [
          Printf.sprintf "Best (%s): %s" (Settings.describe settings) best;
          notice;
        ]
    | Error error -> [ "Could not save settings score: " ^ error ]
  in
  let message =
    String.concat "\n"
      ([
         Printf.sprintf "Score: %d | Accuracy: %.0f%% (%d/%d)" state.score
           accuracy correct_count round_count;
       ]
      @ overall_score_lines @ setting_score_lines)
  in
  print_endline (Game.summary state);
  wait_for_final runtime ~message

(** [play runtime settings ?drawing state] runs the game using [settings] and
    returns what the player chose at the final screen. *)
let rec play runtime settings ?(drawing = Drawing.empty) (state : Game.state) =
  match state.phase with
  | Menu -> play runtime settings (Game.update state Start)
  | Prompt word ->
      Canvas.render Drawing.empty;
      let prompt =
        Printf.sprintf "Round %d/%d  Draw: %s  Score: %d"
          (Game.rounds_played state + 1)
          state.config.rounds word state.score
      in
      if wait_for_round runtime ~prompt then
        play runtime settings (Game.update state Ready)
      else Close
  | Drawing { word; time_left } -> (
      let allow_skip = state.config.allow_skip in
      let skip_control = if allow_skip then "  S skip" else "" in
      let latest_guess = ref [] in
      let on_second sketch =
        latest_guess := top_guess runtime sketch;
        Scoring.rank_of ~target:word !latest_guess = Some 0
      in
      let prompt seconds =
        Printf.sprintf
          "Draw: %s | %.0fs left | Guess: %s\nC clear  U undo%s  Q quit" word
          seconds
          (guess_label !latest_guess)
          skip_control
      in
      let result, remaining =
        Canvas.get_live_drawing ~on_second ~prompt ~allow_skip
          ~time_limit:time_left
      in
      let state = Game.update state (Tick (time_left -. remaining)) in
      match result with
      | Canvas.Quit -> Close
      | Canvas.Skipped -> play runtime settings (Game.update state Skip)
      | Canvas.Timed_out sketch -> play runtime settings ~drawing:sketch state
      | Canvas.Completed sketch ->
          play runtime settings ~drawing:sketch
            (Game.update state (Guesses !latest_guess)))
  | Judging _ ->
      let guesses = top_guess runtime drawing in
      play runtime settings ~drawing (Game.update state (Guesses guesses))
  | Result { word; guesses; outcome; points; time_left } ->
      save_round runtime ~word ~outcome drawing;
      let emphasis =
        match outcome with
        | Game.Hit _ -> Canvas.Good
        | Game.Miss -> Canvas.Bad
        | Game.Skipped -> Canvas.Neutral
      in
      let message =
        Printf.sprintf "%s: %s | +%d pts | Score %d | %.1fs left\nGuess: %s"
          word
          (Game.outcome_to_string outcome)
          points state.score time_left (guess_label guesses)
      in
      if wait_for_result runtime ~emphasis ~message then
        play runtime settings (Game.update state Next)
      else Close
  | Final ->
      Canvas.render Drawing.empty;
      finish_game runtime settings state

(** [load_training ()] loads a prepared 15-category game dataset when present,
    or falls back to the included five-category demo dataset. *)
let load_training () =
  let dataset_path, words =
    if Sys.file_exists "data/quickdraw_game.tsv" then
      ("data/quickdraw_game.tsv", game_words)
    else ("data/quickdraw_demo.tsv", Config.default.words)
  in
  let fail message =
    prerr_endline message;
    prerr_endline
      "Run python3 scripts/prepare_quickdraw.py --game to prepare the \
       15-category data.";
    exit 1
  in
  match Quickdraw_data.load dataset_path with
  | Error message -> fail message
  | Ok { training; _ } -> (
      let has_training word =
        List.exists (fun (sample : Knn.sample) -> sample.label = word) training
      in
      match List.find_opt (fun word -> not (has_training word)) words with
      | Some word -> fail (Printf.sprintf "No training drawings for %s." word)
      | None -> (training, words))

(** [run_selected runtime base_config settings] starts a game with [settings]
    and handles replay or a return to the settings screen. *)
let rec run_selected runtime base_config (settings : Settings.t) =
  let config = Settings.to_config base_config settings in
  let words = Game.shuffle runtime.random config.words in
  let state = Game.init config ~words |> fun game -> Game.update game Start in
  match play runtime settings state with
  | Close -> ()
  | Replay -> run_selected runtime base_config settings
  | Settings -> run_with_settings runtime base_config settings

(** [run_with_settings runtime config settings] shows the settings screen and
    starts a game if the player confirms. *)
and run_with_settings runtime (config : Config.t) (settings : Settings.t) =
  match
    wait_for_settings runtime ~word_count:(List.length config.words) settings
  with
  | None -> ()
  | Some selected -> run_selected runtime config selected

let () =
  let username, personal_file, score_file, highscore_file =
    choose_profile_files ()
  in
  let general, words = load_training () in
  let config = { Config.default with words } in
  let runtime =
    {
      general;
      categories = words;
      personal = load_personal personal_file;
      personal_file;
      score_file;
      highscore_file;
      username;
      highscores = load_highscores highscore_file;
      random = Random.State.make_self_init ();
      personalization_enabled = true;
    }
  in
  Canvas.open_window ();
  Fun.protect ~finally:Canvas.close_window (fun () ->
      Graphics.set_window_title "QuickSketch - Color and Personal k-NN";
      try run_with_settings runtime config (Settings.default config)
      with Graphics.Graphic_failure _ -> ())
