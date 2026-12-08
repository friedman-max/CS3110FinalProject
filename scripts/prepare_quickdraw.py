"""Prepare reproducible five- or fifteen-category Quick, Draw! datasets.

The script downloads only the requested initial examples from each Google
category file. The first 100 training and 25 held-out examples per category
retain the original deterministic split; optional examples expand training
and/or the held-out split without overlap.
"""

import argparse
import ast
import random
import tempfile
import urllib.parse
import urllib.request
from pathlib import Path

CATEGORIES = ["cat", "tree", "house", "bicycle", "airplane"]
GAME_CATEGORIES = CATEGORIES + [
    "dog", "fish", "flower", "apple", "clock", "chair", "star",
    "umbrella", "guitar", "car",
]

BASE_TRAIN_PER_CATEGORY = 100
BASE_TEST_PER_CATEGORY = 25
DEFAULT_TRAIN_PER_CATEGORY = 100
DEFAULT_GAME_TRAIN_PER_CATEGORY = 1000
DEFAULT_TEST_PER_CATEGORY = 25
BASE_SPLIT_SIZE = BASE_TRAIN_PER_CATEGORY + BASE_TEST_PER_CATEGORY
PIXELS = 28 * 28

OUTPUT = Path("data/quickdraw_demo.tsv")
GAME_OUTPUT = Path("data/quickdraw_game.tsv")


def get_bytes(url, start, end):
    """Return bytes [start, end] inclusive using an HTTP range request.

    Raise RuntimeError if the server does not return an exact partial response.
    Network failures are propagated to the caller.
    """
    request = urllib.request.Request(
        url, headers={"Range": f"bytes={start}-{end}"}
    )

    with urllib.request.urlopen(request, timeout=60) as response:
        if response.status != 206:
            raise RuntimeError("Server did not support partial download")
        data = response.read()

    if len(data) != end - start + 1:
        raise RuntimeError("Incomplete download")

    return data


def load_category(name, count):
    """Return the first [count] 784-byte images from Google's named .npy file.

    Validate the NumPy header and ensure the data represent 28x28 uint8
    images. Raise ValueError for an unexpected format; network and range
    errors propagate from [get_bytes].
    """
    url = (
        "https://storage.googleapis.com/"
        "quickdraw_dataset/full/numpy_bitmap/"
        + urllib.parse.quote(name)
        + ".npy"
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

    raw = get_bytes(url, header_end, header_end + count * PIXELS - 1)
    return [raw[i * PIXELS : (i + 1) * PIXELS] for i in range(count)]


def split_images(images, training_count, testing_count):
    """Return reproducible, disjoint training and test image lists.

    The original 100/25 split stays fixed as training grows. When more than 25
    test images are requested, the additional held-out images come immediately
    after the original 125-image subset and are never used for training.
    """
    base = images[:BASE_SPLIT_SIZE]
    random.Random(3110).shuffle(base)
    training = base[:BASE_TRAIN_PER_CATEGORY]
    testing = base[BASE_TRAIN_PER_CATEGORY:]

    remaining = images[BASE_SPLIT_SIZE:]
    extra_test_count = testing_count - BASE_TEST_PER_CATEGORY
    extra_testing = remaining[:extra_test_count]
    extra_training = remaining[extra_test_count:]
    random.Random(3111).shuffle(extra_testing)
    random.Random(3112).shuffle(extra_training)

    training += extra_training[: training_count - BASE_TRAIN_PER_CATEGORY]
    testing += extra_testing
    if len(training) != training_count or len(testing) != testing_count:
        raise ValueError("Not enough images to create the requested split")
    return training, testing


def main():
    """Write the selected balanced dataset to a TSV file.

    Each row contains split, category, and 784 comma-separated byte values.
    The output is replaced only after the whole dataset is written.
    """
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--train",
        type=int,
        help="training references per category (default: 100; game: 1000)",
    )
    parser.add_argument(
        "--test",
        type=int,
        default=DEFAULT_TEST_PER_CATEGORY,
        help="held-out examples per category (default: 25; minimum: 25)",
    )
    parser.add_argument(
        "--game",
        action="store_true",
        help="prepare the fifteen-category gameplay dataset",
    )
    parser.add_argument(
        "--output",
        type=Path,
        help="output TSV path (defaults to a separate file for each dataset)",
    )
    args = parser.parse_args()

    default_training_count = (
        DEFAULT_GAME_TRAIN_PER_CATEGORY
        if args.game
        else DEFAULT_TRAIN_PER_CATEGORY
    )
    training_count = (
        default_training_count if args.train is None else args.train
    )
    testing_count = args.test
    if training_count < BASE_TRAIN_PER_CATEGORY:
        parser.error("--train must be at least 100 to preserve the original split")
    if testing_count < BASE_TEST_PER_CATEGORY:
        parser.error("--test must be at least 25 to preserve the original split")

    categories = GAME_CATEGORIES if args.game else CATEGORIES
    output = args.output or (GAME_OUTPUT if args.game else OUTPUT)
    output.parent.mkdir(parents=True, exist_ok=True)

    temporary_file = tempfile.NamedTemporaryFile(
        mode="w",
        encoding="utf-8",
        dir=output.parent,
        prefix=f".{output.name}.",
        suffix=".tmp",
        delete=False,
    )
    temporary_path = Path(temporary_file.name)
    try:
        with temporary_file as file:
            for category in categories:
                print("Downloading:", category)
                images = load_category(category, training_count + testing_count)
                training, testing = split_images(
                    images, training_count, testing_count
                )

                for split_name, selected in (
                    ("train", training),
                    ("test", testing),
                ):
                    for image in selected:
                        numbers = ",".join(str(pixel) for pixel in image)
                        file.write(f"{split_name}\t{category}\t{numbers}\n")

        temporary_path.replace(output)
    finally:
        temporary_path.unlink(missing_ok=True)

    print("Saved", output)
    print(
        f"{len(categories) * training_count} reference drawings and "
        f"{len(categories) * testing_count} separate held-out drawings"
    )


if __name__ == "__main__":
    main()
