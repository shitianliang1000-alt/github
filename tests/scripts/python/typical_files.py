#!/usr/bin/env python3
"""Organize files in a directory into subfolders by their type."""

import argparse
import logging
import shutil
import sys
import tempfile
from collections import defaultdict
from pathlib import Path

FILE_TYPES = {
    "Images": {".jpg", ".jpeg", ".png", ".gif", ".svg"},
    "Documents": {".pdf", ".docx", ".txt", ".md"},
    "Music": {".mp3", ".wav"},
    "Archives": {".zip", ".tar", ".gz"},
    "Code": {".py", ".js", ".html"},
}

logger = logging.getLogger(__name__)


def get_category(path: Path) -> str:
    for category, extensions in FILE_TYPES.items():
        if path.suffix.lower() in extensions:
            return category
    return "Others"


def unique_path(path: Path) -> Path:
    counter = 1
    candidate = path
    while candidate.exists():
        candidate = path.with_name(f"{path.stem}_{counter}{path.suffix}")
        counter += 1
    return candidate


def organize(directory: Path, dry_run: bool = False) -> dict:
    moved = defaultdict(list)
    for item in sorted(directory.iterdir()):
        if item.is_dir() or item.name.startswith("."):
            logger.debug("Skipping %s", item.name)
            continue
        category = get_category(item)
        target_dir = directory / category
        target = unique_path(target_dir / item.name)
        if dry_run:
            logger.info("[DRY RUN] %s -> %s", item.name, target.relative_to(directory))
        else:
            target_dir.mkdir(parents=True, exist_ok=True)
            shutil.move(str(item), str(target))
            logger.info("Moved %s -> %s", item.name, target.relative_to(directory))
        moved[category].append(target.name)
    return moved


def parse_args(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="directory to organize")
    parser.add_argument("-n", "--dry-run", action="store_true", help="show what would be done")
    parser.add_argument("-v", "--verbose", action="count", default=0)
    return parser.parse_args(argv)


def main():
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        for name in ["photo.JPG", "notes.txt", "song.mp3", "script.py", "data.xyz", ".hidden", "notes2.md"]:
            (root / name).write_text(f"content of {name}\n")
        (root / "Documents").mkdir()
        (root / "Documents" / "notes.txt").write_text("already there\n")
        args = parse_args([str(root), "-vv"])
        logging.basicConfig(level=logging.DEBUG if args.verbose > 1 else logging.INFO,
                            format="%(levelname)s: %(message)s", stream=sys.stdout)
        organize(args.directory, dry_run=True)
        result = organize(args.directory)
        for category, files in sorted(result.items()):
            print(f"{category}: {len(files)} file(s): {', '.join(files)}")
        print("\n".join(str(p.relative_to(root)) for p in sorted(root.rglob("*"))))
        total = sum(p.stat().st_size for p in root.rglob("*") if p.is_file())
        print(f"Total size: {total} bytes = {total / 1024:.2f} KB")


if __name__ == "__main__":
    main()
