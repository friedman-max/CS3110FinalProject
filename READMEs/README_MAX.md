# QuickSketch — Drawing Features and Live Gameplay

**Owner:** Max Friedman

## Overview

Max implemented Quick, Draw! TSV loading and preprocessing so reference
drawings and player sketches use the same 784-value representation. He also
implemented live guessing and native fullscreen layout and helped integrate
these features with the team's settings, personalization and scoring.

## Implementation

- `lib/quickdraw_data.ml` loads labeled training and held-out examples.
- `lib/preprocess.ml` converts strokes to grayscale features.
- `bin/play.ml` checks for a guess once per second while drawing, ends the round
  on a match and makes a final guess at timeout.
- `lib/canvas.ml` handles the drawing layout when the window changes size.

## Running and testing

Follow [INSTALL.md](../INSTALL.md), then run `opam exec -- dune test --force`
and `opam exec -- dune exec bin/play.exe`. The loader and classifier tests cover
the shared data boundary. In the native game, draw while the timer runs and
maximize and restore the window to check that the sketch stays aligned.

## AI usage

Max used OpenAI Codex for live guessing, native fullscreen, release
integration, validation checks and report edits.
