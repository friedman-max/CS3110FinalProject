(** The game window: a drawing area where the player sketches with the mouse,
    plus a text strip for prompts and results.

    This module is a thin layer over the [graphics] library. It translates mouse
    and keyboard events into calls on {!Drawing} and redraws the screen; it
    holds no game logic, so the rules for strokes, clearing and submitting can
    be tested through {!Drawing} without opening a window.

    The square drawing area centers in the available window space and resizes
    with the window without changing drawing coordinates. Timed rounds show a
    draining progress bar, a cursor ring, and the selected pen color.

    Controls while drawing:
    - hold the left mouse button and move: draw a stroke
    - [c]: clear the drawing
    - [u]: undo the latest stroke
    - [Esc] or [q]: quit
    - during timed game rounds, [1]..[7]: black, red, green, blue, yellow,
      brown, orange; changing color starts a new stroke *)

val scale : int
(** On-screen magnification of the drawing area (2 means a 560x560 area for a
    280x280 drawing). Change this to resize the window. *)

val text_height : int
(** Height in pixels of the text strip above the drawing area. *)

val open_window : unit -> unit
(** [open_window ()] opens the game window, sized ([scale] * [Drawing.width]) x
    ([scale] * [Drawing.height] + [text_height]). Must be called before any
    other function in this module. Raises [Graphics.Graphic_failure] if no
    display is available (for example, XQuartz not installed or not running on
    macOS). *)

val close_window : unit -> unit
(** [close_window ()] closes the game window. Does nothing if it is not open. *)

val render : ?cursor:Drawing.point -> Drawing.t -> unit
(** [render ?cursor d] redraws [d], rounded strokes, the canvas border, optional
    cursor ring, and the current text strip. *)

val show_text : string -> unit
(** [show_text s] replaces the contents of the text strip with [s]. *)

type emphasis =
  | Neutral
  | Good
  | Bad  (** Visual tone for the title of a {!show_screen} card. *)

val show_screen :
  title:string -> ?emphasis:emphasis -> (string * bool) list -> unit
(** [show_screen ~title ?emphasis lines] displays a centered card with [title]
    and secondary [(text, bold)] lines. The title color reflects [emphasis]. *)

val read_screen_key : unit -> char
(** [read_screen_key ()] waits for a key and redraws the current card if the
    window is resized. *)

val get_drawing : prompt:string -> Drawing.t option
(** [get_drawing ~prompt] shows [prompt] in the text strip (e.g.
    ["Draw: cat   [Enter] submit  [c] clear"]), starts from an empty drawing,
    and runs the input loop until the player submits or quits. Returns [Some d]
    with the submitted, non-empty drawing [d], or [None] if the player quit
    (including closing the window). Any stroke in progress at submission is
    finished first. *)

type drawing_result =
  | Completed of Drawing.t
  | Timed_out of Drawing.t
  | Skipped
  | Quit

val get_live_drawing :
  on_second:(Drawing.t -> bool) ->
  prompt:(float -> string) ->
  allow_skip:bool ->
  time_limit:float ->
  drawing_result * float
(** Draw with a deadline in seconds. Calls [on_second] with the current sketch
    each second before the deadline. A [true] response returns [Completed]. The
    prompt receives the displayed seconds remaining, rounded up. [C] clears and
    [U] removes the most recent stroke. [S] skips if [allow_skip] is true.
    Expiry returns the drawing so far, including any stroke in progress. The
    second result is the time remaining when input ended. Closing the window
    returns [Quit]. The limit must be finite and positive. *)

val last_stroke_colors : unit -> Hybrid_color.color list
(** [last_stroke_colors ()] returns the pen color used for each stroke in the
    most recent timed drawing, oldest first. The list remains available after
    [get_live_drawing] returns, until the next drawing begins. This metadata is
    deliberately separate from [Drawing.t], so the grayscale preprocessing,
    saved personal references, and existing drawing tests stay unchanged. *)

val show_result : target:string -> guesses:string list -> correct:bool -> unit
(** [show_result ~target ~guesses ~correct] shows the round's outcome in the
    text strip: the target category, the guesses in ranked order (best first),
    and whether the round was won. Then it waits for any key press before
    returning, so the player can read it. [guesses] may be empty. *)
