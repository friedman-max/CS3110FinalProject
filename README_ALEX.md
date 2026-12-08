# QuickSketch — Game Loop, Scoring and Drivers

**Owner:** Alex Chen

## Overview

This contribution is the game logic that sits between the drawing canvas and
the k-NN classifier. It decides which word to draw, runs the clock, scores each
round, and keeps the history for the final summary.

The rules are pure OCaml with no I/O. The game is a value of type `Game.state`,
and a driver feeds it events through `Game.update`. This module reads no clock
and uses no global randomness. Time arrives as `Tick` events, and the word order
is fixed when the game is created, so the whole game can be tested without a
window.

## Implementation

- `lib/config.mli` — game settings: rounds, time limit, point values, whether
  skipping is allowed, and the word list. `Config.default` is 5 rounds of 20
  seconds over the five dataset categories.
- `lib/scoring.mli` — the scoring rules (see below), label matching, and
  accuracy.
- `lib/game.mli` — the state machine: phases, events, `init`, `update`,
  `shuffle`, and `summary`.
- `lib/stub_classifier.mli` — a text stand-in for the classifier, used only by
  the terminal driver.
- `bin/main.ml` — terminal driver. This is the only file that touches the
  clock, stdin/stdout and randomness.
- `bin/play.ml` — windowed driver. It uses `Canvas` for drawing and `Classifier`
  for live guesses.
- `test/test_scoring.ml` — 39 OUnit tests.
- `test/test_game.ml` — 58 OUnit tests.

## How a round works

The game moves through these phases:

```
Menu -> Prompt -> Drawing -> Judging -> Result -> Prompt ... -> Final
```

| Event | What it does |
|---|---|
| `Start` | Leave the menu and show the first word. |
| `Ready` | The player has seen the word, so start the clock. |
| `Tick dt` | `dt` seconds passed. At 0 seconds left the round moves to `Judging`. |
| `Submit` | The player is done drawing early. |
| `Skip` | Skip the word, for 0 points (only if `allow_skip`). |
| `Guesses gs` | Classifier output, best first. Scores the round. |
| `Next` | Continue from the result screen. |

`Game.update` is total. An event that makes no sense in the current phase
returns the state unchanged. `Final` is terminal, so to play again make a new
state with `Game.init`.

**Live guessing:** while the player is drawing, a `Guesses` event whose top
guess matches the word ends the round early as `Hit 0`, keeping the time left.

## Scoring

Scoring is in `Scoring.score_round`. The graphical game sends one guess each
second and ends the round on a match. It makes a final guess at timeout. The
shared engine also supports multiple guesses for the terminal driver. With the
default config:

| Result | Points |
|---|---|
| AI's first guess is right | 100, plus up to 50 time bonus (scaled by time left) |
| Target is the AI's 2nd or 3rd guess | 25, no time bonus |
| Not in the top three, no guesses, or skipped | 0 |

Labels are compared case-insensitively and ignoring surrounding whitespace.
`Scoring.accuracy` is the fraction of rounds the AI got on its first guess;
skipped rounds count as played.

## Running

From the project root, after following [`INSTALL.md`](INSTALL.md):

```bash
dune build
dune test --force
```

### Windowed game

Needs the dataset and a working display (XQuartz on macOS). See
[`INSTALL.md`](INSTALL.md) for setup.

```bash
python3 scripts/prepare_quickdraw.py   # only if data/quickdraw_demo.tsv is missing
dune exec bin/play.exe
```

Controls: **Enter** to continue between screens, **mouse drag** to draw,
**1–7** to choose a pen color, **C** to clear, **U** to undo a stroke,
**S** to skip, and **Q** to quit. The game guesses automatically while you draw.

### Terminal game

No window or dataset is needed. The player "draws" by typing the word, and
`Stub_classifier` turns that into guesses in the same format as
`Classifier.guess`.

```bash
dune exec bin/main.exe -- [--seed N] [--rounds N] [--time SECONDS]
```

- `--seed N` makes the word order reproducible. Without it, a random seed is
  picked and printed so a game can be replayed.
- `--rounds N` and `--time SECONDS` override the defaults.
- Type `skip` to skip a word and `quit` to leave.

## Using the game from other code

```ocaml
open Quicksketch

let config = Config.default
let words = Game.shuffle (Random.State.make [| 42 |]) config.words
let game = Game.init config ~words
let game = Game.update game Game.Start
```

- `Game.init` raises `Invalid_argument` if the config or word list is invalid,
  for example fewer words than rounds, duplicate words, or a non-positive
  time limit.
- Shuffle the words with `Game.shuffle` before passing them in.
- Every word must be a label in the training data, or the classifier can never
  guess it.
- `Game.summary` returns a text table of finished rounds with the total score,
  correct count and accuracy.
