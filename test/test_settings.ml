open OUnit2
open Quicksketch

let tests =
  [
    ( "round choices respect available words" >:: fun _ ->
      assert_equal [ 1 ] (Settings.rounds_choices ~word_count:1);
      assert_equal [ 1; 2; 3; 4; 5 ] (Settings.rounds_choices ~word_count:5);
      assert_equal
        [ 1; 2; 3; 4; 5; 6; 7; 8; 9; 10 ]
        (Settings.rounds_choices ~word_count:15) );
    ( "round cycling wraps" >:: fun _ ->
      let settings = { Settings.rounds = 10; time_seconds = 20 } in
      assert_equal 1 (Settings.next_rounds ~word_count:15 settings).rounds );
    ( "round cycling advances" >:: fun _ ->
      let settings = { Settings.rounds = 4; time_seconds = 20 } in
      assert_equal 5 (Settings.next_rounds ~word_count:5 settings).rounds );
    ( "time cycling wraps" >:: fun _ ->
      let settings = { Settings.rounds = 5; time_seconds = 60 } in
      assert_equal 10 (Settings.next_time settings).time_seconds );
    ( "time cycling advances" >:: fun _ ->
      let settings = { Settings.rounds = 5; time_seconds = 20 } in
      assert_equal 30 (Settings.next_time settings).time_seconds );
    ( "default settings are selected from supported choices" >:: fun _ ->
      assert_equal
        { Settings.rounds = 5; time_seconds = 20 }
        (Settings.default Config.default);
      let words = List.init 15 (fun index -> Printf.sprintf "word%d" index) in
      let config =
        { Config.default with rounds = 15; time_limit = 12.; words }
      in
      (* 10 is the largest permitted round choice; 10 is closer to 12 than 15. *)
      assert_equal
        { Settings.rounds = 10; time_seconds = 10 }
        (Settings.default config) );
    ( "to_config changes only rounds and time" >:: fun _ ->
      let config =
        {
          Config.default with
          words = [ "cat"; "tree"; "house" ];
          points_top1 = 137;
          allow_skip = false;
        }
      in
      let changed =
        Settings.to_config config { Settings.rounds = 2; time_seconds = 45 }
      in
      assert_equal 2 changed.rounds;
      assert_equal 45. changed.time_limit;
      assert_equal config.points_top1 changed.points_top1;
      assert_equal config.time_bonus_max changed.time_bonus_max;
      assert_equal config.points_top3 changed.points_top3;
      assert_equal config.allow_skip changed.allow_skip;
      assert_equal config.words changed.words );
    ( "every round choice passes Game.init" >:: fun _ ->
      let words = List.init 15 (fun index -> Printf.sprintf "word%d" index) in
      let config = { Config.default with words } in
      List.iter
        (fun rounds ->
          let settings = { Settings.rounds; time_seconds = 20 } in
          let game_config = Settings.to_config config settings in
          ignore (Game.init game_config ~words))
        (Settings.rounds_choices ~word_count:(List.length words)) );
  ]

let () = run_test_tt_main ("settings" >::: tests)
