#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["rich>=15.0.0"]
# ///
"""Find folders by name under the current directory and show when each last changed."""

import argparse
import os
import subprocess
import sys
from datetime import datetime
from pathlib import Path

from rich.console import Console
from rich.table import Table
from rich.text import Text

# Generated or dependency content: not searched, and not counted as an edit.
SKIP_DIRS = {
    ".direnv",
    ".git",
    ".mypy_cache",
    ".next",
    ".pytest_cache",
    ".ruff_cache",
    ".terraform",
    ".tox",
    ".venv",
    "__pycache__",
    "node_modules",
    "venv",
}
SKIP_FILES = {".DS_Store"}
# Direct children of $HOME that do not hold projects.
SKIP_IN_HOME = {
    "Applications",
    "Library",
    "Movies",
    "Music",
    "Pictures",
    "Public",
}


def find_folders(root: Path, wanted: tuple[str, ...], search_all: bool) -> list[Path]:
    """Return folders under root whose trailing path components equal wanted.

    Unless search_all is set, hidden folders are only entered when named in wanted,
    and so are the non-project folders in $HOME.
    """
    home = str(Path.home())

    def enter(parent: str, name: str) -> bool:
        if name in SKIP_DIRS:
            return False
        if search_all or name in wanted:
            return True
        return not (name.startswith(".") or (name in SKIP_IN_HOME and parent == home))

    matches = []
    for current, dirs, _ in os.walk(root):
        # Compare the name first: building a Path for every folder is slow.
        if wanted[-1] in dirs:
            path = Path(current, wanted[-1])
            if path.relative_to(root).parts[-len(wanted) :] == wanted:
                matches.append(path)
        dirs[:] = [d for d in dirs if enter(current, d)]
    return matches


def last_edit(folder: Path) -> tuple[float, Path] | None:
    """Return the mtime and path of the most recently modified file in folder."""
    newest = None
    for current, dirs, files in os.walk(folder):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for name in files:
            if name in SKIP_FILES:
                continue
            path = Path(current, name)
            try:
                mtime = path.lstat().st_mtime
            except OSError:
                continue
            if newest is None or mtime > newest[0]:
                newest = (mtime, path)
    return newest


def last_commit(folder: Path) -> tuple[float, str] | str:
    """Return the time and summary of the last commit touching folder, or why there is none."""
    result = subprocess.run(
        ["git", "-C", str(folder), "log", "-1", "--format=%ct %h %s", "--", "."],
        check=False,
        capture_output=True,
        text=True,
        errors="replace",
        env={**os.environ, "LC_ALL": "C"},
    )
    if result.returncode != 0:
        if "not a git repository" in result.stderr:
            return "not a git repo"
        if "does not have any commits" in result.stderr:
            return "no commits"
        return (result.stderr.strip().splitlines() or ["git failed"])[0]
    if not result.stdout.strip():
        return "no commits"
    timestamp, summary = result.stdout.strip().split(" ", 1)
    return float(timestamp), summary


def age(timestamp: float) -> str:
    seconds = max(0, int(datetime.now().timestamp() - timestamp))
    for unit, size in (("y", 31_536_000), ("d", 86_400), ("h", 3_600), ("m", 60)):
        if seconds >= size:
            return f"{seconds // size}{unit} ago"
    return "just now"


def cell(timestamp: float, detail: str) -> Text:
    when = datetime.fromtimestamp(timestamp).strftime("%Y-%m-%d %H:%M:%S")
    return Text.assemble(
        (when, "green"), "\n", (age(timestamp), "yellow"), (f"  {detail}", "dim")
    )


def main() -> int:
    parser = argparse.ArgumentParser(prog="find-last-edit", description=__doc__)
    parser.add_argument("folder", help="folder name, or trailing path such as src/app")
    parser.add_argument(
        "-a",
        "--all",
        action="store_true",
        help="also search hidden folders and ~/Library, ~/Applications, etc.",
    )
    args = parser.parse_args()

    wanted = Path(args.folder).parts
    if not wanted or ".." in wanted or Path(args.folder).is_absolute():
        parser.error("expected a folder name to search for under the current directory")

    root = Path.cwd()
    console = Console()
    errors = Console(stderr=True)
    with errors.status("Searching..."):
        rows = [
            (f, last_commit(f), last_edit(f))
            for f in find_folders(root, wanted, args.all)
        ]

    if not rows:
        errors.print(Text(f"No folder named '{args.folder}' under {root}", "red"))
        if not args.all:
            errors.print(Text("Use -a to include hidden and skipped folders", "dim"))
        return 1

    rows.sort(key=lambda row: row[2][0] if row[2] else 0, reverse=True)
    table = Table(show_lines=True)
    table.add_column("Folder", style="cyan", overflow="fold")
    table.add_column("Last commit", overflow="fold")
    table.add_column("Last edited file", overflow="fold")
    for folder, commit, edit in rows:
        table.add_row(
            Text(str(folder.relative_to(root))),
            Text(commit, "dim") if isinstance(commit, str) else cell(*commit),
            cell(edit[0], str(edit[1].relative_to(folder)))
            if edit
            else Text("no files", "dim"),
        )
    console.print(table)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
