open OUnit2
open Quicksketch

let with_temp_file action =
  let path = Filename.temp_file "quicksketch_personal_" ".tsv" in
  Sys.remove path;
  Fun.protect
    ~finally:(fun () -> if Sys.file_exists path then Sys.remove path)
    (fun () -> action path)

let pixels value = Array.make 784 value

let unwrap = function
  | Ok value -> value
  | Error reason -> assert_failure reason

let user_file name = unwrap (Personalized_data.filename_for_user name)

let tests =
  [
    ( "same username with different capitalization shares references"
    >:: fun _ -> assert_equal (user_file "oded") (user_file "  ODED  ") );
    ( "different usernames have distinct reference files" >:: fun _ ->
      assert_bool "profiles must not collide"
        (user_file "oded" <> user_file "alex") );
    ( "reject unsafe or blank usernames" >:: fun _ ->
      List.iter
        (fun name ->
          match Personalized_data.filename_for_user name with
          | Error _ -> ()
          | Ok _ -> assert_failure ("Unexpected accepted username: " ^ name))
        [ ""; "   "; "../other"; "a/b"; "a\\b"; "a b"; String.make 25 'z' ] );
    ( "accept letters numbers underscore and hyphen" >:: fun _ ->
      assert_equal "data/player_drawings_max_42-a.tsv" (user_file "Max_42-A") );
    ( "missing file loads as empty" >:: fun _ ->
      with_temp_file (fun path ->
          assert_equal [] (unwrap (Personalized_data.load path))) );
    ( "save, reload, and retain exact grayscale features" >:: fun _ ->
      with_temp_file (fun path ->
          let features =
            Array.init 784 (fun i -> float_of_int (i mod 16) /. 16.)
          in
          let info =
            unwrap
              (Personalized_data.save ~filename:path ~label:"cat" ~features)
          in
          assert_bool "saved" info.added;
          assert_equal 1 info.total;
          let loaded = unwrap (Personalized_data.load path) in
          assert_equal 1 (List.length loaded);
          let saved : Knn.sample = List.hd loaded in
          assert_equal "cat" saved.label;
          assert_equal features saved.features) );
    ( "exact duplicate is not stored twice" >:: fun _ ->
      with_temp_file (fun path ->
          let features = pixels 0.4 in
          ignore
            (unwrap
               (Personalized_data.save ~filename:path ~label:"cat" ~features));
          let info =
            unwrap
              (Personalized_data.save ~filename:path ~label:"cat" ~features)
          in
          assert_bool "duplicate not added" (not info.added);
          assert_equal 1 info.total;
          assert_equal 1 (List.length (unwrap (Personalized_data.load path))))
    );
    ( "new examples are capped at 50 per category" >:: fun _ ->
      with_temp_file (fun path ->
          for i = 0 to Personalized_data.max_per_category + 4 do
            let features = pixels (float_of_int i /. 100.) in
            ignore
              (unwrap
                 (Personalized_data.save ~filename:path ~label:"cat" ~features))
          done;
          let saved = unwrap (Personalized_data.load path) in
          assert_equal Personalized_data.max_per_category (List.length saved);
          assert_equal (pixels 0.05) (List.hd saved).features;
          assert_equal (pixels 0.54) (List.hd (List.rev saved)).features) );
    ( "other category drawings are kept" >:: fun _ ->
      with_temp_file (fun path ->
          ignore
            (unwrap
               (Personalized_data.save ~filename:path ~label:"cat"
                  ~features:(pixels 0.1)));
          ignore
            (unwrap
               (Personalized_data.save ~filename:path ~label:"tree"
                  ~features:(pixels 0.3)));
          let saved = unwrap (Personalized_data.load path) in
          assert_equal [ "cat"; "tree" ]
            (List.map (fun (s : Knn.sample) -> s.label) saved)) );
    ( "invalid data is rejected, not persisted" >:: fun _ ->
      with_temp_file (fun path ->
          let bad_values =
            [ pixels nan; pixels infinity; pixels (-0.1); pixels 1.1; [| 0. |] ]
          in
          List.iter
            (fun features ->
              match
                Personalized_data.save ~filename:path ~label:"cat" ~features
              with
              | Error _ -> ()
              | Ok _ -> assert_failure "Expected validation error")
            bad_values;
          assert_bool "no file created" (not (Sys.file_exists path))) );
    ( "malformed file blocks append rather than erasing data" >:: fun _ ->
      with_temp_file (fun path ->
          let output = open_out path in
          output_string output "broken line\n";
          close_out output;
          (match
             Personalized_data.save ~filename:path ~label:"cat"
               ~features:(pixels 0.5)
           with
          | Error _ -> ()
          | Ok _ ->
              assert_failure "Expected malformed saved file to be rejected");
          let input = open_in path in
          let row = input_line input in
          close_in input;
          assert_equal "broken line" row) );
  ]

let () = run_test_tt_main ("personalized_data" >::: tests)
