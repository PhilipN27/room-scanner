"""The lint oracle must fail if the detector is disabled or safe code fails."""

import json
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch

from Scripts import verify_lint_controls


def result(code: int, rules: list[str]) -> subprocess.CompletedProcess:
    return subprocess.CompletedProcess(
        [], code, json.dumps([{"rule_id": rule} for rule in rules]), "",
    )


class NativeLintControlTests(unittest.TestCase):
    def test_safe_failing_and_restored_code_are_all_required(self) -> None:
        with patch.object(verify_lint_controls.subprocess, "run", side_effect=[
            result(0, []), result(2, ["duplicate_imports", "identical_operands"]), result(0, []),
        ]) as run:
            verify_lint_controls.verify(Path("synthetic-swiftlint"))
            self.assertEqual(run.call_count, 3)
            self.assertEqual(run.call_args_list[0].kwargs["input"], verify_lint_controls.SAFE)
            self.assertEqual(run.call_args_list[1].kwargs["input"], verify_lint_controls.UNSAFE)
            self.assertEqual(run.call_args_list[2].kwargs["input"], verify_lint_controls.SAFE)

    def test_disabled_detector_cannot_pass(self) -> None:
        with patch.object(verify_lint_controls.subprocess, "run", return_value=result(0, [])):
            with self.assertRaisesRegex(ValueError, "oracle"):
                verify_lint_controls.verify(Path("synthetic-swiftlint"))

    def test_broken_startup_and_false_positives_cannot_pass(self) -> None:
        for outcome in (result(1, []), result(2, ["duplicate_imports"])):
            with patch.object(verify_lint_controls.subprocess, "run", return_value=outcome):
                with self.assertRaisesRegex(ValueError, "oracle"):
                    verify_lint_controls.verify(Path("synthetic-swiftlint"))


if __name__ == "__main__":
    unittest.main()
