"""Record the selected V compiler without requiring a historical binary pin."""

from pathlib import Path
import hashlib
import os
import re
import shutil
import subprocess


def compiler_identity(compiler: str | os.PathLike[str]) -> dict:
    """Read identity from the executable that actually runs the validation."""
    requested = os.fspath(compiler)
    found = shutil.which(requested)
    if found is None:
        raise SystemExit(f"V compiler not found: {requested}. Run scripts/update_v.sh first.")
    executable = Path(found).resolve()
    result = subprocess.run(
        [str(executable), "-version"], text=True, capture_output=True, check=True,
    )
    version = result.stdout.strip()
    revision = re.search(r"\b[0-9a-f]{7,40}\b", version)
    return {
        "compiler": str(executable),
        "compiler_version": version,
        "compiler_commit": revision.group(0) if revision else None,
        "compiler_sha256": hashlib.sha256(executable.read_bytes()).hexdigest(),
    }
