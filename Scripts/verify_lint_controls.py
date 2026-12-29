"""Prove the native lint configuration accepts safe code and detects faults."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import subprocess
import sys

if __package__:
    from .install_swiftlint import VERSION
else:
    from install_swiftlint import VERSION


ROOT = Path(__file__).resolve().parents[1]
SAFE = "import Foundation\n\nfunc safe(_ value: Int) -> Bool { value > 0 }\n"
UNSAFE = "import Foundation\nimport Foundation\n\nfunc bad(_ value: Int) -> Bool { value == value }\n"


def verify(binary: Path) -> None:
    command = [
        str(binary), "lint", "--strict", "--no-cache", "--quiet",
        "--config", str(ROOT / ".swiftlint.yml"), "--use-stdin", "--reporter", "json",
    ]
    for source, expected_code, expected_rules in (
        (SAFE, 0, set()),
        (UNSAFE, 2, {"duplicate_imports", "identical_operands"}),
        (SAFE, 0, set()),
    ):
        result = subprocess.run(
            command, input=source, text=True, capture_output=True, cwd=ROOT, timeout=60,
        )
        report = json.loads(result.stdout)
        rules = {finding["rule_id"] for finding in report}
        if result.returncode != expected_code or rules != expected_rules:
            raise ValueError("SwiftLint safe/failing/restored control did not match its oracle")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--swiftlint", type=Path,
        default=ROOT / ".artifacts" / "quality-tools" / f"swiftlint-{VERSION}" / "swiftlint",
    )
    args = parser.parse_args()
    try:
        verify(args.swiftlint)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"Native lint controls failed: {error}", file=sys.stderr)
        return 1
    print("Native lint safe/failing/restored controls passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
