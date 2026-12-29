"""Install one checksum-pinned SwiftLint binary, without Homebrew or signing."""

from __future__ import annotations

import argparse
import hashlib
import io
import os
from pathlib import Path
import sys
import urllib.request
import zipfile


ROOT = Path(__file__).resolve().parents[1]
VERSION = "0.65.1"
ARCHIVE_SHA256 = "c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0"
BINARY_SHA256 = "52112ece2dfa99c2442a1367f9a365d43784714cf224c3675bf8bc2f18ebd7c8"
URL = f"https://github.com/realm/SwiftLint/releases/download/{VERSION}/portable_swiftlint.zip"
MAXIMUM_DOWNLOAD_BYTES = 100 * 1024 * 1024


def verified_binary(archive: bytes) -> bytes:
    if hashlib.sha256(archive).hexdigest() != ARCHIVE_SHA256:
        raise ValueError("SwiftLint archive checksum mismatch")
    with zipfile.ZipFile(io.BytesIO(archive)) as source:
        if source.namelist().count("swiftlint") != 1:
            raise ValueError("SwiftLint archive must contain exactly one named binary")
        entry = source.getinfo("swiftlint")
        if entry.file_size > MAXIMUM_DOWNLOAD_BYTES:
            raise ValueError("SwiftLint binary exceeds download bound")
        binary = source.read(entry)
    if hashlib.sha256(binary).hexdigest() != BINARY_SHA256:
        raise ValueError("SwiftLint binary checksum mismatch")
    return binary


def install(destination: Path) -> Path:
    # Never overwrite, follow links, or change a pre-existing unverified tool.
    destination = destination.absolute()
    for ancestor in (destination, *destination.parents):
        if ancestor.is_symlink():
            raise ValueError("SwiftLint destination has a symbolic-link ancestor")
    destination.mkdir(parents=True, exist_ok=True)
    binary = destination / "swiftlint"
    if binary.is_symlink():
        raise ValueError("SwiftLint binary is a symbolic link")
    if binary.exists():
        if (
            not binary.is_file()
            or binary.stat().st_size > MAXIMUM_DOWNLOAD_BYTES
            or hashlib.sha256(binary.read_bytes()).hexdigest() != BINARY_SHA256
        ):
            raise ValueError("Refusing to replace an unverified existing SwiftLint binary")
        if not os.access(binary, os.X_OK):
            raise ValueError("Cached SwiftLint binary is not executable")
        return binary
    with urllib.request.urlopen(URL, timeout=60) as response:
        archive = response.read(MAXIMUM_DOWNLOAD_BYTES + 1)
    if len(archive) > MAXIMUM_DOWNLOAD_BYTES:
        raise ValueError("SwiftLint download exceeds bound")
    payload = verified_binary(archive)
    with binary.open("xb") as output:
        output.write(payload)
    binary.chmod(0o755)
    return binary


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--destination",
        type=Path,
        default=ROOT / ".artifacts" / "quality-tools" / f"swiftlint-{VERSION}",
    )
    args = parser.parse_args()
    if sys.platform != "darwin":
        parser.error("The pinned portable SwiftLint artifact requires macOS")
    try:
        print(install(args.destination))
    except (OSError, ValueError, zipfile.BadZipFile) as error:
        print(f"SwiftLint installation failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
