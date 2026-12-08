open Quicksketch

(* No graphics or downloaded data required. Feed the same ambiguous shape
   scores into the hybrid engine with and without colored pen strokes. *)
let show name xs =
  Printf.printf "%s: %s\n" name
    (String.concat ", "
       (List.map
          (fun (label, score) -> Printf.sprintf "%s (%.3f)" label score)
          xs))

let () =
  let drawing = Drawing.of_strokes [ [ (1, 1); (20, 20) ] ] in
  let shapes = [ ("dog", 0.5); ("tree", 0.5) ] in
  let fuse color =
    Hybrid_color.rank ~color_weight:0.25 ~labels:[ "dog"; "tree" ] ~drawing
      ~stroke_colors:[ color ] shapes
  in
  show "Shape-only" shapes;
  show "Black pen (unchanged)" (fuse Hybrid_color.Black);
  show "Green pen (tree promoted)" (fuse Hybrid_color.Green)
