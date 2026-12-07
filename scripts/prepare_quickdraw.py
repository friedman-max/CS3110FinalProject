
"""Prepare a small reproducible sample of Quick, Draw! 28x28 grayscale images.

This downloads an initial subset per category and splits it into training
and held-out examples; it is not a random sample of the entire dataset.

The original 100 training / 25 test split is fixed across different training
sizes. --train changes only the number of training references per category.
"""

import argparse
import ast
import random
import tempfile
import urllib.parse
import urllib.request
from pathlib import Path

# Keep the five-category benchmark unchanged for the original k-NN evaluations.
CATEGORIES = ["cat", "tree", "house", "bicycle", "airplane"]

# Extra prompts for gameplay. Labels must match the names of Google's .npy
# files exactly; do not add labels without corresponding Quick, Draw! data.
GAME_CATEGORIES = CATEGORIES + [
    "dog", "fish", "flower", "apple", "clock", "chair", "star",
    "umbrella", "guitar", "car",
]

DEFAULT_TRAIN_PER_CATEGORY = 1000
BASE_TRAIN_PER_CATEGORY = 100
TEST_PER_CATEGORY = 25

BASE_SUBSET_SIZE = BASE_TRAIN_PER_CATEGORY + TEST_PER_CATEGORY
PIXELS = 28 * 28

OUTPUT = Path("data/quickdraw_demo.tsv")
GAME_OUTPUT = Path("data/quickdraw_game.tsv")


def get_bytes(url, start, end):
    """Return bytes [start, end] inclusive, requesting an HTTP byte range.

    Raise RuntimeError if the server does not return an exact partial response.
    Network failures are propagated to the caller.
    """
    request = urllib.request.Request(
        url,
        headers={"Range": f"bytes={start}-{end}"}
    )

    with urllib.request.urlopen(request, timeout=60) as response:
        if response.status != 206:
            raise RuntimeError("Server did not support partial download")
        data = response.read()

    if len(data) != end - start + 1:
        raise RuntimeError("Incomplete download")

    return data


def load_category(name, count):
    """Return the first [count] 784-byte images of Google's named .npy category.

    Validate the NumPy header and ensure the data represent 28x28 uint8
    images. Raise ValueError for an unexpected format; network and range
    errors propagate from get_bytes.
    """
    url = (
        "https://storage.googleapis.com/"
        "quickdraw_dataset/full/numpy_bitmap/"
        + urllib.parse.quote(name) + ".npy"
    )

    header_bytes = get_bytes(url, 0, 4095)

    if header_bytes[:6] != b"\x93NUMPY":
        raise ValueError("Not a NumPy dataset")

    if header_bytes[6] == 1:
        header_start = 10
        size = int.from_bytes(header_bytes[8:10], "little")
    else:
        header_start = 12
        size = int.from_bytes(header_bytes[8:12], "little")

    header_end = header_start + size

    if header_end > len(header_bytes):
        raise ValueError("Unexpectedly long NumPy header")

    header = ast.literal_eval(
        header_bytes[header_start:header_end].decode("latin1")
    )

    if (
        header["descr"] not in ("|u1", "<u1")
        or header["fortran_order"]
        or header["shape"][0] < count
        or header["shape"][1:] not in ((784,), (28, 28))
    ):
        raise ValueError("Unexpected image format")

    raw = get_bytes(
        url,
        header_end,
        header_end + count * PIXELS - 1
    )

    return [
        raw[i * PIXELS:(i + 1) * PIXELS]
        for i in range(count)
    ]


def main():
    """Write the selected training/test examples to OUTPUT in TSV format.

    Every row contains split, category, and 784 comma-separated byte values.
    The fixed shuffle seed makes repeated runs reproducible.
    Replace OUTPUT only after the complete dataset has been written.
    """
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--train", type=int, default=DEFAULT_TRAIN_PER_CATEGORY,
        help="training references per category (default: 1000; minimum: 100)",
    )
    parser.add_argument(
        "--game", action="store_true",
        help="prepare the 15-category game dataset instead of the 5-category benchmark",
    )
    args = parser.parse_args()
    if args.train < BASE_TRAIN_PER_CATEGORY:
        parser.error("--train must be at least 100 to preserve the original test split")

    # Separate the gameplay references from Madhav's original benchmark:
    # regenerating the game dataset must not overwrite its fixed test set.
    categories = GAME_CATEGORIES if args.game else CATEGORIES
    output = GAME_OUTPUT if args.game else OUTPUT
    output.parent.mkdir(exist_ok=True)

    temporary_file = tempfile.NamedTemporaryFile(
        mode="w", encoding="utf-8", dir=output.parent,
        prefix=f".{output.name}.", suffix=".tmp", delete=False,
    )
    temporary_path = Path(temporary_file.name)
    try:
        with temporary_file as file:
            for category in categories:
                print("Downloading:", category)

                # Preserve the *exact* original 125-image shuffled subset.
                # The last 25 of that subset remain the held-out test data,
                # regardless of how many more training images we download.
                images = load_category(
                    category, BASE_SUBSET_SIZE + args.train - BASE_TRAIN_PER_CATEGORY
                )
                original_subset = images[:BASE_SUBSET_SIZE]
                random.Random(3110).shuffle(original_subset)

                training = original_subset[:BASE_TRAIN_PER_CATEGORY]
                training += images[BASE_SUBSET_SIZE:]
                testing = original_subset[BASE_TRAIN_PER_CATEGORY:]

                assert len(training) == args.train
                assert len(testing) == TEST_PER_CATEGORY

                for split, selected in (("train", training), ("test", testing)):
                    for image in selected:
                        numbers = ",".join(str(pixel) for pixel in image)
                        file.write(f"{split}\t{category}\t{numbers}\n")

        temporary_path.replace(output)
    finally:
        temporary_path.unlink(missing_ok=True)

    print("Saved", output)
    print(f"{len(categories) * args.train} reference drawings and "
          f"{len(categories) * TEST_PER_CATEGORY} fixed held-out drawings")


if __name__ == "__main__":
    main()
