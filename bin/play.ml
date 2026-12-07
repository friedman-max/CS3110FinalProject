open Quicksketch

(* Personalization lives in the graphics driver, not the pure [Game] state
   machine. The Google examples and baseline [Knn] implementation stay intact. *)
type runtime = {
  general : Knn.sample list;
  mutable personal : Knn.sample list;
  personal_file : string;
}

let personal_weight = 2.0

(* Ask in the terminal before opening Graphics. The username only chooses a
   local reference file; it is not an authenticated account. *)
(* Extra prompts for gameplay only. Keep Config.default unchanged
   to preserve existing game behavior and unit tests. *)
let game_words =
  [
    "cat"; "tree"; "house"; "bicycle"; "airplane";
    "dog"; "fish"; "flower"; "apple"; "clock";
    "chair"; "star"; "umbrella"; "guitar"; "car";
  ]

let rec choose_personal_file () =
  print_string "QuickSketch username: ";
  flush stdout;
  match read_line () with
  | exception End_of_file ->
      prerr_endline "A username is required to play";
      exit 1
  | name -> (
      match Personalized_data.filename_for_user name with
      | Ok filename ->
          Printf.printf "Using player profile: %s\n%!"
            (String.lowercase_ascii (String.trim name));
          filename
      | Error message ->
          Printf.printf "%s. Try again.\n%!" message;
          choose_personal_file ())

let rec wait_for_enter () =
  match Graphics.read_key () with
  | '\r' | '\n' -> true
  | '\027' | 'q' | 'Q' -> false
  | _ -> wait_for_enter ()

(* Personalization is always enabled when saved examples exist. The prompt
   shows how many confirmed references are currently loaded. *)
let rec wait_for_round context ~prompt =
  Canvas.show_text
    (Printf.sprintf
       "%s\nPersonal references: %d  (weight %.0fx)\nEnter start  Q quit" prompt
       (List.length context.personal)
       personal_weight);
  match Graphics.read_key () with
  | '\r' | '\n' -> true
  | '\027' | 'q' | 'Q' -> false
  | _ -> wait_for_round context ~prompt

let guess_shape context drawing =
  if context.personal <> [] then
    Classifier.guess_personalized ~k:3 ~personal_weight ~general:context.general
      ~personal:context.personal drawing
  else Classifier.guess ~k:3 ~training:context.general drawing

(* Shape recognition is unchanged: only blend optional colored ink afterward.
   Keeping this call here avoids changing Game, Scoring, or k-NN itself. *)
let guess context drawing =
  Hybrid_color.rank ~color_weight:0.25 ~labels:game_words ~drawing
    ~stroke_colors:(Canvas.last_stroke_colors ())
    (guess_shape context drawing)

let rec play context ?(drawing = Drawing.empty) (state : Game.state) =
  match state.phase with
  | Menu -> play context (Game.update state Start)
  | Prompt word ->
      Canvas.render Drawing.empty;
      let prompt =
        Printf.sprintf "Round %d/%d  Draw: %s  Score: %d"
          (Game.rounds_played state + 1)
          state.config.rounds word state.score
      in
      if wait_for_round context ~prompt then
        play context (Game.update state Ready)
  | Drawing { word; time_left } -> (
      let allow_skip = state.config.allow_skip in
      let skip_control = if allow_skip then "  S skip" else "" in
      let prompt seconds =
        Printf.sprintf "Draw: %s | %.0fs left\nEnter submit  C clear%s  Q quit"
          word seconds skip_control
      in
      let result, remaining =
        Canvas.get_timed_drawing ~prompt ~allow_skip ~time_limit:time_left
      in
      let state = Game.update state (Tick (time_left -. remaining)) in
      match result with
      | Canvas.Quit -> ()
      | Canvas.Skipped -> play context (Game.update state Skip)
      | Canvas.Timed_out sketch -> play context ~drawing:sketch state
      | Canvas.Submitted sketch ->
          play context ~drawing:sketch (Game.update state Submit))
  | Judging _ ->
      let baseline = Classifier.guess ~k:3 ~training:context.general drawing in
      let guesses = guess context drawing in
      let labels xs = String.concat ", " (List.map fst xs) in
      Printf.printf
        "\nOriginal k-NN: %s\nHybrid k-NN: %s\nSaved references: %d\n%!"
        (labels baseline) (labels guesses)
        (List.length context.personal);
      play context ~drawing (Game.update state (Guesses guesses))
  | Result { word; guesses; outcome; points; time_left = _ } ->
      let labels =
        match guesses with
        | [] -> "(none)"
        | _ -> String.concat ", " (List.map fst guesses)
      in
      (* Automatically store the nonblank drawing using the prompted [word],
         rather than the model's guess. This happens exactly once at the end
         of a completed round and does not change the pure game state machine.
         Saving poorly drawn/mislabeled sketches can reduce future accuracy. *)
      (if (not (Drawing.is_empty drawing)) && outcome <> Game.Skipped then
         let features = Classifier.features drawing in
         match
           Personalized_data.save ~filename:context.personal_file ~label:word
             ~features
         with
         | Error message -> prerr_endline ("Could not save drawing: " ^ message)
         | Ok _ -> (
             match Personalized_data.load context.personal_file with
             | Error message ->
                 prerr_endline ("Could not reload drawings: " ^ message)
             | Ok references -> context.personal <- references));
      Canvas.show_text
        (Printf.sprintf
           "%s: %s | +%d pts | Score %d\nAI guesses: %s\nEnter next  Q quit"
           word
           (Game.outcome_to_string outcome)
           points state.score labels);
      if wait_for_enter () then play context (Game.update state Next)
  | Final ->
      Canvas.render Drawing.empty;
      let outcomes =
        List.map
          (fun (round : Game.round_record) -> round.outcome)
          state.history
      in
      Canvas.show_text
        (Printf.sprintf
           "Game over | Score: %d | Accuracy: %.0f%% (%d/%d)\n\
            Enter close  Q quit"
           state.score
           (100. *. Scoring.accuracy outcomes)
           (Game.correct_count state) (Game.rounds_played state));
      print_endline (Game.summary state);
      ignore (wait_for_enter ())

let load_training words =
  let fail message =
    prerr_endline message;
    prerr_endline
      "Run python3 scripts/prepare_quickdraw.py --game to prepare the data.";
    exit 1
  in
  match Quickdraw_data.load "data/quickdraw_game.tsv" with
  | Error message -> fail message
  | Ok { training; _ } -> (
      let has_training word =
        List.exists (fun (sample : Knn.sample) -> sample.label = word) training
      in
      match List.find_opt (fun word -> not (has_training word)) words with
      | Some word -> fail (Printf.sprintf "No training drawings for %s." word)
      | None -> training)

let load_personal filename =
  match Personalized_data.load filename with
  | Ok saved ->
      Printf.printf "Loaded %d personal drawing references\n%!"
        (List.length saved);
      saved
  | Error message ->
      prerr_endline ("Warning: personal references disabled: " ^ message);
      []

let () =
  let personal_file = choose_personal_file () in
  let config = { Config.default with words = game_words } in
  let general = load_training config.words in
  let context =
    { general; personal = load_personal personal_file; personal_file }
  in
  let words = Game.shuffle (Random.State.make_self_init ()) config.words in
  let game = Game.init config ~words in
  Canvas.open_window ();
  Fun.protect ~finally:Canvas.close_window (fun () ->
      Graphics.set_window_title "QuickSketch - Personalized k-NN";
      try play context game with Graphics.Graphic_failure _ -> ())
