# QuickSketch — Install and Run

QuickSketch is a drawing-and-guessing game: you sketch a prompted category
with the mouse, and an OCaml k-nearest-neighbors classifier guesses what you
drew. This guide goes from a bare machine to a working game session.

**Run every command below from the project root** (the directory containing
this file and `dune-project`).

## 1. Supported platforms and OCaml version

These instructions support:
- **macOS** (Intel or Apple Silicon)
- **Linux** (Ubuntu/Debian; other distributions need equivalent packages)
- **Windows via WSL2** (needs WSLg for the graphics window)

**Setup we tested against:**
- macOS 26 (Darwin 25.6.0), Apple Silicon (arm64)
- opam 2.5.2, with the switch `ocaml-base-compiler.5.3.0`
- dune 3.24.2, `graphics` 5.2.0, `ounit2` 2.2.7
- Python 3.12.10 (any Python 3 works — the data script only uses the
  standard library, no `pip install` needed)

## 2. Create a fresh opam switch and install packages

If you don't already have an opam switch for this course, create one:

```bash
opam switch create quicksketch 5.3.0
eval $(opam env --switch=quicksketch)
```

Then install the packages this project depends on:

```bash
opam install dune ounit2 graphics
```

`graphics` opens the game window and needs an X11 display underneath it, so
install the system pieces below **before** (or, if you installed `graphics`
first, run `opam reinstall graphics` **after**) setting up X11.

### macOS

1. Install XQuartz (the X11 display server for macOS):
   ```bash
   brew install --cask xquartz
   ```
2. **Log out and log back in.** This step is required — it's what sets the
   `DISPLAY` environment variable for your session.
3. Install `pkg-config`, used to locate the X11 libraries:
   ```bash
   brew install pkg-config
   ```
4. Open a **new** terminal and confirm a display is set:
   ```bash
   echo $DISPLAY
   ```
   It should print something like
   `/private/tmp/com.apple.launchd.XXXX/org.xquartz:0`. If it's empty, log
   out/in again.

### Linux (Ubuntu/Debian)

```bash
sudo apt install libx11-dev pkg-config
```

Run the game from a terminal on your desktop, not over SSH (unless you have
X forwarding set up).

### Windows (WSL2)

1. From PowerShell, make sure WSL is current enough for WSLg (graphical
   Linux apps):
   ```powershell
   wsl --update
   wsl --shutdown
   ```
   Reopen your WSL terminal afterward. On Windows 11, `echo $DISPLAY` should
   print `:0`. (Windows 10 has no WSLg; install an X server such as VcXsrv
   instead.)
2. Inside WSL:
   ```bash
   sudo apt install libx11-dev pkg-config
   ```

## 3. Get the code

```bash
git clone https://github.com/friedman-max/CS3110FinalProject.git
cd CS3110FinalProject
```

(If you already have the repo, just `cd` into it — everything from here on
assumes you're in this directory.)

## 4. Get the dataset

The game and its recognition demos need a small prepared sample of Google's
public [Quick, Draw!](https://github.com/googlecreativelab/quickdraw-dataset)
doodle dataset. From the project root:

```bash
python3 scripts/prepare_quickdraw.py
```

This downloads 125 drawings each of `cat`, `tree`, `house`, `bicycle`, and
`airplane` directly from Google's public, unauthenticated storage bucket
(`storage.googleapis.com/quickdraw_dataset`) — there is no account, API key,
login, or credential of any kind involved, so none is needed in this
submission. It splits each category into 100 training and 25 held-out
examples with a fixed shuffle seed (so results are reproducible) and writes
`data/quickdraw_demo.tsv`. It takes under a minute on a normal connection.

**If you see `SSL: CERTIFICATE_VERIFY_FAILED`** (common with the python.org
installer on macOS, since it ships its own certificate store): run the
certificate installer that comes with your Python framework, for example:

```bash
"/Applications/Python 3.12/Install Certificates.command"
```

(adjust the version number to match `python3 --version`), then re-run the
script. If that command doesn't exist on your system, install `certifi`
instead:

```bash
pip3 install --upgrade certifi
export SSL_CERT_FILE=$(python3 -m certifi)
python3 scripts/prepare_quickdraw.py
```

You only need to run this script once — re-run it only if you delete
`data/quickdraw_demo.tsv` or want to regenerate it.

## 5. Build

From the project root:

```bash
dune build
```

This should complete with no output and no errors.

## 6. Run the tests

```bash
dune test
```

All seven OUnit suites (k-NN, drawing/canvas, scoring, game state,
classifier, data loading, recognition experiments) should print `OK`. If you
change code and want to force every test to re-run (bypassing dune's cache),
use `dune test --force`.

## 7. Try it

### A no-window sanity check (no dataset needed)

This doesn't require step 4 or a display — it classifies a small built-in
example so you can confirm the classifier itself works:

```bash
dune exec bin/demo_knn.exe
```

It classifies the fixed query vector `[1.; 0.1; 0.; 1.]` against four
hand-written reference examples with `k = 3`. Expected output:

```
QuickSketch predictions:
cat: 2 votes, 0.67 vote fraction, distance 0.100
house: 1 votes, 0.33 vote fraction, distance 1.345
```

### Playing a full game

Requires the dataset from step 4 and a working display (step 2). From the
project root:

```bash
dune exec bin/play.exe
```

A window titled "QuickSketch" opens. Walk through one round:

1. Press **Enter** at the title screen to see the round's category. Press
   **Enter** again to start the drawing timer.
2. Hold the **left mouse button** and drag in the lower canvas area to draw
   a quick, recognizable sketch of the prompted category (a few simple
   strokes are enough — e.g. for "cat", two triangle ears on a round head).
   Press **c** to clear and retry, or **u** to undo the last stroke, if you
   want.
3. The game shows one guess each second once you've drawn something. A
   correct guess ends the round immediately. The game makes a final guess
   when time runs out.
4. The game shows the final guess, whether it was correct, and your updated
   score. Press **Enter** to continue to the next
   round, or **q** to quit at any point.
5. After all rounds, a final screen shows your total score and recognition
   accuracy.

### Optional browser preview on Ubuntu, Debian, or WSL2

After installing the game dependencies and preparing the dataset, install the
local display and browser viewer:

```bash
sudo apt install tigervnc-standalone-server novnc websockify xauth x11-utils xfonts-base
bash scripts/browser-preview.sh
```

Open <http://localhost:6080/> in your browser. The preview runs the native
game on a local virtual display. Quit the game or press **Ctrl+C** in the
terminal to stop the preview. To use another HTTP port, pass it as the first
argument to the script.
