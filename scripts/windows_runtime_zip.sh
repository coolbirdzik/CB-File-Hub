#!/usr/bin/env bash
# Shared selective ZIP extraction for the pinned Windows subprocess runtimes.
# Python is already required by the Windows build tools; Git Bash does not
# guarantee that unzip is installed.
extract_windows_runtime_zip() {
    local python_cmd=python3
    case "$OSTYPE" in
        msys*|cygwin*|win32*) python_cmd=python ;;
    esac
    if ! command -v "$python_cmd" >/dev/null 2>&1; then
        python_cmd=python
    fi
    if ! command -v "$python_cmd" >/dev/null 2>&1; then
        echo "Python 3 is required to extract the Windows runtime." >&2
        return 1
    fi
    "$python_cmd" - "$@" <<'PYTHON'
import os
from pathlib import Path
import shutil
import sys
import tempfile
import zipfile

archive, destination, prefix, *files = sys.argv[1:]
destination = Path(destination)
destination.mkdir(parents=True, exist_ok=True)

# Stage only exact, allowlisted entries. Validate every member (including
# its ZIP CRC) before replacing the existing runtime or clearing its marker.
with zipfile.ZipFile(archive) as release, tempfile.TemporaryDirectory(
    prefix="runtime-", dir=destination.parent
) as temporary:
    stage = Path(temporary)
    for name in files:
        entry = f"{prefix}/{name}" if prefix else name
        info = release.getinfo(entry)
        if info.is_dir() or not info.file_size:
            raise ValueError(f"Missing or empty runtime file: {entry}")
        with release.open(info) as source, (stage / name).open("wb") as target:
            shutil.copyfileobj(source, target)
    (destination / ".runtime-version").unlink(missing_ok=True)
    for name in files:
        os.replace(stage / name, destination / name)
PYTHON
}
