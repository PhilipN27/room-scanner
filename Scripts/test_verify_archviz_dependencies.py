"""Positive and negative controls for Satin pin drift, xatlas provenance/digest mutations, and adapter boundaries."""

from __future__ import annotations

import copy
import json
import os
import shutil
import tempfile
import unittest
from pathlib import Path

from Scripts import verify_archviz_dependencies as deps_verifier
from Scripts import verify_xcode_scaffold as scaffold


ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "RoomScanStudio.xcodeproj" / "project.pbxproj"
PACKAGE_RESOLVED = (
    ROOT
    / "RoomScanStudio.xcodeproj"
    / "project.xcworkspace"
    / "xcshareddata"
    / "swiftpm"
    / "Package.resolved"
)
DEPENDENCIES_DOC = ROOT / "Docs" / "dependencies.md"
XATLAS_VENDOR_DIR = ROOT / deps_verifier.XATLAS_VENDOR_REL


class SatinPinMutationControlsTests(unittest.TestCase):
    """VAL-RENDER-001 & VAL-RENDER-002: exact Satin pin and negative drift controls."""

    def setUp(self) -> None:
        self.pbx = PROJECT.read_text(encoding="utf-8")
        self.resolved = json.loads(PACKAGE_RESOLVED.read_text(encoding="utf-8"))

    def _satin_pin(self, doc: dict) -> dict:
        for pin in doc.get("pins", []):
            if pin.get("identity") == "satin":
                return pin
        self.fail("Package.resolved missing satin pin")

    def test_live_satin_and_existing_pins_pass(self) -> None:
        pbx_errors: list[str] = []
        scaffold.verify_remote_package_pin(self.pbx, pbx_errors)
        self.assertEqual(pbx_errors, [])
        self.assertEqual(scaffold.resolved_package_pin_errors(self.resolved), [])

        # Confirm existing pins remain untouched.
        pins_by_id = {pin["identity"]: pin for pin in self.resolved["pins"]}
        self.assertEqual(set(pins_by_id.keys()), {"metalsplatter", "spz-swift", "swift-argument-parser", "satin"})
        self.assertEqual(pins_by_id["metalsplatter"]["state"]["revision"], "2b965de1934de38dda1c71cf90bf798aa948a14c")
        self.assertEqual(pins_by_id["spz-swift"]["state"]["revision"], "e2410c91bceba2539c11157ad92e488ef6e16416")
        self.assertEqual(pins_by_id["swift-argument-parser"]["state"]["revision"], "6a52f3251125d74daf04fcbd5e6f08a75d074382")
        self.assertEqual(pins_by_id["satin"]["location"], deps_verifier.SATIN_URL)
        self.assertEqual(pins_by_id["satin"]["state"]["revision"], deps_verifier.SATIN_REVISION)

    def test_satin_pbx_mutations_fail_and_restored_passes(self) -> None:
        satin_body = scaffold.object_body(self.pbx, deps_verifier.SATIN_REFERENCE_ID)
        self.assertIsNotNone(satin_body, "Satin XCRemoteSwiftPackageReference missing from project.pbxproj")

        mutations = {
            "other_revision": satin_body.replace(
                deps_verifier.SATIN_REVISION,
                "1111111111111111111111111111111111111111",
                1,
            ),
            "floating_branch": satin_body.replace(
                f"kind = revision;\n\t\t\t\trevision = {deps_verifier.SATIN_REVISION};",
                "kind = branch;\n\t\t\t\tbranch = main;",
                1,
            ),
            "semantic_version": satin_body.replace(
                f"kind = revision;\n\t\t\t\trevision = {deps_verifier.SATIN_REVISION};",
                "kind = upToNextMajorVersion;\n\t\t\t\tminimumVersion = 1.0.0;",
                1,
            ),
            "unapproved_source": satin_body.replace(
                deps_verifier.SATIN_URL,
                "https://github.com/unapproved-fork/Satin.git",
                1,
            ),
        }

        for label, mutated_body in mutations.items():
            with self.subTest(mutation=label):
                self.assertNotEqual(mutated_body, satin_body)
                mutated_pbx = self.pbx.replace(satin_body, mutated_body, 1)
                errors: list[str] = []
                scaffold.verify_remote_package_pin(mutated_pbx, errors)
                self.assertTrue(errors, f"Expected PBX mutation '{label}' to fail")

        # Restored control passes.
        restored_errors: list[str] = []
        scaffold.verify_remote_package_pin(self.pbx, restored_errors)
        self.assertEqual(restored_errors, [])

    def test_satin_package_resolved_mutations_fail_and_restored_passes(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            resolved_copy_path = Path(tmp) / "Package.resolved"
            original_text = PACKAGE_RESOLVED.read_text(encoding="utf-8")
            resolved_copy_path.write_text(original_text, encoding="utf-8")

            # Positive control on temp fixture.
            self.assertEqual(scaffold.resolved_package_pin_errors(json.loads(resolved_copy_path.read_text("utf-8"))), [])

            def mutate_and_assert_fails(label: str, mutator) -> None:
                doc = copy.deepcopy(self.resolved)
                mutator(doc)
                resolved_copy_path.write_text(json.dumps(doc, indent=2), encoding="utf-8")
                errs = scaffold.resolved_package_pin_errors(json.loads(resolved_copy_path.read_text("utf-8")))
                self.assertTrue(errs, f"Expected Package.resolved mutation '{label}' to fail")

            mutate_and_assert_fails(
                "other_revision",
                lambda d: self._satin_pin(d)["state"].__setitem__("revision", "deadbeef" * 5),
            )
            mutate_and_assert_fails(
                "floating_branch",
                lambda d: self._satin_pin(d)["state"].__setitem__("branch", "main"),
            )
            mutate_and_assert_fails(
                "branch_only_without_revision",
                lambda d: (self._satin_pin(d)["state"].clear(), self._satin_pin(d)["state"].__setitem__("branch", "main")),
            )
            mutate_and_assert_fails(
                "semantic_version",
                lambda d: self._satin_pin(d)["state"].__setitem__("version", "1.0.0"),
            )
            mutate_and_assert_fails(
                "unapproved_source",
                lambda d: self._satin_pin(d).__setitem__("location", "https://github.com/unapproved-fork/Satin.git"),
            )
            mutate_and_assert_fails(
                "missing_satin_pin",
                lambda d: d["pins"].remove(self._satin_pin(d)),
            )

            # Restore exact approved fixture and verify it passes again.
            resolved_copy_path.write_text(original_text, encoding="utf-8")
            self.assertEqual(scaffold.resolved_package_pin_errors(json.loads(resolved_copy_path.read_text("utf-8"))), [])


class XAtlasProvenanceMutationControlsTests(unittest.TestCase):
    """VAL-RENDER-004 & VAL-RENDER-005: exact vendored xatlas provenance and negative controls."""

    def test_live_xatlas_provenance_passes(self) -> None:
        self.assertEqual(deps_verifier.xatlas_provenance_errors(), [])

    def _copy_valid_vendor_tree(self, tmp_root: Path) -> Path:
        dst = tmp_root / "xatlas"
        shutil.copytree(XATLAS_VENDOR_DIR, dst, symlinks=False)
        return dst

    def test_xatlas_mutations_fail_closed_and_untouched_passes(self) -> None:
        # Untouched positive control before mutations.
        self.assertEqual(deps_verifier.xatlas_provenance_errors(), [])

        with tempfile.TemporaryDirectory() as tmp:
            tmp_root = Path(tmp)

            # 1. Source byte mutation
            d1 = self._copy_valid_vendor_tree(tmp_root / "m1")
            src_cpp = d1 / "xatlas.cpp"
            src_cpp.write_bytes(src_cpp.read_bytes() + b"\n")
            errs1 = deps_verifier.xatlas_provenance_errors(vendor_dir=d1, repo_root=d1.parent)
            self.assertTrue(any("digest mismatch" in e or "byteCount mismatch" in e for e in errs1), errs1)

            # 2. Recorded digest mutation
            d2 = self._copy_valid_vendor_tree(tmp_root / "m2")
            mpath = d2 / deps_verifier.XATLAS_MANIFEST_NAME
            manifest = json.loads(mpath.read_text("utf-8"))
            manifest["files"][2]["sha256"] = "0" * 64
            mpath.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
            errs2 = deps_verifier.xatlas_provenance_errors(vendor_dir=d2, repo_root=d2.parent)
            self.assertTrue(any("sha256" in e or "digest" in e for e in errs2), errs2)

            # 3. Revision mutation
            d3 = self._copy_valid_vendor_tree(tmp_root / "m3")
            mpath = d3 / deps_verifier.XATLAS_MANIFEST_NAME
            manifest = json.loads(mpath.read_text("utf-8"))
            manifest["revision"] = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
            mpath.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
            errs3 = deps_verifier.xatlas_provenance_errors(vendor_dir=d3, repo_root=d3.parent)
            self.assertTrue(any("revision mismatch" in e for e in errs3), errs3)

            # 4. Origin mutation
            d4 = self._copy_valid_vendor_tree(tmp_root / "m4")
            mpath = d4 / deps_verifier.XATLAS_MANIFEST_NAME
            manifest = json.loads(mpath.read_text("utf-8"))
            manifest["origin"] = "unapproved/xatlas-fork"
            mpath.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
            errs4 = deps_verifier.xatlas_provenance_errors(vendor_dir=d4, repo_root=d4.parent)
            self.assertTrue(any("origin mismatch" in e for e in errs4), errs4)

            # 5. License mutation (text altered & license SPDX altered)
            d5 = self._copy_valid_vendor_tree(tmp_root / "m5")
            (d5 / "LICENSE").write_text("Proprietary License\n", encoding="utf-8")
            errs5 = deps_verifier.xatlas_provenance_errors(vendor_dir=d5, repo_root=d5.parent)
            self.assertTrue(any("LICENSE" in e for e in errs5), errs5)

            # 6. Inventory entry removal / alteration
            d6 = self._copy_valid_vendor_tree(tmp_root / "m6")
            mpath = d6 / deps_verifier.XATLAS_MANIFEST_NAME
            manifest = json.loads(mpath.read_text("utf-8"))
            manifest["files"] = [f for f in manifest["files"] if f["path"] != "xatlas.h"]
            mpath.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
            errs6 = deps_verifier.xatlas_provenance_errors(vendor_dir=d6, repo_root=d6.parent)
            self.assertTrue(any("inventory missing required file: xatlas.h" in e for e in errs6), errs6)

            # 7. Symlink status mutation (replace xatlas.h with symlink to external copy)
            d7 = self._copy_valid_vendor_tree(tmp_root / "m7")
            ext_copy = tmp_root / "external_xatlas.h"
            shutil.copy2(d7 / "xatlas.h", ext_copy)
            (d7 / "xatlas.h").unlink()
            os.symlink(ext_copy, d7 / "xatlas.h")
            errs7 = deps_verifier.xatlas_provenance_errors(vendor_dir=d7, repo_root=d7.parent)
            self.assertTrue(any("symlink rejected" in e for e in errs7), errs7)

            # 8. Unexpected source file added
            d8 = self._copy_valid_vendor_tree(tmp_root / "m8")
            (d8 / "extra_unreviewed.cpp").write_text("int extra() { return 0; }\n", encoding="utf-8")
            errs8 = deps_verifier.xatlas_provenance_errors(vendor_dir=d8, repo_root=d8.parent)
            self.assertTrue(any("unexpected file" in e for e in errs8), errs8)

            # 9. Positive copy restored passes
            d_ok = self._copy_valid_vendor_tree(tmp_root / "ok")
            self.assertEqual(deps_verifier.xatlas_provenance_errors(vendor_dir=d_ok, repo_root=d_ok.parent), [])

        # Untouched live positive control after mutations.
        self.assertEqual(deps_verifier.xatlas_provenance_errors(), [])


class AdapterBoundaryAndDocsTests(unittest.TestCase):
    """VAL-RENDER-003, VAL-RENDER-004, VAL-RENDER-006: adapter reachability, PBX membership, and docs."""

    def test_live_adapter_boundaries_pbx_and_docs_pass(self) -> None:
        self.assertEqual(deps_verifier.archviz_dependency_errors(), [])

    def test_fictitious_xatlas_swiftpm_pin_rejected(self) -> None:
        pbx = PROJECT.read_text(encoding="utf-8")
        mutated = pbx + '\n\t\t\trepositoryURL = "https://github.com/jpcy/xatlas.git";\n'
        errs = deps_verifier.pbx_adapter_membership_errors(mutated)
        self.assertTrue(any("fictitious remote SwiftPM package for xatlas" in e for e in errs), errs)

    def test_satin_import_leak_outside_adapter_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            # Copy minimal adapter files + Package.swift
            for rel in (
                "Package.swift",
                "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomScanStudio-Bridging-Header.h",
                "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomXAtlasBridge.h",
                "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomXAtlasBridge.cpp",
                "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomXAtlasUVAdapter.swift",
                "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomSatinRendererAdapter.swift",
                "RoomScanStudio/Infrastructure/ArchViz/Adapters/ArchVizRenderFault.swift",
                "RoomScanStudio/Infrastructure/ArchViz/Adapters/ArchVizRenderContracts.swift",
            ):
                dst = root / rel
                dst.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(ROOT / rel, dst)

            self.assertEqual(deps_verifier.adapter_boundary_errors(repo_root=root), [])

            # Inject Satin import in Features layer.
            leak = root / "RoomScanStudio/Features/RoomViewer/LeakedView.swift"
            leak.parent.mkdir(parents=True, exist_ok=True)
            leak.write_text("import Satin\nstruct LeakedView {}\n", encoding="utf-8")
            errs = deps_verifier.adapter_boundary_errors(repo_root=root)
            self.assertTrue(any("Satin import outside app-owned Satin adapter" in e for e in errs), errs)
            leak.unlink()

            # Inject xatlas C bridge call outside adapter.
            xleak = root / "RoomScanStudio/Features/RoomViewer/LeakedUV.swift"
            xleak.write_text("func bad() { room_xatlas_free_output(nil) }\n", encoding="utf-8")
            errs2 = deps_verifier.adapter_boundary_errors(repo_root=root)
            self.assertTrue(any("xatlas C bridge symbol called outside" in e for e in errs2), errs2)
            xleak.unlink()

            # Restored passes.
            self.assertEqual(deps_verifier.adapter_boundary_errors(repo_root=root), [])

    def test_dependencies_doc_missing_satin_or_xatlas_digest_fails(self) -> None:
        doc = DEPENDENCIES_DOC.read_text(encoding="utf-8")
        self.assertEqual(deps_verifier.dependencies_doc_errors(doc), [])
        for needle in (deps_verifier.SATIN_REVISION, deps_verifier.XATLAS_REVISION, deps_verifier.XATLAS_LICENSE_SHA256):
            with self.subTest(missing=needle):
                errs = deps_verifier.dependencies_doc_errors(doc.replace(needle, "REDACTED"))
                self.assertTrue(errs)


if __name__ == "__main__":
    unittest.main()
