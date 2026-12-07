let features = Preprocess.features

(* Keep k-NN's ranking and use the vote fraction as the score. An error means
   the classifier could not judge the drawing, so the game gets no guesses. *)
let of_knn = function
  | Ok predictions ->
      List.map
        (fun (p : Knn.prediction) -> (p.label, p.vote_fraction))
        predictions
  | Error _ -> []

let guess ~k ~training drawing =
  (* Blank-canvas rule: nothing drawn means nothing to recognize. *)
  if Drawing.is_empty drawing then []
  else of_knn (Knn.predict ~k ~training (features drawing))

(* The personalized path is opt-in. The original [guess] above deliberately
   remains unchanged so it can be used as a direct experimental control. *)
let guess_personalized ~k ~personal_weight ~general ~personal drawing =
  if Drawing.is_empty drawing then []
  else
    match
      Personalized_knn.predict ~k ~personal_weight ~general ~personal
        (features drawing)
    with
    | Error _ -> []
    | Ok predictions ->
        List.map
          (fun (p : Personalized_knn.prediction) -> (p.label, p.score))
          predictions
