(** Personalized source-weighted k-NN. The unmodified [Knn] module remains the
    control/baseline implementation. *)

type prediction = {
  label : string;
  score : float;
  nearest_distance : float;
  supporting_neighbors : int;
}

type error = Invalid_personal_weight of float | Knn_error of Knn.error

let error_to_string = function
  | Invalid_personal_weight w ->
      Printf.sprintf "Personal reference weight must be within 1..10 (got %g)" w
  | Knn_error e -> Knn.error_to_string e

type neighbor = { label : string; squared_distance : float; personal : bool }

module LabelMap = Map.Make (String)

type tally = { total_weight : float; nearest_squared : float; count : int }

(* Use baseline tie-breaking, additionally preferring personal references if
   identical labels have identical distances at the k-neighbor boundary. *)
let compare_neighbors a b =
  let by_distance = Float.compare a.squared_distance b.squared_distance in
  if by_distance <> 0 then by_distance
  else
    let by_label = String.compare a.label b.label in
    if by_label <> 0 then by_label
    else Int.compare (if a.personal then 0 else 1) (if b.personal then 0 else 1)

let compare_predictions a b =
  let by_score = Float.compare b.score a.score in
  if by_score <> 0 then by_score
  else
    let by_distance = Float.compare a.nearest_distance b.nearest_distance in
    if by_distance <> 0 then by_distance else String.compare a.label b.label

let rec take n xs =
  if n <= 0 then []
  else match xs with [] -> [] | x :: rest -> x :: take (n - 1) rest

(* Validate and measure ALL samples, including ones that will not be in the
   nearest k. This keeps validation behavior consistent with [Knn.predict]. *)
let rec measure query personal acc = function
  | [] -> Ok acc
  | (sample : Knn.sample) :: rest -> (
      if String.trim sample.label = "" then Error (Knn_error Knn.Empty_label)
      else
        match Knn.squared_distance query sample.features with
        | Error e -> Error (Knn_error e)
        | Ok squared_distance ->
            measure query personal
              ({ label = sample.label; squared_distance; personal } :: acc)
              rest)

let predict ~k ~personal_weight ~general ~personal query =
  if k <= 0 then Error (Knn_error (Knn.Invalid_k k))
  else if
    (not (Float.is_finite personal_weight))
    || personal_weight < 1. || personal_weight > 10.
  then Error (Invalid_personal_weight personal_weight)
  else if general = [] && personal = [] then
    Error (Knn_error Knn.Empty_training_set)
  else
    (* Validating the query first matches the baseline's error precedence. *)
    match Knn.squared_distance query query with
    | Error e -> Error (Knn_error e)
    | Ok _ -> (
        match measure query false [] general with
        | Error error -> Error error
        | Ok general_neighbors -> (
            match measure query true general_neighbors personal with
            | Error error -> Error error
            | Ok neighbors ->
                let selected =
                  neighbors |> List.sort compare_neighbors |> take k
                in
                let votes =
                  List.fold_left
                    (fun totals neighbor ->
                      let weight =
                        if neighbor.personal then personal_weight else 1.
                      in
                      let previous =
                        match LabelMap.find_opt neighbor.label totals with
                        | Some tally -> tally
                        | None ->
                            {
                              total_weight = 0.;
                              nearest_squared = infinity;
                              count = 0;
                            }
                      in
                      LabelMap.add neighbor.label
                        {
                          total_weight = previous.total_weight +. weight;
                          nearest_squared =
                            min previous.nearest_squared
                              neighbor.squared_distance;
                          count = previous.count + 1;
                        }
                        totals)
                    LabelMap.empty selected
                in
                let total_weight =
                  LabelMap.fold
                    (fun _ tally sum -> sum +. tally.total_weight)
                    votes 0.
                in
                Ok
                  (LabelMap.bindings votes
                  |> List.map (fun (label, tally) ->
                      {
                        label;
                        score = tally.total_weight /. total_weight;
                        nearest_distance = sqrt tally.nearest_squared;
                        supporting_neighbors = tally.count;
                      })
                  |> List.sort compare_predictions)))
