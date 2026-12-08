(** Settings-specific local game scores. *)

type entry = {
  player : string;
  score : int;
  correct : int;
  rounds : int;
  time_seconds : int;
  played_at : float;
}
(** One completed game and the settings used for it. *)

val filename_for_user : string -> (string, string) result
(** [filename_for_user username] is the high-score file for a valid QuickSketch
    username. *)

val of_game :
  player:string -> settings:Settings.t -> played_at:float -> Game.state -> entry
(** [of_game ~player ~settings ~played_at game] records a completed game.
    [played_at] is Unix time. The game must be in its final phase. *)

val best : rounds:int -> time_seconds:int -> entry list -> entry option
(** [best ~rounds ~time_seconds entries] is the highest score among entries with
    exactly those settings. Ties select the earliest [played_at]. *)

val is_new_best : entry -> entry list -> bool
(** [is_new_best entry entries] is true if [entry] strictly exceeds the previous
    best for its settings. *)

val to_line : entry -> string
(** [to_line entry] serializes an entry as one tab-separated row. Tabs and
    newline characters are removed from [player]. *)

val of_line : string -> entry option
(** [of_line line] parses one valid tab-separated entry, or returns [None] if
    the row is malformed or contains invalid values. *)

val parse : string -> entry list * int
(** [parse contents] returns valid entries and the number of malformed lines.
    Blank lines and lines beginning with [#] are ignored. *)

val serialize : entry list -> string
(** [serialize entries] writes a version header followed by each entry. *)

val load : string -> entry list * int
(** [load filename] reads entries and a malformed-line count. A missing or
    unreadable file returns [([], 0)]. *)

val save : string -> entry list -> (unit, string) result
(** [save filename entries] atomically writes entries, creating parent
    directories as needed. *)

val reset : string -> (unit, string) result
(** [reset filename] removes the score file if it exists. *)
