open Quicksketch

(** An OFFLINE COUNTERFACTUAL for hybrid color recognition.

    This uses the very same held-out grayscale drawings as
    [demo_game_accuracy.exe]. It deliberately does NOT claim to measure real
    colored-drawing accuracy: Google's bitmap images contain no pen-color data.

    We supply artificial color metadata to {!Hybrid_color.rank} while leaving
    each image's 784 grayscale features and k-NN predictions unchanged.
    "Label-informed" colors use the known test label (an oracle, and therefore
    answer leakage); "shuffled" colors preserve those colors' frequency while
    breaking most of their association with the correct labels. *)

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

(** A plausible but artificial palette for each category. These choices are made
    WITH KNOWLEDGE of the correct answer. Consequently the resulting score is an
    optimistic diagnostic, NOT independent validation. *)
let label_informed_color = function
  | "cat" -> Hybrid_color.Orange
  | "tree" -> Hybrid_color.Green
  | "house" -> Hybrid_color.Red
  | "bicycle" -> Hybrid_color.Blue
  | "airplane" -> Hybrid_color.Blue
  | "dog" -> Hybrid_color.Brown
  | "fish" -> Hybrid_color.Blue
  | "flower" -> Hybrid_color.Yellow
  | "apple" -> Hybrid_color.Red
  | "clock" -> Hybrid_color.Yellow
  | "chair" -> Hybrid_color.Brown
  | "star" -> Hybrid_color.Yellow
  | "umbrella" -> Hybrid_color.Blue
  | "guitar" -> Hybrid_color.Brown
  | "car" -> Hybrid_color.Red
  | label -> failwith ("Unknown test label: " ^ label)

(** A single nonempty surrogate stroke gives the hybrid engine a length with
    which to interpret the synthetic color. This is NOT a conversion of the
    bitmap into genuinely colored mouse strokes. Shape recognition uses the
    original, unchanged held-out image. *)
let color_carrier = Drawing.of_strokes [ [ (0, 0); (27, 0) ] ]

(** The baseline classifier's ranked vote fractions for one actual test image.
    These are the SAME k-NN scores used for both synthetic color conditions. *)
let baseline_scores ~training (sample : Knn.sample) =
  match Knn.predict ~k:3 ~training sample.features with
  | Error err -> failwith (Knn.error_to_string err)
  | Ok [] -> failwith "k-NN returned no predictions"
  | Ok predictions ->
      List.map
        (fun (p : Knn.prediction) -> (p.label, p.vote_fraction))
        predictions

type item = { truth : string; shape_scores : (string * float) list }

let first_label = function
  | (label, _) :: _ -> label
  | [] -> failwith "No prediction available"

type results = {
  hits : int;
  fixed_by_color : int;
  broken_by_color : int;
  per_category : int array;
}
(** Report hit counts and paired improvements/harm on IDENTICAL images. *)

let find_category label =
  let rec loop i =
    if i = Array.length categories then
      failwith ("Unknown test category: " ^ label)
    else if categories.(i) = label then i
    else loop (i + 1)
  in
  loop 0

(** [evaluate weight items assigned_colors] compares shape-only and hybrid
    predictions, using exactly one assigned synthetic color per test image.

    Requires: [items] and [assigned_colors] have equal lengths, and [weight] is
    in [[0., 1.]]. This function does not mutate the input arrays. *)
let evaluate weight items assigned_colors =
  if Array.length items <> Array.length assigned_colors then
    invalid_arg "evaluate: number of images and colors differ";
  let hits = ref 0 in
  let fixed_by_color = ref 0 in
  let broken_by_color = ref 0 in
  let per_category = Array.make (Array.length categories) 0 in
  Array.iteri
    (fun i item ->
      let before = first_label item.shape_scores in
      let after =
        Hybrid_color.rank ~color_weight:weight
          ~labels:(Array.to_list categories) ~drawing:color_carrier
          ~stroke_colors:[ assigned_colors.(i) ]
          item.shape_scores
        |> first_label
      in
      let correct_before = before = item.truth in
      let correct_after = after = item.truth in
      if correct_after then (
        incr hits;
        let category = find_category item.truth in
        per_category.(category) <- per_category.(category) + 1);
      if (not correct_before) && correct_after then incr fixed_by_color;
      if correct_before && not correct_after then incr broken_by_color)
    items;
  {
    hits = !hits;
    fixed_by_color = !fixed_by_color;
    broken_by_color = !broken_by_color;
    per_category;
  }

(** A reproducible Fisher-Yates shuffle gives the negative control the same
    distribution of colors but no deliberate correct-label assignment. *)
let shuffled_colors ~seed colors =
  let copy = Array.copy colors in
  let random = Random.State.make [| 3110; seed |] in
  for i = Array.length copy - 1 downto 1 do
    let j = Random.State.int random (i + 1) in
    let tmp = copy.(i) in
    copy.(i) <- copy.(j);
    copy.(j) <- tmp
  done;
  copy

(** An intentionally noisy color signal: an oracle color is supplied with
    probability [reliability]; otherwise the sketch receives a randomly shuffled
    color. This STILL uses true labels for some inputs and is thus a simulation,
    not a measured human-coloring distribution. *)
let mixed_colors ~seed ~reliability informed =
  let shuffled = shuffled_colors ~seed informed in
  let random = Random.State.make [| 3110; seed; 75 |] in
  Array.mapi
    (fun i color ->
      if Random.State.float random 1. < reliability then color else shuffled.(i))
    informed

let print_summary label result count =
  Printf.printf "%-24s %3d/%d (%.1f%%)" label result.hits count
    (100. *. float_of_int result.hits /. float_of_int count);
  Printf.printf " | corrected %d, harmed %d\n" result.fixed_by_color
    result.broken_by_color

let () =
  let weight = ref 0.25 in
  Arg.parse
    [
      ( "--weight",
        Arg.Set_float weight,
        "Weight of colored ink (default 0.25, matching play.ml)" );
    ]
    (fun arg -> raise (Arg.Bad ("Unexpected argument: " ^ arg)))
    "Usage: dune exec bin/demo_synthetic_color_accuracy.exe -- [--weight 0.25]";
  if (not (Float.is_finite !weight)) || !weight < 0. || !weight > 1. then
    invalid_arg "--weight must be finite and between 0 and 1";
  let dataset =
    match Quickdraw_data.load "data/quickdraw_game.tsv" with
    | Ok data -> data
    | Error message ->
        failwith (message ^ " (run python3 scripts/prepare_quickdraw.py --game)")
  in
  let training = dataset.training in
  let testing = dataset.testing in
  let category_counts = Array.make (Array.length categories) 0 in
  let items =
    testing
    |> List.map (fun (sample : Knn.sample) ->
        let category = find_category sample.label in
        category_counts.(category) <- category_counts.(category) + 1;
        {
          truth = sample.label;
          shape_scores = baseline_scores ~training sample;
        })
    |> Array.of_list
  in
  let expected_per_category =
    match Array.to_list category_counts with
    | [] -> failwith "No test categories configured"
    | first :: rest when first > 0 && List.for_all (( = ) first) rest -> first
    | _ -> failwith "Expected a nonempty, balanced held-out test set"
  in
  let count = Array.length items in
  let baseline_hits =
    Array.fold_left
      (fun hits item ->
        if first_label item.shape_scores = item.truth then hits + 1 else hits)
      0 items
  in
  let informed =
    Array.map (fun item -> label_informed_color item.truth) items
  in
  let black = Array.make count Hybrid_color.Black in
  let black_result = evaluate !weight items black in
  if black_result.hits <> baseline_hits then
    failwith "Black-ink fallback differs from shape-only k-NN";
  let oracle_result = evaluate !weight items informed in
  Printf.printf "Loaded %d training, %d held-out images, %d categories\n"
    (List.length training) count (Array.length categories);
  Printf.printf "Synthetic color weight: %.2f\n\n" !weight;
  Printf.printf "Shape-only / black ink:  %3d/%d (%.1f%%)\n" baseline_hits count
    (100. *. float_of_int baseline_hits /. float_of_int count);
  print_summary "Label-informed colors:" oracle_result count;
  Printf.printf "\nPer-category shape-only -> label-informed:\n";
  Array.iteri
    (fun i label ->
      let baseline_count =
        Array.fold_left
          (fun hits item ->
            if item.truth = label && first_label item.shape_scores = label then
              hits + 1
            else hits)
          0 items
      in
      Printf.printf "  %10s: %2d/%d -> %2d/%d\n" label baseline_count
        expected_per_category
        oracle_result.per_category.(i)
        expected_per_category)
    categories;
  (* Average multiple random shuffles instead of presenting one arbitrary
     shuffled split as a reliable estimate. *)
  let trials = 20 in
  let shuffled_total = ref 0 in
  let shuffled_min = ref max_int in
  let shuffled_max = ref min_int in
  for trial = 1 to trials do
    let colors = shuffled_colors ~seed:trial informed in
    let result = evaluate !weight items colors in
    shuffled_total := !shuffled_total + result.hits;
    shuffled_min := min !shuffled_min result.hits;
    shuffled_max := max !shuffled_max result.hits
  done;
  Printf.printf
    "\nShuffled color control (%d trials): avg %.1f/%d (%.1f%%); range %d-%d\n"
    trials
    (float_of_int !shuffled_total /. float_of_int trials)
    count
    (100.
    *. float_of_int !shuffled_total
    /. (float_of_int trials *. float_of_int count))
    !shuffled_min !shuffled_max;
  let mixed_total = ref 0 in
  for trial = 1 to trials do
    let colors = mixed_colors ~seed:trial ~reliability:0.75 informed in
    let result = evaluate !weight items colors in
    mixed_total := !mixed_total + result.hits
  done;
  Printf.printf
    "75%% label-informed, 25%% shuffled (%d trials): avg %.1f/%d (%.1f%%)\n"
    trials
    (float_of_int !mixed_total /. float_of_int trials)
    count
    (100. *. float_of_int !mixed_total
    /. (float_of_int trials *. float_of_int count));
  Printf.printf
    "\n\
     INTERPRETATION: Labels were used to choose colors for the\n\
     label-informed condition. This leaks the correct answers and is\n\
     NOT a real-world accuracy measurement. Compare against the shuffled\n\
     control; evaluate genuine colored player drawings separately.\n"
