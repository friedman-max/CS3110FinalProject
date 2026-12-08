type t = { rounds : int; time_seconds : int }

let time_choices = [ 10; 15; 20; 30; 45; 60 ]

let rounds_choices ~word_count =
  List.init (max 0 (min 10 word_count)) (fun index -> index + 1)

let nearest choices value =
  match choices with
  | [] -> value
  | first :: rest ->
      List.fold_left
        (fun best choice ->
          if abs (choice - value) < abs (best - value) then choice else best)
        first rest

let default (config : Config.t) =
  let round_choices = rounds_choices ~word_count:(List.length config.words) in
  let requested_seconds = int_of_float (Float.round config.time_limit) in
  {
    rounds = nearest round_choices config.rounds;
    time_seconds = nearest time_choices requested_seconds;
  }

let next_choice choices current =
  match choices with
  | [] -> current
  | [ only ] -> only
  | first :: _ -> (
      match List.find_index (( = ) current) choices with
      | Some index -> List.nth choices ((index + 1) mod List.length choices)
      | None -> first)

let next_rounds ~word_count settings =
  {
    settings with
    rounds = next_choice (rounds_choices ~word_count) settings.rounds;
  }

let next_time settings =
  {
    settings with
    time_seconds = next_choice time_choices settings.time_seconds;
  }

let to_config (config : Config.t) settings =
  {
    config with
    rounds = settings.rounds;
    time_limit = float settings.time_seconds;
  }

let describe settings =
  Printf.sprintf "%d round%s · %ds" settings.rounds
    (if settings.rounds = 1 then "" else "s")
    settings.time_seconds
