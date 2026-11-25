"""Paired positive and negative controls for the ArchViz resource oracle.

Mutations are applied to in-memory manifests and PBX text, or to temporary
directories that hard-link the reviewed resource files. The live repository files
are only read.
"""

import base64
import copy
import json
import os
import re
import shutil
import struct
import tempfile
import unittest
import zlib
from pathlib import Path

from Scripts import verify_archviz_resources as archviz


DIRECTORY = archviz.ARCHVIZ_DIRECTORY
PNG_NAME = "builtin-floor-lvp-light-oak.png"
NORMAL_NAME = "builtin-floor-lvp-light-oak-normal.png"
ROUGHNESS_NAME = "builtin-floor-lvp-light-oak-roughness.png"
TERRAZZO_NAME = "builtin-floor-terrazzo.png"
EVENING_NAME = "builtin-hdri-evening-interior-showcase.hdr"
CATALOG_NAME = "ArchVizResourceCatalog.swift"
LVP_FINISH = "finish.floor.lvp-commercial-light-oak"
CHARCOAL_FINISH = "finish.fixture.gondola-steel-matte-charcoal"
ALABASTER_FINISH = "finish.fixture.gondola-steel-alabaster-white"
STAINLESS_FINISH = "finish.metal.brushed-304-stainless"
CLEAR_GLASS_FINISH = "finish.glass.clear-tempered"
FROSTED_GLASS_FINISH = "finish.glass.frosted-tempered"
# A real 8x8 baseline JPEG. It is a substitution payload for the controls only; no JPEG ships.
JPEG_PAYLOAD = base64.b64decode(
    "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAMCAgMCAgMDAwMEAwMEBQgFBQQEBQoHBwYIDAoMDAsKCwsNDhIQDQ4RDgsLEBYQERMUFRUVDA8XGBYUGBIUFRT/2wBDAQMEBAUEBQkFBQkUDQsNFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQT/wAARCAAIAAgDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDy+iiiv6NPuz//2Q=="
)


def png_chunks(data: bytes) -> tuple[bytes, list[tuple[bytes, bytes]]]:
    """Splits a PNG into its signature and (type, raw chunk bytes) pairs without validating them."""
    chunks = []
    position = 8
    while position < len(data):
        length = struct.unpack(">I", data[position : position + 4])[0]
        end = position + 12 + length
        chunks.append((data[position + 4 : position + 8], data[position:end]))
        position = end
    return data[:8], chunks


def png_chunk(kind: bytes, body: bytes) -> bytes:
    return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF)


def with_png_chunk(data: bytes, kind: bytes, body: bytes) -> bytes:
    signature, chunks = png_chunks(data)
    # IHDR is always the first chunk, so the inserted chunk follows it.
    return signature + chunks[0][1] + png_chunk(kind, body) + b"".join(raw for _, raw in chunks[1:])


def without_png_chunk(data: bytes, kind: bytes) -> bytes:
    signature, chunks = png_chunks(data)
    return signature + b"".join(raw for name, raw in chunks if name != kind)


def finish_record(manifest: dict, finish_id: str) -> dict:
    return next(item for item in manifest["finishes"] if item["finishID"] == finish_id)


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

    def replaced_file(self, name: str, data: bytes) -> tuple[Path, dict]:
        """Returns a directory with one file replaced and a manifest whose size and digest match the replacement."""
        manifest = self.fresh_manifest()
        for record in manifest["resources"]:
            if record["file"] == name:
                record["byteCount"] = len(data)
                record["sha256"] = archviz.sha256_bytes(data)
        return self.linked_directory(replace={name: data}), manifest

    def assert_error_containing(self, errors: list[str], fragment: str) -> None:
        self.assertTrue(any(fragment in error for error in errors), f"expected '{fragment}' in {errors[:5]}")

    # Positive controls.

    def test_live_library_passes(self) -> None:
        self.assertEqual(self.errors(), [])

    def test_png_and_radiance_parsers_read_live_geometry(self) -> None:
        png = (DIRECTORY / PNG_NAME).read_bytes()
        geometry = archviz.png_geometry(png)
        self.assertEqual(
            (geometry["width"], geometry["height"], geometry["colorType"], geometry["sRGBIntent"], geometry["gammaValue"]),
            (2048, 2048, 2, 0, None),
        )
        self.assertIsInstance(archviz.png_geometry(png[:-200]), str)
        self.assertIsInstance(archviz.png_geometry(b"not a png\n"), str)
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

    def test_surface_file_extension_drift_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        record = next(item for item in manifest["resources"] if item["id"] == "builtin.floor.terrazzo")
        record["file"] = "builtin-floor-terrazzo.jpg"
        self.assert_error_containing(self.errors(manifest=manifest), "must reference a .png file")

    def test_declared_dimension_drift_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        record = next(item for item in manifest["resources"] if item["id"] == "builtin.floor.lvp-light-oak")
        record["format"]["width"] = 1024
        record["format"]["height"] = 1024
        self.assert_error_containing(self.errors(manifest=manifest), "decodes to 2048x2048, manifest declares 1024x1024")

    # Surface-format controls: PNG only, and JPEG substitution must fail explicitly.

    def test_jpeg_container_declaration_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        record = next(item for item in manifest["resources"] if item["id"] == "builtin.floor.lvp-light-oak")
        record["format"]["container"] = "jpeg"
        self.assert_error_containing(self.errors(manifest=manifest), "surface textures must use ASTC, KTX2, or PNG")

    def test_jpeg_substitution_for_png_texture_is_rejected(self) -> None:
        # The replaced bytes and manifest digest agree, so only the container check can reject the JPEG.
        directory, manifest = self.replaced_file(PNG_NAME, JPEG_PAYLOAD)
        errors = self.errors(manifest=manifest, directory=directory)
        self.assert_error_containing(errors, "JPEG content is not an approved surface format")
        self.assertFalse(any("digest differs" in error or "bytes, manifest declares" in error for error in errors))

    def test_non_png_texture_without_png_signature_is_rejected(self) -> None:
        directory, manifest = self.replaced_file(PNG_NAME, b"BM" + b"\x00" * 64)
        self.assert_error_containing(self.errors(manifest=manifest, directory=directory), "PNG signature is missing")

    def test_metadata_chunk_in_png_is_rejected(self) -> None:
        original = (DIRECTORY / PNG_NAME).read_bytes()
        directory, manifest = self.replaced_file(PNG_NAME, with_png_chunk(original, b"tEXt", b"Comment\x00provenance"))
        self.assert_error_containing(self.errors(manifest=manifest, directory=directory), "carries metadata chunk tEXt")

    def test_srgb_chunk_on_non_color_map_is_rejected(self) -> None:
        original = (DIRECTORY / NORMAL_NAME).read_bytes()
        directory, manifest = self.replaced_file(NORMAL_NAME, with_png_chunk(original, b"sRGB", b"\x00"))
        self.assert_error_containing(
            self.errors(manifest=manifest, directory=directory),
            "must not carry the sRGB chunk for non-color data",
        )

    def test_albedo_without_srgb_chunk_is_rejected(self) -> None:
        original = (DIRECTORY / PNG_NAME).read_bytes()
        directory, manifest = self.replaced_file(PNG_NAME, without_png_chunk(original, b"sRGB"))
        self.assert_error_containing(self.errors(manifest=manifest, directory=directory), "must carry the sRGB chunk for albedo color")

    def test_gamma_drift_on_roughness_map_is_rejected(self) -> None:
        original = (DIRECTORY / ROUGHNESS_NAME).read_bytes()
        drifted = with_png_chunk(without_png_chunk(original, b"gAMA"), b"gAMA", struct.pack(">I", 45455))
        directory, manifest = self.replaced_file(ROUGHNESS_NAME, drifted)
        self.assert_error_containing(self.errors(manifest=manifest, directory=directory), "must carry gAMA 100000 (linear)")

    def test_png_chunk_crc_damage_is_rejected(self) -> None:
        original = bytearray((DIRECTORY / TERRAZZO_NAME).read_bytes())
        original[len(original) // 2] ^= 0xFF
        directory, manifest = self.replaced_file(TERRAZZO_NAME, bytes(original))
        self.assert_error_containing(self.errors(manifest=manifest, directory=directory), "chunk CRC differs")

    # Missing, truncated, altered, and unreferenced files.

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
        (directory / "stray-texture.jpg").write_bytes(JPEG_PAYLOAD)
        errors = self.errors(directory=directory)
        self.assert_error_containing(errors, "unreferenced file on disk: stray-texture.jpg")
        self.assert_error_containing(errors, "JPEG file in the ArchViz resource directory")

    # PBX membership and JPEG-reference controls.

    def test_missing_resource_membership_is_rejected(self) -> None:
        pattern = re.compile(r"\n\t\t\t\t[0-9A-F]{24} /\* " + re.escape(PNG_NAME) + r" in Resources \*/,")
        mutated, count = pattern.subn("", self.pbx, count=1)
        self.assertEqual(count, 1, "control must remove one real Resources phase membership")
        self.assert_error_containing(self.errors(pbx=mutated), f"missing explicit app Resources membership for {PNG_NAME}")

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

    # Procedural finish controls: each finish keeps its own tint, roughness, metallic, and transmission.

    def test_live_procedural_oracle_passes(self) -> None:
        self.assertEqual(archviz.procedural_finish_errors(self.manifest), [])

    def test_omitted_roughness_factor_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        del finish_record(manifest, LVP_FINISH)["roughnessFactor"]
        self.assert_error_containing(self.errors(manifest=manifest), f"{LVP_FINISH} omits roughnessFactor")

    def test_omitted_transmission_key_on_glass_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        del finish_record(manifest, CLEAR_GLASS_FINISH)["transmission"]
        self.assert_error_containing(self.errors(manifest=manifest), f"{CLEAR_GLASS_FINISH} omits transmission")

    def test_two_channel_tint_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        finish_record(manifest, CHARCOAL_FINISH)["baseColorTint"] = [0.17, 0.18]
        self.assert_error_containing(self.errors(manifest=manifest), f"{CHARCOAL_FINISH} baseColorTint must be three channels")

    def test_glass_without_transmission_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        finish_record(manifest, CLEAR_GLASS_FINISH)["transmission"] = None
        self.assert_error_containing(self.errors(manifest=manifest), f"{CLEAR_GLASS_FINISH} is transmissive and must carry transmission")

    def test_opaque_finish_with_transmission_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        finish_record(manifest, LVP_FINISH)["transmission"] = {"indexOfRefraction": 1.5, "amount": 0.5, "roughness": 0.2}
        self.assert_error_containing(self.errors(manifest=manifest), f"{LVP_FINISH} is opaque and must not carry transmission")

    def test_frosted_transmission_roughness_drift_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        finish_record(manifest, FROSTED_GLASS_FINISH)["transmission"]["roughness"] = 0.2
        self.assert_error_containing(self.errors(manifest=manifest), f"{FROSTED_GLASS_FINISH} transmission differs from the literal design oracle")

    def test_gondola_variant_taking_the_other_tint_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        finish_record(manifest, ALABASTER_FINISH)["baseColorTint"] = list(finish_record(manifest, CHARCOAL_FINISH)["baseColorTint"])
        self.assert_error_containing(self.errors(manifest=manifest), f"{ALABASTER_FINISH} baseColorTint differs from the literal design oracle")

    def test_brushed_stainless_metallic_drift_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        finish_record(manifest, STAINLESS_FINISH)["metallicFactor"] = 0.0
        self.assert_error_containing(self.errors(manifest=manifest), f"{STAINLESS_FINISH} metallicFactor differs from the literal design oracle")

    def test_roughness_outside_unit_interval_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        finish_record(manifest, LVP_FINISH)["roughnessFactor"] = 1.2
        self.assert_error_containing(self.errors(manifest=manifest), f"{LVP_FINISH} roughnessFactor must be a finite value within 0 to 1")

    def test_missing_resolver_source_membership_is_rejected(self) -> None:
        pattern = re.compile(r"\n\t\t\t\t[0-9A-F]{24} /\* ArchVizFinishResolver\.swift in Sources \*/,")
        mutated, count = pattern.subn("", self.pbx, count=1)
        self.assertEqual(count, 1, "control must remove one real app Sources membership")
        self.assert_error_containing(self.errors(pbx=mutated), "missing explicit app Sources membership for ArchVizFinishResolver.swift")

    def test_missing_resolver_test_membership_is_rejected(self) -> None:
        pattern = re.compile(r"\n\t\t\t\t[0-9A-F]{24} /\* ArchVizFinishResolverTests\.swift in Sources \*/,")
        mutated, count = pattern.subn("", self.pbx, count=1)
        self.assertEqual(count, 1, "control must remove one real test Sources membership")
        self.assert_error_containing(self.errors(pbx=mutated), "missing explicit test Sources membership for ArchVizFinishResolverTests.swift")

    def test_app_png_recompression_left_enabled_is_rejected(self) -> None:
        mutated = self.pbx.replace("\t\t\t\tCOMPRESS_PNG_FILES = NO;\n", "", 1)
        self.assertNotEqual(mutated, self.pbx, "control must remove one real build setting")
        self.assert_error_containing(self.errors(pbx=mutated), "must set COMPRESS_PNG_FILES = NO")

    def test_app_png_text_stripping_left_enabled_is_rejected(self) -> None:
        mutated = self.pbx.replace("\t\t\t\tSTRIP_PNG_TEXT = NO;\n", "", 1)
        self.assertNotEqual(mutated, self.pbx, "control must remove one real build setting")
        self.assert_error_containing(self.errors(pbx=mutated), "must set STRIP_PNG_TEXT = NO")

    def test_jpeg_reference_in_xcode_project_is_rejected(self) -> None:
        mutated = self.pbx.replace(PNG_NAME, "builtin-floor-lvp-light-oak.jpg")
        self.assert_error_containing(self.errors(pbx=mutated), "Xcode project references a JPEG surface texture")

    def test_jpeg_reference_in_dependency_inventory_is_rejected(self) -> None:
        mutated = self.dependencies + "\nSurface albedo: builtin-floor-lvp-light-oak.jpg\n"
        self.assert_error_containing(self.errors(dependencies=mutated), "Docs/dependencies.md references a JPEG surface texture")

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

    def evening_record(self, manifest: dict) -> dict:
        return next(item for item in manifest["resources"] if item["id"] == archviz.EVENING_HDRI_ID)

    def test_live_evening_exterior_review_passes(self) -> None:
        self.assertEqual(archviz.environment_review_errors(self.manifest), [])

    def test_stale_indoor_evening_category_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        review = self.evening_record(manifest)["environmentReview"]
        review["category"] = "interior-artificial-night"
        review["providerTags"] = ["indoor", "artificial light", "night"]
        self.assert_error_containing(
            self.errors(manifest=manifest), "must carry the exterior-natural-light-evening category"
        )

    def test_evening_hdri_with_artificial_light_tag_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        self.evening_record(manifest)["environmentReview"]["providerTags"].append("artificial light")
        self.assert_error_containing(
            self.errors(manifest=manifest), "must not include indoor, artificial light, or night"
        )

    def test_evening_hdri_without_category_record_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        del self.evening_record(manifest)["environmentReview"]
        self.assert_error_containing(self.errors(manifest=manifest), "lacks an environmentReview category record")

    def test_stale_indoor_evening_provenance_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        source = self.evening_record(manifest)["source"]
        source["assetID"] = "warm_restaurant_night"
        source["pageURL"] = "https://polyhaven.com/a/warm_restaurant_night"
        source["downloadURL"] = "https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/2k/warm_restaurant_night_2k.hdr"
        self.assert_error_containing(
            self.errors(manifest=manifest), "still cites retired indoor source warm_restaurant_night"
        )

    def test_retired_indoor_source_in_dependency_inventory_is_rejected(self) -> None:
        self.assert_error_containing(
            self.errors(dependencies=self.dependencies + "\nwarm_restaurant_night\n"),
            "still lists retired indoor source warm_restaurant_night",
        )

    def test_evening_hdri_duplicating_another_digest_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        other = next(item for item in manifest["resources"] if item["id"] == "builtin.hdri.golden-hour")
        self.evening_record(manifest)["sha256"] = other["sha256"]
        self.assert_error_containing(self.errors(manifest=manifest), "distinct digests")

    def test_altered_evening_hdri_bytes_are_rejected(self) -> None:
        data = bytearray((DIRECTORY / EVENING_NAME).read_bytes())
        data[-1] ^= 0x01
        directory, manifest = self.replaced_file(EVENING_NAME, bytes(data))
        self.assert_error_containing(
            self.errors(directory=directory, manifest=manifest), "MD5 differs from the recorded source MD5"
        )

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


    # Calibration, channel-sync, and Core repeat controls.

    def set_surface_scale(self, manifest: dict, resource_id: str, width: float, height: float) -> None:
        """Sets an albedo and its normal and roughness channels to one physical scale."""
        for record in manifest["resources"]:
            if record["id"] in (resource_id, resource_id + ".normal", resource_id + ".roughness"):
                record["physicalScale"]["widthMeters"] = width
                record["physicalScale"]["heightMeters"] = height

    def set_finish_scale(self, manifest: dict, finish_id: str, width: float, height: float) -> None:
        for finish in manifest["finishes"]:
            if finish["finishID"] == finish_id:
                finish["uvScaleMeters"] = {"width": width, "height": height}

    def core_directory_replacing(self, name: str, text: str) -> Path:
        """Copies the Core sources, replacing one file, so a mutation never touches the repository."""
        directory = Path(tempfile.mkdtemp(prefix="archviz-core-"))
        self.addCleanup(shutil.rmtree, directory, True)
        for source in archviz.CORE_SOURCES.glob("*.swift"):
            shutil.copyfile(source, directory / source.name)
        (directory / name).write_text(text, encoding="utf-8")
        return directory

    def test_live_calibration_and_core_declarations_pass(self) -> None:
        self.assertEqual(archviz.calibration_errors(self.manifest), [])
        self.assertEqual(archviz.core_repeat_table_errors(self.manifest, archviz.CORE_SOURCES), [])
        self.assertEqual(archviz.core_declaration_errors(archviz.CORE_SOURCES), [])

    def test_restored_sixth_tenths_porcelain_repeat_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        self.set_surface_scale(manifest, "builtin.floor.porcelain-gray-24", 0.6096, 0.6096)
        self.set_finish_scale(manifest, "finish.floor.matte-gray-24-porcelain", 0.6096, 0.6096)
        self.assert_error_containing(archviz.calibration_errors(manifest), "not the measured 0.6096 x 0.6096 m pitch")
        self.assert_error_containing(self.errors(manifest=manifest), "not the measured 0.6096 x 0.6096 m pitch")

    def test_restored_sixth_tenths_act_repeat_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        self.set_surface_scale(manifest, "builtin.ceiling.fissured-2x4", 0.6096, 1.2192)
        self.set_finish_scale(manifest, "finish.ceiling.fissured-2x4-act-tile", 0.6096, 1.2192)
        self.assert_error_containing(archviz.calibration_errors(manifest), "not the measured 0.6096 x 1.2192 m pitch")

    def test_calibrated_channel_without_motif_grid_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        record = next(item for item in manifest["resources"] if item["id"] == "builtin.floor.porcelain-gray-24.normal")
        del record["physicalScale"]["motifGrid"]
        self.assert_error_containing(
            archviz.calibration_errors(manifest),
            "builtin.floor.porcelain-gray-24.normal must declare its measured motif grid",
        )

    def test_channel_scale_drift_from_its_albedo_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        record = next(item for item in manifest["resources"] if item["id"] == "builtin.ceiling.fissured-2x4.roughness")
        record["physicalScale"]["widthMeters"] = 1.8288
        self.assert_error_containing(
            self.errors(manifest=manifest),
            "builtin.ceiling.fissured-2x4.roughness physical scale, basis, or motif grid differs from its albedo",
        )

    def test_act_finish_uv_drift_is_rejected(self) -> None:
        manifest = self.fresh_manifest()
        self.set_finish_scale(manifest, "finish.ceiling.fissured-2x4-act-tile", 0.6096, 1.2192)
        self.assert_error_containing(
            self.errors(manifest=manifest),
            "finish.ceiling.fissured-2x4-act-tile UV scale does not match the albedo physical scale",
        )

    def test_numeric_uv_literal_in_core_declaration_is_rejected(self) -> None:
        core = self.core_directory_replacing(
            "RestoredDefaults.swift",
            "let restored = RoomArchitecturalUVScale(widthMeters: 0.6096, heightMeters: 0.6096)\n",
        )
        self.assert_error_containing(archviz.core_declaration_errors(core), "numeric uvScale literal")

    def test_core_declaration_without_repeat_table_reference_is_rejected(self) -> None:
        factory = (archviz.CORE_SOURCES / "RoomArchitecturalRoomFactory.swift").read_text(encoding="utf-8")
        core = self.core_directory_replacing(
            "RoomArchitecturalRoomFactory.swift",
            factory.replace("RoomArchitecturalResourceRepeat", "RoomArchitecturalRepeatTable"),
        )
        self.assert_error_containing(
            archviz.core_declaration_errors(core),
            "does not declare its repeats through RoomArchitecturalResourceRepeat",
        )

    def test_core_repeat_table_drift_from_manifest_is_rejected(self) -> None:
        table = archviz.CORE_REPEAT_TABLE.read_text(encoding="utf-8")
        drifted = table.replace(
            "porcelainMotifRepeat = RoomArchitecturalUVScale(widthMeters: 4.8768, heightMeters: 4.8768)",
            "porcelainMotifRepeat = RoomArchitecturalUVScale(widthMeters: 0.6096, heightMeters: 0.6096)",
        )
        self.assertNotEqual(drifted, table, "the control must change the table")
        core = self.core_directory_replacing(archviz.CORE_REPEAT_TABLE.name, drifted)
        self.assert_error_containing(
            self.errors(core_sources=core),
            "Core repeat table builtin.floor.porcelain-gray-24 differs from the manifest",
        )

    def test_core_resource_missing_from_repeat_table_is_rejected(self) -> None:
        table = archviz.CORE_REPEAT_TABLE.read_text(encoding="utf-8")
        without = "".join(line for line in table.splitlines(keepends=True) if '"builtin.vinyl.cove"' not in line)
        self.assertNotEqual(without, table, "the control must remove the table entry")
        core = self.core_directory_replacing(archviz.CORE_REPEAT_TABLE.name, without)
        self.assert_error_containing(
            self.errors(core_sources=core),
            "Core references builtin.vinyl.cove without a repeat in the table",
        )

if __name__ == "__main__":
    unittest.main()
