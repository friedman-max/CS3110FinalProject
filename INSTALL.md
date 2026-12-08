# QuickSketch — Installation and Run Guide

QuickSketch is an OCaml graphical drawing game with timed rounds, k-nearest-neighbor (k-NN) sketch recognition, optional personalized recognition, color-assisted guessing, and local score records.

**Run every project command below from the project root:** the folder containing `dune-project`, `bin/`, `lib/`, `test/`, and `data/`. If you received `source.zip`, extract it first and enter the extracted project folder.

## 1. Supported environment and dependencies

- **OCaml:** 5.3.0.
- **Dune:** 3.24 or later.
- **OCaml packages:** `graphics`, `ounit2`, and `dune`, installed with OPAM.
- **Other tools:** OPAM, Python 3 (only needed to regenerate datasets), and an X11-capable graphical display to play the game.
- **Operating systems covered by these instructions:** macOS with XQuartz; Ubuntu/Debian Linux with a graphical desktop; and Windows 11 using Ubuntu in WSL2 with WSLg. Native Windows installation is not covered.

The previous team guide reported development builds on **macOS 26.6.2, OCaml 5.3.0**, using the `cs3110-2026fa` OPAM switch. **That is not an independent fresh-install check.** Ubuntu and WSLg instructions have not been independently confirmed on a fresh setup for this release. Record the actual tested setup in Section 6.

### macOS

Install Homebrew if necessary, then run:

```sh
brew install opam pkgconf python3
brew install --cask xquartz
```

Start XQuartz and, if prompted, log out and back in so its display configuration takes effect. In a terminal, run:

```sh
opam init
opam switch create quicksketch ocaml-base-compiler.5.3.0
eval "$(opam env --switch=quicksketch)"
opam install dune graphics ounit2
```

If OPAM requests additional Homebrew system packages, install those and rerun the OPAM install command. Keep XQuartz available when launching the graphical game.

### Ubuntu or Debian Linux

Run:

```sh
sudo apt update
sudo apt install opam pkg-config libx11-dev libxft-dev python3
opam init
opam switch create quicksketch ocaml-base-compiler.5.3.0
eval "$(opam env --switch=quicksketch)"
opam install dune graphics ounit2
```

Use a desktop session with a working X11 display for the graphical game. If OPAM identifies another missing system package, install it through the system package manager and rerun `opam install`.

### Windows using WSL2

Install Ubuntu through WSL2. From PowerShell, run `wsl --update`, then `wsl --shutdown`, and reopen Ubuntu. Follow the **Ubuntu or Debian Linux** commands inside the Ubuntu terminal. **WSLg** provides Linux graphical windows on supported Windows systems. On a system without WSLg, configure a compatible X server before attempting to play. A Windows-native build has not been verified.

**Existing OPAM users:** a switch called `quicksketch` must not already exist for the `opam switch create` command to work. Use a different switch name for a second independent installation. After opening a new terminal, activate the chosen switch again using `eval "$(opam env --switch=quicksketch)"`.

## 2. Obtain or regenerate the drawing data

**Both required TSV datasets are included in the submitted source ZIP**, so an internet connection should not be necessary for a normal installation:

| File | Contents | Used for |
| --- | --- | --- |
| `data/quickdraw_game.tsv` | 15 categories × (1,000 training + 25 held-out drawings) = **15,375 rows** | Main graphical game and 15-category recognition evaluation |
| `data/quickdraw_demo.tsv` | 5 categories × (100 training + 25 held-out drawings) = **625 rows** | Original five-category recognition experiments and fallback game |

The game loads `data/quickdraw_game.tsv` when available. If that file is missing, it falls back to `data/quickdraw_demo.tsv`. Do not delete both datasets.

If the data files are absent, regenerate them **from the project root** with an internet connection:

```sh
python3 scripts/prepare_quickdraw.py --game --train 1000
python3 scripts/prepare_quickdraw.py --train 100
```

The script uses the Python standard library and downloads images from the [Google Quick, Draw! dataset](https://github.com/googlecreativelab/quickdraw-dataset). It writes deterministic balanced training/test splits. Regeneration is optional when using the included TSV files.

**For the separate five-category 1,000-training-images-per-category experiment**, run:

```sh
python3 scripts/prepare_quickdraw.py --train 1000
```

This overwrites `data/quickdraw_demo.tsv` with a larger five-category training set; its original 125 held-out drawings remain fixed. The standard submitted `quickdraw_demo.tsv` has 100 training images per category. To restore it, rerun the `--train 100` command above.

## 3. Build and run automated tests

From the project root, with the `quicksketch` OPAM switch selected:

```sh
opam exec -- dune build
opam exec -- dune test --force
```

**Expected:** Dune compiles the OCaml libraries and executables; the OUnit test suites complete without failures. If the build fails because Graphics cannot find an X11 library, check that the platform-specific system dependencies in Section 1 are installed. No graphical window is needed for the automated tests.

Do not assume a successful build or test result until these commands have been run on the **actual submitted archive**.

## 4. Run and try the graphical game

From the project root, run:

```sh
opam exec -- dune exec bin/play.exe
```

**Example playthrough (what to expect):**

1. The **terminal first prompts for a username** (`QuickSketch username:`). Enter a name such as `tester`. This selects a local profile for personal drawings and scores.
2. A graphical **Game settings** screen opens. Press **R** to cycle the number of rounds, **T** to cycle seconds per round, and **P** to turn personalized recognition on or off. Press **Enter** to begin or **Q** to quit.
3. The game shows the word to draw. Press **Enter** to open the drawing canvas. Draw with your mouse; press **1–7** to choose black, red, green, blue, yellow, brown, or orange. Press **C** to clear or **U** to undo a stroke.
4. Press **Enter** to submit, **S** to skip, **Q** to quit, or continue drawing until the timer expires. The next screen reports the target, recognition guesses, and awarded points. Press **Enter** to continue; **P** can also change personalization between rounds.
5. At the end, the game shows the score and personal records. Press **N** to replay the same settings, **Enter** to choose new settings, **R** to reset saved score records, or **Q** to quit.

**Recognition behavior:** Shape is compared with Google reference drawings by k-NN. Color is a separate heuristic ranking signal, not a trained color dataset. With personalization **ON**, nonempty, non-skipped completed sketches can become player-specific references; saved examples influence later predictions. With personalization **OFF**, general Google references are used and new player drawings are not saved. Turning personalization off does not delete earlier saved drawings. The game remembers scores for each username separately.

Local profile files are written under `data/` as needed:

```text
data/player_drawings_<username>.tsv
data/player_scores_<username>.tsv
data/player_highscores_<username>.tsv
```

These user-generated files are not needed in the release ZIP. The graphical application requires XQuartz, X11, or WSLg as appropriate. The game is driven by keyboard shortcuts rather than clickable menu buttons.

## 5. Optional recognition and non-graphical demos

From the project root, the following commands exercise recognition independently of a live player drawing:

```sh
opam exec -- dune exec bin/demo_real_knn.exe
opam exec -- dune exec bin/demo_knn_experiments.exe
opam exec -- dune exec bin/demo_game_accuracy.exe
opam exec -- dune exec bin/demo_personalized_knn.exe
opam exec -- dune exec bin/demo_hybrid_color.exe
opam exec -- dune exec bin/demo_synthetic_color_accuracy.exe
```

The five-category demos use the file currently in `data/quickdraw_demo.tsv`, so changing its training count as described in Section 2 changes their inputs and potentially their output. The expanded game-accuracy and synthetic-color demos use the 15-category data. The synthetic-color demo uses artificially chosen colors; its results do **not** measure accuracy on naturally colored live drawings.

For a terminal-only historical prototype, run:

```sh
opam exec -- dune exec bin/main.exe
```

This is a separate text-driven prototype with a stub classifier; **use `bin/play.exe` to evaluate the actual graphical sketch recognizer**.

## 6. Mandatory independent installation check — completion required

**Course MS3 requirement:** A teammate **other than the author of this guide** must follow the guide from a **fresh clone** and **fresh OPAM switch**, then record the actual result **in this file**. A successful test on a previously configured development environment is not sufficient.

**Status for the archive reviewed here: NOT YET VERIFIED.** Replace the entries below with observations from the real teammate test. Do not claim the check passed until it has happened.

- **Tester (name and NetID):** [To be completed after test]
- **Guide author:** [Name]
- **Test date:** [Date]
- **Operating system and version:** [Exact OS/version]
- **OCaml version:** [Output of `opam exec -- ocaml -version`]
- **OPAM switch:** [Name; confirm it was newly created]
- **Starting point:** [Fresh clone location and revision]
- **Commands run:** [Record dependency installation, `dune build`, `dune test --force`, `dune exec bin/play.exe`]
- **Observed results:** [Build/test outcomes; whether a graphical window opened and a sample round worked]
- **Problems discovered and fixes made:** [Actual problems and changes, or "none"]
- **Submitted ZIP rechecked:** [Confirm the exact release ZIP was extracted and includes code, `INSTALL.md`, and both TSV files]

Finally, re-run the instructions against the exact `source.zip` that the team will submit. Record any corrections above before finalizing the release.
