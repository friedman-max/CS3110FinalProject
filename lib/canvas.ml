open Graphics

let scale = 2
let text_height = 76
let pen_width = 4 * scale
let time_bar_height = 4

type layout = { width : int; height : int; side : int; x : int; y : int }

let window_size () = (size_x (), size_y ())

let layout () =
  let width, height = window_size () in
  let side = max 1 (min width (height - text_height)) in
  {
    width;
    height;
    side;
    x = (width - side) / 2;
    y = max 0 ((height - text_height - side) / 2);
  }

let canvas_bg = rgb 250 250 248
let ink = rgb 45 45 45
let strip_bg = rgb 232 232 228
let border_color = rgb 190 190 182
let cursor_color = rgb 70 130 200
let good_color = rgb 40 150 70
let bad_color = rgb 190 60 60
let subtitle_color = rgb 95 92 85
let displayed_text = ref ""
let bar_fraction = ref None

(* Color metadata stays separate from [Drawing.t] so preprocessing and saved
   player references remain grayscale. *)
let stroke_colors : Hybrid_color.color list ref = ref []
let pen_color = ref Hybrid_color.Black
let palette_visible = ref false
let last_stroke_colors () = !stroke_colors

let graphics_color = function
  | Hybrid_color.Black -> ink
  | Hybrid_color.Red -> rgb 224 44 44
  | Hybrid_color.Green -> rgb 35 153 67
  | Hybrid_color.Blue -> rgb 44 96 224
  | Hybrid_color.Yellow -> rgb 230 171 12
  | Hybrid_color.Brown -> rgb 135 84 39
  | Hybrid_color.Orange -> rgb 237 120 31

let reset_palette () =
  stroke_colors := [];
  pen_color := Hybrid_color.Black

let open_window () =
  open_graph
    (Printf.sprintf " %dx%d" (Drawing.width * scale)
       ((Drawing.height * scale) + text_height));
  set_window_title "QuickSketch";
  auto_synchronize false;
  displayed_text := "";
  bar_fraction := None

let close_window () = try close_graph () with Graphic_failure _ -> ()

let to_screen area (x, y) =
  ( area.x + (x * area.side / Drawing.width),
    area.y + (y * area.side / Drawing.height) )

let draw_stroke area stroke =
  match List.map (to_screen area) stroke with
  | [] -> ()
  | [ (x, y) ] -> fill_circle x y (pen_width / 2)
  | (x, y) :: rest as points ->
      moveto x y;
      List.iter (fun (x, y) -> lineto x y) rest;
      List.iter (fun (x, y) -> fill_circle x y (pen_width / 2)) points

let draw_cursor area point =
  let x, y = to_screen area point in
  set_color cursor_color;
  draw_circle x y ((pen_width / 2) + 3)

let time_bar_color fraction =
  if fraction > 0.5 then rgb 95 165 95
  else if fraction > 0.15 then rgb 215 165 60
  else rgb 195 75 70

let draw_time_bar area ~y fraction =
  let fraction = max 0. (min 1. fraction) in
  set_color (time_bar_color fraction);
  fill_rect area.x y
    (int_of_float (float_of_int area.side *. fraction))
    time_bar_height

let draw_strip area =
  let canvas_top = area.y + area.side in
  let bar_height =
    match !bar_fraction with Some _ -> time_bar_height | None -> 0
  in
  let content_top = canvas_top + text_height - bar_height in
  set_color strip_bg;
  fill_rect area.x (canvas_top + 1) area.side (text_height - 1);
  (match !bar_fraction with
  | None -> ()
  | Some fraction -> draw_time_bar area ~y:content_top fraction);
  set_color ink;
  let lines = String.split_on_char '\n' !displayed_text in
  let lines =
    if !palette_visible then
      lines
      @ [
          Printf.sprintf "1:Blk 2:Red 3:Grn 4:Blu 5:Yel 6:Brn 7:Org | Pen: %s"
            (Hybrid_color.name !pen_color);
        ]
    else lines
  in
  let _, line_height = text_size "Ag" in
  List.iteri
    (fun index line ->
      moveto (area.x + 8) (content_top - ((index + 1) * (line_height + 4)));
      draw_string line)
    lines

let render ?cursor drawing =
  let area = layout () in
  set_color canvas_bg;
  fill_rect 0 0 area.width area.height;
  let rec draw_strokes colors = function
    | [] -> ()
    | stroke :: rest ->
        let color, remaining =
          match colors with
          | color :: colors -> (color, colors)
          | [] -> (Hybrid_color.Black, [])
        in
        set_color (graphics_color color);
        draw_stroke area stroke;
        draw_strokes remaining rest
  in
  set_line_width pen_width;
  draw_strokes !stroke_colors (Drawing.strokes drawing);
  set_line_width 1;
  set_color border_color;
  draw_rect area.x area.y (area.side - 1) area.side;
  (match cursor with None -> () | Some point -> draw_cursor area point);
  draw_strip area;
  synchronize ()

let show_text text =
  displayed_text := text;
  bar_fraction := None;
  draw_strip (layout ());
  synchronize ()

let show_timed_text text ~fraction =
  displayed_text := text;
  bar_fraction := Some fraction;
  draw_strip (layout ());
  synchronize ()

type emphasis = Neutral | Good | Bad

let emphasis_color = function
  | Neutral -> ink
  | Good -> good_color
  | Bad -> bad_color

let draw_screen ~title ~emphasis subtitle =
  let window_width, window_height = window_size () in
  set_color canvas_bg;
  fill_rect 0 0 window_width window_height;
  let lines = (title, true) :: subtitle in
  let _, line_height = text_size "Ag" in
  let line_gap = line_height + 10 in
  let block_height = List.length lines * line_gap in
  let max_width =
    List.fold_left
      (fun width (line, _) -> max width (fst (text_size line)))
      0 lines
  in
  let padding_x = 28 and padding_y = 20 in
  let box_width = max_width + (2 * padding_x) in
  let box_height = block_height + (2 * padding_y) in
  let box_x = max 0 ((window_width - box_width) / 2) in
  let box_y = max 0 ((window_height - box_height) / 2) in
  let box_width = min box_width window_width in
  let box_height = min box_height window_height in
  set_color strip_bg;
  fill_rect box_x box_y box_width box_height;
  set_color border_color;
  draw_rect box_x box_y (max 0 (box_width - 1)) (max 0 (box_height - 1));
  let top = box_y + box_height - padding_y - line_height in
  List.iteri
    (fun index (line, bold) ->
      let line_width, _ = text_size line in
      let x = max (box_x + 8) ((window_width - line_width) / 2) in
      let y = top - (index * line_gap) in
      set_color (if index = 0 then emphasis_color emphasis else subtitle_color);
      moveto x y;
      draw_string line;
      if bold then (
        moveto (x + 1) y;
        draw_string line))
    lines;
  synchronize ()

let redraw_screen = ref ignore

let show_screen ~title ?(emphasis = Neutral) subtitle =
  displayed_text := "";
  bar_fraction := None;
  let redraw () = draw_screen ~title ~emphasis subtitle in
  redraw_screen := redraw;
  redraw ()

let read_screen_key () =
  let rec wait previous_size =
    let status = wait_next_event [ Poll ] in
    let current_size = window_size () in
    if current_size <> previous_size then !redraw_screen ();
    if status.keypressed then read_key ()
    else (
      Unix.sleepf 0.02;
      wait current_size)
  in
  wait (window_size ())

type drawing_result =
  | Submitted of Drawing.t
  | Timed_out of Drawing.t
  | Skipped
  | Quit

type drawing_event = Input of status | Deadline

let remove_last_color colors =
  match List.rev colors with [] -> [] | _ :: rest -> List.rev rest

(** [undo_last_stroke drawing] removes the most recently drawn stroke. *)
let undo_last_stroke drawing =
  match List.rev (Drawing.strokes drawing) with
  | [] -> drawing
  | _ :: remaining -> Drawing.of_strokes (List.rev remaining)

let point_in_canvas area x y =
  let local_x = x - area.x and local_y = y - area.y in
  let inside =
    0 <= local_x && local_x < area.side && 0 <= local_y && local_y < area.side
  in
  let point =
    (local_x * Drawing.width / area.side, local_y * Drawing.height / area.side)
  in
  (inside, point)

let rec loop ~next ~allow_skip drawing down cursor previous_area =
  let continue = loop ~next ~allow_skip in
  match next drawing with
  | Deadline -> Timed_out (Drawing.end_stroke drawing)
  | Input status when status.keypressed -> (
      match status.key with
      | 'c' | 'C' ->
          stroke_colors := [];
          let cleared = Drawing.clear drawing in
          render ?cursor cleared;
          continue cleared status.button cursor (layout ())
      | 'u' | 'U' ->
          let undo = undo_last_stroke drawing in
          if
            List.length (Drawing.strokes undo)
            < List.length (Drawing.strokes drawing)
          then stroke_colors := remove_last_color !stroke_colors;
          render undo;
          continue undo false None (layout ())
      | '\r' | '\n' ->
          if Drawing.is_empty drawing then
            continue drawing down cursor previous_area
          else Submitted (Drawing.end_stroke drawing)
      | ('s' | 'S') when allow_skip -> Skipped
      | '\027' | 'q' | 'Q' -> Quit
      | key when !palette_visible -> (
          match Hybrid_color.color_of_key key with
          | None -> continue drawing down cursor previous_area
          | Some selected ->
              pen_color := selected;
              let ended = Drawing.end_stroke drawing in
              render ended;
              continue ended false None (layout ()))
      | _ -> continue drawing down cursor previous_area)
  | Input status ->
      let area = layout () in
      let in_canvas, point =
        point_in_canvas area status.mouse_x status.mouse_y
      in
      let previous_cursor = cursor in
      let cursor = if in_canvas then Some point else None in
      let drawing' =
        if area <> previous_area && down then Drawing.end_stroke drawing
        else
          match (status.button, down) with
          | true, false when in_canvas ->
              if !palette_visible then
                stroke_colors := !stroke_colors @ [ !pen_color ];
              Drawing.start_stroke point drawing
          | true, true -> Drawing.add_point point drawing
          | false, true -> Drawing.end_stroke drawing
          | _ -> drawing
      in
      if
        drawing' != drawing || cursor <> previous_cursor
        || area <> previous_area
      then render ?cursor drawing';
      continue drawing' status.button cursor area

let get_drawing ~prompt =
  palette_visible := false;
  reset_palette ();
  show_text prompt;
  render Drawing.empty;
  let next _ =
    Input
      (wait_next_event [ Button_down; Button_up; Mouse_motion; Key_pressed ])
  in
  try
    match loop ~next ~allow_skip:false Drawing.empty false None (layout ()) with
    | Submitted drawing -> Some drawing
    | Timed_out _ | Skipped | Quit -> None
  with Graphic_failure _ -> None

let get_timed_drawing ~prompt ~allow_skip ~time_limit =
  if not (Float.is_finite time_limit && time_limit > 0.) then
    invalid_arg
      "Canvas.get_timed_drawing: time_limit must be finite and positive";
  palette_visible := true;
  reset_palette ();
  try
    let shown = ref (ceil time_limit) in
    show_timed_text (prompt !shown) ~fraction:1.;
    render Drawing.empty;
    let deadline = Unix.gettimeofday () +. time_limit in
    let remaining () =
      max 0. (min time_limit (deadline -. Unix.gettimeofday ()))
    in
    let time_left = ref time_limit in
    let last_bar_update = ref (Unix.gettimeofday ()) in
    let next _ =
      Unix.sleepf (min 0.02 (remaining ()));
      let status = wait_next_event [ Poll ] in
      let status =
        if status.keypressed then { status with key = read_key () } else status
      in
      time_left := remaining ();
      if !time_left = 0. then Deadline
      else
        let seconds = ceil !time_left in
        let now = Unix.gettimeofday () in
        if seconds <> !shown then (
          shown := seconds;
          show_timed_text (prompt seconds) ~fraction:(!time_left /. time_limit);
          last_bar_update := now)
        else if now -. !last_bar_update >= 0.04 then (
          show_timed_text (prompt seconds) ~fraction:(!time_left /. time_limit);
          last_bar_update := now);
        Input status
    in
    let result = loop ~next ~allow_skip Drawing.empty false None (layout ()) in
    palette_visible := false;
    bar_fraction := None;
    (result, !time_left)
  with Graphic_failure _ ->
    palette_visible := false;
    bar_fraction := None;
    (Quit, 0.)

let show_result ~target ~guesses ~correct =
  let verdict = if correct then "Correct!" else "Not quite." in
  let guess_text =
    match guesses with [] -> "(none)" | guesses -> String.concat ", " guesses
  in
  show_text
    (Printf.sprintf "Target: %s - %s\nGuesses: %s  (press a key)" target verdict
       guess_text);
  try ignore (wait_next_event [ Key_pressed ]) with Graphic_failure _ -> ()
