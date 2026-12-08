open OUnit2
open Quicksketch

let with_temp_file action =
  let path = Filename.temp_file "quicksketch_score_" ".tsv" in
  Sys.remove path;
  Fun.protect
    ~finally:(fun () -> if Sys.file_exists path then Sys.remove path)
    (fun () -> action path)

let unwrap = function
  | Ok value -> value
  | Error message -> assert_failure message

let tests =
  [
    ( "missing score history starts empty" >:: fun _ ->
      with_temp_file (fun path ->
          assert_equal
            {
              Score_store.games_played = 0;
              last_score = None;
              best_score = None;
            }
            (unwrap (Score_store.load path))) );
    ( "records previous score and preserves personal best" >:: fun _ ->
      with_temp_file (fun path ->
          let first =
            unwrap (Score_store.finish_game ~filename:path ~score:80)
          in
          assert_bool "first game establishes a best" first.is_new_best;
          assert_equal None first.previous.last_score;
          assert_equal (Some 80) first.current.best_score;
          let second =
            unwrap (Score_store.finish_game ~filename:path ~score:55)
          in
          assert_bool "lower score is not a new best" (not second.is_new_best);
          assert_equal (Some 80) second.previous.last_score;
          assert_equal (Some 80) second.current.best_score;
          assert_equal (Some 55) second.current.last_score;
          assert_equal 2 second.current.games_played;
          let third =
            unwrap (Score_store.finish_game ~filename:path ~score:95)
          in
          assert_bool "higher score becomes best" third.is_new_best;
          assert_equal (Some 95) third.current.best_score;
          assert_equal third.current (unwrap (Score_store.load path))) );
    ( "reset clears only the score record" >:: fun _ ->
      with_temp_file (fun path ->
          ignore (unwrap (Score_store.finish_game ~filename:path ~score:12));
          ignore (unwrap (Score_store.reset path));
          assert_bool "score file removed" (not (Sys.file_exists path));
          assert_equal 0 (unwrap (Score_store.load path)).games_played) );
    ( "rejects negative scores" >:: fun _ ->
      with_temp_file (fun path ->
          match Score_store.finish_game ~filename:path ~score:(-1) with
          | Error _ ->
              assert_bool "no score file written" (not (Sys.file_exists path))
          | Ok _ -> assert_failure "negative score was accepted") );
    ( "score filenames use safe player names" >:: fun _ ->
      assert_equal (Ok "data/player_scores_madhav-1.tsv")
        (Score_store.filename_for_user "  Madhav-1  ");
      match Score_store.filename_for_user "../other" with
      | Error _ -> ()
      | Ok _ -> assert_failure "unsafe username was accepted" );
  ]

let () = run_test_tt_main ("score_store" >::: tests)
