"""Protect secret/build paths without hiding environment documentation."""

from pathlib import Path
import subprocess
import unittest


ROOT = Path(__file__).resolve().parents[1]


def ignored_paths(paths: list[str]) -> set[str]:
    result = subprocess.run(
        ["git", "-C", str(ROOT), "check-ignore", "--no-index", "-z", "--stdin"],
        input="\0".join(paths) + "\0",
        text=True,
        capture_output=True,
        check=False,
    )
    if result.returncode not in (0, 1):
        raise RuntimeError("git check-ignore failed: " + result.stderr)
    return set(result.stdout.rstrip("\0").split("\0")) if result.stdout else set()


class GitignoreContractTests(unittest.TestCase):
    def test_environment_secrets_are_ignored_at_every_package_depth(self) -> None:
        paths = [
            prefix + name
            for prefix in ("", "HostedService/", "HostedService/web/", "new-package/")
            for name in (".env", ".env.local", ".env.production", ".env.test.local")
        ]
        self.assertEqual(ignored_paths(paths), set(paths))

    def test_environment_examples_and_reviewed_inputs_remain_visible(self) -> None:
        paths = [
            prefix + name
            for prefix in ("", "HostedService/", "HostedService/web/", "new-package/")
            for name in (".env.example", ".env.sample", ".env.template")
        ] + [
            "HostedService/package-lock.json",
            "HostedService/web/package-lock.json",
            "RoomScanStudio.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved",
            "Configs/Operator.example.xcconfig",
            "Configs/RoomScanStudio.example-entitlements.plist",
            "Docs/evidence/new-verification.md",
            "HostedService/web/screenshots/new-evidence.png",
        ]
        self.assertEqual(ignored_paths(paths), set())

    def test_generated_outputs_and_private_editor_state_are_ignored(self) -> None:
        paths = [
            prefix + name
            for prefix in ("", "HostedService/", "new-package/")
            for name in (
                "node_modules/example/index.js",
                "dist/generated.js",
                ".test-dist/generated.js",
                "coverage/results.json",
                ".idea/workspace.xml",
                ".vscode/settings.json",
                "compile.tsbuildinfo",
                ".DS_Store",
            )
        ] + [
            ".build/build.db",
            "DerivedData/Build/Products/app",
            ".artifacts/verification.json",
            "Configs/Operator.local.xcconfig",
            "Configs/RoomScanStudio.local.entitlements",
            "Scripts/__pycache__/verifier.pyc",
        ]
        self.assertEqual(ignored_paths(paths), set(paths))


if __name__ == "__main__":
    unittest.main()
