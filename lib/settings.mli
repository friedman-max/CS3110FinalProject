(** User-selectable game settings. *)

type t = { rounds : int; time_seconds : int }
(** A game length and the number of seconds allowed for each drawing. *)

val time_choices : int list
(** [time_choices] is the supported list of round lengths, in seconds. *)

val rounds_choices : word_count:int -> int list
(** [rounds_choices ~word_count] lists round counts from one through the smaller
    of ten and [word_count]. It is empty when [word_count] is not positive. *)

val default : Config.t -> t
(** [default config] is the available choice nearest to [config.rounds] and
    [config.time_limit]. *)

val next_rounds : word_count:int -> t -> t
(** [next_rounds ~word_count settings] advances to the next round-count choice,
    wrapping to the first. If there are no choices, [settings] is unchanged. *)

val next_time : t -> t
(** [next_time settings] advances to the next time choice, wrapping to the
    first. *)

val to_config : Config.t -> t -> Config.t
(** [to_config config settings] updates only [rounds] and [time_limit]. *)

val describe : t -> string
(** [describe settings] is a short description such as ["5 rounds · 20s"]. *)
