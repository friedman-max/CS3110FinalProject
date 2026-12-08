# QuickSketch — Hybrid Shape and Color Recognition

**Owner:** Oded Harazi
**Extension:** Color-aware drawing and a source-weighted k-NN + color fusion engine

## Overview

This extension adds selectable pen colors to the graphical game and combines
color information with the existing **shape classifier**. It builds on the
original k-NN and persistent, username-specific weighted k-NN without replacing
or modifying either algorithm.

Google Quick, Draw! reference images are grayscale, so this is a **hybrid
heuristic**, not a supervised model trained on colored Google examples. The
engine uses shape votes from the existing classifier and a small set of
hand-selected category-color associations. Color helps break ambiguities; it is
not supposed to overpower a confident shape prediction.

## Implementation

- `lib/hybrid_color.ml` / `.mli` — pure recognition engine. Defines colors,
  measures colored-ink proportions by stroke length, associates colors with
  the 15 categories, and combines shape and color scores.
- `lib/canvas.ml` / `.mli` — minimal input/display integration. Shows colored
  strokes and records each stroke's selected pen color without altering the
  `Drawing.t` representation or preprocessing.
- `bin/play.ml` — feeds existing source-weighted k-NN guesses and the captured
  stroke colors to the new engine. The only decision-layer change is the call to
  the hybrid engine after computing shape scores.
- `test/test_hybrid_color.ml` — OUnit tests for palette behavior, ink weighting,
  ranking, fallback to original scores, and invalid inputs.
- `bin/demo_hybrid_color.ml` — small, dataset-free demonstration of fusion.
- `bin/dune` and `test/dune` — register the additional demo and test.

The teammate-owned `Drawing`, `Preprocess`, `Knn`, `Personalized_knn`, `Game`,
`Scoring`, and data-preparation modules are unchanged.

## Controls

During a timed drawing round, press **1 through 7** to change the pen color:

| Key | Pen color |
| --- | --- |
| 1 | Black (default) |
| 2 | Red |
| 3 | Green |
| 4 | Blue |
| 5 | Yellow |
| 6 | Brown |
| 7 | Orange |

The current color and shortcuts appear in the prompt strip. Each stroke keeps
its own color even after the pen selection changes. `C` still clears the whole
drawing; Enter submits, S skips (when allowed), and Q quits. The pen starts
black in each round.

## Recognition and Weighting

1. Convert strokes to the same **28×28 grayscale shape features** used before.
2. Run the existing personalized source-weighted k-NN (`personal_weight=2.0`)
   if the player has saved references; otherwise run the baseline k-NN (`k=3`).
3. Measure each colored stroke's geometric length. Normalize the six nonblack
   colors by **total ink length**, including black, so small colored details
   have proportionally small influence.
4. Compare the observed colors to the hand-selected associations for each
   of the 15 known categories.
5. Combine the shape-vote score and color evidence with default
   `color_weight=0.25`:

   `hybrid(label) = (1 - 0.25 * colored_coverage) * shape_score(label) + 0.25 * matching_colored_ink_fraction(label)`

6. Rank all candidate labels using the hybrid score and return the top three.
   Candidate labels include the 15 game categories plus any existing shape
   predictions.

**Example:** An ambiguous sketch with 50% dog and 50% tree shape votes has
both classes tied when drawn in black. Drawn entirely in green, its hybrid
scores are dog = 0.375 and tree = 0.625, so tree ranks first.

**Backward compatibility:** If the sketch is entirely black (or color metadata
is absent), the hybrid engine returns the shape guesses **exactly unchanged**.
Nothing about the original 5- or 15-category grayscale accuracy benchmark is
changed by this extension.

## Running and Testing

After generating the same expanded game dataset as before:

```bash
python3 scripts/prepare_quickdraw.py --game --train 1000
dune build
dune test --force
dune exec bin/demo_hybrid_color.exe
dune exec bin/play.exe
```

To tune the effect, edit `~color_weight:0.25` in `bin/play.ml`. A weight of
`0.0` disables the color adjustment; `1.0` gives it its maximum possible
influence, and is generally not recommended for gameplay.

## Synthetic Color Accuracy Benchmark

To evaluate whether color can improve recognition, I added a standalone benchmark using the **same 375 held-out Google Quick, Draw! images** from the earlier 15-category accuracy evaluation. It uses 15,000 training references (1,000 per category), the original k-NN classifier, and a default color weight of 0.25.

Because Google's reference images contain no color, the benchmark artificially assigns color metadata and compares four conditions:

- **Shape-only / black ink:** Original classifier with no color influence.
- **Label-informed colors:** Colors chosen to match each image's actual category.
- **Shuffled colors:** Colors randomly reassigned among drawings, serving as a control.
- **75% label-informed colors:** A simulation mixing 75% category-appropriate colors with 25% shuffled assignments.

Run the benchmark using:

```bash
dune exec bin/demo_synthetic_color_accuracy.exe
```

### Overall Results

| Test condition | Correct | Accuracy |
| --- | ---: | ---: |
| Shape-only / black ink | 300/375 | 80.0% |
| Label-informed colors | 311/375 | 82.9% |
| Shuffled colors (20 trials) | 301.2/375 average | 80.3% |
| 75% label-informed (20 trials) | 308.4/375 average | 82.2% |

With fully label-informed colors, the hybrid classifier corrected **11 previously incorrect predictions** without harming any initially correct predictions. This increased accuracy from 80.0% to 82.9%, an improvement of **2.9 percentage points**.

The shuffled-color control averaged 80.3%, with results ranging from 297 to 305 correct predictions. This suggests that arbitrary color information provides little benefit in this experiment.

### Per-Category Results

| Category | Shape-only | Label-informed hybrid |
| --- | ---: | ---: |
| Cat | 16/25 | 16/25 |
| Tree | 15/25 | 16/25 |
| House | 22/25 | 22/25 |
| Bicycle | 19/25 | 20/25 |
| Airplane | 18/25 | 21/25 |
| Dog | 9/25 | 11/25 |
| Fish | 23/25 | 24/25 |
| Flower | 22/25 | 22/25 |
| Apple | 24/25 | 25/25 |
| Clock | 24/25 | 24/25 |
| Chair | 20/25 | 20/25 |
| Star | 20/25 | 20/25 |
| Umbrella | 24/25 | 24/25 |
| Guitar | 25/25 | 25/25 |
| Car | 19/25 | 21/25 |
| **Overall** | **300/375 (80.0%)** | **311/375 (82.9%)** |

### Interpretation

The results demonstrate that **color information can change predictions in beneficial ways when the colors correlate with the correct object category**. Airplane, dog, and car showed some of the largest improvements.

However, the label-informed condition uses the correct categories to choose the synthetic colors. This introduces answer leakage, so the 82.9% result is an optimistic simulation, **not a measured real-world accuracy improvement**.

A stronger evaluation would require genuinely colored, independently labeled player sketches. The synthetic benchmark instead demonstrates the hybrid algorithm's potential, backward compatibility, and sensitivity to informative versus uninformative color signals.


## Limitations

- Color associations are **semantic, manually selected priors**, not learned
  from colored training images. For instance, green favors tree/apple/flower,
  and brown favors dog/cat/tree/chair/guitar. Real objects can have any color,
  so the hybrid may also introduce errors.
- Saved personal references remain **grayscale shape features only**. Colors
  affect current recognition but are **not yet persisted** in player profiles.
- Existing benchmark results (90.4% with 5 categories; 80.0% with 15
  categories) measure shape-only recognition on Google's grayscale examples.
  A new labeled collection of **colored** player drawings would be needed to
  measure the accuracy of this hybrid feature quantitatively.
- The ranking values are not calibrated probabilities.

## AI Usage

Note by Oded: I used ChatGPT to design and implement the new hybrid color
engine, connect pen colors to recognition with minimal drawing/UI changes,
write specifications and OUnit tests, and document the system. I ran the
benchmark locally, reviewed the measured results, and am responsible
for final gameplay validation and team review.
