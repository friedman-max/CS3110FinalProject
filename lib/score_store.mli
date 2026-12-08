(** Local persistence for a player's last and best completed-game scores. *)

type record = {
  games_played : int;
  last_score : int option;
  best_score : int option;
}
(** A player's score history. A new profile has no last or best score. *)

type update = { previous : record; current : record; is_new_best : bool }
(** The score history before and after recording a game. *)

val filename_for_user : string -> (string, string) result
(** [filename_for_user name] is the local score-history path for a valid
    QuickSketch username. The username rules match saved drawing profiles. *)

val load : string -> (record, string) result
(** [load filename] reads a score history. A missing file means a new profile;
    malformed content returns an error. *)

val finish_game : filename:string -> score:int -> (update, string) result
(** [finish_game ~filename ~score] records the completed game, preserving the
    highest score and updating the last score. Negative scores are rejected. The
    update reports whether [score] is a new personal best. *)

val reset : string -> (unit, string) result
(** [reset filename] removes the score history if present. *)
