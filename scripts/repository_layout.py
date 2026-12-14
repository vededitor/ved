"""Resolve the paths used by pre-relocation translation records and tools."""

import argparse
import json
from functools import lru_cache
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = Path("translations/manifest.json")


@lru_cache(maxsize=None)
def read_layout(root=ROOT):
    filename = root / MANIFEST
    return json.loads(filename.read_text()) if filename.is_file() else {}


def relocated_path(path, layout):
    """Map a repository-relative historical path to its present location."""
    if path in layout.get("files", {}):
        return layout["files"][path]
    directories = layout.get("directories", {})
    for parent in (Path(path), *Path(path).parents):
        current = directories.get(parent.as_posix())
        if current:
            return (Path(current) / Path(path).relative_to(parent)).as_posix()
    first, separator, rest = path.partition("/")
    return layout.get("modules", {}).get(first, first) + separator + rest


def repo_path(root, path):
    path = Path(path)
    if path.is_absolute() or (root / path).exists():
        return root / path
    return root / relocated_path(path.as_posix(), read_layout(root))


def module_import(name):
    return relocated_path(name, read_layout()).replace("/", ".")


def in_module(path, module):
    """Match a recorded file to its module across either layout."""
    layout = read_layout()
    return relocated_path(path, layout).startswith(relocated_path(module, layout) + "/")


def validation_output(root, name):
    directory = root / "build/validation"
    directory.mkdir(parents=True, exist_ok=True)
    return directory / name


def historical_paths(layout):
    """Index relocated records and module roots by their current paths."""
    return {
        current: previous
        for field in ("files", "modules", "directories")
        for previous, current in layout.get(field, {}).items()
    }


def historical_path(path, aliases):
    if path in aliases:
        return aliases[path]
    parent, _, filename = path.rpartition("/")
    if parent in aliases:
        return f"{aliases[parent]}/{filename}"
    for directory in Path(parent).parents:
        previous = aliases.get(directory.as_posix())
        if previous:
            return f"{previous}/{Path(path).relative_to(directory).as_posix()}"
    return path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("path", help="historical source, module or record path")
    args = parser.parse_args()
    path = repo_path(ROOT, args.path)
    if not path.exists():
        parser.error(f"no repository path for {args.path!r}")
    print(path.relative_to(ROOT))


if __name__ == "__main__":
    main()
