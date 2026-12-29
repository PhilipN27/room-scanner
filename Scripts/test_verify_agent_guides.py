"""Owned fixtures and restored negative controls for the guide freshness oracle."""

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from Scripts import verify_agent_guides as verifier


ROOT_COMMANDS = """## Exact commands

| Purpose | Command |
| --- | --- |
| Scaffold | `python3 -B Scripts/verify_xcode_scaffold.py` |
| Python | `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` |
| Selector | `python3 -B Scripts/select_simulators.py --self-test` |
| Core | `swift test` |
| Resolve | `xcodebuild -resolvePackageDependencies -project RoomScanStudio.xcodeproj` |
| Build | `xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build` |
| Npm | `npm --prefix HostedService ci` / `npm --prefix HostedService test` / `npm --prefix HostedService run build` |
"""


class AgentGuideTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary = tempfile.TemporaryDirectory(prefix="agent-guide-tests-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.tracked: set[str] = set()
        self.write("AGENTS.md", ROOT_COMMANDS)
        self.write("Scripts/verify_xcode_scaffold.py", "# structural verifier\n")
        self.write("Scripts/select_simulators.py", "# selector\n")
        self.write("Scripts/test_control.py", "# test fixture\n")
        self.write("Package.swift", "let package = Package(targets: [.testTarget(name: \"CoreTests\")])")
        self.write("RoomScanStudio.xcodeproj/project.pbxproj", "// owned PBX fixture\n")
        self.write(
            "RoomScanStudio.xcodeproj/xcshareddata/xcschemes/RoomScanStudio.xcscheme",
            '<Scheme><BuildAction><BuildActionEntries><BuildActionEntry>'
            '<BuildableReference BlueprintName="RoomScanStudio" '
            'ReferencedContainer="container:RoomScanStudio.xcodeproj"/>'
            '</BuildActionEntry></BuildActionEntries></BuildAction></Scheme>',
        )
        self.write(
            "HostedService/package.json",
            json.dumps({"scripts": {"test": "node --test", "build": "tsc"}}),
        )
        self.write("HostedService/package-lock.json", "{}")
        self.write("HostedService/AGENTS.md", "# Hosted\n")
        self.write("Docs/control.md", "# Control\n")
        self.write("HostedService/scripts/control.mjs", "// control\n")

    def write(self, relative: str, content: str) -> None:
        target = self.root / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(content, encoding="utf-8")
        self.tracked.add(relative)

    def audit(self) -> verifier.AuditResult:
        return verifier.audit(self.root, tracked_files=self.tracked)

    def assert_clean(self) -> None:
        self.assertEqual(self.audit().findings, [])

    def assert_mutation(self, relative: str, replacement: str, code: str) -> None:
        """The same fixture must pass, detect the mutation, then pass restored."""
        original = (self.root / relative).read_text(encoding="utf-8")
        self.assert_clean()
        self.write(relative, replacement)
        self.assertIn(code, {finding.code for finding in self.audit().findings})
        self.write(relative, original)
        self.assert_clean()

    def test_owned_control(self) -> None:
        result = self.audit()
        self.assertEqual(result.findings, [])
        self.assertEqual(result.guides, 2)
        self.assertGreaterEqual(result.commands, 9)

    def test_nonexistent_npm_script_mutation_and_restoration(self) -> None:
        self.assert_mutation(
            "AGENTS.md",
            ROOT_COMMANDS.replace("run build", "run does-not-exist"),
            "npm-script",
        )

    def test_npm_run_ci_is_a_script_not_the_install_operation(self) -> None:
        self.assert_mutation(
            "HostedService/AGENTS.md", "`npm --prefix HostedService run ci`", "npm-script"
        )
        self.write(
            "HostedService/package.json",
            json.dumps({"scripts": {"test": "node --test", "build": "tsc", "ci": "node ci.mjs"}}),
        )
        self.write("HostedService/AGENTS.md", "`npm --prefix HostedService run ci`")
        self.assert_clean()
        # Even a real script named ci cannot replace a documented locked install.
        self.assert_mutation(
            "AGENTS.md", ROOT_COMMANDS.replace("HostedService ci", "HostedService run ci"),
            "table-coverage",
        )

    def test_stale_npm_flag_and_prefix_mutations(self) -> None:
        for old, new, code in (
            ("HostedService test", "HostedService test --if-present", "command-form"),
            ("--prefix HostedService ci", "--prefix MissingService ci", "path-missing"),
            ("--prefix HostedService ci", "--prefex HostedService ci", "command-form"),
        ):
            with self.subTest(new=new):
                self.assert_mutation("AGENTS.md", ROOT_COMMANDS.replace(old, new), code)

    def test_locked_install_can_disable_lifecycle_scripts_but_not_ignore_failures(self) -> None:
        self.write("HostedService/AGENTS.md", "`npm --prefix HostedService ci --ignore-scripts`")
        self.assert_clean()
        for flag in ("--ignore-script", "--if-present", "--force"):
            self.assert_mutation(
                "HostedService/AGENTS.md",
                f"`npm --prefix HostedService ci {flag}`",
                "command-form",
            )

    def test_stale_native_and_python_flags(self) -> None:
        for old, new in (
            ("-sdk iphoneos", "-sdk iphonesimulator"),
            ("CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_ALLOWED=YES"),
            ("--self-test", "--self-tests"),
            ("python3 -B Scripts/verify_xcode_scaffold.py", "python3 Scripts/verify_xcode_scaffold.py"),
            ("swift test", "swift test --stale"),
        ):
            with self.subTest(new=new):
                self.assert_mutation("AGENTS.md", ROOT_COMMANDS.replace(old, new), "command-form")

    def test_missing_script_reference_and_command(self) -> None:
        for content in (
            "# Hosted\nUse `scripts/missing.mjs`.\n",
            "# Hosted\n`python3 -B Scripts/missing.py`\n",
        ):
            self.assert_mutation("HostedService/AGENTS.md", content, "path-missing")

    def test_manifest_references(self) -> None:
        self.write("HostedService/tsconfig.json", "{}")
        self.write("HostedService/AGENTS.md", "Use `package.json` and `tsconfig.json`.")
        self.assert_mutation(
            "HostedService/AGENTS.md", "Use `tsconfig.missing.json`.", "path-missing"
        )

    def test_links_resolve_from_guide_not_repository_root(self) -> None:
        self.write("HostedService/AGENTS.md", '[Control](../Docs/control.md "title")\n')
        self.assert_mutation(
            "HostedService/AGENTS.md", "[Control](Docs/control.md)", "path-missing"
        )

    def test_missing_link_and_escape_controls(self) -> None:
        for target, code in (
            ("../Docs/missing.md", "path-missing"),
            ("../../outside.md", "path-escape"),
            ("%2e%2e/%2e%2e/outside.md", "path-escape"),
            ("/etc/passwd", "path-escape"),
            ("file:///etc/passwd", "link-scheme"),
        ):
            with self.subTest(target=target):
                self.assert_mutation(
                    "HostedService/AGENTS.md", f"[Control]({target})", code
                )

    def test_symlink_and_untracked_links_are_rejected_without_reading(self) -> None:
        self.write("Docs/untracked.md", "# Must not be read\n")
        self.tracked.remove("Docs/untracked.md")
        self.assert_mutation(
            "HostedService/AGENTS.md", "[Control](../Docs/untracked.md)", "path-untracked"
        )
        link = self.root / "Docs/linked.md"
        link.symlink_to("control.md")
        self.tracked.add("Docs/linked.md")
        self.assert_mutation(
            "HostedService/AGENTS.md", "[Control](../Docs/linked.md)", "path-symlink"
        )
        (self.root / "alias").symlink_to("Docs", target_is_directory=True)
        self.tracked.add("alias/control.md")
        self.assert_mutation(
            "HostedService/AGENTS.md", "[Control](../alias/control.md)", "path-symlink"
        )

    def test_symlink_prefix_cannot_hide_behind_parent_traversal(self) -> None:
        (self.root / "alias").symlink_to("Docs", target_is_directory=True)
        self.assert_mutation(
            "HostedService/AGENTS.md", "[Control](../alias/../Docs/control.md)", "path-symlink"
        )

    def test_reference_links_images_angle_paths_and_parentheses(self) -> None:
        self.write("Docs/space (copy).md", "# Control\n")
        self.write(
            "HostedService/AGENTS.md",
            "[a][guide] ![b](../Docs/control.md#heading) [c](<../Docs/space (copy).md>)\n"
            "[guide]: ../Docs/control.md 'title'\n"
            "[external](https://example.invalid/no-network) [anchor](#heading)\n",
        )
        self.assert_clean()
        self.assert_mutation(
            "HostedService/AGENTS.md", "[a][missing]\n", "link-reference"
        )

    def test_quoted_combined_commands_and_shell_continuations(self) -> None:
        self.write(
            "HostedService/AGENTS.md",
            "```sh\n"
            "# explanatory prose is not a command\n"
            "npm --prefix 'HostedService' ci && \\\n"
            'npm --prefix="HostedService" run build; npm --prefix HostedService test\n'
            "```\n"
            "`npm run build` compiles generated output.\n",
        )
        self.assert_clean()
        self.assert_mutation(
            "HostedService/AGENTS.md",
            "`npm --prefix 'HostedService' ci && npm --prefix HostedService run absent`",
            "npm-script",
        )

    def test_paths_with_spaces_are_not_split(self) -> None:
        self.write("Hosted Service/package.json", '{"scripts":{"test":"node --test"}}')
        self.write("Hosted Service/package-lock.json", "{}")
        self.write(
            "HostedService/AGENTS.md",
            "`npm --prefix 'Hosted Service' ci && npm --prefix 'Hosted Service' test`",
        )
        # A package without a guide is not an extra required root-table interface.
        self.assert_clean()
        self.write("Scripts/quoted control.py", "# control\n")
        self.write("HostedService/AGENTS.md", "`python3 -B 'Scripts/quoted control.py'`")
        self.assert_clean()

    def test_exact_table_preserves_shell_pipes_inside_code(self) -> None:
        self.write(
            "AGENTS.md",
            ROOT_COMMANDS.replace(
                "`npm --prefix HostedService ci` / `npm --prefix HostedService test`",
                "`npm --prefix HostedService ci || npm --prefix HostedService test`",
            ),
        )
        self.assert_clean()

    def test_nested_web_skill_reference_needs_two_parent_components(self) -> None:
        self.write(".factory/skills/hosted/SKILL.md", "# Skill fixture\n")
        self.write(
            "HostedService/web/AGENTS.md",
            "Use `../../.factory/skills/hosted/SKILL.md`.",
        )
        self.assert_mutation(
            "HostedService/web/AGENTS.md",
            "Use `../../../.factory/skills/hosted/SKILL.md`.",
            "path-escape",
        )

    def test_prose_code_blocks_and_generated_paths_do_not_become_commands(self) -> None:
        self.write(
            "HostedService/AGENTS.md",
            "```text\nUse the script scripts/control.mjs for owned fixtures.\n"
            "Do not run npm builds on real providers.\n```\n"
            "`dist/manifest.json` and `.test-dist/test.py` are generated.\n"
            "Template `.factory/skills/<name>/SKILL.md`; `npm --prefix <package> test`.\n",
        )
        self.assert_clean()
        self.assertGreater(self.audit().skipped_templates, 0)

    def test_exact_table_rejects_templates_unknown_commands_and_removed_rows(self) -> None:
        for replacement, code in (
            (ROOT_COMMANDS.replace("HostedService ci", "<package> ci"), "command-template"),
            (ROOT_COMMANDS.replace("swift test", "make test"), "table-command"),
            (ROOT_COMMANDS.replace("| Core | `swift test` |\n", ""), "table-coverage"),
            (ROOT_COMMANDS.replace("## Exact commands", "## Removed"), "table-missing"),
        ):
            with self.subTest(code=code):
                self.assert_mutation("AGENTS.md", replacement, code)

    def test_malformed_quoted_command_and_package_json_fail_closed(self) -> None:
        self.assert_mutation(
            "HostedService/AGENTS.md", '`npm --prefix "HostedService test`', "command-syntax"
        )
        self.assert_mutation("HostedService/package.json", "{broken", "package-json")

    def test_unittest_focused_paths_and_discovery_are_checked(self) -> None:
        self.write(
            "HostedService/AGENTS.md",
            "`python3 -B -m unittest Scripts/test_control.py`",
        )
        self.assert_mutation(
            "HostedService/AGENTS.md",
            "`python3 -B -m unittest Scripts/test_absent.py`",
            "path-missing",
        )
        self.assert_mutation(
            "AGENTS.md", ROOT_COMMANDS.replace("-s Scripts", "-s MissingTests"), "command-form"
        )

    def test_tracked_missing_guide_is_not_silently_omitted(self) -> None:
        self.tracked.add("Gone/AGENTS.md")
        self.assertIn("path-missing", {finding.code for finding in self.audit().findings})

    def test_placeholder_command_cannot_hide_broken_concrete_command(self) -> None:
        self.write(
            "HostedService/AGENTS.md",
            "`npm --prefix <package> test && npm --prefix HostedService run build`",
        )
        self.assert_mutation(
            "HostedService/AGENTS.md",
            "`npm --prefix <package> test && npm --prefix HostedService run missing`",
            "npm-script",
        )
        self.assert_mutation(
            "HostedService/AGENTS.md",
            "`npm --prefix <package> test --if-present`",
            "command-form",
        )

    def test_package_script_removal_empty_script_and_missing_lockfile(self) -> None:
        for scripts in ({}, {"test": "", "build": "tsc"}, {"test": 1, "build": "tsc"}):
            with self.subTest(scripts=scripts):
                self.assert_mutation(
                    "HostedService/package.json", json.dumps({"scripts": scripts}), "npm-script"
                )
        lockfile = self.root / "HostedService/package-lock.json"
        self.assert_clean()
        lockfile.unlink()
        self.assertIn("path-missing", {finding.code for finding in self.audit().findings})
        self.write("HostedService/package-lock.json", "{}")
        self.assert_clean()

    def test_command_prefix_symlink_and_escape(self) -> None:
        (self.root / "AliasService").symlink_to("HostedService", target_is_directory=True)
        self.tracked.add("AliasService/package.json")
        for prefix, code in (("AliasService", "path-symlink"), ("../outside", "path-escape")):
            with self.subTest(prefix=prefix):
                self.assert_mutation(
                    "HostedService/AGENTS.md", f"`npm --prefix {prefix} test`", code
                )

    def test_source_test_target_and_shared_scheme_mutations(self) -> None:
        self.assert_mutation(
            "Package.swift", "let package = Package(targets: [])", "swift-source"
        )
        scheme = "RoomScanStudio.xcodeproj/xcshareddata/xcschemes/RoomScanStudio.xcscheme"
        self.assert_mutation(scheme, '<Scheme><BuildAction/></Scheme>', "xcode-source")
        self.assert_mutation(scheme, '<broken', "xcode-source")

    def test_reference_globs_missing_and_untracked_controls(self) -> None:
        self.write("HostedService/AGENTS.md", "Scripts are `scripts/*.mjs`.")
        self.assert_mutation(
            "HostedService/AGENTS.md", "Scripts are `scripts/missing-*.mjs`.", "path-missing"
        )
        self.write("HostedService/scripts/untracked.mjs", "// not an audited input\n")
        self.tracked.remove("HostedService/scripts/untracked.mjs")
        self.assert_mutation(
            "HostedService/AGENTS.md", "Use `scripts/untracked.mjs`.", "path-untracked"
        )

    def test_link_syntax_and_templates_fail_closed(self) -> None:
        for text, code in (
            ("[Control](../Docs/control.md", "link-syntax"),
            ("[Control](<../Docs/control.md)", "link-syntax"),
            ("[Control](../Docs/<name>.md)", "link-template"),
            ("[Control](//example.invalid/control.md)", "link-scheme"),
        ):
            with self.subTest(text=text):
                self.assert_mutation("HostedService/AGENTS.md", text, code)

    def test_code_example_links_are_not_treated_as_real_links(self) -> None:
        self.write(
            "HostedService/AGENTS.md",
            "`[example](../not-real.txt)`\n```md\n[example](../also-not-real.txt)\n```\n",
        )
        self.assert_clean()
        self.assertEqual(self.audit().links, 0)

    def test_shell_chains_with_empty_or_unknown_commands_fail_closed(self) -> None:
        for command, code in (
            ("npm --prefix HostedService test &&", "command-syntax"),
            ("npm --prefix HostedService test && && npm --prefix HostedService ci", "command-syntax"),
            ("npm --prefix HostedService test && make deploy", "command-form"),
        ):
            with self.subTest(command=command):
                self.assert_mutation("HostedService/AGENTS.md", f"`{command}`", code)

    def test_cli_uses_git_scope_and_nonzero_for_mutation(self) -> None:
        subprocess.run(["git", "init", "-q", str(self.root)], check=True, capture_output=True)
        subprocess.run(
            ["git", "-C", str(self.root), "add", "--", *sorted(self.tracked)],
            check=True, capture_output=True,
        )
        script = Path(__file__).with_name("verify_agent_guides.py")
        command = [sys.executable, "-B", str(script), "--root", str(self.root)]
        control = subprocess.run(command, capture_output=True, text=True, check=False)
        self.assertEqual(control.returncode, 0, control.stdout + control.stderr)
        self.assertIn("PASS", control.stdout)
        # Untracked guides/operator inputs must never enlarge scope.
        self.write("operator/AGENTS.md", "`npm --prefix secret deploy`")
        self.write("HostedService/AGENTS.md", "[bad](../missing.md)")
        negative = subprocess.run(command, capture_output=True, text=True, check=False)
        self.assertEqual(negative.returncode, 1, negative.stdout + negative.stderr)
        self.assertIn("HostedService/AGENTS.md:1", negative.stdout)
        self.assertNotIn("operator/AGENTS.md", negative.stdout)


if __name__ == "__main__":
    unittest.main()
