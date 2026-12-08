(** Local, opt-in persistence of labeled player sketches. The feature vectors
    are saved as floats, preserving the output of {!Preprocess.features}; the
    Google training/test dataset is never modified. *)

val filename_for_user : string -> (string, string) result
(** [filename_for_user name] constructs the local TSV path for a player. It
    removes outer whitespace, converts ASCII letters to lowercase, and accepts
    only 1..24 characters from [a-z], [0-9], [_] and [-]. Invalid names return
    [Error] instead of creating an unsafe path. Two players entering the same
    normalized username share the same references; different usernames have
    different files. No passwords or user authentication are provided. *)

val max_per_category : int
(** Maximum number of distinct saved drawings per label (50). Oldest entries for
    that category are discarded when the limit is reached. *)

type save_info = { added : bool; total : int; category_count : int }
(** Result of a save. [added] is false when that exact label/vector was already
    stored. The counts describe the file after saving. *)

val load : string -> (Knn.sample list, string) result
(** [load path] reads a two-column TSV of [label] and comma-separated 784
    normalized float values in original save order. A missing file is an empty
    reference set. Malformed files return an error with the offending line. *)

val save :
  filename:string ->
  label:string ->
  features:float array ->
  (save_info, string) result
(** [save ~filename ~label ~features] validates a nonblank label and a
    784-dimensional finite vector in [0,1], ignores an exact duplicate, and
    atomically rewrites the local reference file. It creates the containing
    directory if it does not exist. Existing malformed data is not overwritten.
    The caller is responsible for confirming the intended label with the user;
    it must never use the model's unverified guess as the label. *)
