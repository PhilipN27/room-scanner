"""Keep the new quality gates substantive, portable and connected to CI."""

from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]


class ReadinessCIContractTests(unittest.TestCase):
    def test_agent_and_hosted_gate_runs_checks_and_fault_controls(self) -> None:
        workflow = (ROOT / ".github/workflows/ci.yml").read_text()
        job = workflow.split("  agent-quality:", 1)[1].split("  validate-and-test:", 1)[0]
        for command in (
            "python3 -B Scripts/verify_agent_guides.py",
            "npm --prefix Tools/Quality ci --ignore-scripts",
            "npm --prefix Tools/Quality test",
            "npm --prefix Tools/Quality run lint",
        ):
            self.assertIn(command, job)
        for module in (
            "test_gitignore_contract.py", "test_verify_agent_guides.py",
            "test_dependency_update_policy.py", "test_install_swiftlint.py",
            "test_verify_lint_controls.py", "test_readiness_ci_contract.py",
        ):
            self.assertIn(module, job)
        self.assertNotIn("continue-on-error", job)

    def test_native_gate_has_pinned_tool_and_real_fault_controls(self) -> None:
        workflow = (ROOT / ".github/workflows/ci.yml").read_text()
        self.assertIn("python3 -B Scripts/install_swiftlint.py", workflow)
        self.assertIn("python3 -B Scripts/verify_lint_controls.py", workflow)
        self.assertIn(".artifacts/quality-tools/swiftlint-0.65.1/swiftlint lint", workflow)
        self.assertIn("--strict --no-cache --quiet --config .swiftlint.yml", workflow)
        self.assertNotIn("--baseline", workflow)
        for revision in re.findall(r"uses:\s+[^\s@]+@([^\s#]+)", workflow):
            self.assertRegex(revision, r"^[0-9a-f]{40}$")


if __name__ == "__main__":
    unittest.main()
