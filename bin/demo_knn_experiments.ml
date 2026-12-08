open Quicksketch

let categories = [ "cat"; "tree"; "house"; "bicycle"; "airplane" ]
let default_dataset_path = "data/quickdraw_demo.tsv"

type model =
  | Baseline
  | Experiment of {
      k : int;
      metric : Knn_experiments.metric;
      voting : Knn_experiments.voting;
    }

type configuration = {
  name : string;
  k : string;
  metric_name : string;
  voting_name : string;
  model : model;
  predict : float array -> (string, Knn.error) result;
}

(** [count_label label examples] is the number of [examples] with [label]. *)
let count_label label examples =
  List.fold_left
    (fun count (sample : Knn.sample) ->
      if sample.label = label then count + 1 else count)
    0 examples

(** [validate_split name expected examples] checks that [examples] has the
    expected count for every category and contains no unknown labels. *)
let validate_split name expected examples =
  match
    List.find_opt
      (fun (sample : Knn.sample) -> not (List.mem sample.label categories))
      examples
  with
  | Some sample ->
      Error
        (Printf.sprintf "unknown category in %s split: %s" name sample.label)
  | None -> (
      match
        List.find_opt
          (fun label -> count_label label examples <> expected)
          categories
      with
      | Some label ->
          Error
            (Printf.sprintf "expected %d %s examples in %s split, found %d"
               expected label name
               (count_label label examples))
      | None -> Ok ())

(** [balanced_count name examples] returns the per-category count when every
    configured category occurs equally often in [examples]. *)
let balanced_count name examples =
  let counts = List.map (fun label -> count_label label examples) categories in
  match counts with
  | [] -> Error ("no categories configured for " ^ name)
  | first :: _ when first = 0 ->
      Error (Printf.sprintf "expected a nonempty %s split" name)
  | first :: rest when List.for_all (( = ) first) rest -> Ok first
  | first :: _ ->
      Error
        (Printf.sprintf
           "expected balanced categories in %s split (found %d for %s)" name
           first (List.hd categories))

(** [split_at n examples] returns the first [n] examples and the remainder. *)
let split_at n examples =
  let rec take count taken remaining =
    if count <= 0 then (List.rev taken, remaining)
    else
      match remaining with
      | [] -> (List.rev taken, [])
      | example :: rest -> take (count - 1) (example :: taken) rest
  in
  take n [] examples

(** [split_training examples] reserves one fifth of each category for tuning and
    keeps the rest for fitting candidate models. *)
let split_training examples =
  let split_category label =
    let category_examples =
      List.filter (fun (sample : Knn.sample) -> sample.label = label) examples
    in
    let validation_count = max 1 (List.length category_examples / 5) in
    let training_count = List.length category_examples - validation_count in
    split_at training_count category_examples
  in
  List.fold_left
    (fun (training, validation) label ->
      let category_training, category_validation = split_category label in
      (training @ category_training, validation @ category_validation))
    ([], []) categories

(** [metric_name metric] is the display name of [metric]. *)
let metric_name = function
  | Knn_experiments.Euclidean -> "euclidean"
  | Knn_experiments.Manhattan -> "manhattan"

(** [voting_name voting] is the display name of [voting]. *)
let voting_name = function
  | Knn_experiments.Uniform -> "uniform"
  | Knn_experiments.Inverse_distance -> "inverse-distance"

(** [make_configuration training model] binds [model] to [training]. *)
let make_configuration training model =
  match model with
  | Baseline ->
      {
        name = "baseline";
        k = "3";
        metric_name = "euclidean";
        voting_name = "uniform";
        model;
        predict =
          (fun features ->
            match Knn.predict ~k:3 ~training features with
            | Error _ as error -> error
            | Ok (best :: _) -> Ok best.label
            | Ok [] -> Error Knn.Empty_training_set);
      }
  | Experiment { k; metric; voting } ->
      {
        name = "experiment";
        k = string_of_int k;
        metric_name = metric_name metric;
        voting_name = voting_name voting;
        model;
        predict =
          (fun features ->
            match
              Knn_experiments.predict ~k ~metric ~voting ~training features
            with
            | Error _ as error -> error
            | Ok (best :: _) -> Ok best.label
            | Ok [] -> Error Knn.Empty_training_set);
      }

(** [models] lists the baseline and parameter combinations considered during
    validation-based tuning. *)
let models =
  let experiments =
    List.concat_map
      (fun k ->
        List.concat_map
          (fun metric ->
            List.map
              (fun voting -> Experiment { k; metric; voting })
              [ Knn_experiments.Uniform; Knn_experiments.Inverse_distance ])
          [ Knn_experiments.Euclidean; Knn_experiments.Manhattan ])
      [ 1; 3; 5; 7; 9 ]
  in
  Baseline :: experiments

(** [configurations training] binds every candidate in [models] to [training].
*)
let configurations training = List.map (make_configuration training) models

(** [evaluate_all examples configurations] evaluates every configuration on the
    same labeled examples. *)
let evaluate_all examples configurations =
  let rec loop results = function
    | [] -> Ok (List.rev results)
    | configuration :: rest -> (
        match Evaluation.evaluate ~predict:configuration.predict examples with
        | Error error -> Error (Evaluation.error_to_string error)
        | Ok result -> loop ((configuration, result) :: results) rest)
  in
  loop [] configurations

(** [select_best results] chooses the most accurate validation configuration.
    Ties retain the earlier candidate, preferring the baseline. *)
let select_best results =
  match results with
  | [] -> None
  | first :: rest ->
      Some
        (List.fold_left
           (fun ((_, best_result) as best) ((_, result) as candidate) ->
             if result.Evaluation.accuracy > best_result.Evaluation.accuracy
             then candidate
             else best)
           first rest)

(** [class_accuracy label result] is the accuracy text for [label] in [result].
*)
let class_accuracy label result =
  match
    List.find_opt
      (fun class_result -> class_result.Evaluation.label = label)
      result.Evaluation.by_class
  with
  | None -> "n/a"
  | Some class_result -> Printf.sprintf "%.1f%%" (100. *. class_result.accuracy)

(** [print_results results] prints overall and per-category accuracy and average
    prediction time for each classifier configuration. *)
let print_results results =
  Printf.printf "%-12s %-4s %-12s %-18s %-9s %-7s %-7s %-7s %-9s %-9s\n"
    "configuration" "k" "metric" "voting" "correct" "cat" "tree" "house"
    "bicycle" "airplane";
  List.iter
    (fun (configuration, result) ->
      Printf.printf
        "%-12s %-4s %-12s %-18s %3d/%-5d %-7s %-7s %-7s %-9s %-9s  %.4f \
         ms/example\n"
        configuration.name configuration.k configuration.metric_name
        configuration.voting_name result.Evaluation.correct result.total
        (class_accuracy "cat" result)
        (class_accuracy "tree" result)
        (class_accuracy "house" result)
        (class_accuracy "bicycle" result)
        (class_accuracy "airplane" result)
        (result.average_prediction_seconds *. 1000.))
    results

(** [dataset_path ()] reads an optional TSV path from the command line. *)
let dataset_path () =
  match Array.length Sys.argv with
  | 1 -> default_dataset_path
  | 2 -> Sys.argv.(1)
  | _ ->
      prerr_endline "Usage: demo_knn_experiments.exe [DATASET.tsv]";
      exit 1

let () =
  let path = dataset_path () in
  match Quickdraw_data.load path with
  | Error message ->
      prerr_endline message;
      prerr_endline
        "Run python3 scripts/prepare_quickdraw.py to prepare the dataset.";
      exit 1
  | Ok { training; testing } -> (
      match
        (balanced_count "training" training, balanced_count "test" testing)
      with
      | Error message, _ | _, Error message ->
          prerr_endline message;
          exit 1
      | Ok training_count, Ok testing_count -> (
          if training_count < 2 then (
            prerr_endline
              "Tuning needs at least two training examples per category.";
            exit 1);
          match
            ( validate_split "training" training_count training,
              validate_split "test" testing_count testing )
          with
          | Error message, _ | _, Error message ->
              prerr_endline message;
              exit 1
          | Ok (), Ok () -> (
              let fitting, validation = split_training training in
              Printf.printf
                "Tuning on %d validation drawings; fitting on %d drawings.\n"
                (List.length validation) (List.length fitting);
              match evaluate_all validation (configurations fitting) with
              | Error message ->
                  prerr_endline message;
                  exit 1
              | Ok validation_results -> (
                  print_endline
                    "\nValidation results (used to select settings):";
                  print_results validation_results;
                  match select_best validation_results with
                  | None ->
                      prerr_endline
                        "No classifier configurations were evaluated.";
                      exit 1
                  | Some (selected, selected_result) -> (
                      Printf.printf
                        "\n\
                         Selected %s (k=%s, %s, %s) at %.1f%% validation \
                         accuracy.\n"
                        selected.name selected.k selected.metric_name
                        selected.voting_name
                        (100. *. selected_result.Evaluation.accuracy);
                      let baseline = make_configuration training Baseline in
                      let tuned = make_configuration training selected.model in
                      let final_configurations =
                        if selected.model = Baseline then [ baseline ]
                        else [ baseline; tuned ]
                      in
                      Printf.printf
                        "\n\
                         Final held-out results (selected only on validation; \
                         %d drawings):\n"
                        (List.length testing);
                      match evaluate_all testing final_configurations with
                      | Error message ->
                          prerr_endline message;
                          exit 1
                      | Ok final_results -> print_results final_results)))))
