# Recognition experiments and evaluation

This contribution adds recognition experiments alongside the existing `Knn`
baseline. `Knn.predict` remains unchanged and is included as a comparison row.
I have since extended that initial work with more evaluation support and
connected the team's existing recognition, color, personalization, and game
modules through the graphical game driver. The modules remain separate; the
driver brings them together into one playable game.

`Knn_experiments` compares k values 1, 3, 5, 7, and 9; Euclidean and Manhattan
distance; and uniform and inverse-distance voting. `Evaluation.evaluate` reports
overall and per-category held-out accuracy and average prediction time. The demo
compares k values 1, 3, 5, 7, and 9 with both distance metrics and both voting
rules. It reserves one fifth of each training category for tuning, selects the
most accurate setting there (preferring the baseline on ties), then refits the
selected setting on all training examples and reports it against the baseline
on the separate test split. The held-out test set does not choose the setting.

Prepare the dataset and run the comparison from the project root:

```sh
python3 scripts/prepare_quickdraw.py
dune exec bin/demo_knn_experiments.exe
```

For a larger comparison with 500 training and 100 held-out drawings per
category (2,500 training and 500 test drawings total), prepare a separate file
and pass its path to the same demo:

```sh
python3 scripts/prepare_quickdraw.py \
  --train 500 --test 100 --output data/quickdraw_large.tsv
dune exec bin/demo_knn_experiments.exe -- data/quickdraw_large.tsv
```

The larger split is balanced and uses the same fixed shuffle seed for every
category. The 500 training examples per category provide 400 fitting and 100
tuning examples; the separate 100-per-category test split is used only for the
final baseline-versus-selected comparison. The script downloads the first
requested number of examples from each Quick, Draw! category file, so the split
is reproducible but is not a random sample of Google's full dataset. The
default 100/25 demo remains available unchanged.

The default prepared split contains 100 training and 25 held-out drawings for
each of cat, tree, house, bicycle, and airplane. The demo uses the same
deterministic split for every candidate. Results from the older, untuned demo
on the default split are retained below as a reference; the validation-based
demo prints new final held-out results when it runs.

On the current validation procedure, the baseline k=3 Euclidean/uniform model
classified 80 of 100 tuning examples correctly and remained selected. It then
classified 106 of 125 final held-out examples correctly (84.8%). The final set
was not used to choose parameters. These are preliminary results from a small
sample; run the larger command above before drawing conclusions about the
settings.

The experiment suite covers Manhattan distance, invalid distances, weighted
voting, exact-match handling, invalid k, baseline compatibility, and evaluation
accuracy. The personalization suites cover weighted classification, preserving
baseline behavior without personal references, safe usernames, saving and
reloading, duplicate handling, and per-category storage limits. The settings
and high-score suites cover the pregame choices, score comparisons, file format,
and local persistence. Run all suites with `opam exec -- dune test --force`.
The current test run passes 227 tests across 13 suites. Prediction times compare
configurations on the same machine; they are not formal benchmarks.

## Optional player-specific references

The graphical game asks for a local username and starts personalization ON.
Press **P** on the settings screen, a round prompt, or a result screen to turn
it ON or OFF. When ON, previously saved sketches can affect the top three neighbors
with a 2x vote weight, and each completed, nonblank, non-skipped drawing is
saved using the prompted category. When OFF, gameplay uses the original k=3
classifier and does not save the drawing. The feature vectors stay in
`data/player_drawings_<username>.tsv`, separate from Google's reference data;
the `.gitignore` excludes those personal files. Each profile keeps at most 50
distinct drawings per category. Remove that local file to clear a profile's
learned references.

At the end of a game, `Score_store` records the player's last score and overall
personal best in `data/player_scores_<username>.tsv`. The final screen also
shows the best score for the current settings. Those entries are stored by
round count and time limit in `data/player_highscores_<username>.tsv`, so games
with different settings have separate records. Both files are local and are
excluded from Git. Press **R** on the final screen to reset the score records;
this does not delete saved drawing references.

## Pregame settings and final scores

The graphical game opens with a settings screen. Press **R** to cycle the
number of rounds (from one to at most ten, limited by the available categories),
**T** to cycle the time per round (10, 15, 20, 30, 45, or 60 seconds), **P** to
toggle personal references, **Enter** to start, or **Q** to quit. The screen
shows the best score for the selected round count and time. Settings start at
the configured defaults on a fresh launch; **N** on the final screen replays
with the current settings, while **Enter** returns to the settings screen.

The final screen reports the current score and accuracy, the overall score
history, and the best for that settings combination. A strictly higher score
is marked as a new personal best for those settings. Removing the player's
`player_scores` and `player_highscores` files resets the corresponding score
records.

This work builds on the initial k-NN evaluation contribution: I added
selectable pregame settings and settings-specific score tracking, and
integrated these features with the existing classifier, optional player
references, color ranking, canvas, and game loop. The recognition and
teammate-owned modules remain independently defined.

Oded owns the personalized-memory classifier and persistence modules; this
driver integration exposes his ON/OFF choice during gameplay. Madhav's
validation-based k-NN comparison remains a separate experiment and does not
silently replace the game's baseline settings.

## Color recognition and expanded gameplay

The graphical canvas also supports seven pen choices during timed rounds:
black, red, green, blue, yellow, brown, and orange (keys **1** through **7**).
Oded's `Hybrid_color` module adds a small, hand-selected color prior to the
shape ranking when nonblack ink is used. Black ink leaves the shape-only ranking
unchanged. This is a heuristic, not a learned color model: the Google Quick,
Draw! reference images are grayscale, and the offline synthetic-color demo uses
label-informed colors that must not be presented as real accuracy evidence.

When `data/quickdraw_game.tsv` is present, the game offers 15 categories. The
preparation command is `python3 scripts/prepare_quickdraw.py --game`; it creates
a separate dataset and leaves Madhav's five-category experiment data alone.
Without that download, the game can still run using the included five-category
demo dataset. To prepare and run the full game and its benchmarks:

```sh
python3 scripts/prepare_quickdraw.py --game
opam exec -- dune exec bin/play.exe
opam exec -- dune exec bin/demo_game_accuracy.exe
opam exec -- dune exec bin/demo_synthetic_color_accuracy.exe
```

The synthetic-color benchmark deliberately uses label-informed artificial
colors and is a diagnostic only; it is not evidence of real-player accuracy.
