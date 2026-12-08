open Quicksketch

(* Standalone reproducible example with no GUI or network. The original
   baseline favors cat (two of three neighbors); weighting the user's single
   saved dog example by 3 flips the selected category to dog. *)
let sample label x : Knn.sample = { label; features = [| x |] }

let show predictions =
  List.iter
    (fun (p : Personalized_knn.prediction) ->
      Printf.printf
        "  %s: %.3f weighted vote share, %d neighbors, distance %.3f\n" p.label
        p.score p.supporting_neighbors p.nearest_distance)
    predictions

let () =
  let general = [ sample "cat" 0.1; sample "cat" 0.2 ] in
  let personal = [ sample "dog" 0.05 ] in
  let query = [| 0. |] in
  List.iter
    (fun weight ->
      Printf.printf "Personal vote multiplier %.1fx:\n" weight;
      match
        Personalized_knn.predict ~k:3 ~personal_weight:weight ~general ~personal
          query
      with
      | Error error -> failwith (Personalized_knn.error_to_string error)
      | Ok predictions -> show predictions)
    [ 1.; 3. ]
