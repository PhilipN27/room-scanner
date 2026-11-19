"""Paired positive and negative controls for the ArchViz resource oracle.

Mutations are applied to in-memory manifests and PBX text, or to temporary
directories that hard-link the reviewed resource files. The live repository files
are only read.
"""

import copy
import json
import os
import re
import shutil
import tempfile
import unittest
from pathlib import Path

from Scripts import verify_archviz_resources as archviz


DIRECTORY = archviz.ARCHVIZ_DIRECTORY
JPEG_NAME = "builtin-floor-lvp-light-oak.jpg"
TERRAZZO_NAME = "builtin-floor-terrazzo.jpg"
CATALOG_NAME = "ArchVizResourceCatalog.swift"


class ArchVizResourceOracleTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.pbx = archviz.PROJECT.read_text(encoding="utf-8")
        cls.manifest_text = (DIRECTORY / archviz.MANIFEST_NAME).read_text(encoding="utf-8")
        cls.dependencies = archviz.DEPENDENCIES_DOC.read_text(encoding="utf-8")
        cls.manifest = json.loads(cls.manifest_text)

    def fresh_manifest(self) -> dict:
        return copy.deepcopy(self.manifest)

    def errors(self, *, pbx=None, manifest=None, directory=None, core_sources=None,
               dependencies=None, catalog_sources=None) -> list[str]:
        return archviz.archviz_resource_errors(
            pbx=self.pbx if pbx is None else pbx,
            directory=DIRECTORY if directory is None else directory,
            manifest_text=self.manifest_text if manifest is None else json.dumps(manifest),
            core_sources=archviz.CORE_SOURCES if core_sources is None else core_sources,
            dependencies_text=self.dependencies if dependencies is None else dependencies,
            catalog_sources=catalog_sources,
        )

    def linked_directory(self, *, omit=(), replace=None) -> Path:
        directory = Path(tempfile.mkdtemp(prefix="archviz-oracle-"))
        self.addCleanup(shutil.rmtree, directory, True)
        replace = replace or {}
        for entry in DIRECTORY.iterdir():
            if not entry.is_file() or entry.name in omit:
                continue
            target = directory / entry.name
            if entry.name in replace:
                target.write_bytes(replace[entry.name])
                continue
            try:
                os.link(entry, target)
            except OSError:
                shutil.copyfile(entry, target)
        return directory

    def assert_error_containing(self, errors: list[str], fragment: str) -> None:
        self.assertTrue(any(fragment in error for error in errors), f"expected '{fragment}' in {errors[:5]}")

    # Positive controls.

    def test_live_library_passes(self) -> None:
        self.assertEqual(self.errors(), [])

    def test_jpeg_and_radiance_parsers_read_live_geometry(self) -> None:
        jpeg = (DIRECTORY / JPEG_NAME).read_bytes()
        self.assertEqual(archviz.jpeg_geometry(jpeg), (2048, 2048, 3))
        self.assertIsInstance(archviz.jpeg_geometry(jpeg[:-200]), str)
        hdr = (DIRECTORY / "builtin-hdri-midday-clear.hdr").read_bytes()
        self.assertEqual(archviz.radiance_geometry(hdr), (2048, 1024))
        self.assertIsInstance(archviz.radiance_geometry(b"not radiance\n"), str)

    def test_compiled_app_inventory_matches_reviewed_bytes(self) -> None:
        app = self.linked_directory()
        errors, summary = archviz.compiled_app_report(app, DIRECTORY)
        self.assertEqual(errors, [])
        self.assertEqual(summary["compiledFiles"], 55)
        self.assertFalse(summary["hardThreshold"])
        self.assertEqual(summary["approximateBudgetMiB"], 97)

    # Provenance and license controls.

    def test_missing_license_text_is_rejected(self) -> None:
        errors = self.errors(directory=self.linked_directory(omit=[archviz.LICENSE_NAME]))
        self.assert_error_containing(errors, "missing license text CC0-1.0.txt")

    def test_altered_license_text_is_rejected(self) -> None:
        directory = self.linked_directory(replace={archviz.LICENSE_NAME: b"Creative Commons Legal Code\nCC0 1.0 Universal altered\n"})
        self.assert_error_containing(self.errors(directory=directory), "digest differs from the reviewed CC0-1.0 legal code")

    def test_license_record_without_cc0_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        manifest["resources"][0]["license"]["spdx"] = "CC-BY-4.0"
        self.assert_error_containing(self.errors(manifest=manifest), "must declare CC0-1.0")

    def test_unapproved_provider_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        manifest["resources"][0]["source"]["provider"] = "unknown-host"
        self.assert_error_containing(self.errors(manifest=manifest), "unapproved provider")

    # Proxy labeling and exact-match controls.

    def test_renamed_epoxy_proxy_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        finish = next(item for item in manifest["finishes"] if item["finishID"] == "finish.floor.seamless-clinical-epoxy")
        finish["displayName"] = "Seamless Clinical Epoxy (CC0 smooth concrete)"
        self.assert_error_containing(self.errors(manifest=manifest), "names an epoxy, quartz, or walnut finish without a proxy label")

    def test_renamed_quartz_proxy_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        finish = next(item for item in manifest["finishes"] if item["finishID"] == "finish.countertop.quartz-solid-surface")
        finish["displayName"] = "Quartz Solid-Surface Countertop (CC0 gray marble)"
        self.assert_error_containing(self.errors(manifest=manifest), "names an epoxy, quartz, or walnut finish without a proxy label")

    def test_exact_match_claim_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        manifest["finishes"][0]["matchKind"] = "exact"
        self.assert_error_containing(self.errors(manifest=manifest), "exact or unknown matches are not permitted")

    def test_proxy_without_proxy_label_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        manifest["finishes"][0]["displayName"] = "Commercial Light Oak LVP"
        self.assert_error_containing(self.errors(manifest=manifest), "must be labeled proxy")

    # Scale and manifest-integrity controls.

    def test_uv_scale_that_differs_from_albedo_scale_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        manifest["finishes"][0]["uvScaleMeters"]["width"] = 1.0
        self.assert_error_containing(self.errors(manifest=manifest), "UV scale does not match")

    def test_surface_without_physical_width_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        record = next(item for item in manifest["resources"] if item["id"] == "builtin.floor.terrazzo")
        record["physicalScale"]["widthMeters"] = 0
        self.assert_error_containing(self.errors(manifest=manifest), "positive physical width and height")

    def test_hdri_scale_that_is_not_environment_geometry_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        record = next(item for item in manifest["resources"] if item["id"] == "builtin.hdri.morning")
        record["physicalScale"]["kind"] = "surface"
        self.assert_error_containing(self.errors(manifest=manifest), "environment geometry")

    def test_albedo_declared_as_non_color_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        record = next(item for item in manifest["resources"] if item["id"] == "builtin.floor.lvp-light-oak")
        record["format"]["colorInterpretation"] = "linear non-color (OpenGL tangent-space normal)"
        self.assert_error_containing(self.errors(manifest=manifest), "colorInterpretation 'sRGB'")

    def test_normal_map_declared_as_srgb_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        record = next(item for item in manifest["resources"] if item["id"] == "builtin.floor.lvp-light-oak.normal")
        record["format"]["colorInterpretation"] = "sRGB"
        self.assert_error_containing(
            self.errors(manifest=manifest),
            "colorInterpretation 'linear non-color (OpenGL tangent-space normal)'",
        )

    def test_hdri_declared_as_srgb_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        record = next(item for item in manifest["resources"] if item["id"] == "builtin.hdri.morning")
        record["format"]["colorInterpretation"] = "sRGB"
        self.assert_error_containing(self.errors(manifest=manifest), "colorInterpretation 'linear HDR radiance'")

    def test_manifest_digest_drift_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        record = next(item for item in manifest["resources"] if item["id"] == "builtin.floor.terrazzo")
        record["sha256"] = "0" * 64
        self.assert_error_containing(self.errors(manifest=manifest), "digest differs from the manifest")

    def test_missing_bundle_file_is_rejected(self) -> None:
        errors = self.errors(directory=self.linked_directory(omit=[TERRAZZO_NAME]))
        self.assert_error_containing(errors, "references a missing file")
        self.assert_error_containing(errors, "referenced file absent from disk: " + TERRAZZO_NAME)

    def test_truncated_bundle_file_is_rejected(self) -> None:
        original = (DIRECTORY / TERRAZZO_NAME).read_bytes()
        directory = self.linked_directory(replace={TERRAZZO_NAME: original[: len(original) // 2]})
        self.assert_error_containing(self.errors(directory=directory), "bytes, manifest declares")

    def test_same_size_altered_bundle_file_is_rejected(self) -> None:
        original = bytearray((DIRECTORY / TERRAZZO_NAME).read_bytes())
        original[len(original) // 2] ^= 0xFF
        directory = self.linked_directory(replace={TERRAZZO_NAME: bytes(original)})
        self.assert_error_containing(self.errors(directory=directory), "digest differs from the manifest")

    def test_unreferenced_bundle_file_is_rejected(self) -> None:
        directory = self.linked_directory()
        (directory / "stray-texture.jpg").write_bytes(b"\xff\xd8\xff\xd9")
        self.assert_error_containing(self.errors(directory=directory), "unreferenced file on disk: stray-texture.jpg")

    # PBX membership controls.

    def test_missing_resource_membership_is_rejected(self) -> None:
        pattern = re.compile(r"\n\t\t\t\t[0-9A-F]{24} /\* " + re.escape(JPEG_NAME) + r" in Resources \*/,")
        mutated, count = pattern.subn("", self.pbx, count=1)
        self.assertEqual(count, 1, "control must remove one real Resources phase membership")
        self.assert_error_containing(self.errors(pbx=mutated), f"missing explicit app Resources membership for {JPEG_NAME}")

    def test_missing_app_source_membership_is_rejected(self) -> None:
        pattern = re.compile(r"\n\t\t\t\t[0-9A-F]{24} /\* " + re.escape(CATALOG_NAME) + r" in Sources \*/,")
        mutated, count = pattern.subn("", self.pbx, count=1)
        self.assertEqual(count, 1)
        self.assert_error_containing(self.errors(pbx=mutated), f"missing explicit app Sources membership for {CATALOG_NAME}")

    def test_missing_test_source_membership_is_rejected(self) -> None:
        pattern = re.compile(r"\n\t\t\t\t[0-9A-F]{24} /\* ArchVizResourceLibraryTests\.swift in Sources \*/,")
        mutated, count = pattern.subn("", self.pbx, count=1)
        self.assertEqual(count, 1)
        self.assert_error_containing(self.errors(pbx=mutated), "missing explicit test Sources membership for ArchVizResourceLibraryTests.swift")

    # Core, HDRI, and catalog controls.

    def core_directory_with(self, *, extra: str | None = None, lighting: str | None = None) -> Path:
        directory = Path(tempfile.mkdtemp(prefix="archviz-core-"))
        self.addCleanup(shutil.rmtree, directory, True)
        shutil.copyfile(archviz.HDRI_SOURCE, directory / archviz.HDRI_SOURCE.name)
        if lighting is not None:
            (directory / archviz.HDRI_SOURCE.name).write_text(lighting, encoding="utf-8")
        if extra is not None:
            (directory / "ExtraMaterials.swift").write_text(extra, encoding="utf-8")
        return directory

    def test_core_reference_to_unbundled_resource_is_rejected(self) -> None:
        core = self.core_directory_with(extra='let unbundled = "builtin.floor.unbundled"\n')
        self.assert_error_containing(self.errors(core_sources=core), "Core references unbundled resource builtin.floor.unbundled")

    def test_core_hdri_case_drift_is_rejected(self) -> None:
        lighting = archviz.HDRI_SOURCE.read_text(encoding="utf-8").replace('"golden-hour"', '"golden-hour-alt"')
        core = self.core_directory_with(lighting=lighting)
        self.assert_error_containing(self.errors(core_sources=core), "Core RoomHDRI cases")

    def test_missing_hdri_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        manifest["hdris"] = [entry for entry in manifest["hdris"] if entry["hdri"] != "golden-hour"]
        self.assert_error_containing(self.errors(manifest=manifest), "must list the five approved keys")

    def test_duplicate_hdri_digest_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        source = next(item for item in manifest["resources"] if item["id"] == "builtin.hdri.morning")
        target = next(item for item in manifest["resources"] if item["id"] == "builtin.hdri.midday-clear")
        target["sha256"] = source["sha256"]
        self.assert_error_containing(self.errors(manifest=manifest), "distinct digests")

    def test_network_token_in_catalog_is_rejected(self) -> None:
        directory = Path(tempfile.mkdtemp(prefix="archviz-catalog-"))
        self.addCleanup(shutil.rmtree, directory, True)
        source = directory / "ArchVizResourceCatalog.swift"
        source.write_text("let session = URLSession.shared\n", encoding="utf-8")
        self.assert_error_containing(self.errors(catalog_sources=[source]), "network token URLSession")

    def test_dependency_inventory_omission_is_rejected(self) -> None:
        if archviz.DOCS_HEADING not in self.dependencies:
            self.skipTest("dependency inventory section is not written yet")
        omitted = self.dependencies.replace("finish.glass.frosted-tempered", "finish.glass.redacted")
        self.assert_error_containing(self.errors(dependencies=omitted), "omits finish finish.glass.frosted-tempered")

    def test_dependency_inventory_heading_removal_is_rejected(self) -> None:
        self.assert_error_containing(self.errors(dependencies="# Dependencies\n"), "lacks the")


if __name__ == "__main__":
    unittest.main()
