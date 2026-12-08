open OUnit2
open Quicksketch

let sample label values : Knn.sample = { label; features = values }
let one label value = sample label [| value |]

let predictions result =
  match result with
  | Ok ps -> ps
  | Error error -> assert_failure (Personalized_knn.error_to_string error)

let first_label predictions =
  match predictions with
  | (p : Personalized_knn.prediction) :: _ -> p.label
  | [] -> assert_failure "Expected a prediction"

let assert_close expected actual =
  assert_bool
    (Printf.sprintf "expected %.12f, got %.12f" expected actual)
    (abs_float (expected -. actual) < 1e-10)

let tests =
  [
    ( "source weight changes result" >:: fun _ ->
      (* The single close personal dog competes with two general cats. *)
      let general = [ one "cat" 0.1; one "cat" 0.2 ] in
      let personal = [ one "dog" 0.05 ] in
      let predict weight =
        predictions
          (Personalized_knn.predict ~k:3 ~personal_weight:weight ~general
             ~personal [| 0. |])
      in
      assert_equal "cat" (first_label (predict 1.));
      assert_equal "dog" (first_label (predict 3.));
      let dogs =
        List.find
          (fun (p : Personalized_knn.prediction) -> p.label = "dog")
          (predict 3.)
      in
      assert_close 0.6 dogs.score;
      assert_equal 1 dogs.supporting_neighbors );
    ( "without personalization agrees with baseline" >:: fun _ ->
      let general =
        [ one "cat" 0.1; one "cat" 0.2; one "tree" 0.3; one "house" 0.5 ]
      in
      let adaptive =
        predictions
          (Personalized_knn.predict ~k:3 ~personal_weight:2. ~general
             ~personal:[] [| 0. |])
      in
      let baseline =
        match Knn.predict ~k:3 ~training:general [| 0. |] with
        | Ok ps -> ps
        | Error e -> assert_failure (Knn.error_to_string e)
      in
      assert_equal
        (List.map (fun (p : Knn.prediction) -> p.label) baseline)
        (List.map (fun (p : Personalized_knn.prediction) -> p.label) adaptive);
      List.iter2
        (fun (b : Knn.prediction) (p : Personalized_knn.prediction) ->
          assert_close b.vote_fraction p.score;
          assert_close b.nearest_distance p.nearest_distance)
        baseline adaptive );
    ( "only k nearest get votes" >:: fun _ ->
      let general = [ one "cat" 0.01; one "cat" 0.02 ] in
      let personal = [ one "dog" 10. ] in
      let ps =
        predictions
          (Personalized_knn.predict ~k:2 ~personal_weight:10. ~general ~personal
             [| 0. |])
      in
      assert_equal [ "cat" ]
        (List.map (fun (p : Personalized_knn.prediction) -> p.label) ps);
      assert_close 1. (List.hd ps).score );
    ( "a previously saved exact drawing is nearest" >:: fun _ ->
      let query = Array.init 784 (fun i -> if i mod 11 = 0 then 1. else 0.) in
      let general = [ sample "tree" (Array.make 784 0.) ] in
      let personal = [ sample "cat" (Array.copy query) ] in
      let ps =
        predictions
          (Personalized_knn.predict ~k:2 ~personal_weight:2. ~general ~personal
             query)
      in
      assert_equal "cat" (first_label ps);
      assert_close 0. (List.hd ps).nearest_distance );
    ( "invalid k is rejected" >:: fun _ ->
      assert_equal (Error (Personalized_knn.Knn_error (Knn.Invalid_k 0)))
        (Personalized_knn.predict ~k:0 ~personal_weight:2.
           ~general:[ one "cat" 0. ]
           ~personal:[] [| 0. |]) );
    ( "bad multiplier is rejected" >:: fun _ ->
      let check w =
        match
          Personalized_knn.predict ~k:1 ~personal_weight:w
            ~general:[ one "cat" 0. ]
            ~personal:[] [| 0. |]
        with
        | Error (Personalized_knn.Invalid_personal_weight _) -> ()
        | _ -> assert_failure "Expected an invalid weight error"
      in
      List.iter check [ 0.; 11.; nan; infinity ] );
    ( "invalid samples and query return kNN errors" >:: fun _ ->
      let general = [ one "cat" 0. ] in
      assert_equal
        (Error
           (Personalized_knn.Knn_error
              (Knn.Dimension_mismatch { expected = 2; actual = 1 })))
        (Personalized_knn.predict ~k:1 ~personal_weight:2. ~general ~personal:[]
           [| 0.; 0. |]);
      assert_equal (Error (Personalized_knn.Knn_error Knn.Empty_label))
        (Personalized_knn.predict ~k:1 ~personal_weight:2.
           ~general:[ one " " 0. ]
           ~personal:[] [| 0. |]);
      assert_equal (Error (Personalized_knn.Knn_error Knn.Non_finite_value))
        (Personalized_knn.predict ~k:1 ~personal_weight:2. ~general ~personal:[]
           [| infinity |]) );
    ( "all training feature arrays remain unchanged" >:: fun _ ->
      let general = [ one "cat" 0.2 ] in
      let personal = [ one "tree" 0.3 ] in
      let query = [| 0.1 |] in
      ignore
        (predictions
           (Personalized_knn.predict ~k:2 ~personal_weight:2. ~general ~personal
              query));
      assert_equal [| 0.2 |] (List.hd general).features;
      assert_equal [| 0.3 |] (List.hd personal).features;
      assert_equal [| 0.1 |] query );
    ( "game adapter uses personalized predictions" >:: fun _ ->
      let sketch = Drawing.of_strokes [ [ (10, 10); (100, 100) ] ] in
      let saved : Knn.sample =
        { label = "cat"; features = Preprocess.features sketch }
      in
      let general = [ sample "house" (Array.make 784 0.) ] in
      let guesses =
        Classifier.guess_personalized ~k:2 ~personal_weight:2. ~general
          ~personal:[ saved ] sketch
      in
      assert_equal "cat" (fst (List.hd guesses));
      assert_equal []
        (Classifier.guess_personalized ~k:2 ~personal_weight:2. ~general
           ~personal:[ saved ] Drawing.empty) );
  ]

let () = run_test_tt_main ("personalized_knn" >::: tests)
