#!/usr/bin/env python3
"""Structural oracle for the bundled ArchViz CC0 resource library.

Standard library only. Checks the reviewed manifest against the files on disk, PNG surface chunk
structure and Radiance HDR headers, explicit app target membership in the Xcode
project, proxy labels and scale calibration, Core resource references, HDRI
identity, the provenance inventory in Docs/dependencies.md, and (with
--compiled-app) the bytes inside a built app.
Pixel decoding is performed by the app XCTest, not here.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import re
import struct
import sys
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ARCHVIZ_DIRECTORY = ROOT / "RoomScanStudio" / "Resources" / "ArchViz"
PROJECT = ROOT / "RoomScanStudio.xcodeproj" / "project.pbxproj"
CORE_SOURCES = ROOT / "RoomScanCore" / "Sources" / "RoomScanCore"
HDRI_SOURCE = CORE_SOURCES / "RoomArchitecturalLighting.swift"
APP_ARCHVIZ_SOURCES = ROOT / "RoomScanStudio" / "Infrastructure" / "ArchViz"
DEPENDENCIES_DOC = ROOT / "Docs" / "dependencies.md"

MANIFEST_NAME = "ArchVizResourceManifest.json"
LICENSE_NAME = "CC0-1.0.txt"
LICENSE_SHA256 = "a2010f343487d3f7618affe54f789f5487602331c0a8d03f49e9a7c547cf0499"
CC0_URL = "https://creativecommons.org/publicdomain/zero/1.0/"
APPROXIMATE_BUDGET_MIB = 97

APP_BUNDLE_IDENTIFIER = "org.roomscanstudio.app"
# Xcode recompresses loose PNGs with copypng unless the app target turns this off, which rewrites the reviewed bytes.
APP_PNG_BUILD_SETTINGS = (("COMPRESS_PNG_FILES", "NO"), ("STRIP_PNG_TEXT", "NO"))
BUILD_CONFIGURATION = re.compile(r"\n\t\t[0-9A-F]{24} /\* (?:Debug|Release) \*/ = \{\n\t\t\tisa = XCBuildConfiguration;.*?\n\t\t\};", re.S)
APP_SOURCES_PHASE = "A80000000000000000000001"
APP_RESOURCES_PHASE = "A80000000000000000000002"
TEST_SOURCES_PHASE = "A80000000000000000000004"
APP_SWIFT_SOURCES = ("ArchVizResourceCatalog.swift", "ArchVizRadianceDecoder.swift", "ArchVizFinishResolver.swift")
TEST_SWIFT_SOURCES = ("ArchVizResourceLibraryTests.swift", "ArchVizFinishResolverTests.swift")

DOCS_HEADING = "## ArchViz CC0 resource library"
EXPECTED_RESOURCE_RECORDS = 58
EXPECTED_TEXTURE_FILES = 48
EXPECTED_FINISH_IDS = (
    "finish.floor.lvp-commercial-light-oak",
    "finish.floor.warm-walnut-lvp",
    "finish.floor.matte-gray-24-porcelain",
    "finish.floor.terrazzo",
    "finish.floor.seamless-clinical-epoxy",
    "finish.floor.charcoal-walk-off-mat",
    "finish.base.dark-gray-vinyl-cove",
    "finish.wall.matte-pure-white-lrv85",
    "finish.wall.warm-greige-eggshell",
    "finish.wall.clinical-sage-teal-accent",
    "finish.ceiling.fissured-2x4-act-tile",
    "finish.metal.brushed-aluminum-grid",
    "finish.laminate.white-hpl",
    "finish.millwork.natural-maple",
    "finish.countertop.quartz-solid-surface",
    "finish.metal.brushed-304-stainless",
    "finish.fixture.gondola-steel-alabaster-white",
    "finish.fixture.gondola-steel-matte-charcoal",
    "finish.glass.clear-tempered",
    "finish.glass.frosted-tempered",
)
# The literal procedural oracle mirrored from the design inventory: category, base-color tint, roughness, metallic,
# and the glass transmission triple (index of refraction, amount, roughness). Opaque finishes carry no transmission.
WHITE_TINT = (1.0, 1.0, 1.0)
EXPECTED_PROCEDURAL = {
    "finish.floor.lvp-commercial-light-oak": ("flooring", WHITE_TINT, 1.0, 0.0, None),
    "finish.floor.warm-walnut-lvp": ("flooring", WHITE_TINT, 1.0, 0.0, None),
    "finish.floor.matte-gray-24-porcelain": ("flooring", WHITE_TINT, 1.0, 0.0, None),
    "finish.floor.terrazzo": ("flooring", WHITE_TINT, 1.0, 0.0, None),
    "finish.floor.seamless-clinical-epoxy": ("flooring", WHITE_TINT, 1.0, 0.0, None),
    "finish.floor.charcoal-walk-off-mat": ("flooring", (0.75, 0.75, 0.76), 1.0, 0.0, None),
    "finish.base.dark-gray-vinyl-cove": ("base", WHITE_TINT, 0.8, 0.0, None),
    "finish.wall.matte-pure-white-lrv85": ("wall", WHITE_TINT, 1.0, 0.0, None),
    "finish.wall.warm-greige-eggshell": ("wall", (0.9, 0.86, 0.8), 1.0, 0.0, None),
    "finish.wall.clinical-sage-teal-accent": ("wall", (0.6, 0.76, 0.7), 1.0, 0.0, None),
    "finish.ceiling.fissured-2x4-act-tile": ("ceiling", WHITE_TINT, 1.0, 0.0, None),
    "finish.metal.brushed-aluminum-grid": ("metal", WHITE_TINT, 1.0, 1.0, None),
    "finish.laminate.white-hpl": ("millwork", WHITE_TINT, 1.0, 0.0, None),
    "finish.millwork.natural-maple": ("millwork", WHITE_TINT, 1.0, 0.0, None),
    "finish.countertop.quartz-solid-surface": ("countertop", WHITE_TINT, 1.0, 0.0, None),
    "finish.metal.brushed-304-stainless": ("metal", WHITE_TINT, 1.0, 1.0, None),
    "finish.fixture.gondola-steel-alabaster-white": ("fixture", (0.94, 0.93, 0.9), 1.0, 0.0, None),
    "finish.fixture.gondola-steel-matte-charcoal": ("fixture", (0.17, 0.18, 0.19), 1.0, 0.0, None),
    "finish.glass.clear-tempered": ("glass", WHITE_TINT, 0.0, 0.0, (1.52, 1.0, 0.0)),
    "finish.glass.frosted-tempered": ("glass", (0.96, 0.97, 0.98), 0.35, 0.0, (1.52, 1.0, 0.35)),
}
ALLOWED_FINISH_CATEGORIES = ("flooring", "base", "wall", "ceiling", "metal", "millwork", "countertop", "fixture", "glass")
REQUIRED_FINISH_KEYS = (
    "category",
    "matchKind",
    "matchNote",
    "uvScaleMeters",
    "baseColorTint",
    "roughnessFactor",
    "metallicFactor",
    "transmission",
    "normalResourceID",
    "roughnessResourceID",
)
PROCEDURAL_TOLERANCE = 1e-9
IOR_RANGE = (1.0, 3.0)
EXPECTED_HDRI_KEYS = ("morning", "midday-clear", "overcast-soft", "golden-hour", "evening-interior-showcase")
ALLOWED_MATCH_KINDS = ("proxy", "type-match", "procedural-proxy")
PROXY_MATCH_KINDS = ("proxy", "procedural-proxy")
NON_EXACT_WORDS = ("epoxy", "quartz", "walnut")
ROLE_FORMATS = {
    "albedo": ("png", "rgb8"),
    "normal": ("png", "rgb8"),
    "roughness": ("png", "gray8"),
    "hdri": ("radiance-rgbe", "rgbe32 (shared exponent)"),
}
ROLE_COLOR_INTERPRETATIONS = {
    "albedo": "sRGB",
    "normal": "linear non-color (OpenGL tangent-space normal)",
    "roughness": "linear non-color (roughness)",
    "hdri": "linear HDR radiance",
}
APPROVED_SURFACE_CONTAINERS = ("astc", "ktx2", "png")
SURFACE_EXTENSION = ".png"
HDRI_EXTENSION = ".hdr"
EVENING_HDRI_ID = "builtin.hdri.evening-interior-showcase"
EVENING_CATEGORY = "exterior-natural-light-evening"
EVENING_TIMES_OF_DAY = ("dusk", "twilight")
EXCLUDED_EVENING_TAGS = ("indoor", "artificial light", "night")
# Source assets retired from the library. Their names must not reappear as a current source or inventory entry.
RETIRED_HDRI_ASSET_IDS = ("warm_restaurant_night",)
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
PNG_COLOR_TYPE_COMPONENTS = {0: 1, 2: 3}
PNG_COLOR_TYPES = {"rgb8": 2, "gray8": 0}
PNG_METADATA_CHUNKS = (b"iCCP", b"eXIf", b"tEXt", b"iTXt", b"zTXt", b"pHYs", b"tIME")
PNG_LINEAR_GAMMA = 100000
JPEG_SIGNATURE = b"\xff\xd8\xff"
BUILTIN_JPEG_REFERENCE = re.compile(r"builtin-[A-Za-z0-9\-]+\.jpe?g")
CORE_BUILTIN_LITERAL = re.compile(r'"(builtin\.[A-Za-z0-9_.\-]+)"')
FORBIDDEN_CATALOG_TOKENS = ("URLSession", "URLRequest", "URLSessionTask", "URL(string:", "http://", "https://")
CORE_REPEAT_TABLE = CORE_SOURCES / "RoomArchitecturalResourceRepeat.swift"
CORE_DECLARATION_FILES = (
    "RoomArchitecturalRoomFactory.swift",
    "RoomArchitecturalOpeningMaterials.swift",
    "RoomCeilingGridMaterials.swift",
)
CORE_UV_LITERAL = re.compile(r"RoomArchitecturalUVScale\(\s*widthMeters:\s*[0-9]")
REPEAT_CONSTANT = re.compile(r"public static let (\w+) = RoomArchitecturalUVScale\(widthMeters: ([0-9.]+), heightMeters: ([0-9.]+)\)")
REPEAT_TABLE_ENTRY = re.compile(r'"(builtin\.[A-Za-z0-9_.\-]+)":\s*(\w+),')
# Calibrated sheets: albedo resource -> (columns, rows, motif width m, motif height m). A repeat is columns x rows motifs.
CALIBRATED_SHEETS = {
    "builtin.floor.porcelain-gray-24": (8, 8, 0.6096, 0.6096),
    "builtin.ceiling.fissured-2x4": (6, 6, 0.6096, 1.2192),
}


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def png_geometry(data: bytes) -> dict | str:
    """Parses PNG chunks, verifies each CRC-32, and checks the inflated scanline size.

    Returns the IHDR geometry, the chunk order, and the color-chunk values, or a
    fault string. Pixel reconstruction is performed by the app XCTest.
    """
    if data[:8] != PNG_SIGNATURE:
        return "PNG signature is missing"
    position = 8
    header = None
    chunk_names: list[str] = []
    srgb_intent = None
    gamma = None
    compressed: list[bytes] = []
    ended = False
    while position < len(data):
        if position + 12 > len(data):
            return "PNG chunk header is truncated"
        length = struct.unpack(">I", data[position : position + 4])[0]
        kind = data[position + 4 : position + 8]
        name = kind.decode("ascii", "replace")
        end = position + 12 + length
        if end > len(data):
            return f"PNG {name} chunk is truncated"
        body = data[position + 8 : position + 8 + length]
        crc = struct.unpack(">I", data[position + 8 + length : end])[0]
        if zlib.crc32(kind + body) & 0xFFFFFFFF != crc:
            return f"PNG {name} chunk CRC differs from its contents"
        chunk_names.append(name)
        if header is None and kind != b"IHDR":
            return "PNG IHDR must be the first chunk"
        if kind == b"IHDR":
            if header is not None or length != 13:
                return "PNG IHDR must appear once with 13 bytes"
            header = struct.unpack(">IIBBBBB", body)
        elif kind == b"sRGB":
            if length != 1:
                return "PNG sRGB chunk must be one byte"
            srgb_intent = body[0]
        elif kind == b"gAMA":
            if length != 4:
                return "PNG gAMA chunk must be four bytes"
            gamma = struct.unpack(">I", body)[0]
        elif kind == b"IDAT":
            compressed.append(body)
        elif kind == b"IEND":
            ended = True
            position = end
            break
        position = end
    if header is None:
        return "PNG IHDR is missing"
    if not ended:
        return "PNG IEND is missing"
    if position != len(data):
        return "PNG has bytes after IEND"
    width, height, bit_depth, color_type, compression, method, interlace = header
    if width <= 0 or height <= 0:
        return "PNG dimensions must be positive"
    if bit_depth != 8 or color_type not in PNG_COLOR_TYPE_COMPONENTS:
        return f"PNG bit depth {bit_depth} or color type {color_type} is unsupported"
    if compression != 0 or method != 0 or interlace != 0:
        return "PNG compression, filter method, or interlace is unsupported"
    try:
        raw = zlib.decompress(b"".join(compressed))
    except zlib.error:
        return "PNG image data does not inflate"
    stride = width * PNG_COLOR_TYPE_COMPONENTS[color_type]
    if len(raw) != height * (stride + 1):
        return f"PNG scanlines inflate to {len(raw)} bytes; expected {height * (stride + 1)}"
    return {
        "width": width,
        "height": height,
        "bitDepth": bit_depth,
        "colorType": color_type,
        "chunkNames": chunk_names,
        "sRGBIntent": srgb_intent,
        "gammaValue": gamma,
    }


def surface_fault(name: str, data: bytes, record: dict) -> str | None:
    """Returns the first structural fault in a PNG surface texture, or None."""
    if data.startswith(JPEG_SIGNATURE):
        return f"{name}: JPEG content is not an approved surface format"
    geometry = png_geometry(data)
    if isinstance(geometry, str):
        return f"{name}: {geometry}"
    fmt = record["format"]
    if (geometry["width"], geometry["height"]) != (fmt["width"], fmt["height"]):
        return f"{name} decodes to {geometry['width']}x{geometry['height']}, manifest declares {fmt['width']}x{fmt['height']}"
    if geometry["colorType"] != PNG_COLOR_TYPES[fmt["channels"]]:
        return f"{name} has color type {geometry['colorType']}, manifest declares {fmt['channels']}"
    names = geometry["chunkNames"]
    for chunk in PNG_METADATA_CHUNKS:
        if chunk.decode("ascii") in names:
            return f"{name} carries metadata chunk {chunk.decode('ascii')}; surface PNGs must be metadata-free"
    first_data = names.index("IDAT")
    if record.get("role") == "albedo":
        if "sRGB" not in names:
            return f"{name} must carry the sRGB chunk for albedo color"
        if names.index("sRGB") > first_data:
            return f"{name} places the sRGB chunk after IDAT"
        if geometry["gammaValue"] is not None:
            return f"{name} must not carry gAMA beside the albedo sRGB chunk"
        return None
    if "sRGB" in names:
        return f"{name} must not carry the sRGB chunk for non-color data"
    if geometry["gammaValue"] != PNG_LINEAR_GAMMA:
        return f"{name} must carry gAMA 100000 (linear)"
    if names.index("gAMA") > first_data:
        return f"{name} places the gAMA chunk after IDAT"
    return None


def radiance_geometry(data: bytes) -> tuple[int, int] | str:
    """Returns (width, height) from a flat-header RGBE file, or a fault string."""
    lines: list[str] = []
    position = 0
    while True:
        end = data.find(b"\n", position)
        if end < 0:
            return "Radiance header is unterminated"
        line = data[position:end].decode("ascii", "replace")
        position = end + 1
        if line == "":
            break
        lines.append(line)
    if not lines or not (lines[0].startswith("#?RADIANCE") or lines[0].startswith("#?RGBE")):
        return "missing Radiance magic"
    if [line for line in lines if line.startswith("FORMAT=")] != ["FORMAT=32-bit_rle_rgbe"]:
        return "unsupported Radiance FORMAT"
    end = data.find(b"\n", position)
    if end < 0:
        return "Radiance resolution line is missing"
    parts = data[position:end].decode("ascii", "replace").split()
    if len(parts) != 4 or parts[0] != "-Y" or parts[2] != "+X":
        return "unsupported Radiance resolution line"
    try:
        height, width = int(parts[1]), int(parts[3])
    except ValueError:
        return "non-integer Radiance resolution"
    if height <= 0 or width < 8 or width > 32767:
        return "Radiance resolution is out of range"
    return width, height


def object_body(pbx: str, identifier: str) -> str | None:
    match = re.search(
        r"\n\t\t" + re.escape(identifier) + r" /\*[^\n]*?\*/ = \{\n(.*?)\n\t\t\};",
        pbx,
        re.S,
    )
    return match.group(1) if match else None


def phase_member_paths(pbx: str, phase_id: str) -> set[str]:
    """Returns the file names that a build phase copies or compiles, resolved through PBX references."""
    body = object_body(pbx, phase_id)
    if body is None:
        return set()
    members: set[str] = set()
    for build_id in re.findall(r"^\s*([0-9A-F]{24}) /\*", body, re.M):
        build = re.search(
            r"^\t\t" + build_id + r" /\*[^\n]*?\*/ = \{isa = PBXBuildFile; fileRef = ([0-9A-F]{24})",
            pbx,
            re.M,
        )
        if build is None:
            continue
        reference = re.search(
            r"^\t\t" + build.group(1) + r" /\*[^\n]*?\*/ = \{isa = PBXFileReference;[^\n]*?path = ([^;\n]+);",
            pbx,
            re.M,
        )
        if reference is not None:
            members.add(reference.group(1).strip().strip('"'))
    return members


def core_hdri_raw_values(source: str) -> list[str]:
    enum = re.search(r"public enum RoomHDRI\b[^{]*\{(.*?)\n\}", source, re.S)
    if enum is None:
        return []
    values = []
    for match in re.finditer(r'^\s*case\s+(\w+)(?:\s*=\s*"([^"]+)")?\s*$', enum.group(1), re.M):
        values.append(match.group(2) or match.group(1))
    return values


def core_builtin_ids(core_sources: Path) -> set[str]:
    ids: set[str] = set()
    for path in sorted(core_sources.rglob("*.swift")):
        ids.update(CORE_BUILTIN_LITERAL.findall(path.read_text(encoding="utf-8")))
    return ids


def manifest_structure_errors(manifest: object) -> list[str]:
    errors: list[str] = []
    if not isinstance(manifest, dict):
        return ["manifest root must be an object"]
    if manifest.get("schemaVersion") != 1:
        errors.append("manifest schemaVersion must be 1")
    if manifest.get("budget") != {"approximateTargetMiB": APPROXIMATE_BUDGET_MIB, "hardThreshold": False}:
        errors.append("manifest budget must be an approximate 97 MiB target that is not a hard threshold")
    if manifest.get("licenseFile") != LICENSE_NAME:
        errors.append(f"manifest licenseFile must be {LICENSE_NAME}")
    resources = manifest.get("resources")
    if not isinstance(resources, list) or len(resources) != EXPECTED_RESOURCE_RECORDS:
        errors.append(f"manifest must list {EXPECTED_RESOURCE_RECORDS} resource records")
        return errors
    identities = [record.get("id") for record in resources if isinstance(record, dict)]
    if len(identities) != len(set(identities)):
        errors.append("manifest resource identities must be unique")
    for record in resources:
        if not isinstance(record, dict):
            errors.append("manifest resource records must be objects")
            continue
        identity = record.get("id", "<missing id>")
        role = record.get("role")
        if role not in ROLE_FORMATS:
            errors.append(f"{identity} has an unsupported role {role!r}")
            continue
        for key in ("file", "byteCount", "sha256", "format", "source", "license", "physicalScale"):
            if key not in record:
                errors.append(f"{identity} is missing {key}")
        file_name = str(record.get("file", ""))
        if role == "hdri" and not file_name.endswith(HDRI_EXTENSION):
            errors.append(f"{identity} must reference a {HDRI_EXTENSION} file")
        if role != "hdri" and not file_name.endswith(SURFACE_EXTENSION):
            errors.append(f"{identity} must reference a {SURFACE_EXTENSION} file")
        if role != "hdri" and record.get("format", {}).get("container") not in APPROVED_SURFACE_CONTAINERS:
            errors.append(f"{identity} uses an unapproved container; surface textures must use ASTC, KTX2, or PNG")
        if not re.fullmatch(r"[0-9a-f]{64}", str(record.get("sha256", ""))):
            errors.append(f"{identity} has a malformed sha256")
        license_record = record.get("license", {})
        if license_record.get("spdx") != "CC0-1.0" or license_record.get("url") != CC0_URL:
            errors.append(f"{identity} must declare CC0-1.0 with the Creative Commons URL")
        source = record.get("source", {})
        if source.get("provider") not in ("ambientCG", "Poly Haven"):
            errors.append(f"{identity} has an unapproved provider {source.get('provider')!r}")
        if not str(source.get("pageURL", "")).startswith("https://") or not source.get("assetID"):
            errors.append(f"{identity} must cite an https page and an asset identity")
        scale = record.get("physicalScale", {})
        fmt = record.get("format", {})
        if role == "hdri":
            if (
                scale.get("kind") != "environment"
                or scale.get("equirectangularWidthPixels") != fmt.get("width")
                or scale.get("equirectangularHeightPixels") != fmt.get("height")
                or scale.get("horizontalDegrees") != 360
                or scale.get("verticalDegrees") != 180
                or not str(scale.get("meterScale", "")).strip()
            ):
                errors.append(f"{identity} must declare environment geometry matching its equirectangular format")
        else:
            if not all(isinstance(scale.get(key), (int, float)) and scale.get(key) > 0 for key in ("widthMeters", "heightMeters")):
                errors.append(f"{identity} must declare positive physical width and height in meters")
            if not str(scale.get("basis", "")).strip():
                errors.append(f"{identity} must state the physical-scale basis")
        container, channels = ROLE_FORMATS[role]
        if fmt.get("container") != container or fmt.get("channels") != channels:
            errors.append(f"{identity} must use {container}/{channels} for role {role}")
        expected_color = ROLE_COLOR_INTERPRETATIONS[role]
        if fmt.get("colorInterpretation") != expected_color:
            errors.append(f"{identity} must declare colorInterpretation {expected_color!r} for role {role}")
    return errors


def license_errors(directory: Path) -> list[str]:
    path = directory / LICENSE_NAME
    if not path.is_file():
        return [f"missing license text {LICENSE_NAME}"]
    data = path.read_bytes()
    errors = []
    if sha256_bytes(data) != LICENSE_SHA256:
        errors.append(f"{LICENSE_NAME} digest differs from the reviewed CC0-1.0 legal code")
    if b"CC0 1.0 Universal" not in data or b"Creative Commons Legal Code" not in data:
        errors.append(f"{LICENSE_NAME} is not the CC0 1.0 Universal legal code")
    return errors


def resource_file_errors(manifest: dict, directory: Path) -> list[str]:
    errors: list[str] = []
    checked: dict[str, object] = {}
    for record in manifest.get("resources", []):
        identity = record.get("id")
        name = record.get("file")
        path = directory / str(name)
        if not path.is_file():
            errors.append(f"{identity} references a missing file {name}")
            continue
        if name not in checked:
            data = path.read_bytes()
            fault = None
            if len(data) != record.get("byteCount"):
                fault = f"{name} has {len(data)} bytes, manifest declares {record.get('byteCount')}"
            elif sha256_bytes(data) != record.get("sha256"):
                fault = f"{name} digest differs from the manifest"
            elif record.get("role") != "hdri":
                fault = surface_fault(name, data, record)
            else:
                source = record.get("source", {})
                geometry = radiance_geometry(data)
                if isinstance(geometry, str):
                    fault = f"{name}: {geometry}"
                elif geometry != (record["format"]["width"], record["format"]["height"]):
                    fault = f"{name} is {geometry[0]}x{geometry[1]}, manifest declares {record['format']['width']}x{record['format']['height']}"
                elif str(source.get("derivation", "")).startswith("byte-identical") and (
                    hashlib.md5(data).hexdigest() != source.get("sourceMD5")
                ):
                    fault = f"{name} MD5 differs from the recorded source MD5 of its byte-identical copy"
            checked[name] = fault
        if checked[name]:
            errors.append(f"{identity}: {checked[name]}")
    return errors


def inventory_errors(manifest: dict, directory: Path) -> list[str]:
    referenced = {record.get("file") for record in manifest.get("resources", [])}
    referenced.update({MANIFEST_NAME, LICENSE_NAME})
    on_disk = {entry.name for entry in directory.iterdir() if entry.is_file()} if directory.is_dir() else set()
    errors = [f"unreferenced file on disk: {name}" for name in sorted(on_disk - referenced)]
    errors.extend(
        f"JPEG file in the ArchViz resource directory: {name}"
        for name in sorted(on_disk)
        if Path(name).suffix.lower() in (".jpg", ".jpeg")
    )
    errors.extend(f"referenced file absent from disk: {name}" for name in sorted(referenced - on_disk))
    return errors


def membership_errors(manifest: dict, pbx: str) -> list[str]:
    errors: list[str] = []
    resource_members = phase_member_paths(pbx, APP_RESOURCES_PHASE)
    required_resources = {record.get("file") for record in manifest.get("resources", [])}
    required_resources.update({MANIFEST_NAME, LICENSE_NAME})
    for name in sorted(required_resources - resource_members):
        errors.append(f"missing explicit app Resources membership for {name}")
    app_members = phase_member_paths(pbx, APP_SOURCES_PHASE)
    for name in APP_SWIFT_SOURCES:
        if name not in app_members:
            errors.append(f"missing explicit app Sources membership for {name}")
    test_members = phase_member_paths(pbx, TEST_SOURCES_PHASE)
    for name in TEST_SWIFT_SOURCES:
        if name not in test_members:
            errors.append(f"missing explicit test Sources membership for {name}")
    return errors


def finish_errors(manifest: dict) -> list[str]:
    errors: list[str] = []
    finishes = manifest.get("finishes", [])
    identities = tuple(finish.get("finishID") for finish in finishes)
    if identities != EXPECTED_FINISH_IDS:
        errors.append("finish inventory must list the 20 design-specified finishes in order")
    resources = {record.get("id"): record for record in manifest.get("resources", [])}
    for finish in finishes:
        identity = finish.get("finishID", "<missing finishID>")
        display = str(finish.get("displayName", ""))
        kind = finish.get("matchKind")
        if kind not in ALLOWED_MATCH_KINDS:
            errors.append(f"{identity} has matchKind {kind!r}; exact or unknown matches are not permitted")
        if not str(finish.get("matchNote", "")).strip():
            errors.append(f"{identity} must state its match note")
        if kind in PROXY_MATCH_KINDS and "proxy" not in display.lower():
            errors.append(f"{identity} is a {kind} and must be labeled proxy in its display name")
        if any(word in display.lower() or word in identity for word in NON_EXACT_WORDS) and "proxy" not in display.lower():
            errors.append(f"{identity} names an epoxy, quartz, or walnut finish without a proxy label")
        albedo = resources.get(finish.get("albedoResourceID"))
        if albedo is None or albedo.get("role") != "albedo":
            errors.append(f"{identity} must resolve an albedo resource")
            continue
        for key, role in (("normalResourceID", "normal"), ("roughnessResourceID", "roughness")):
            reference = finish.get(key)
            if reference is None:
                continue
            resource = resources.get(reference)
            if resource is None or resource.get("role") != role:
                errors.append(f"{identity} {key} must resolve a {role} resource")
        uv = finish.get("uvScaleMeters", {})
        scale = albedo.get("physicalScale", {})
        if abs(uv.get("width", -1) - scale.get("widthMeters", -2)) > 1e-9 or abs(uv.get("height", -1) - scale.get("heightMeters", -2)) > 1e-9:
            errors.append(f"{identity} UV scale does not match the albedo physical scale")
    return errors


def is_number(value: object) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def is_unit(value: object) -> bool:
    return is_number(value) and 0 <= value <= 1


def matches_oracle(actual: object, expected: object) -> bool:
    if expected is None:
        return actual is None
    if isinstance(expected, str):
        return actual == expected
    if isinstance(expected, tuple):
        return isinstance(actual, (list, tuple)) and len(actual) == len(expected) and all(
            matches_oracle(item, value) for item, value in zip(actual, expected)
        )
    return is_number(actual) and abs(actual - expected) <= PROCEDURAL_TOLERANCE


def procedural_finish_errors(manifest: dict) -> list[str]:
    """Each finish keeps its own tint, roughness, metallic, and transmission, and each matches the literal oracle."""
    errors: list[str] = []
    for finish in manifest.get("finishes", []):
        identity = finish.get("finishID", "<missing finishID>")
        missing = [key for key in REQUIRED_FINISH_KEYS if key not in finish]
        errors.extend(f"{identity} omits {key}" for key in missing)
        if missing:
            continue
        category = finish.get("category")
        if category not in ALLOWED_FINISH_CATEGORIES:
            errors.append(f"{identity} has an unapproved category {category!r}")
        tint = finish.get("baseColorTint")
        if not isinstance(tint, list) or len(tint) != 3 or not all(is_unit(channel) for channel in tint):
            errors.append(f"{identity} baseColorTint must be three channels within 0 to 1")
        for key in ("roughnessFactor", "metallicFactor"):
            if not is_unit(finish.get(key)):
                errors.append(f"{identity} {key} must be a finite value within 0 to 1")
        transmission = finish.get("transmission")
        if category == "glass":
            if not isinstance(transmission, dict):
                errors.append(f"{identity} is transmissive and must carry transmission")
            else:
                ior = transmission.get("indexOfRefraction")
                if not is_number(ior) or not IOR_RANGE[0] <= ior <= IOR_RANGE[1]:
                    errors.append(f"{identity} indexOfRefraction must be finite within 1 to 3")
                for key in ("amount", "roughness"):
                    if not is_unit(transmission.get(key)):
                        errors.append(f"{identity} transmission {key} must be a finite value within 0 to 1")
        elif transmission is not None:
            errors.append(f"{identity} is opaque and must not carry transmission")
        expected = EXPECTED_PROCEDURAL.get(identity)
        if expected is None:
            errors.append(f"{identity} has no literal procedural oracle row")
            continue
        expected_category, expected_tint, expected_roughness, expected_metallic, expected_transmission = expected
        actual_transmission = (
            None
            if not isinstance(transmission, dict)
            else (transmission.get("indexOfRefraction"), transmission.get("amount"), transmission.get("roughness"))
        )
        checks = (
            ("category", category, expected_category),
            ("baseColorTint", tint, expected_tint),
            ("roughnessFactor", finish.get("roughnessFactor"), expected_roughness),
            ("metallicFactor", finish.get("metallicFactor"), expected_metallic),
            ("transmission", actual_transmission, expected_transmission),
        )
        errors.extend(
            f"{identity} {label} differs from the literal design oracle"
            for label, actual, expected_value in checks
            if not matches_oracle(actual, expected_value)
        )
    return errors


def core_reference_errors(manifest: dict, core_sources: Path) -> list[str]:
    known = {record.get("id") for record in manifest.get("resources", [])}
    return [f"Core references unbundled resource {identity}" for identity in sorted(core_builtin_ids(core_sources) - known)]


def hdri_errors(manifest: dict, core_sources: Path) -> list[str]:
    errors: list[str] = []
    hdri_source = core_sources / HDRI_SOURCE.name
    if not hdri_source.is_file():
        return ["RoomArchitecturalLighting.swift is missing"]
    core_values = core_hdri_raw_values(hdri_source.read_text(encoding="utf-8"))
    if tuple(core_values) != EXPECTED_HDRI_KEYS:
        errors.append(f"Core RoomHDRI cases {core_values} must match the five approved keys")
    hdris = manifest.get("hdris", [])
    if tuple(entry.get("hdri") for entry in hdris) != EXPECTED_HDRI_KEYS:
        errors.append("manifest hdris must list the five approved keys in specification order")
    resources = {record.get("id"): record for record in manifest.get("resources", [])}
    digests = set()
    for entry in hdris:
        key = entry.get("hdri")
        if entry.get("resourceID") != f"builtin.hdri.{key}":
            errors.append(f"HDRI {key} must resolve builtin.hdri.{key}")
        resource = resources.get(entry.get("resourceID"))
        if resource is None or resource.get("role") != "hdri" or resource.get("file") != entry.get("file"):
            errors.append(f"HDRI {key} resource record does not match its file")
            continue
        digests.add(resource.get("sha256"))
    if len(digests) != len(hdris):
        errors.append("the five daylight HDRIs must have distinct digests")
    return errors


def environment_review_errors(manifest: dict) -> list[str]:
    """The evening HDRI must be a reviewed exterior natural-light environment, not the retired indoor night interior."""
    record = next((item for item in manifest.get("resources", []) if item.get("id") == EVENING_HDRI_ID), None)
    if record is None:
        return [f"{EVENING_HDRI_ID} is missing from the manifest"]
    errors: list[str] = []
    source = record.get("source", {})
    asset = str(source.get("assetID", ""))
    for retired in RETIRED_HDRI_ASSET_IDS:
        if retired in json.dumps(source):
            errors.append(f"{EVENING_HDRI_ID} still cites retired indoor source {retired}")
    if (
        not asset
        or not str(source.get("pageURL", "")).endswith(asset)
        or not str(source.get("downloadURL", "")).endswith(f"{asset}_2k.hdr")
    ):
        errors.append(f"{EVENING_HDRI_ID} page and download URLs must name its source asset")
    review = record.get("environmentReview")
    if not isinstance(review, dict):
        errors.append(f"{EVENING_HDRI_ID} lacks an environmentReview category record")
        return errors
    if review.get("category") != EVENING_CATEGORY:
        errors.append(f"{EVENING_HDRI_ID} must carry the {EVENING_CATEGORY} category")
    if review.get("setting") != "outdoor" or review.get("lightSource") != "natural":
        errors.append(f"{EVENING_HDRI_ID} must declare an outdoor setting lit by natural light")
    if review.get("timeOfDay") not in EVENING_TIMES_OF_DAY:
        errors.append(f"{EVENING_HDRI_ID} must declare a dusk or twilight time of day")
    tags = review.get("providerTags")
    tags = tags if isinstance(tags, list) else []
    if not {"outdoor", "natural light"} <= set(tags):
        errors.append(f"{EVENING_HDRI_ID} provider tags must include outdoor and natural light")
    if any(tag in tags for tag in EXCLUDED_EVENING_TAGS):
        errors.append(f"{EVENING_HDRI_ID} provider tags must not include indoor, artificial light, or night")
    attributes = review.get("providerAttributes")
    if (
        not isinstance(attributes, dict)
        or attributes.get("environment") != "outdoor"
        or attributes.get("light_type") != "natural"
        or attributes.get("sky_view") != "open"
    ):
        errors.append(f"{EVENING_HDRI_ID} provider attributes must be outdoor, natural light, with an open sky")
    return errors


def catalog_source_errors(paths: list[Path]) -> list[str]:
    errors: list[str] = []
    for path in paths:
        if not path.is_file():
            errors.append(f"missing app ArchViz source {path.name}")
            continue
        text = path.read_text(encoding="utf-8")
        for token in FORBIDDEN_CATALOG_TOKENS:
            if token in text:
                errors.append(f"{path.name} contains network token {token}; the library must read only bundled files")
    return errors


def dependency_doc_errors(manifest: dict, text: str) -> list[str]:
    errors: list[str] = []
    if DOCS_HEADING not in text:
        errors.append(f"Docs/dependencies.md lacks the '{DOCS_HEADING}' inventory")
        return errors
    section = text[text.index(DOCS_HEADING):]
    for finish in manifest.get("finishes", []):
        if finish.get("finishID") not in section:
            errors.append(f"Docs/dependencies.md omits finish {finish.get('finishID')}")
    asset_ids = {record.get("source", {}).get("assetID") for record in manifest.get("resources", [])}
    for asset in sorted(item for item in asset_ids if item):
        if asset not in section:
            errors.append(f"Docs/dependencies.md omits source asset {asset}")
    for retired in RETIRED_HDRI_ASSET_IDS:
        if retired in section:
            errors.append(f"Docs/dependencies.md still lists retired indoor source {retired}")
    return errors


def app_png_build_setting_errors(pbx: str) -> list[str]:
    blocks = [
        match.group(0)
        for match in BUILD_CONFIGURATION.finditer(pbx)
        if f"PRODUCT_BUNDLE_IDENTIFIER = {APP_BUNDLE_IDENTIFIER};" in match.group(0)
    ]
    if len(blocks) < 2:
        return [f"app target build configurations were not found for {APP_BUNDLE_IDENTIFIER}"]
    errors: list[str] = []
    for block in blocks:
        for key, value in APP_PNG_BUILD_SETTINGS:
            if f"\t\t\t\t{key} = {value};" not in block:
                errors.append(f"app target must set {key} = {value} so Xcode copies reviewed PNG bytes unchanged")
    return errors


def jpeg_reference_errors(text: str, where: str) -> list[str]:
    match = BUILTIN_JPEG_REFERENCE.search(text)
    return [f"{where} references a JPEG surface texture: {match.group(0)}"] if match else []


def archviz_resource_errors(
    *,
    pbx: str,
    directory: Path = ARCHVIZ_DIRECTORY,
    manifest_text: str | None = None,
    core_sources: Path = CORE_SOURCES,
    catalog_sources: list[Path] | None = None,
    dependencies_text: str | None = None,
) -> list[str]:
    manifest_path = directory / MANIFEST_NAME
    if manifest_text is None:
        if not manifest_path.is_file():
            return [f"missing ArchViz manifest {MANIFEST_NAME}"]
        manifest_text = manifest_path.read_text(encoding="utf-8")
    try:
        manifest = json.loads(manifest_text)
    except json.JSONDecodeError as error:
        return [f"ArchViz manifest is not JSON: {error}"]
    if dependencies_text is None:
        dependencies_text = DEPENDENCIES_DOC.read_text(encoding="utf-8") if DEPENDENCIES_DOC.is_file() else ""
    if catalog_sources is None:
        catalog_sources = [APP_ARCHVIZ_SOURCES / name for name in APP_SWIFT_SOURCES]
    errors: list[str] = []
    errors.extend(jpeg_reference_errors(manifest_text, "ArchViz manifest"))
    errors.extend(manifest_structure_errors(manifest))
    if not isinstance(manifest, dict) or "resources" not in manifest:
        return errors
    errors.extend(license_errors(directory))
    errors.extend(resource_file_errors(manifest, directory))
    errors.extend(inventory_errors(manifest, directory))
    errors.extend(jpeg_reference_errors(pbx, "Xcode project"))
    errors.extend(membership_errors(manifest, pbx))
    errors.extend(app_png_build_setting_errors(pbx))
    errors.extend(finish_errors(manifest))
    errors.extend(procedural_finish_errors(manifest))
    errors.extend(channel_scale_errors(manifest))
    errors.extend(calibration_errors(manifest))
    errors.extend(core_repeat_table_errors(manifest, core_sources))
    errors.extend(core_declaration_errors(core_sources))
    errors.extend(core_reference_errors(manifest, core_sources))
    errors.extend(hdri_errors(manifest, core_sources))
    errors.extend(environment_review_errors(manifest))
    errors.extend(catalog_source_errors(catalog_sources))
    errors.extend(jpeg_reference_errors(dependencies_text, "Docs/dependencies.md"))
    errors.extend(dependency_doc_errors(manifest, dependencies_text))
    texture_files = {
        record.get("file") for record in manifest.get("resources", []) if record.get("role") != "hdri"
    }
    if len(texture_files) != EXPECTED_TEXTURE_FILES:
        errors.append(f"expected {EXPECTED_TEXTURE_FILES} unique texture files, found {len(texture_files)}")
    return errors


def calibration_errors(manifest: dict) -> list[str]:
    """Checks each calibrated sheet: whole measured motifs per repeat, the motif pitch, and the grid on every channel."""
    errors: list[str] = []
    resources = {record.get("id"): record for record in manifest.get("resources", [])}
    for sheet_id, (columns, rows, motif_width, motif_height) in CALIBRATED_SHEETS.items():
        expected_grid = {
            "columns": columns,
            "rows": rows,
            "motifWidthMeters": motif_width,
            "motifHeightMeters": motif_height,
        }
        for channel_id in (sheet_id, f"{sheet_id}.normal", f"{sheet_id}.roughness"):
            channel = resources.get(channel_id)
            if channel is None:
                errors.append(f"{channel_id} is missing from the manifest")
            elif channel.get("physicalScale", {}).get("motifGrid") != expected_grid:
                errors.append(
                    f"{channel_id} must declare its measured motif grid "
                    f"({columns} x {rows} motifs of {motif_width} x {motif_height} m)"
                )
        albedo = resources.get(sheet_id)
        if albedo is None:
            continue
        scale = albedo.get("physicalScale", {})
        width = scale.get("widthMeters", -1)
        height = scale.get("heightMeters", -1)
        if abs(width - columns * motif_width) > 1e-9 or abs(height - rows * motif_height) > 1e-9:
            errors.append(f"{sheet_id} repeat {width} x {height} m is not {columns} x {rows} whole measured motifs")
        pitch_width = width / columns
        pitch_height = height / rows
        if abs(pitch_width - motif_width) > 1e-9 or abs(pitch_height - motif_height) > 1e-9:
            errors.append(
                f"{sheet_id} motif pitch {pitch_width:.4f} x {pitch_height:.4f} m is not the measured "
                f"{motif_width:.4f} x {motif_height:.4f} m pitch"
            )
    return errors


def channel_scale_errors(manifest: dict) -> list[str]:
    """Normal and roughness channels share the physical scale, basis, and motif grid of their albedo."""
    resources = {record.get("id"): record for record in manifest.get("resources", [])}
    errors: list[str] = []
    for record in manifest.get("resources", []):
        if record.get("role") != "albedo":
            continue
        for suffix in (".normal", ".roughness"):
            channel = resources.get(record.get("id", "") + suffix)
            if channel is not None and channel.get("physicalScale") != record.get("physicalScale"):
                errors.append(f"{channel['id']} physical scale, basis, or motif grid differs from its albedo")
    return errors


def core_repeat_table_errors(manifest: dict, core_sources: Path) -> list[str]:
    """The Core repeat table must equal the catalog albedo scale for every Core albedo and calibrated sheet."""
    path = core_sources / CORE_REPEAT_TABLE.name
    if not path.is_file():
        return [f"{CORE_REPEAT_TABLE.name} is missing"]
    source = path.read_text(encoding="utf-8")
    constants = {name: (float(width), float(height)) for name, width, height in REPEAT_CONSTANT.findall(source)}
    resources = {record.get("id"): record for record in manifest.get("resources", [])}
    errors: list[str] = []
    table: dict[str, tuple[float, float]] = {}
    for resource_id, name in REPEAT_TABLE_ENTRY.findall(source):
        if name not in constants:
            errors.append(f"Core repeat table entry {resource_id} names an undeclared repeat {name}")
            continue
        table[resource_id] = constants[name]
    for resource_id, (width, height) in table.items():
        record = resources.get(resource_id)
        if record is None or record.get("role") != "albedo":
            errors.append(f"Core repeat table entry {resource_id} is not a bundled albedo resource")
            continue
        scale = record.get("physicalScale", {})
        if abs(width - scale.get("widthMeters", -1)) > 1e-9 or abs(height - scale.get("heightMeters", -1)) > 1e-9:
            errors.append(f"Core repeat table {resource_id} differs from the manifest albedo scale")
    for sheet_id in CALIBRATED_SHEETS:
        if sheet_id not in table:
            errors.append(f"Core repeat table lacks calibrated sheet {sheet_id}")
    for identity in sorted(core_builtin_ids(core_sources)):
        record = resources.get(identity)
        if record is not None and record.get("role") == "albedo" and identity not in table:
            errors.append(f"Core references {identity} without a repeat in the table")
    return errors


def core_declaration_errors(core_sources: Path) -> list[str]:
    """Core declares repeats only through the table, so no production file carries its own numeric uvScale."""
    errors: list[str] = []
    for path in sorted(core_sources.rglob("*.swift")):
        if path.name == CORE_REPEAT_TABLE.name:
            continue
        if CORE_UV_LITERAL.search(path.read_text(encoding="utf-8")):
            errors.append(f"{path.name} declares a numeric uvScale literal; take its repeat from RoomArchitecturalResourceRepeat")
    for name in CORE_DECLARATION_FILES:
        path = core_sources / name
        if not path.is_file():
            errors.append(f"{name} is missing")
        elif "RoomArchitecturalResourceRepeat" not in path.read_text(encoding="utf-8"):
            errors.append(f"{name} does not declare its repeats through RoomArchitecturalResourceRepeat")
    return errors


def compiled_app_report(app: Path, directory: Path = ARCHVIZ_DIRECTORY) -> tuple[list[str], dict]:
    """Checks that a built app contains every reviewed file with the manifest bytes and digests."""
    manifest = json.loads((directory / MANIFEST_NAME).read_text(encoding="utf-8"))
    owners: dict[str, list[str]] = {}
    for record in manifest["resources"]:
        owners.setdefault(record["file"], []).append(record["id"])
    owners.setdefault(MANIFEST_NAME, []).append("manifest")
    owners.setdefault(LICENSE_NAME, []).append("license")
    errors: list[str] = []
    rows = []
    total = 0
    for name in sorted(owners):
        path = app / name
        if not path.is_file():
            errors.append(f"compiled app is missing {name}")
            continue
        data = path.read_bytes()
        digest = sha256_bytes(data)
        expected = directory / name
        if digest != sha256_bytes(expected.read_bytes()):
            errors.append(f"compiled {name} digest differs from the reviewed file")
        total += len(data)
        rows.append({"file": name, "bytes": len(data), "sha256": digest, "resourceIDs": owners[name]})
    mebibytes = total / (1024 * 1024)
    summary = {
        "compiledFiles": len(rows),
        "compiledUniqueBytes": total,
        "compiledMiB": round(mebibytes, 2),
        "approximateBudgetMiB": APPROXIMATE_BUDGET_MIB,
        "withinApproximateBudget": mebibytes <= APPROXIMATE_BUDGET_MIB,
        "hardThreshold": False,
        "files": rows,
    }
    return errors, summary


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--compiled-app", type=Path, help="Inspect a built .app bundle instead of the source tree.")
    parser.add_argument("--report", type=Path, help="Write the compiled-app inventory as JSON.")
    arguments = parser.parse_args(argv)
    if arguments.compiled_app is not None:
        errors, summary = compiled_app_report(arguments.compiled_app)
        if arguments.report is not None:
            arguments.report.write_text(json.dumps(summary, indent=1) + "\n", encoding="utf-8")
        print(f"compiled ArchViz files: {summary['compiledFiles']}; unique bytes: {summary['compiledUniqueBytes']} ({summary['compiledMiB']} MiB; approximate target {APPROXIMATE_BUDGET_MIB} MiB, not a threshold)")
    else:
        errors = archviz_resource_errors(pbx=PROJECT.read_text(encoding="utf-8"))
    if errors:
        print("ArchViz resource library failed")
        for error in errors:
            print(f"- {error}")
        return 1
    print("ArchViz resource library passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
