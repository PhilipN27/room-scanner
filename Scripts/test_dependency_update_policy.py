"""Keep automated updates bounded, pinned, and review-only."""

import json
from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / ".github" / "dependabot.yml"


class DependencyUpdatePolicyTests(unittest.TestCase):
    def config(self) -> dict:
        # JSON is a YAML subset and avoids adding a Python YAML dependency.
        return json.loads(CONFIG.read_text(encoding="utf-8"))

    def test_all_hosted_packages_receive_reviewed_updates(self) -> None:
        config = self.config()
        self.assertEqual(config["version"], 2)
        npm = [item for item in config["updates"] if item["package-ecosystem"] == "npm"]
        self.assertEqual(len(npm), 1)
        self.assertEqual(
            set(npm[0]["directories"]),
            {"/HostedService", "/HostedService/db", "/HostedService/infra", "/HostedService/web", "/Tools/Quality"},
        )
        for directory in npm[0]["directories"]:
            package = json.loads((ROOT / directory.lstrip("/") / "package.json").read_text())
            self.assertTrue(package["name"])
            self.assertTrue((ROOT / directory.lstrip("/") / "package-lock.json").is_file())
        self.assertEqual(npm[0]["versioning-strategy"], "increase")
        self.assertGreaterEqual(npm[0]["cooldown"]["default-days"], 7)
        self.assertGreaterEqual(npm[0]["cooldown"]["semver-major-days"], 14)
        self.assertIn(
            {"dependency-name": "*", "update-types": ["version-update:semver-major"]},
            npm[0]["ignore"],
        )
        self.assertEqual(npm[0]["groups"]["aws-sdk"]["patterns"], ["@aws-sdk/*"])

    def test_actions_are_covered_without_unreviewed_swift_or_runtime_upgrades(self) -> None:
        updates = self.config()["updates"]
        self.assertEqual({item["package-ecosystem"] for item in updates}, {"npm", "github-actions"})
        actions = next(item for item in updates if item["package-ecosystem"] == "github-actions")
        self.assertEqual(actions["directory"], "/")
        for update in updates:
            self.assertEqual(update["schedule"]["interval"], "weekly")
            self.assertLessEqual(update["open-pull-requests-limit"], 5)
        policy = (ROOT / "Docs" / "dependencies.md").read_text(encoding="utf-8")
        self.assertIn("at least 7 days", policy)
        self.assertIn("No auto-merge", policy)
        self.assertIn("MetalSplatter", policy)
        self.assertIn("security updates", policy)
        workflow = (ROOT / ".github" / "workflows" / "ci.yml").read_text(encoding="utf-8")
        for revision in re.findall(r"uses:\s+[^\s@]+@([^\s#]+)", workflow):
            self.assertRegex(revision, r"^[0-9a-f]{40}$")


if __name__ == "__main__":
    unittest.main()
