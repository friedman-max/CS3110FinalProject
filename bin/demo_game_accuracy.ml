open Quicksketch

(* This benchmark is game-only. It does not change Madhav's five-category
   experiments, the original classifier, or player-specific references. *)
let categories =
  [|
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
  |]

let find_category label =
  let rec search i =
    if i = Array.length categories then
      failwith ("Unexpected category in game dataset: " ^ label)
    else if categories.(i) = label then i
    else search (i + 1)
  in
  search 0

let () =
  let filename = "data/quickdraw_game.tsv" in
  let dataset =
    match Quickdraw_data.load filename with
    | Ok data -> data
    | Error message ->
        failwith (message ^ " (run python3 scripts/prepare_quickdraw.py --game)")
  in
  let training = dataset.training in
  let testing = dataset.testing in
  let totals = Array.make (Array.length categories) 0 in
  let hits = Array.make (Array.length categories) 0 in
  let test_count = List.length testing in
  if test_count = 0 || test_count mod Array.length categories <> 0 then
    failwith "Expected a nonempty, balanced held-out test set";
  let expected_per_category = test_count / Array.length categories in
  Printf.printf "Loaded %d training, %d held-out test drawings\n%!"
    (List.length training) (List.length testing);

  (* Baseline k=3: each test drawing is never used as a training reference.
     Personalized player references are intentionally excluded. *)
  List.iter
    (fun (drawing : Knn.sample) ->
      let i = find_category drawing.label in
      totals.(i) <- totals.(i) + 1;
      match Knn.predict ~k:3 ~training drawing.features with
      | Error error -> failwith (Knn.error_to_string error)
      | Ok [] -> failwith "No prediction returned"
      | Ok (best :: _) ->
          if best.label = drawing.label then hits.(i) <- hits.(i) + 1)
    testing;

  let total_hits = ref 0 in
  let total_tests = ref 0 in
  Array.iteri
    (fun i category ->
      let seen = totals.(i) in
      let correct = hits.(i) in
      if seen <> expected_per_category then
        failwith
          (Printf.sprintf "Expected %d held-out drawings for %s, got %d"
             expected_per_category category seen);
      total_hits := !total_hits + correct;
      total_tests := !total_tests + seen;
      Printf.printf "%10s: %d/%d correct (%.1f%%)\n" category correct seen
        (100. *. float_of_int correct /. float_of_int seen))
    categories;
  Printf.printf "OVERALL (15 categories): %d/%d (%.1f%%)\n" !total_hits
    !total_tests
    (100. *. float_of_int !total_hits /. float_of_int !total_tests)
