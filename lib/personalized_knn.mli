(** Source-weighted nearest-neighbor recognition.

    This is a separate experiment: the original {!Knn.predict} implementation,
    its public interface, and its tests remain unchanged. Both reference lists
    use the same 28x28 feature representation. *)

type prediction = {
  label : string;
  score : float;
  nearest_distance : float;
  supporting_neighbors : int;
}
(** A category represented among the selected neighbors. [score] is its share of
    the total weighted vote (not a calibrated probability). Distances are
    ordinary Euclidean distances; [supporting_neighbors] counts references,
    regardless of their weights. *)

type error = Invalid_personal_weight of float | Knn_error of Knn.error

val error_to_string : error -> string
(** Explain an invalid multiplier or a baseline k-NN validation error. *)

val predict :
  k:int ->
  personal_weight:float ->
  general:Knn.sample list ->
  personal:Knn.sample list ->
  float array ->
  (prediction list, error) result
(** [predict ~k ~personal_weight ~general ~personal query] sorts all general and
    player-saved examples by squared Euclidean distance, picks the closest
    [min k total_examples] references, and sums their votes by label. Each
    general reference votes with weight 1; each saved reference votes with
    weight [personal_weight]. Scores are normalized by the total selected vote
    weight. Rank by descending score, nearest supporting distance, then label.

    [personal_weight] must be finite and within [1, 10]. An exact distance/label
    tie selects a personal reference before a general one. With [personal = []]
    the ranking and scores are the same as baseline [Knn.predict]. Invalid [k],
    labels, feature vectors and distance overflow return [Knn_error]. Neither
    input list nor any feature array is mutated. This is SOURCE-weighting, not
    Madhav's inverse-distance weighting. *)
