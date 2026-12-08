(** Pure color-and-shape fusion for QuickSketch recognition.

    Google's Quick, Draw! bitmaps contain grayscale pixels, so they cannot
    supply reliable training colors. This module instead combines an existing
    k-NN shape-vote distribution with transparent, hand-selected category-color
    associations. All logic is pure; it does not depend on {!Graphics} or change
    {!Drawing}, {!Preprocess}, {!Knn}, or {!Personalized_knn}.

    Color is a *heuristic*, not a trained probability or a claim about what a
    category must look like. A sketch drawn entirely in black retains exactly
    the original shape classifier's ordering and scores. *)

type color =
  | Black
  | Red
  | Green
  | Blue
  | Yellow
  | Brown
  | Orange
      (** The available pen colors. [Black] contributes to shape but has no
          semantic color bonus; this preserves behavior for users who do not
          choose colors. *)

val color_of_key : char -> color option
(** [color_of_key c] maps keys ['1'] through ['7'] to, respectively, black, red,
    green, blue, yellow, brown, and orange. Other keys give [None]. *)

val name : color -> string
(** [name c] is the human-readable name of [c], for the palette display. *)

val ink_weights : Drawing.t -> color list -> (color * float) list
(** [ink_weights drawing colors] measures each stroke's approximate length and
    returns fractions of the *total* ink length for the six nonblack colors.
    [colors] is aligned with [Drawing.strokes drawing], oldest first. Any
    missing colors default to black; excess colors are ignored. Each segment
    contributes its Euclidean length, and a single-point stroke contributes one
    unit. Only colors with nonzero weight appear in the output. Therefore the
    returned fractions sum to at most 1; the remainder is black ink. *)

val rank :
  color_weight:float ->
  labels:string list ->
  drawing:Drawing.t ->
  stroke_colors:color list ->
  (string * float) list ->
  (string * float) list
(** [rank ~color_weight ~labels ~drawing ~stroke_colors shapes] combines shape
    scores from baseline or personalized k-NN with color evidence and returns at
    most three labels in decreasing hybrid score order.

    The proportion of nonblack ink is [coverage]. Each label receives:

    [(1 - color_weight * coverage) * shape_score + color_weight *
     matching_colored_ink_fraction]

    where the second term measures the fraction of total ink whose color is in
    the label's hand-selected color associations. Candidate labels are the union
    of [labels] and the shape-predicted labels, so a color-supported category
    can enter the top three even if it had no shape votes.

    Requires: [color_weight] is finite and within [[0, 1]], and shape scores are
    finite and nonnegative. Violations raise [Invalid_argument]. If [shapes] is
    empty, [drawing] is empty, or there is no nonblack ink, returns [shapes]
    *unchanged*. The function does not mutate its arguments. These scores are
    heuristic ranking values, not calibrated probabilities. *)
