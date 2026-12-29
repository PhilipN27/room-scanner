#!/usr/bin/env python3
"""Static freshness checks for tracked AGENTS.md files; never run their commands.

Coverage is deliberately bounded: Markdown inline/reference links; code spans
and fences containing checked-in script/document/manifest paths; npm ci/test/run;
Swift test; the root unsigned Xcode forms; Python -B script invocations and
unittest. Commands are tokenized with shlex, not interpreted as a shell. Unknown
commands in the root Exact commands table fail; elsewhere they are outside this
oracle. Templates and generated path examples are counted, not read. Link
fragments and remote URLs are not fetched or checked. This is not a build oracle.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass, field
import fnmatch
import json
from pathlib import Path, PurePosixPath
import re
import shlex
import subprocess
from typing import Iterable
from urllib.parse import unquote, urlsplit
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]
COMMANDS = {"npm", "python3", "swift", "xcodebuild"}
SEPARATORS = {"&&", "||", ";", "|", "/"}
TEMPLATE = re.compile(r"<[^>]+>|\$\{?[\w(]|\{\{")
GENERATED_PARTS = {
    "dist", ".test-dist", "node_modules", ".build", ".swiftpm", ".artifacts",
    "DerivedData", "cdk.out", "test-results",
}
GENERATED_NAMES = {"asset-manifest.json", "cdk.context.json"}
PATH_TOKEN = re.compile(r"[.\w/<>{}*?%$:+@~-]+(?:[.][\w*-]+)")
SCRIPT_OR_DOCUMENT = re.compile(r"\.(?:py|mjs|sh|md)$")
MANIFEST = re.compile(
    r"(?:package(?:-lock)?\.json|tsconfig(?:\.[\w-]+)?\.json|"
    r"migration-manifest\.json|Package\.swift|Package\.resolved|"
    r"project\.pbxproj|ci\.yml)$"
)


@dataclass(frozen=True, order=True)
class Finding:
    guide: str
    line: int
    code: str
    detail: str

    def __str__(self) -> str:
        return f"{self.guide}:{self.line}: [{self.code}] {self.detail}"


@dataclass
class AuditResult:
    findings: list[Finding] = field(default_factory=list)
    guides: int = 0
    commands: int = 0
    links: int = 0
    references: int = 0
    table_commands: int = 0
    skipped_templates: int = 0
    skipped_generated: int = 0


@dataclass(frozen=True)
class Segment:
    text: str
    line: int
    # Shell fences are logical command lines; other code is still scanned for paths.
    shell: bool = False


def tracked_inventory(root: Path) -> set[str]:
    """Only Git's index determines production scope, including deleted files."""
    completed = subprocess.run(
        ["git", "-C", str(root), "ls-files", "-z"],
        check=True, capture_output=True, timeout=30,
    )
    return {
        value.decode("utf-8") for value in completed.stdout.split(b"\0") if value
    }


def code_segments(text: str) -> list[Segment]:
    """Retain line bindings, join shell continuations, and avoid scanning fences twice."""
    result: list[Segment] = []
    fence: str | None = None
    shell = False
    pending = ""
    pending_line = 0
    for line_number, line in enumerate(text.splitlines(), 1):
        marker = re.match(r"^\s*(`{3,}|~{3,})(.*)$", line)
        if marker:
            if fence is None:
                fence = marker[1][0]
                shell = marker[2].strip().lower() in {"sh", "shell", "bash", "zsh", ""}
            elif marker[1][0] == fence:
                if pending:
                    result.append(Segment(pending, pending_line, shell))
                    pending = ""
                fence = None
            continue
        if fence is not None:
            if not pending:
                pending_line = line_number
            pending += line.rstrip().removesuffix("\\") if line.rstrip().endswith("\\") else line
            if line.rstrip().endswith("\\"):
                pending += " "
                continue
            result.append(Segment(pending, pending_line, shell))
            pending = ""
        else:
            for match in re.finditer(r"(`+)(.+?)\1", line):
                result.append(Segment(match[2], line_number))
    if pending:
        result.append(Segment(pending, pending_line, shell))
    return result


def link_destination(source: str, start: int, inline: bool) -> tuple[str, int] | None:
    """Parse a bounded Markdown destination (angles, escapes, balanced parentheses)."""
    cursor = start
    while cursor < len(source) and source[cursor].isspace():
        cursor += 1
    if cursor >= len(source):
        return None
    if source[cursor] == "<":
        end = source.find(">", cursor + 1)
        return (source[cursor + 1:end], end + 1) if end >= 0 else None
    begin = cursor
    depth = 0
    while cursor < len(source):
        character = source[cursor]
        if character == "\\" and cursor + 1 < len(source):
            cursor += 2
            continue
        if character.isspace():
            break
        if character == "(":
            depth += 1
        elif character == ")":
            if depth == 0 and inline:
                break
            depth -= 1
        cursor += 1
    if cursor == begin:
        return ("", cursor) if inline else None
    return re.sub(r"\\([\\() ])", r"\1", source[begin:cursor]), cursor


def visible_markdown(text: str) -> str:
    """Blank code while preserving newlines/offsets so example links are not links."""
    lines = text.splitlines(keepends=True)
    fence: str | None = None
    output: list[str] = []
    for line in lines:
        marker = re.match(r"^\s*(`{3,}|~{3,})", line)
        if marker:
            if fence is None:
                fence = marker[1][0]
            elif marker[1][0] == fence:
                fence = None
            output.append(re.sub(r"[^\n]", " ", line))
        elif fence is not None:
            output.append(re.sub(r"[^\n]", " ", line))
        else:
            output.append(re.sub(r"(`+)(.+?)\1", lambda m: " " * len(m[0]), line))
    return "".join(output)


def table_cells(line: str) -> list[str]:
    """Do not mistake quoted shell/code pipes for Markdown column separators."""
    visible = re.sub(r"(`+)(.+?)\1", lambda m: " " * len(m[0]), line)
    boundaries = [m.start() for m in re.finditer(r"(?<!\\)\|", visible)]
    return [
        line[begin + 1:end].strip()
        for begin, end in zip(boundaries, boundaries[1:])
    ]


class Auditor:
    def __init__(self, root: Path, tracked: set[str]) -> None:
        self.root = root
        self.tracked = tracked
        self.result = AuditResult()
        self.packages: dict[str, dict[str, object] | None] = {}
        self.table_interfaces: set[str] = set()

    def error(self, guide: str, line: int, code: str, detail: str) -> None:
        self.result.findings.append(Finding(guide, line, code, detail))

    def safe_path(self, guide: str, line: int, value: str, base: str = "") -> Path | None:
        """Reject escape and *every* symlink component before opening tracked bytes."""
        if not value or "\0" in value or "\\" in value or PurePosixPath(value).is_absolute():
            self.error(guide, line, "path-escape", f"unsafe repository path: {value!r}")
            return None
        parts = list(PurePosixPath(base).parts)
        for component in value.split("/"):
            if component in {"", "."}:
                continue
            if component == "..":
                if not parts:
                    self.error(guide, line, "path-escape", f"path escapes repository: {value}")
                    return None
                parts.pop()
            else:
                parts.append(component)
            current = self.root.joinpath(*parts)
            if current.is_symlink():
                self.error(guide, line, "path-symlink", f"symlink path is forbidden: {value}")
                return None
        relative = "/".join(parts)
        candidate = self.root / relative
        if not candidate.exists():
            self.error(guide, line, "path-missing", f"missing repository path: {relative or value}")
            return None
        if relative not in self.tracked and not (
            candidate.is_dir() and any(p.startswith(relative + "/") for p in self.tracked)
        ):
            self.error(guide, line, "path-untracked", f"path is not tracked: {relative or value}")
            return None
        return candidate

    def file_path(self, guide: str, line: int, value: str, base: str = "") -> Path | None:
        path = self.safe_path(guide, line, value, base)
        if path is not None and not path.is_file():
            self.error(guide, line, "path-type", f"expected tracked file: {value}")
            return None
        return path

    def read(self, guide: str, line: int, value: str, base: str = "") -> str | None:
        path = self.file_path(guide, line, value, base)
        if path is None:
            return None
        try:
            return path.read_text(encoding="utf-8")
        except (OSError, UnicodeError) as error:
            self.error(guide, line, "path-read", f"cannot read {value}: {error}")
            return None

    def check_links(self, guide: str, text: str) -> None:
        visible = visible_markdown(text)
        definitions: dict[str, str] = {}
        for match in re.finditer(r"(?m)^ {0,3}\[([^\]]+)\]:[ \t]*(.*)$", visible):
            destination = link_destination(match[2], 0, False)
            if destination is None:
                self.error(guide, visible.count("\n", 0, match.start()) + 1,
                           "link-syntax", "malformed reference-link definition")
                continue
            definitions[" ".join(match[1].lower().split())] = destination[0]
            self.check_link(guide, visible.count("\n", 0, match.start()) + 1, destination[0])
        # Reference definitions are handled once above, not as shortcut references.
        visible = re.sub(r"(?m)^ {0,3}\[[^\]]+\]:.*$", lambda m: " " * len(m[0]), visible)
        for match in re.finditer(r"!?\[([^\]\n]+)\](?!:)", visible):
            end = match.end()
            line = visible.count("\n", 0, match.start()) + 1
            if visible[end:end + 1] == "(":
                destination = link_destination(visible, end + 1, True)
                if destination is None:
                    self.error(guide, line, "link-syntax", "malformed inline link")
                else:
                    # A title is optional; a closing parenthesis is mandatory.
                    suffix = visible[destination[1]:].split("\n", 1)[0]
                    if not re.match(r"""^\s*(?:["'][^"']*["']\s*)?\)""", suffix):
                        self.error(guide, line, "link-syntax", "unterminated inline link")
                    self.check_link(guide, line, destination[0])
            elif visible[end:end + 1] == "[":
                close = visible.find("]", end + 1)
                label = visible[end + 1:close] or match[1]
                key = " ".join(label.lower().split())
                if close < 0 or key not in definitions:
                    self.error(guide, line, "link-reference", f"undefined link reference: {label}")
            else:
                key = " ".join(match[1].lower().split())
                # Bare brackets are often prose; only defined shortcut references are links.
                if key in definitions:
                    continue

    def check_link(self, guide: str, line: int, destination: str) -> None:
        self.result.links += 1
        if TEMPLATE.search(destination):
            self.error(guide, line, "link-template", f"link is not a concrete target: {destination}")
            return
        try:
            parsed = urlsplit(destination)
        except ValueError:
            self.error(guide, line, "link-syntax", f"invalid link: {destination}")
            return
        if parsed.scheme or parsed.netloc:
            if parsed.scheme.lower() not in {"https", "http", "mailto"} or parsed.netloc and not parsed.scheme:
                self.error(guide, line, "link-scheme", f"unsupported link scheme: {destination}")
            return
        if not parsed.path:
            return  # Same-document anchors are intentionally outside fragment coverage.
        self.safe_path(guide, line, unquote(parsed.path), str(PurePosixPath(guide).parent))

    def reference_base(self, guide: str, value: str) -> tuple[str, str]:
        if value == "Package.swift":
            return "", value  # The only Swift package is explicitly at repository root.
        if value == "Package.resolved":
            return "", "RoomScanStudio.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
        first = value.split("/", 1)[0]
        root_directories = {p.split("/", 1)[0] for p in self.tracked if "/" in p}
        if first in root_directories and not first.startswith("."):
            return "", value
        return str(PurePosixPath(guide).parent), value

    def check_references(self, guide: str, segment: Segment) -> None:
        if re.match(r"^\s*(?:npm|python3|swift|xcodebuild)(?:\s|$)", segment.text):
            # Command handlers bind paths to argument roles (e.g. -p is a
            # unittest pattern, not a standalone repository filename).
            return
        for match in PATH_TOKEN.finditer(segment.text):
            value = match[0].rstrip(".:")
            if not (SCRIPT_OR_DOCUMENT.search(value) or MANIFEST.search(value)):
                continue
            if TEMPLATE.search(value):
                self.result.skipped_templates += 1
                continue
            base, value = self.reference_base(guide, value)
            relative = str(PurePosixPath(base) / value)
            if relative not in self.tracked and (
                any(p in GENERATED_PARTS for p in PurePosixPath(value).parts)
                or PurePosixPath(value).name in GENERATED_NAMES
                or value.startswith("evidence/") and "*" in value
            ):
                self.result.skipped_generated += 1
                continue
            self.result.references += 1
            if "*" in value or "?" in value:
                matches = [p for p in self.tracked if fnmatch.fnmatchcase(p, relative)]
                if not matches:
                    self.error(guide, segment.line, "path-missing", f"no tracked paths match: {relative}")
                for target in matches:
                    self.file_path(guide, segment.line, target)
            else:
                self.file_path(guide, segment.line, value, base)

    def package(self, guide: str, line: int, prefix: str) -> dict[str, object] | None:
        source = self.read(guide, line, f"{prefix}/package.json")
        if source is None:
            return None
        # Read fresh for every invocation; the cache only avoids repeated JSON decoding.
        if prefix not in self.packages:
            try:
                data = json.loads(source)
                if not isinstance(data, dict) or not isinstance(data.get("scripts", {}), dict):
                    raise ValueError("expected an object with a scripts object")
                self.packages[prefix] = data
            except (ValueError, TypeError) as error:
                self.error(guide, line, "package-json", f"invalid {prefix}/package.json: {error}")
                self.packages[prefix] = None
        return self.packages[prefix]

    def nearest_package(self, guide: str) -> str | None:
        parent = PurePosixPath(guide).parent
        for directory in [parent, *parent.parents]:
            if str(directory / "package.json") in self.tracked:
                return str(directory)
        return None

    def check_npm(self, guide: str, line: int, tokens: list[str]) -> str | None:
        remaining = tokens[1:]
        prefix = self.nearest_package(guide)
        if remaining and remaining[0] == "--prefix":
            if len(remaining) < 3:
                self.error(guide, line, "command-form", "npm --prefix requires a path and operation")
                return None
            prefix, remaining = remaining[1], remaining[2:]
        elif remaining and remaining[0].startswith("--prefix="):
            prefix, remaining = remaining[0].split("=", 1)[1], remaining[1:]
        if prefix is None:
            self.error(guide, line, "command-form", "npm command has no tracked package context")
            return None
        install = remaining in (["ci"], ["ci", "--ignore-scripts"])
        if install:
            operation = "ci"
        elif remaining == ["test"]:
            operation = "test"
        elif len(remaining) == 2 and remaining[0] == "run" and not remaining[1].startswith("-"):
            operation = remaining[1]
        else:
            self.error(guide, line, "command-form", f"unsupported npm flags/operation: {shlex.join(tokens)}")
            return None
        if TEMPLATE.search(prefix) or TEMPLATE.search(operation):
            self.result.skipped_templates += 1
            return None
        data = self.package(guide, line, prefix)
        if data is None:
            return None
        if install:
            self.file_path(guide, line, f"{prefix}/package-lock.json")
        else:
            scripts = data.get("scripts", {})
            assert isinstance(scripts, dict)
            if not isinstance(scripts.get(operation), str) or not str(scripts[operation]).strip():
                self.error(guide, line, "npm-script", f"{prefix}/package.json has no script {operation!r}")
        return f"npm:{prefix}:ci" if install else f"npm:{prefix}:run:{operation}"

    def check_python(self, guide: str, line: int, tokens: list[str]) -> str | None:
        if len(tokens) < 3 or tokens[1] != "-B":
            self.error(guide, line, "command-form", "Python guide commands must use python3 -B")
            return None
        arguments = tokens[2:]
        if arguments[:2] == ["-m", "unittest"]:
            tests = arguments[2:]
            if tests == ["discover", "-s", "Scripts", "-p", "test_*.py"]:
                self.safe_path(guide, line, "Scripts")
                if not any(fnmatch.fnmatchcase(p, "Scripts/test_*.py") for p in self.tracked):
                    self.error(guide, line, "path-missing", "unittest discovery matches no tracked tests")
                return "python:unittest"
            if tests and all(p.startswith("Scripts/") and p.endswith(".py") for p in tests):
                for path in tests:
                    self.file_path(guide, line, path)
                return "python:focused-unittest"
            self.error(guide, line, "command-form", "unsupported unittest discovery/arguments")
            return None
        script = arguments[0]
        self.file_path(guide, line, script)
        # This interface deliberately excludes arbitrary artifact/operator flags.
        expected = ["--self-test"] if script == "Scripts/select_simulators.py" else []
        if not script.startswith("Scripts/") or not script.endswith(".py") or arguments[1:] != expected:
            self.error(guide, line, "command-form", f"unsupported Python script flags: {shlex.join(tokens)}")
            return None
        return f"python:{script}"

    def check_swift(self, guide: str, line: int, tokens: list[str]) -> str | None:
        if tokens != ["swift", "test"]:
            self.error(guide, line, "command-form", "approved Core command is swift test")
            return None
        source = self.read(guide, line, "Package.swift")
        if source is not None and not re.search(r"\.testTarget\s*\(", source):
            self.error(guide, line, "swift-source", "Package.swift no longer declares a testTarget")
        return "swift:test"

    def check_xcode(self, guide: str, line: int, tokens: list[str]) -> str | None:
        # Compare token roles, not whitespace/quoting or an entire copied guide.
        arguments = tokens[1:]
        options: dict[str, str] = {}
        actions: list[str] = []
        cursor = 0
        while cursor < len(arguments):
            token = arguments[cursor]
            if token in {"-project", "-scheme", "-sdk", "-destination"}:
                if cursor + 1 == len(arguments) or token in options:
                    break
                options[token] = arguments[cursor + 1]
                cursor += 2
            else:
                actions.append(token)
                cursor += 1
        resolve = options == {"-project": "RoomScanStudio.xcodeproj"} and actions == ["-resolvePackageDependencies"]
        build = options == {
            "-project": "RoomScanStudio.xcodeproj", "-scheme": "RoomScanStudio",
            "-sdk": "iphoneos", "-destination": "generic/platform=iOS",
        } and sorted(actions) == ["CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO", "build"]
        if cursor != len(arguments) or not (resolve or build):
            self.error(guide, line, "command-form", f"unsupported/stale Xcode flags: {shlex.join(tokens)}")
            return None
        self.file_path(guide, line, "RoomScanStudio.xcodeproj/project.pbxproj")
        if build:
            source = self.read(
                guide, line, "RoomScanStudio.xcodeproj/xcshareddata/xcschemes/RoomScanStudio.xcscheme"
            )
            if source is not None:
                try:
                    scheme = ET.fromstring(source)
                    if not any(
                        node.get("BlueprintName") == "RoomScanStudio"
                        and node.get("ReferencedContainer") == "container:RoomScanStudio.xcodeproj"
                        for node in scheme.findall(".//BuildAction//BuildableReference")
                    ):
                        raise ValueError("shared scheme has no RoomScanStudio project build reference")
                except (ET.ParseError, ValueError) as error:
                    self.error(guide, line, "xcode-source", f"invalid shared scheme: {error}")
        return "xcode:resolve" if resolve else "xcode:build"

    def check_commands(self, guide: str, segment: Segment, exact: bool = False) -> None:
        text = segment.text.strip()
        # Mixed prose in a text fence is not shell. Inline spans with commands
        # begin at the recognized executable; table cells contain only code spans.
        executable = re.match(r"^(npm|python3|swift|xcodebuild)(?:\s|$)", text)
        if not executable:
            if exact:
                self.error(guide, segment.line, "table-command", f"unsupported exact-table command: {text}")
            return
        try:
            lexer = shlex.shlex(text, posix=True, punctuation_chars=";&|")
            lexer.whitespace_split = True
            tokens = list(lexer)
        except ValueError as error:
            self.error(guide, segment.line, "command-syntax", f"invalid quoting: {error}")
            return
        chunks: list[list[str]] = [[]]
        for token in tokens:
            if token in SEPARATORS:
                if not chunks[-1]:
                    self.error(guide, segment.line, "command-syntax", "empty command in chain")
                chunks.append([])
            else:
                chunks[-1].append(token)
        if not chunks[-1]:
            self.error(guide, segment.line, "command-syntax", "empty/trailing command")
        for chunk in chunks:
            if not chunk:
                continue
            if chunk[0] not in COMMANDS:
                self.error(guide, segment.line, "command-form", f"unsupported command in recognized chain: {chunk[0]}")
                continue
            self.result.commands += 1
            if exact:
                self.result.table_commands += 1
                if any(TEMPLATE.search(token) for token in chunk):
                    self.error(guide, segment.line, "command-template", "exact command table contains a placeholder")
                    continue
            handler = {
                "npm": self.check_npm, "python3": self.check_python,
                "swift": self.check_swift, "xcodebuild": self.check_xcode,
            }[chunk[0]]
            interface = handler(guide, segment.line, chunk)
            if exact and interface:
                self.table_interfaces.add(interface)

    def check_root_table(self, text: str) -> set[int]:
        lines = text.splitlines()
        heading = next((i for i, line in enumerate(lines) if line.strip() == "## Exact commands"), None)
        if heading is None:
            self.error("AGENTS.md", 1, "table-missing", "root guide is missing ## Exact commands")
            return set()
        table_lines: set[int] = set()
        command_column: int | None = None
        for index in range(heading + 1, len(lines)):
            line = lines[index]
            if line.startswith("## "):
                break
            if not line.lstrip().startswith("|"):
                continue
            cells = table_cells(line)
            if "Command" in cells:
                command_column = cells.index("Command")
                table_lines.add(index + 1)
                continue
            if command_column is None or all(re.fullmatch(r"[: -]+", cell) for cell in cells):
                continue
            table_lines.add(index + 1)
            if len(cells) <= command_column:
                self.error("AGENTS.md", index + 1, "table-command", "missing command cell")
                continue
            cell = cells[command_column]
            segments = code_segments(cell)
            remainder = re.sub(r"(`+)(.+?)\1", "", cell).strip()
            if not segments or re.sub(r"\s|/", "", remainder):
                self.error("AGENTS.md", index + 1, "table-command", "command cell must contain code spans separated by /")
            for segment in segments:
                self.check_commands("AGENTS.md", Segment(segment.text, index + 1), exact=True)
        if not self.result.table_commands:
            self.error("AGENTS.md", heading + 1, "table-missing", "root exact command table is empty")
        required = {
            "swift:test", "xcode:resolve", "xcode:build", "python:unittest",
            "python:Scripts/verify_xcode_scaffold.py", "python:Scripts/select_simulators.py",
        }
        for path in self.tracked:
            if path.endswith("/AGENTS.md") and path.startswith("HostedService/"):
                prefix = str(PurePosixPath(path).parent)
                if f"{prefix}/package.json" in self.tracked:
                    required.add(f"npm:{prefix}:ci")
                    # Offline infrastructure's verification script is its full test gate.
                    alternatives = {f"npm:{prefix}:run:test", f"npm:{prefix}:run:verify"}
                    if not alternatives & self.table_interfaces:
                        self.error("AGENTS.md", heading + 1, "table-coverage",
                                   f"exact table lacks npm test/verify for {prefix}")
        for interface in sorted(required - self.table_interfaces):
            self.error("AGENTS.md", heading + 1, "table-coverage", f"exact table lacks {interface}")
        return table_lines

    def run(self) -> AuditResult:
        guides = sorted(p for p in self.tracked if PurePosixPath(p).name == "AGENTS.md")
        if "AGENTS.md" not in guides:
            self.error("AGENTS.md", 1, "guide-missing", "root AGENTS.md is not tracked")
        for guide in guides:
            self.result.guides += 1
            source = self.read(guide, 1, guide)
            if source is None:
                continue
            self.check_links(guide, source)
            table_lines = self.check_root_table(source) if guide == "AGENTS.md" else set()
            for segment in code_segments(source):
                self.check_references(guide, segment)
                if segment.line not in table_lines:
                    self.check_commands(guide, segment)
        self.result.findings = sorted(set(self.result.findings))
        return self.result


def audit(root: Path, *, tracked_files: Iterable[str] | None = None) -> AuditResult:
    """Tests may supply an owned inventory; CLI always uses git ls-files."""
    root = root.resolve()
    tracked = set(tracked_files) if tracked_files is not None else tracked_inventory(root)
    if any(PurePosixPath(p).is_absolute() or ".." in PurePosixPath(p).parts for p in tracked):
        raise ValueError("tracked inventory contains unsafe paths")
    return Auditor(root, tracked).run()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT, help="repository root (default: this script's repository)")
    arguments = parser.parse_args(argv)
    try:
        result = audit(arguments.root)
    except (OSError, UnicodeError, ValueError, subprocess.SubprocessError) as error:
        print(f"FAIL: cannot audit tracked guide scope: {error}")
        return 1
    for finding in result.findings:
        print(finding)
    print(
        f"{'FAIL' if result.findings else 'PASS'}: {result.guides} tracked guides; "
        f"{result.commands} recognized commands ({result.table_commands} root-table); "
        f"{result.links} links; {result.references} script/document/manifest references; "
        f"{len(result.findings)} findings."
    )
    print(
        "Coverage: local Markdown targets (not anchors/remote content), code path references, "
        "npm ci/test/run against tracked package inputs, approved Python/Core/unsigned Xcode forms. "
        f"Skipped {result.skipped_templates} templates and {result.skipped_generated} generated examples. "
        "Other prose/commands are outside scope; no documented command or provider was executed."
    )
    return 1 if result.findings else 0


if __name__ == "__main__":
    raise SystemExit(main())
