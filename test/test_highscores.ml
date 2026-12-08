open OUnit2
open Quicksketch

let entry ?(player = "madhav") ?(score = 100) ?(correct = 2) ?(rounds = 5)
    ?(time_seconds = 20) ?(played_at = 10.) () : Highscores.entry =
  { player; score; correct; rounds; time_seconds; played_at }

let with_temp_file action =
  let path = Filename.temp_file "quicksketch_highscores_" ".tsv" in
  Sys.remove path;
  Fun.protect
    ~finally:(fun () -> if Sys.file_exists path then Sys.remove path)
    (fun () -> action path)

let with_temp_dir action =
  let path = Filename.temp_file "quicksketch_highscores_" ".dir" in
  Sys.remove path;
  Unix.mkdir path 0o700;
  Fun.protect
    ~finally:(fun () ->
      if Sys.file_exists (Filename.concat path "scores.tsv") then
        Sys.remove (Filename.concat path "scores.tsv");
      Unix.rmdir path)
    (fun () -> action path)

let finished_game () =
  let config = { Config.default with rounds = 1; words = [ "cat" ] } in
  Game.init config ~words:[ "cat" ] |> fun state ->
  Game.update state Game.Start |> fun state ->
  Game.update state Game.Ready |> fun state ->
  Game.update state Game.Submit |> fun state ->
  Game.update state (Game.Guesses [ ("cat", 1.) ]) |> fun state ->
  Game.update state Game.Next

let tests =
  [
    ( "of_game records finished state and selected settings" >:: fun _ ->
      let settings = { Settings.rounds = 1; time_seconds = 20 } in
      let game = finished_game () in
      let result =
        Highscores.of_game ~player:"madhav" ~settings ~played_at:123. game
      in
      (* A first-guess hit at full time earns 100 base + 50 time bonus. *)
      assert_equal
        (entry ~score:150 ~correct:1 ~rounds:1 ~played_at:123. ())
        result );
    ( "of_game rejects unfinished state" >:: fun _ ->
      let settings = { Settings.rounds = 1; time_seconds = 20 } in
      let game = Game.init Config.default ~words:Config.default.words in
      assert_raises
        (Invalid_argument "Highscores.of_game: game must be finished")
        (fun () ->
          Highscores.of_game ~player:"madhav" ~settings ~played_at:0. game) );
    ( "best filters settings and picks earliest tie" >:: fun _ ->
      let earlier = entry ~score:125 ~played_at:5. () in
      let later = entry ~score:125 ~played_at:8. () in
      let other_settings = entry ~rounds:3 ~score:900 () in
      assert_equal None (Highscores.best ~rounds:2 ~time_seconds:20 [ earlier ]);
      assert_equal (Some earlier)
        (Highscores.best ~rounds:5 ~time_seconds:20
           [ later; other_settings; earlier ]) );
    ( "is_new_best requires a strictly higher score" >:: fun _ ->
      let previous = entry ~score:100 () in
      assert_bool "first score is a best" (Highscores.is_new_best previous []);
      assert_bool "higher score is a best"
        (Highscores.is_new_best (entry ~score:101 ()) [ previous ]);
      assert_bool "tie is not a best"
        (not (Highscores.is_new_best previous [ previous ]));
      assert_bool "lower score is not a best"
        (not (Highscores.is_new_best (entry ~score:99 ()) [ previous ])) );
    ( "line round trip removes tabs and newlines from player" >:: fun _ ->
      let original = entry ~player:"ma\tdhav\nname\r" () in
      let parsed = Highscores.of_line (Highscores.to_line original) in
      assert_equal (Some { original with player = "madhavname" }) parsed );
    ( "of_line rejects malformed data" >:: fun _ ->
      let valid = Highscores.to_line (entry ()) in
      let fields = String.split_on_char '\t' valid in
      let rewrite index replacement =
        List.mapi
          (fun current field -> if current = index then replacement else field)
          fields
        |> String.concat "\t"
      in
      List.iter
        (fun line -> assert_equal None (Highscores.of_line line))
        [
          "only\ttwo";
          rewrite 1 "not-a-number";
          rewrite 1 "-1";
          rewrite 2 "-1";
          rewrite 2 "6";
          rewrite 3 "0";
          rewrite 4 "-1";
          rewrite 5 "nan";
          rewrite 5 "-2";
        ] );
    ( "parse ignores headers and blanks and counts invalid rows" >:: fun _ ->
      let valid = Highscores.to_line (entry ()) in
      let contents = "# quicksketch scores v1\n\n" ^ valid ^ "\nbroken\n" in
      let entries, skipped = Highscores.parse contents in
      assert_equal [ entry () ] entries;
      assert_equal 1 skipped;
      assert_bool "serialize includes version header"
        (String.starts_with ~prefix:"# quicksketch scores v1\n"
           (Highscores.serialize [ entry () ])) );
    ( "missing file loads empty" >:: fun _ ->
      with_temp_file (fun path ->
          let entries, skipped = Highscores.load path in
          assert_equal [] entries;
          assert_equal 0 skipped) );
    ( "save and load round trip" >:: fun _ ->
      with_temp_dir (fun directory ->
          let path = Filename.concat directory "scores.tsv" in
          let entries = [ entry (); entry ~rounds:3 ~score:220 () ] in
          assert_equal (Ok ()) (Highscores.save path entries);
          assert_equal (entries, 0) (Highscores.load path)) );
    ( "saving creates missing parent directories" >:: fun _ ->
      let directory = Filename.temp_file "quicksketch_missing_scores_" ".dir" in
      Sys.remove directory;
      let nested = Filename.concat directory "nested" in
      let path = Filename.concat nested "scores.tsv" in
      Fun.protect
        ~finally:(fun () ->
          if Sys.file_exists path then Sys.remove path;
          if Sys.file_exists nested then Unix.rmdir nested;
          if Sys.file_exists directory then Unix.rmdir directory)
        (fun () ->
          assert_equal (Ok ()) (Highscores.save path [ entry () ]);
          assert_equal ([ entry () ], 0) (Highscores.load path)) );
    ( "saving to a non-directory path returns an error" >:: fun _ ->
      let result = Highscores.save "/dev/null/scores.tsv" [ entry () ] in
      match result with
      | Error _ -> ()
      | Ok () -> assert_failure "save unexpectedly succeeded" );
    ( "load keeps good rows from a corrupt file" >:: fun _ ->
      with_temp_file (fun path ->
          let output = open_out path in
          output_string output
            (Highscores.serialize [ entry () ] ^ "malformed row\n");
          close_out output;
          let entries, skipped = Highscores.load path in
          assert_equal [ entry () ] entries;
          assert_equal 1 skipped) );
    ( "filename uses safe username" >:: fun _ ->
      assert_equal (Ok "data/player_highscores_madhav-1.tsv")
        (Highscores.filename_for_user " Madhav-1 ");
      match Highscores.filename_for_user "../other" with
      | Error _ -> ()
      | Ok _ -> assert_failure "unsafe username was accepted" );
  ]

let () = run_test_tt_main ("highscores" >::: tests)
