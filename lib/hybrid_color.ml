(** Recognition-engine implementation of color/shape fusion. The canvas only
    supplies chosen pen colors; this module owns all interpretation and voting. *)

type color = Black | Red | Green | Blue | Yellow | Brown | Orange

let color_of_key = function
  | '1' -> Some Black
  | '2' -> Some Red
  | '3' -> Some Green
  | '4' -> Some Blue
  | '5' -> Some Yellow
  | '6' -> Some Brown
  | '7' -> Some Orange
  | _ -> None

let name = function
  | Black -> "Black"
  | Red -> "Red"
  | Green -> "Green"
  | Blue -> "Blue"
  | Yellow -> "Yellow"
  | Brown -> "Brown"
  | Orange -> "Orange"

(* Approximate the amount of ink in a stroke, independent of mouse sampling
   frequency. This prevents one slowly drawn stroke with many sampled points
   from overwhelming a long stroke sampled at fewer points. *)
let stroke_length stroke =
  match stroke with
  | [] -> 0.
  | [ _ ] -> 1.
  | first :: rest ->
      let _, distance =
        List.fold_left
          (fun ((px, py), total) (x, y) ->
            let dx = float_of_int (x - px) in
            let dy = float_of_int (y - py) in
            ((x, y), total +. sqrt ((dx *. dx) +. (dy *. dy))))
          (first, 0.) rest
      in
      max 1. distance

(* The pair lists align by stroke order. Missing colors are intentionally
   interpreted as black so old uncolored callers remain correct. *)
let ink_weights drawing colors =
  let lengths =
    let rec collect acc strokes colors =
      match strokes with
      | [] -> List.rev acc
      | stroke :: rest ->
          let color, remaining =
            match colors with
            | c :: cs -> (c, cs)
            | [] -> (Black, [])
          in
          collect ((color, stroke_length stroke) :: acc) rest remaining
    in
    collect [] (Drawing.strokes drawing) colors
  in
  let total = List.fold_left (fun n (_, amount) -> n +. amount) 0. lengths in
  if total = 0. then []
  else
    let colors = [ Red; Green; Blue; Yellow; Brown; Orange ] in
    List.filter_map
      (fun color ->
        let matching =
          List.fold_left
            (fun sum (c, amount) -> if c = color then sum +. amount else sum)
            0. lengths
        in
        if matching = 0. then None else Some (color, matching /. total))
      colors

(* Hand-selected associations for the 15 gameplay labels. This is a simple
   semantic prior, not something learned from Google's grayscale examples.
   Black is excluded to ensure ordinary uncolored sketches use pure k-NN. *)
let expected_colors = function
  | "cat" -> [ Brown; Orange ]
  | "tree" -> [ Green; Brown ]
  | "house" -> [ Red; Brown; Blue ]
  | "bicycle" -> [ Red; Blue ]
  | "airplane" -> [ Blue ]
  | "dog" -> [ Brown; Orange ]
  | "fish" -> [ Blue; Orange ]
  | "flower" -> [ Red; Yellow; Green ]
  | "apple" -> [ Red; Green ]
  | "clock" -> [ Yellow; Brown ]
  | "chair" -> [ Brown ]
  | "star" -> [ Yellow ]
  | "umbrella" -> [ Red; Blue; Yellow ]
  | "guitar" -> [ Brown; Orange ]
  | "car" -> [ Red; Blue ]
  | _ -> []

(* Sum the fractions of *all* ink matching one label's expected colors.
   Multiple selected colors contribute proportionally; no color bonus is
   assigned to a label without an association. *)
let matching_ink_fraction label weights =
  let expected = expected_colors (String.lowercase_ascii label) in
  List.fold_left
    (fun total (color, fraction) ->
      if List.mem color expected then total +. fraction else total)
    0. weights

(* Retain the pre-fusion shape order on exact score ties, so applying a zero
   color bonus never introduces a surprising alphabetic reordering. *)
let rec shape_position label i = function
  | [] -> max_int
  | (other, _) :: rest ->
      if label = other then i else shape_position label (i + 1) rest

let rec take n = function
  | _ when n <= 0 -> []
  | [] -> []
  | first :: rest -> first :: take (n - 1) rest

let rank ~color_weight ~labels ~drawing ~stroke_colors shapes =
  if not (Float.is_finite color_weight)
     || color_weight < 0. || color_weight > 1.
  then invalid_arg "Hybrid_color.rank: color_weight must be between 0 and 1";
  if List.exists (fun (_, score) -> not (Float.is_finite score) || score < 0.) shapes
  then invalid_arg "Hybrid_color.rank: shape scores must be finite and nonnegative";
  if shapes = [] || Drawing.is_empty drawing || color_weight = 0. then shapes
  else
    let weights = ink_weights drawing stroke_colors in
    let coverage = List.fold_left (fun sum (_, x) -> sum +. x) 0. weights in
    if coverage = 0. then shapes
    else
      let color_contribution = color_weight *. coverage in
      let shape_contribution = 1. -. color_contribution in
      let candidates =
        List.sort_uniq String.compare (labels @ List.map fst shapes)
      in
      let shape_score label =
        match List.assoc_opt label shapes with
        | Some score -> score
        | None -> 0.
      in
      let scored =
        List.map
          (fun label ->
            ( label,
              (shape_contribution *. shape_score label)
              +. (color_weight *. matching_ink_fraction label weights) ))
          candidates
      in
      scored
      |> List.filter (fun (_, score) -> score > 0.)
      |> List.sort (fun (a, ascore) (b, bscore) ->
             let by_score = Float.compare bscore ascore in
             if by_score <> 0 then by_score
             else
               let by_shape =
                 Int.compare
                   (shape_position a 0 shapes)
                   (shape_position b 0 shapes)
               in
               if by_shape <> 0 then by_shape else String.compare a b)
      |> take 3
