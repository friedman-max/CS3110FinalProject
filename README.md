# QuickSketch

QuickSketch is a timed OCaml drawing game. Sketch the prompt while the game
guesses once per second. A correct guess ends the round.

Follow the [installation guide](INSTALL.md), then run `opam exec -- dune exec bin/play.exe`
from the project root. Run `opam exec -- dune test --force` for the automated tests.

## Contributions

- [Alex Chen — game loop, scoring and drivers](README_ALEX.md)
- [Lindell Valsote — drawing interface and setup](READMEs/README_INTERFACE.md)
- [Madhav Girish — recognition experiments and evaluation](READMEs/README_MADHAV.md)
- [Max Friedman — preprocessing and live gameplay](READMEs/README_MAX.md)
- [Oded Harazi — baseline recognition](READMEs/README_ODED_KNN.md),
  [training datasets](READMEs/README_ODED_HIGHER_SAMPLE_MORE_CATEGORIES),
  [personalization](READMEs/README_ODED_PERSONALIZED_MEMORY_KNN), and
  [color assistance](READMEs/README_ODED_HYBRID_COLOR.md)

See [authors and acknowledgments](AUTHORS.md) for AI use and dataset attribution.
