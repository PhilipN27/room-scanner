#!/usr/bin/env python3
"""Structural and provenance oracle for ArchViz rendering dependencies (Satin + vendored xatlas).

Standard library only. Verifies:
- Vendored jpcy/xatlas exact origin, revision, MIT license, reviewed file inventory,
  SHA-256 digests, absence of symlinks, and absence of unexpected files.
- Adapter isolation: Satin and xatlas are reachable only through app-owned adapters,
  Core remains free of Satin/xatlas references (Core neutrality is owned by VAL-MESH-021),
  and no fictitious upstream xatlas SwiftPM pin exists.
- Explicit PBX membership for C++, Swift, and test adapter files plus bridging header and C++17.
- Synchronized Docs/dependencies.md entries for Satin, xatlas, and preserved existing pins.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

SATIN_URL = "https://github.com/Hi-Rez/Satin.git"
SATIN_REVISION = "a91c469f517cef1946d5ed4dd9771df4843a30ef"
SATIN_REFERENCE_ID = "B50000000000000000000003"
SATIN_PRODUCT_ID = "B60000000000000000000005"
SATIN_BUILD_FILE_ID = "AD4000000000000000000001"

XATLAS_ORIGIN = "jpcy/xatlas"
XATLAS_REPO_URL = "https://github.com/jpcy/xatlas"
XATLAS_REVISION = "f700c7790aaa030e794b52ba7791a05c085faf0c"
XATLAS_MANIFEST_NAME = "XAtlasProvenanceManifest.json"
XATLAS_LICENSE_NAME = "LICENSE"
XATLAS_LICENSE_SHA256 = "2c16d5b1c2808277fe975b4f70f0fd9afc9b3bcf04e6c676665a82cb2d5579e3"

XATLAS_EXPECTED_FILES: dict[str, dict[str, object]] = {
    "LICENSE": {
        "upstreamPath": "LICENSE",
        "role": "license",
        "byteCount": 1075,
        "sha256": XATLAS_LICENSE_SHA256,
    },
    "xatlas.h": {
        "upstreamPath": "source/xatlas/xatlas.h",
        "role": "header",
        "byteCount": 9904,
        "sha256": "e7675335ad8ab1c1cc9060ad153cf6b8ba2ee914282044eb5f02c49590218fbd",
    },
    "xatlas.cpp": {
        "upstreamPath": "source/xatlas/xatlas.cpp",
        "role": "source",
        "byteCount": 332735,
        "sha256": "0ed0283aad005c94738cb0cc4612dba264379d29dea5b3c9b242f2d4752d5df4",
    },
}

MIT_LICENSE_REQUIRED_FRAGMENTS = (
    "MIT License",
    "Copyright (c) 2018-2020 Jonathan Young",
    "Permission is hereby granted, free of charge, to any person obtaining a copy",
    "The above copyright notice and this permission notice shall be included in all",
    'THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND',
)

XATLAS_VENDOR_REL = Path("RoomScanStudio") / "Infrastructure" / "ArchViz" / "Vendor" / "xatlas"
ADAPTERS_REL = Path("RoomScanStudio") / "Infrastructure" / "ArchViz" / "Adapters"
BRIDGING_HEADER_REL = "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomScanStudio-Bridging-Header.h"

ALLOWED_SATIN_IMPORT_REL = {
    "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomSatinRendererAdapter.swift",
}
ALLOWED_XATLAS_INCLUDE_REL = {
    "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomXAtlasBridge.cpp",
    "RoomScanStudio/Infrastructure/ArchViz/Vendor/xatlas/xatlas.cpp",
}
ALLOWED_XATLAS_BRIDGE_SYMBOL_REL = {
    "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomXAtlasBridge.h",
    "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomXAtlasBridge.cpp",
    "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomXAtlasUVAdapter.swift",
}
ADAPTER_CONTRACT_REL = (
    "RoomScanStudio/Infrastructure/ArchViz/Adapters/ArchVizRenderFault.swift",
    "RoomScanStudio/Infrastructure/ArchViz/Adapters/ArchVizRenderContracts.swift",
)

APP_SOURCES_PHASE = "A80000000000000000000001"
TEST_SOURCES_PHASE = "A80000000000000000000004"
APP_CONFIG_IDS = ("A62000000000000000000001", "A62000000000000000000002")

REQUIRED_APP_ADAPTER_SOURCES = (
    "xatlas.cpp",
    "RoomXAtlasBridge.cpp",
    "ArchVizRenderFault.swift",
    "ArchVizRenderContracts.swift",
    "RoomSatinRendererAdapter.swift",
    "RoomXAtlasUVAdapter.swift",
)
REQUIRED_TEST_ADAPTER_SOURCES = (
    "ArchVizDependencyAdapterTests.swift",
)

SOURCE_EXTENSIONS = {".swift", ".h", ".hpp", ".c", ".cpp", ".m", ".mm"}


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        while True:
            chunk = handle.read(65536)
            if not chunk:
                break
            digest.update(chunk)
    return digest.hexdigest()


def object_body(pbx: str, identifier: str) -> str | None:
    pattern = rf"(?m)^\s*{re.escape(identifier)}\s*/\*[^\r\n]*?\*/\s*=\s*\{{"
    match = re.search(pattern, pbx)
    if match is None:
        return None
    depth = 1
    for index in range(match.end(), len(pbx)):
        ch = pbx[index]
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return pbx[match.end():index]
    return None


def phase_member_names(pbx: str, phase_id: str) -> set[str]:
    body = object_body(pbx, phase_id)
    if body is None:
        return set()
    files_match = re.search(r"files\s*=\s*\((.*?)\);", body, re.S)
    if files_match is None:
        return set()
    names: set[str] = set()
    for line in files_match.group(1).splitlines():
        comment = re.search(r"/\*\s*([^\s*/][^*]*?)\s+in\s+(?:Sources|Resources|Frameworks)\s*\*/", line)
        if comment:
            names.add(comment.group(1).strip())
    return names


def _check_ancestors_no_symlink(target: Path, stop_at: Path) -> str | None:
    current = target
    while True:
        if current.is_symlink():
            return str(current)
        if current == stop_at or current.parent == current:
            break
        current = current.parent
    return None


def xatlas_provenance_errors(
    vendor_dir: Path | None = None,
    repo_root: Path | None = None,
) -> list[str]:
    """Verify vendored xatlas provenance, MIT license, inventory, digests, and symlink hygiene."""
    root = repo_root or ROOT
    vdir = vendor_dir or (root / XATLAS_VENDOR_REL)
    errors: list[str] = []

    if not vdir.exists() and not vdir.is_symlink():
        return [f"xatlas vendor directory is missing: {vdir}"]

    symlink_ancestor = _check_ancestors_no_symlink(vdir, root if str(vdir).startswith(str(root)) else vdir.parent)
    if symlink_ancestor is not None:
        errors.append(f"xatlas symlink rejected at {symlink_ancestor}")
        return errors

    if not vdir.is_dir():
        return [f"xatlas vendor path is not a directory: {vdir}"]

    # Walk directory without following symlinks to catch any symlink or unexpected entry.
    observed_files: set[str] = set()
    stack = [vdir]
    while stack:
        current = stack.pop()
        for entry in sorted(os.scandir(current), key=lambda item: item.name):
            entry_path = Path(entry.path)
            rel = entry_path.relative_to(vdir).as_posix()
            if entry.is_symlink():
                errors.append(f"xatlas symlink rejected: {rel}")
                continue
            if entry.is_dir(follow_symlinks=False):
                errors.append(f"xatlas unexpected subdirectory in vendor tree: {rel}")
                stack.append(entry_path)
                continue
            if not entry.is_file(follow_symlinks=False):
                errors.append(f"xatlas non-regular file rejected: {rel}")
                continue
            observed_files.add(rel)

    allowed_on_disk = set(XATLAS_EXPECTED_FILES.keys()) | {XATLAS_MANIFEST_NAME}
    for unexpected in sorted(observed_files - allowed_on_disk):
        errors.append(f"xatlas unexpected file in vendor tree: {unexpected}")

    manifest_path = vdir / XATLAS_MANIFEST_NAME
    if XATLAS_MANIFEST_NAME not in observed_files:
        errors.append(f"xatlas provenance manifest missing: {XATLAS_MANIFEST_NAME}")
        return errors

    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        errors.append(f"xatlas provenance manifest unreadable JSON: {exc}")
        return errors

    if not isinstance(manifest, dict):
        errors.append("xatlas provenance manifest must be a JSON object")
        return errors

    if manifest.get("schemaVersion") != 1:
        errors.append(f"xatlas provenance manifest unexpected schemaVersion: {manifest.get('schemaVersion')!r}")
    if manifest.get("library") != "xatlas":
        errors.append(f"xatlas provenance manifest unexpected library: {manifest.get('library')!r}")
    if manifest.get("origin") != XATLAS_ORIGIN:
        errors.append(f"xatlas provenance origin mismatch: expected {XATLAS_ORIGIN!r}, got {manifest.get('origin')!r}")
    if manifest.get("repositoryURL") != XATLAS_REPO_URL:
        errors.append(
            f"xatlas provenance repositoryURL mismatch: expected {XATLAS_REPO_URL!r}, got {manifest.get('repositoryURL')!r}"
        )
    if manifest.get("revision") != XATLAS_REVISION:
        errors.append(
            f"xatlas provenance revision mismatch: expected {XATLAS_REVISION!r}, got {manifest.get('revision')!r}"
        )
    if manifest.get("integrationMode") != "vendored-source":
        errors.append(f"xatlas provenance integrationMode must be 'vendored-source', got {manifest.get('integrationMode')!r}")
    if manifest.get("upstreamHasPackageSwift") is not False:
        errors.append("xatlas provenance must declare upstreamHasPackageSwift = false")

    license_obj = manifest.get("license")
    if not isinstance(license_obj, dict):
        errors.append("xatlas provenance license section missing or malformed")
    else:
        if license_obj.get("spdxIdentifier") != "MIT":
            errors.append(f"xatlas license must be MIT, got {license_obj.get('spdxIdentifier')!r}")
        if license_obj.get("file") != XATLAS_LICENSE_NAME:
            errors.append(f"xatlas license file must be {XATLAS_LICENSE_NAME!r}, got {license_obj.get('file')!r}")
        if license_obj.get("sha256") != XATLAS_LICENSE_SHA256:
            errors.append(f"xatlas license digest mismatch in manifest: {license_obj.get('sha256')!r}")

    license_path = vdir / XATLAS_LICENSE_NAME
    if XATLAS_LICENSE_NAME not in observed_files:
        errors.append("xatlas MIT LICENSE file missing from vendor tree")
    else:
        try:
            license_text = license_path.read_text(encoding="utf-8")
        except OSError as exc:
            errors.append(f"xatlas LICENSE unreadable: {exc}")
            license_text = ""
        for fragment in MIT_LICENSE_REQUIRED_FRAGMENTS:
            if fragment not in license_text:
                errors.append(f"xatlas LICENSE missing required MIT text: {fragment}")
        actual_license_sha = sha256_file(license_path)
        if actual_license_sha != XATLAS_LICENSE_SHA256:
            errors.append(
                f"xatlas LICENSE SHA-256 mismatch: expected {XATLAS_LICENSE_SHA256}, got {actual_license_sha}"
            )

    files_list = manifest.get("files")
    if not isinstance(files_list, list):
        errors.append("xatlas provenance manifest files inventory missing or not a list")
        return errors

    seen_paths: set[str] = set()
    declared_by_path: dict[str, dict] = {}
    for entry in files_list:
        if not isinstance(entry, dict) or not isinstance(entry.get("path"), str):
            errors.append("xatlas inventory contains malformed entry")
            continue
        rel_path = entry["path"]
        if rel_path.startswith("/") or ".." in Path(rel_path).parts or "\\" in rel_path:
            errors.append(f"xatlas inventory contains unsafe path: {rel_path!r}")
            continue
        if rel_path in seen_paths:
            errors.append(f"xatlas inventory duplicates file entry: {rel_path}")
            continue
        seen_paths.add(rel_path)
        declared_by_path[rel_path] = entry

    expected_set = set(XATLAS_EXPECTED_FILES.keys())
    for missing in sorted(expected_set - seen_paths):
        errors.append(f"xatlas inventory missing required file: {missing}")
    for extra in sorted(seen_paths - expected_set):
        errors.append(f"xatlas inventory lists unapproved file: {extra}")

    for rel_path, expected in XATLAS_EXPECTED_FILES.items():
        disk_path = vdir / rel_path
        if rel_path not in observed_files:
            errors.append(f"xatlas vendored file missing on disk: {rel_path}")
            continue
        actual_bytes = disk_path.stat().st_size
        actual_sha = sha256_file(disk_path)
        if actual_bytes != expected["byteCount"]:
            errors.append(
                f"xatlas file byteCount mismatch for {rel_path}: expected {expected['byteCount']}, got {actual_bytes}"
            )
        if actual_sha != expected["sha256"]:
            errors.append(
                f"xatlas file digest mismatch for {rel_path}: expected {expected['sha256']}, got {actual_sha}"
            )
        entry = declared_by_path.get(rel_path)
        if entry is None:
            continue
        for key in ("upstreamPath", "role", "byteCount", "sha256"):
            if entry.get(key) != expected[key]:
                errors.append(
                    f"xatlas inventory {rel_path} mismatch for {key}: expected {expected[key]!r}, got {entry.get(key)!r}"
                )
        if entry.get("sha256") != actual_sha:
            errors.append(
                f"xatlas recorded digest disagrees with disk bytes for {rel_path}: manifest={entry.get('sha256')}, disk={actual_sha}"
            )

    return errors


def adapter_boundary_errors(repo_root: Path | None = None) -> list[str]:
    """Verify Satin and xatlas are reachable only through app-owned adapters and never leak into Core."""
    root = repo_root or ROOT
    errors: list[str] = []

    required_files = [
        *ALLOWED_SATIN_IMPORT_REL,
        "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomScanStudio-Bridging-Header.h",
        "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomXAtlasBridge.h",
        "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomXAtlasBridge.cpp",
        "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomXAtlasUVAdapter.swift",
        *ADAPTER_CONTRACT_REL,
    ]
    for rel in required_files:
        if not (root / rel).is_file():
            errors.append(f"missing required ArchViz adapter file: {rel}")

    satin_import_re = re.compile(r"(?m)^\s*(?:@testable\s+)?import\s+(?:Satin|SatinCore)\b")
    xatlas_include_re = re.compile(r'#include\s*[<"][^>"]*xatlas(?:_c)?\.h[>"]')
    xatlas_bridge_sym_re = re.compile(r"\broom_xatlas_[a-zA-Z0-9_]+\b")
    vendor_type_leak_re = re.compile(r"\b(?:Satin|SatinCore|xatlas|RoomXAtlas[A-Z]\w*)\b")

    # Check Root Package.swift has zero Satin/xatlas dependencies.
    pkg_swift = root / "Package.swift"
    if pkg_swift.is_file():
        pkg_text = pkg_swift.read_text(encoding="utf-8")
        if re.search(r"\b(?:Satin|xatlas)\b", pkg_text, re.IGNORECASE):
            errors.append("root Package.swift must not reference Satin or xatlas")

    # Scan RoomScanCore and RoomScanStudio source trees.
    for top in ("RoomScanCore", "RoomScanStudio"):
        base = root / top
        if not base.is_dir():
            continue
        for path in sorted(base.rglob("*")):
            if path.is_symlink() or not path.is_file():
                continue
            if path.suffix not in SOURCE_EXTENSIONS:
                continue
            rel = path.relative_to(root).as_posix()
            text = path.read_text(encoding="utf-8", errors="replace")

            if top == "RoomScanCore":
                if satin_import_re.search(text) or xatlas_include_re.search(text) or xatlas_bridge_sym_re.search(text):
                    errors.append(f"Core neutrality violation (see VAL-MESH-021): vendor reference in {rel}")
                continue

            if satin_import_re.search(text) and rel not in ALLOWED_SATIN_IMPORT_REL:
                errors.append(f"Satin import outside app-owned Satin adapter: {rel}")

            if xatlas_include_re.search(text) and rel not in ALLOWED_XATLAS_INCLUDE_REL:
                errors.append(f"xatlas header included outside narrow C++ wrapper: {rel}")

            if xatlas_bridge_sym_re.search(text) and rel not in ALLOWED_XATLAS_BRIDGE_SYMBOL_REL:
                errors.append(f"xatlas C bridge symbol called outside app-owned xatlas adapter: {rel}")

    for rel in ADAPTER_CONTRACT_REL:
        contract_path = root / rel
        if contract_path.is_file():
            # Strip line/block comments before scanning for vendor type leakage.
            raw = contract_path.read_text(encoding="utf-8")
            stripped = re.sub(r"//[^\n]*", "", raw)
            stripped = re.sub(r"/\*.*?\*/", "", stripped, flags=re.S)
            if satin_import_re.search(stripped):
                errors.append(f"adapter contract file must not import Satin: {rel}")
            if xatlas_bridge_sym_re.search(stripped):
                errors.append(f"adapter contract file must not reference C bridge symbols: {rel}")
            if re.search(r"\b(?:SatinCore|xatlas::)\b", stripped):
                errors.append(f"adapter contract file leaks vendor symbol: {rel}")

    # Verify Satin adapter actually imports Satin and uses typed ArchVizRenderFault.
    satin_adapter = root / "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomSatinRendererAdapter.swift"
    if satin_adapter.is_file():
        satin_text = satin_adapter.read_text(encoding="utf-8")
        if not satin_import_re.search(satin_text):
            errors.append("RoomSatinRendererAdapter.swift must import Satin")
        if "ArchVizRenderFault" not in satin_text:
            errors.append("RoomSatinRendererAdapter.swift must translate faults into ArchVizRenderFault")

    # Verify xatlas bridging header does not include xatlas.h directly.
    bridge_h = root / "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomXAtlasBridge.h"
    if bridge_h.is_file():
        bh_text = bridge_h.read_text(encoding="utf-8")
        if xatlas_include_re.search(bh_text) or "namespace xatlas" in bh_text:
            errors.append("RoomXAtlasBridge.h must remain pure C ABI without including xatlas.h")

    return errors


def pbx_adapter_membership_errors(pbx: str) -> list[str]:
    """Verify explicit PBX membership for C++, Swift, and test adapter files plus bridging header."""
    errors: list[str] = []

    if re.search(r"repositoryURL\s*=\s*\"[^\"]*xatlas[^\"]*\"", pbx, re.IGNORECASE):
        errors.append("project.pbxproj must not declare a fictitious remote SwiftPM package for xatlas")

    app_sources = phase_member_names(pbx, APP_SOURCES_PHASE)
    for name in REQUIRED_APP_ADAPTER_SOURCES:
        if name not in app_sources:
            errors.append(f"project.pbxproj app Sources phase misses adapter file: {name}")

    test_sources = phase_member_names(pbx, TEST_SOURCES_PHASE)
    for name in REQUIRED_TEST_ADAPTER_SOURCES:
        if name not in test_sources:
            errors.append(f"project.pbxproj unit test Sources phase misses adapter test file: {name}")

    for config_id in APP_CONFIG_IDS:
        body = object_body(pbx, config_id)
        if body is None:
            errors.append(f"project.pbxproj missing app build configuration: {config_id}")
            continue
        header_match = re.search(
            r'SWIFT_OBJC_BRIDGING_HEADER\s*=\s*"?' + re.escape(BRIDGING_HEADER_REL) + r'"?;',
            body,
        )
        if header_match is None:
            errors.append(f"app build configuration {config_id} misses SWIFT_OBJC_BRIDGING_HEADER = {BRIDGING_HEADER_REL}")
        cxx_match = re.search(r'CLANG_CXX_LANGUAGE_STANDARD\s*=\s*"?(?:gnu\+\+17|c\+\+17)"?;', body)
        if cxx_match is None:
            errors.append(f"app build configuration {config_id} must set CLANG_CXX_LANGUAGE_STANDARD to C++17")

    return errors


def dependencies_doc_errors(dependencies_text: str) -> list[str]:
    """Verify Docs/dependencies.md accurately documents Satin, vendored xatlas, and preserved pins."""
    errors: list[str] = []
    required_fragments = (
        ("Satin URL", SATIN_URL),
        ("Satin exact revision", SATIN_REVISION),
        ("Satin MIT license", "MIT"),
        ("Satin adapter isolation", "RoomSatinRendererAdapter.swift"),
        ("xatlas origin", XATLAS_ORIGIN),
        ("xatlas exact revision", XATLAS_REVISION),
        ("xatlas provenance manifest", XATLAS_MANIFEST_NAME),
        ("xatlas no Package.swift note", "Package.swift"),
        ("xatlas LICENSE SHA-256", XATLAS_EXPECTED_FILES["LICENSE"]["sha256"]),
        ("xatlas.h SHA-256", XATLAS_EXPECTED_FILES["xatlas.h"]["sha256"]),
        ("xatlas.cpp SHA-256", XATLAS_EXPECTED_FILES["xatlas.cpp"]["sha256"]),
        ("preserved MetalSplatter revision", "2b965de1934de38dda1c71cf90bf798aa948a14c"),
        ("preserved spz-swift revision", "e2410c91bceba2539c11157ad92e488ef6e16416"),
        ("preserved swift-argument-parser revision", "6a52f3251125d74daf04fcbd5e6f08a75d074382"),
    )
    for label, fragment in required_fragments:
        if str(fragment) not in dependencies_text:
            errors.append(f"Docs/dependencies.md missing {label}: {fragment}")
    return errors


def archviz_dependency_errors(
    *,
    pbx: str | None = None,
    dependencies_text: str | None = None,
    vendor_dir: Path | None = None,
    repo_root: Path | None = None,
) -> list[str]:
    root = repo_root or ROOT
    errors: list[str] = []
    errors.extend(xatlas_provenance_errors(vendor_dir=vendor_dir, repo_root=root))
    errors.extend(adapter_boundary_errors(repo_root=root))

    pbx_text = pbx
    if pbx_text is None:
        pbx_path = root / "RoomScanStudio.xcodeproj" / "project.pbxproj"
        pbx_text = pbx_path.read_text(encoding="utf-8") if pbx_path.is_file() else ""
    if pbx_text:
        errors.extend(pbx_adapter_membership_errors(pbx_text))
    else:
        errors.append("RoomScanStudio.xcodeproj/project.pbxproj missing")

    doc_text = dependencies_text
    if doc_text is None:
        doc_path = root / "Docs" / "dependencies.md"
        doc_text = doc_path.read_text(encoding="utf-8") if doc_path.is_file() else ""
    errors.extend(dependencies_doc_errors(doc_text))
    return errors


def build_report(repo_root: Path | None = None) -> dict[str, object]:
    root = repo_root or ROOT
    vdir = root / XATLAS_VENDOR_REL
    digests: dict[str, dict[str, object]] = {}
    if vdir.is_dir() and not vdir.is_symlink():
        for name in sorted(XATLAS_EXPECTED_FILES.keys()):
            p = vdir / name
            if p.is_file() and not p.is_symlink():
                digests[name] = {
                    "byteCount": p.stat().st_size,
                    "sha256": sha256_file(p),
                    "expectedSha256": XATLAS_EXPECTED_FILES[name]["sha256"],
                    "matches": sha256_file(p) == XATLAS_EXPECTED_FILES[name]["sha256"],
                }
    errors = archviz_dependency_errors(repo_root=root)
    return {
        "satin": {
            "url": SATIN_URL,
            "revision": SATIN_REVISION,
            "allowedImportFiles": sorted(ALLOWED_SATIN_IMPORT_REL),
        },
        "xatlas": {
            "origin": XATLAS_ORIGIN,
            "repositoryURL": XATLAS_REPO_URL,
            "revision": XATLAS_REVISION,
            "vendorDirectory": str(XATLAS_VENDOR_REL),
            "recomputedFiles": digests,
        },
        "coreNeutralityReference": "VAL-MESH-021",
        "errors": errors,
        "passed": len(errors) == 0,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Verify ArchViz rendering dependencies and provenance.")
    parser.add_argument("--report", type=Path, default=None, help="Optional path to write JSON verification report.")
    args = parser.parse_args(argv)
    report = build_report()
    if args.report is not None:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    errors = report["errors"]
    if errors:
        print("ArchViz dependency verification failed:")
        for err in errors:
            print(f"- {err}")
        return 1
    print("ArchViz dependency verification passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
