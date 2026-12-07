open OUnit2
open Quicksketch

(* These tests exercise the pure engine without opening a Graphics window or
   downloading a dataset. Exact scores are from the documented fusion rule. *)

let line length = Drawing.of_strokes [ [ (0, 0); (length, 0) ] ]

let mixed_strokes =
  Drawing.of_strokes
    [ [ (0, 0); (10, 0) ]; [ (0, 0); (20, 0) ] ]

let rank ?(weight = 0.25) ?(labels = [ "dog"; "tree"; "apple" ]) drawing
    colors shapes =
  Hybrid_color.rank ~color_weight:weight ~labels ~drawing
    ~stroke_colors:colors shapes

let first = function
  | (label, _) :: _ -> label
  | [] -> "(no predictions)"

let find_score label scored = List.assoc label scored

let assert_close expected actual =
  assert_bool
    (Printf.sprintf "expected %.12f, got %.12f" expected actual)
    (abs_float (expected -. actual) < 0.000000001)

let tests =
  [
    ("palette maps 1 to 7; other keys ignored" >:: fun _ ->
      assert_equal (Some Hybrid_color.Black) (Hybrid_color.color_of_key '1');
      assert_equal (Some Hybrid_color.Orange) (Hybrid_color.color_of_key '7');
      assert_equal None (Hybrid_color.color_of_key 'q'));
    ("all black drawing preserves exact shape scores and order" >:: fun _ ->
      let shapes = [ ("dog", 0.5); ("tree", 0.5) ] in
      assert_equal shapes (rank (line 10) [ Hybrid_color.Black ] shapes));
    ("missing color metadata defaults to black" >:: fun _ ->
      let shapes = [ ("dog", 0.7); ("tree", 0.3) ] in
      assert_equal shapes (rank (line 10) [] shapes));
    ("setting color weight to zero disables fusion" >:: fun _ ->
      let shapes = [ ("dog", 0.5); ("tree", 0.5) ] in
      assert_equal shapes
        (rank ~weight:0. (line 10) [ Hybrid_color.Green ] shapes));
    ("green ink breaks an equal shape vote in favor of tree" >:: fun _ ->
      let shapes = [ ("dog", 0.5); ("tree", 0.5) ] in
      let result = rank (line 10) [ Hybrid_color.Green ] shapes in
      assert_equal "tree" (first result);
      assert_close 0.625 (find_score "tree" result);
      assert_close 0.375 (find_score "dog" result));
    ("shape can still dominate a strong, unrelated color" >:: fun _ ->
      let result =
        rank (line 10) [ Hybrid_color.Green ] [ ("dog", 1.) ]
      in
      assert_equal "dog" (first result);
      assert_close 0.75 (find_score "dog" result);
      assert_close 0.25 (find_score "tree" result));
    ("black ink dilutes the semantic effect of colored details" >:: fun _ ->
      let shapes = [ ("dog", 0.5); ("tree", 0.5) ] in
      let colors = [ Hybrid_color.Black; Hybrid_color.Green ] in
      let result = rank mixed_strokes colors shapes in
      assert_equal "tree" (first result);
      assert_close (0.5 +. (0.25 /. 3.)) (find_score "tree" result));
    ("length-weighted colors ignore point-sampling density" >:: fun _ ->
      let proportions =
        Hybrid_color.ink_weights mixed_strokes
          [ Hybrid_color.Red; Hybrid_color.Green ]
      in
      assert_close (1. /. 3.) (List.assoc Hybrid_color.Red proportions);
      assert_close (2. /. 3.) (List.assoc Hybrid_color.Green proportions));
    ("an unseen shape label can enter the top three through color" >:: fun _ ->
      let shapes = [ ("dog", 0.34); ("cat", 0.33); ("house", 0.33) ] in
      let result =
        rank ~labels:[ "dog"; "cat"; "house"; "tree" ]
          (line 10) [ Hybrid_color.Green ] shapes
      in
      assert_equal 3 (List.length result);
      assert_bool "tree appears among top three" (List.mem_assoc "tree" result));
    ("single click is valid colored ink" >:: fun _ ->
      let drawing = Drawing.of_strokes [ [ (8, 7) ] ] in
      let proportions =
        Hybrid_color.ink_weights drawing [ Hybrid_color.Yellow ]
      in
      assert_equal [ (Hybrid_color.Yellow, 1.) ] proportions);
    ("blank drawing cannot be classified by color alone" >:: fun _ ->
      let shapes = [ ("dog", 1.) ] in
      assert_equal shapes
        (rank Drawing.empty [ Hybrid_color.Green ] shapes);
      assert_equal [] (rank (line 10) [ Hybrid_color.Green ] []));
    ("invalid weights are rejected" >:: fun _ ->
      List.iter
        (fun weight ->
          assert_raises
            (Invalid_argument
               "Hybrid_color.rank: color_weight must be between 0 and 1")
            (fun () ->
              ignore
                (rank ~weight (line 10) [ Hybrid_color.Red ]
                   [ ("dog", 1.) ])))
        [ -0.1; 1.1; nan ]);
    ("nonnumeric shape scores are rejected" >:: fun _ ->
      assert_raises
        (Invalid_argument
           "Hybrid_color.rank: shape scores must be finite and nonnegative")
        (fun () ->
          ignore
            (rank (line 10) [ Hybrid_color.Red ] [ ("dog", infinity) ])));
    ("unknown label has no fabricated color prior" >:: fun _ ->
      let result =
        rank ~labels:[ "mystery"; "tree" ] (line 10)
          [ Hybrid_color.Green ] [ ("mystery", 0.5); ("tree", 0.5) ]
      in
      assert_equal "tree" (first result));
  ]

let () = run_test_tt_main ("hybrid color" >::: tests)
