# RoomScanStudio Pharmacy ArchViz Studio — Execution Plan & Mission Playbook

Date: 2026-11-12
Specification: [2026-11-12-pharmacy-archviz-studio-design.md](../specs/2026-11-12-pharmacy-archviz-studio-design.md)
Status: ready for Factory Mission Mode (`/missions`) execution (plan only; not execution or release evidence)

---

## 1. Mission Architecture & Repository Guardrails (Read Before Running)

Every worker and validator in Factory Mission Mode must honor the existing repository verification gates documented in `AGENTS.md`, `Docs/AGENTS.md`, and `Scripts/AGENTS.md`:

1. **Xcode Explicit PBX Membership:** Adding a `.swift`, `.metal`, `.cpp`, `.h`, or resource file to disk does **not** add it to `RoomScanStudio.xcodeproj`. Every new app/test/resource file must be added to `RoomScanStudio.xcodeproj/project.pbxproj` target membership and verified via `python3 -B Scripts/verify_xcode_scaffold.py`.
2. **Pinned Dependency Gate (`Scripts/verify_xcode_scaffold.py` & `Docs/dependencies.md`):**
   - `RoomScanCore` (`Package.swift`) must keep **zero** external package dependencies and zero Apple UI/capture/cloud imports so `swift test` runs fast and deterministically on macOS.
   - When adding `Hi-Rez/Satin` or vendored/SPM `jpcy/xatlas` to `RoomScanStudio.xcodeproj`, update `Package.resolved`, `Docs/dependencies.md`, **and** `EXPECTED_RESOLVED_PINS` (plus doc assertions) in `Scripts/verify_xcode_scaffold.py` alongside `Scripts/test_*.py` in the exact same feature commit.
3. **Always Pass `-B` to Python:** `verify_xcode_scaffold.py` fails closed if `__pycache__`, `.pyc`, or `.pyo` files exist anywhere in the tree. Always run `python3 -B ...`.
4. **Preserve Guest Network Isolation:** `Scripts/verify_xcode_scaffold.py` enforces that `URLSession` and network APIs never appear outside `RoomScanStudio/Professional/ProfessionalTransportBoundary.swift`. All rendering, PBR materials, HDRIs, fixtures, and exports must stay 100% local/offline.
5. **Headless Render Verification Harness:** Because Simulator cannot capture real LiDAR, Milestone 3 introduces a deterministic headless Metal offscreen test (`RoomArchVizOffscreenRenderTests`) that renders a populated pharmacy fixture scene to a PNG attachment and asserts non-empty luminance, valid normal/PBR shading variance, vertical 2-point perspective alignment, and zero shader/validation errors.

---

## 2. Milestones & Feature Breakdown

### Milestone 1: Parametric BIM Shell, Pharmacy Catalog & ADA Clearance Core (`RoomScanCore`)
**Goal:** Give `RoomScanCore` full architectural CAD/BIM, PBR material, photometric light, commercial pharmacy fixture, and ADA clearance modeling without adding external dependencies to `Package.swift`.

- **Feature 1.1 — Architectural Units & Parametric Wall/Opening/Ceiling Graph:**
  - Implement `RoomUnitFormatter` (`ft'-in"` fractional/decimal + `m`/`cm`), `RoomArchitecturalScene` (`schemaVersion: "roomscan-arch-scene-v1"`), `RoomArchitecturalWall` (thickness, height, mitered/butt corner joins, cove base), `RoomWallOpening` (single/double doors, storefront mullions, Rx pass-through windows, drive-thru windows), `RoomSlabRegion` (full `polygonCorners` support), and `RoomCeilingSystem` (`2'x4'` / `2'x2'` ACT grid, flat drywall, soffits/bulkheads).
  - Fix `RoomFloorPlanProjection.swift` to project true polygon floor/ceiling contours, wall thickness, door swing arcs, and storefront glazing rather than bounding-box rectangles.
- **Feature 1.2 — Structural & Architectural Revision Authoring + Blueprint Underlay Model:**
  - Extend `RoomRevisionEditor` and `LocalRoomProjectStore` to create projects from **dimensions or calibrated PDF/image floor-plan underlays** (no initial LiDAR scan required) and to author/split/move/delete parametric walls, openings, ceilings, and soffits while preserving immutable revision CAS lineage.
- **Feature 1.3 — Commercial Pharmacy Fixture Catalog, PBR Material & Lighting Schemas:**
  - Define `RoomPlacedFixture`, `RoomPharmacyFixtureCatalog` (all 14 retail + Rx dispensary + clinical + signage categories from Spec Section 4 with parametric width/depth/height/ADA-section rules), `RoomPBRMaterial` (physical meter UV scale, albedo/normal/roughness/metallic/transmission/emissive), and `RoomLightingRig` (auto-grid `4000K`/`3500K` LED troffers, under-shelf LED strips, HDRI daylight settings, 2-point architectural camera presets).
- **Feature 1.4 — Multi-Room Property Registration & Live ADA / Workflow Clearance Engine:**
  - Implement `RoomPropertySpatialGraphV1` (shared-coordinate multi-room doorway/wall snapping + `ARWorldMap` transform carrier) and `RoomClearanceValidator` (`36"` minimum ADA route, `42"`–`48"` retail/Rx workflow lanes, `60"` wheelchair turning circle checks, door/safe/fridge swing-arc collision checks).
- **Milestone 1 Gate:** `swift test`, `python3 -B Scripts/verify_xcode_scaffold.py`, and `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`.

---

### Milestone 2: Procedural 3D BIM Geometry & Modular Pharmacy Fixture Mesh Generator (`RoomScanCore` + `RoomScanStudio`)
**Goal:** Convert any `RoomArchitecturalScene` into watertight, UV-mapped, multi-material 3D meshes with crisp architectural corners, boolean wall cutouts, ceiling grids, and detailed 3D pharmacy fixtures.

- **Feature 2.1 — Watertight Parametric Wall CSG, Cove Base, Floor & 2x4 Ceiling Grid Extruder:**
  - Build `RoomBIMMeshGenerator` producing clean normals, tangents, physical-meter world UVs (UV0), and sharp 90-degree corners with boolean cutouts for doors, storefront mullion frames, and Rx pass-through windows, plus extruded T-bar `2'x4'` acoustic ceiling grids and perimeter soffits.
- **Feature 2.2 — Procedural High-Detail 3D Pharmacy Fixture & Signage Mesh Builder:**
  - Build deterministic multi-submesh 3D generators for double-sided OTC gondolas (base deck, upright posts, angled shelves, price rails, optional stocked product proxies), endcaps, perimeter wall bays, POS islands, modular Rx counters (with stepped `42"` transaction top + `34"` ADA lowered section), frosted-glass HIPAA consultation booths, Will-Call racks, stepped drug bays, compounding hoods, stainless sinks, glass-door vaccine refrigerators, narcotics safes, waiting chairs, and extruded 3D bulkhead signage.
- **Feature 2.3 — Bundled CC0 Commercial PBR Material & Daylight HDRI Pack:**
  - Add curated, license-verified CC0 commercial textures (LVP oak/walnut, porcelain tile, terrazzo, clinical epoxy, painted drywall, acoustic ceiling tile, white/maple HPL millwork, quartz, brushed stainless, frosted/clear glass) and daylight HDRIs into `RoomScanStudio/Resources/`, documented in `Docs/dependencies.md`.
- **Milestone 2 Gate:** Core + App unit tests verifying watertight index bounds, UV finite values, physical dimension accuracy (`34"` ADA counter height, `2'x4'` grid pitch), and unsigned iOS build.

---

### Milestone 3: Satin + Metal Real-Time PBR Engine, `xatlas` Baking & On-Device Ray-Traced Render Studio (`RoomScanStudio`)
**Goal:** Deliver architect-grade lighting, materials, reflections, 120fps rendering, and hardware-ray-traced 4K photos, 360s, and MP4 tours on iPhone 17 Pro.

- **Feature 3.1 — Pin `Hi-Rez/Satin` + `jpcy/xatlas` & Build Unified PBR Viewport:**
  - Pin `Hi-Rez/Satin` (MIT) and `jpcy/xatlas` (MIT) cleanly in `RoomScanStudio.xcodeproj`, update `Docs/dependencies.md` and `Scripts/verify_xcode_scaffold.py`, and implement `RoomArchVizRenderer` supporting Disney Physical PBR materials (including clear/frosted glass transmission and emissive LED lenses), HDRI IBL, directional sunlight + area troffer lights, soft shadows, AgX/ACES filmic tone mapping, 2-point vertical perspective camera correction, and optional semi-transparent LiDAR colored-mesh ghost underlay.
- **Feature 3.2 — On-Device `xatlas` Lightmap UV Packing & GPU AO / Bounce Baker:**
  - Integrate `xatlas` UV1 chart packing on architectural shells and static millwork, paired with a Metal ray-tracing / compute lightmap baker (executed foreground or via `BGContinuedProcessingTask`) so 60–120fps walkthroughs display realistic indirect bounce light and crisp corner/counter contact shadows.
- **Feature 3.3 — On-Device Metal Path-Traced "Hero Render" Studio (4K Stills, 360° Panoramas & MP4 Video):**
  - Build `RoomPathTracingEngine` using Metal `MTLAccelerationStructure` hardware ray tracing (with BVH compute fallback on Simulator) + progressive multi-sample accumulation + denoising (MetalFX denoiser where supported + edge-preserving À-Trous bilateral fallback), outputting `3840x2160` 4K stills, `4096x2048` 360° equirectangular panoramas, and smooth keyframed `AVAssetWriter` H.264/HEVC `.mp4` camera flythroughs.
- **Milestone 3 Gate:** `RoomArchVizOffscreenRenderTests` rendering synthetic pharmacy test scenes on Simulator GPU, verifying non-black shaded PBR output, shadow/emissive contrast, 2-point verticality, 4K still generation, and valid `.mp4` track output.

---

### Milestone 4: Touch 2D/3D Pharmacy Design Studio & Eye-Level Collision Walkthrough (`RoomScanStudio`)
**Goal:** Replace the developer text-field editor with an intuitive, touch-first 2D/3D studio tailored to designing and walking through a pharmacy on iPhone 17 Pro.

- **Feature 4.1 — "New Pharmacy / Commercial Space" Entry Flow & Blueprint Trace Calibrator:**
  - Add project creation options from `HomeView`: **Scan Space with LiDAR**, **Trace PDF/Image Lease Plan** (with 2-point reference wall length calibration), or **Start from Room Template / Dimensions** (e.g., `1,800 sq ft Community Pharmacy`, `3,500 sq ft Retail + Drive-Thru Shell`).
- **Feature 4.2 — Interactive 2D CAD Floor Plan & Split 3D Gizmo Studio:**
  - Replace `RoomEditorView.swift` raw radian/meter `TextField` forms with an interactive 2D/3D canvas: finger-draw and drag walls, stamp doors/storefronts/Rx pass-throughs, browse the categorized **Pharmacy Fixture Catalog**, drag/rotate items in 2D or 3D (via `Satin` BVH raycasting handles with magnetic wall & gondola-run snapping), apply one-tap **Commercial Style & Lighting Presets**, and toggle the live **ADA & Workflow Clearance** overlay.
- **Feature 4.3 — 60–120 fps Eye-Level Collision Walkthrough & Pharmacist Sightline Mode:**
  - Upgrade walk mode with capsule-vs-wall/fixture collision (`isNoClip = false` default, optional ghost toggle), configurable human eye height (`5'0"`–`6'2"`), multi-room doorway traversal, one-tap **Pharmacist Behind-the-Bench Sightline**, overhead Dollhouse mini-map jump, and interactive 3D point-to-point laser tape measure.
- **Milestone 4 Gate:** Full iPhone + iPad Simulator XCUITest coverage of blueprint creation, touch fixture placement, material/lighting preset switching, ADA clearance badge display, eye-level walkthrough navigation, Dynamic Type (`accessibility3`), and WCAG contrast checks.

---

### Milestone 5: Composed Cross-Device Exports (`USDZ`, `GLB`, Scaled Architectural `PDF`)
**Goal:** Make sharing to any iPhone, iPad, Mac, Windows PC, contractor, landlord, or partner effortless and faithful to every user edit.

- **Feature 5.1 — Composed Textured `.usdz` & Binary `.glb` Scene Exporters:**
  - Build `RoomComposedUSDZExporter` (`ModelIO` / USD preview surface materials + baked/PBR textures + full edited walls/ceilings/pharmacy fixtures) and `RoomComposedGLBExporter` (strict binary glTF 2.0 `0x46546C67` writer in `RoomScanCore` with PBR metallic-roughness materials, embedded PNG/JPEG textures, and `KHR_lights_punctual`), replacing the `.skipped` (`noVerifiedConverter`) stubs in `RoomHeadExportBuilder`.
- **Feature 5.2 — Scaled Multi-Page Architectural Presentation PDF & Prominent Share Studio:**
  - Build `RoomArchitecturalPacketPDFBuilder` generating a clean vector presentation packet: Cover + Project Summary, Scaled Dimensioned 2D Architectural Floor Plan (with wall dimensions, door swings, and fixture tags), ADA & Workflow Clearance Diagram, Itemized Pharmacy Fixture & Finish Schedule (counts + dimensions), and embedded 4K Hero Renders.
  - Promote **Share & Export** to a top-level studio action (AirDrop USDZ, Export GLB, Share 4K Renders / MP4 Tour, Export Architectural PDF Packet).
- **Milestone 5 Gate:** Automated round-trip structural validation of exported `.usdz`, binary `.glb` chunk/JSON/accessor invariants, multi-page `.pdf` page/text/vector checks, and full native validation (`roomscan-native-validation` skill).

---

### Milestone 6: Interactive 3D Web Walkthrough Portal (`HostedService` + `HostedService/web`)
**Goal:** Upgrade optional shareable web links from a 128 KB 2D wireframe into an interactive 3D textured walkthrough on any Windows PC, Mac, iPad, or phone while preserving all `HostedService` security invariants.

- **Feature 6.1 — Versioned `scene_glb` / `scene_usdz` Publication Contracts & Validators:**
  - Add `scene_glb` (`model/gltf-binary`, up to `128 MiB`) and `scene_usdz` (`model/vnd.usdz+zip`, up to `128 MiB`) plus multi-room `roomToPropertyTransform` support in `RoomPublishedSnapshotContracts.swift`, PostgreSQL migration `0010_archviz_3d_portal.up.sql` (with regenerated `migration-manifest.json`), and `HostedService/service/src/publication/archive-validator.ts` (strict binary glTF header/chunk validator forbidding external URIs; relaxed safe `sRGB`/`iCCP`/`gAMA`/`pHYs` PNG metadata handling via strip/re-verify).
- **Feature 6.2 — Three.js WebGL2/WebGPU Walkthrough + Path Tracer + AR Quick Look in `HostedService/web`:**
  - Update `portal-document.ts` and `dom.ts` to serve hash-verified self-hosted `portal-3d.js` (`worker-src 'self' blob:`, zero external network origins) powering a Three.js PBR + lightmapped 3D viewer with Orbit, Dollhouse, and First-Person WASD/Touch Walkthrough modes, point-to-point browser measurement, optional `three-gpu-pathtracer` progressive photo mode, and `<a rel="ar">` Apple Quick Look on iOS/visionOS, plus matching 3D preview inside `/p?workspace=1` (`professional/application.ts`).
- **Milestone 6 Gate:** Full hosted verification lane (`npm --prefix HostedService test`, `typecheck`, `build`; `HostedService/db test`; `HostedService/infra run verify`; `HostedService/web test`, `build`, `test:e2e` Playwright 3D walkthrough tests; `Tools/Quality run lint`; `python3 -B Scripts/verify_agent_guides.py`).

---

## 3. Factory Mission Mode Setup & Copy-Paste Launch Guide

### Step 1: Configure `~/.factory/settings.json`

Add or merge this `missionModelSettings` block into `~/.factory/settings.json`:

```json
{
  "missionModelSettings": {
    "orchestratorModel": "kimi-k3.1-pro",
    "orchestratorReasoningEffort": "high",
    "workerModel": "claude-haiku-5-5",
    "workerReasoningEffort": "high",
    "validationWorkerModel": "gpt-6.1-sol",
    "validationWorkerReasoningEffort": "high"
  }
}
```

> **Note on Milestone 3 (Metal Shaders & `xatlas` C++ Interop):** `claude-haiku-5-5` (`0.04x` multiplier) is the best cost/speed worker across Milestones 1, 2, 4, 5, and 6. If a worker hits retry loops on custom Metal ray-tracing shaders in Milestone 3, temporarily switch `"workerModel"` to `"gpt-6.1-sol"` or `"claude-sonnet-5-5"` for Milestone 3, then switch back to `"claude-haiku-5-5"` for Milestones 4–6.

---

### Step 2: Recommended Mission Execution Strategy

You can run all 6 milestones in a single Mission, **or** split them into **two clean Missions** (recommended so your iPhone 17 Pro native app is ready to use on your pharmacy project as fast as possible before touching the optional cloud/web stack):

- **Mission 1 (Native iOS & Core — Milestones 1 through 5):** Delivers the complete standalone iPhone 17 Pro / iPad Pharmacy 3D Design Studio, 120fps Collision Walkthrough, On-Device Metal Ray-Traced 4K Render & MP4 Studio, and Composed USDZ / GLB / Scaled Architectural PDF Exports.
- **Mission 2 (Cloud & Web 3D Portal — Milestone 6):** Upgrades `HostedService` and `HostedService/web` for browser-based 3D walkthrough share links.

---

### Step 3: Copy-Paste Prompt to Start Mission 1 (Native iPhone 17 Pro Studio — Milestones 1–5)

Open a **fresh** Factory session in `/Users/philipnora/room-scanner/room-scanner`, run `/missions`, and paste:

```text
Execute Milestones 1 through 5 of the approved Pharmacy ArchViz Studio specification and mission plan:
- Spec: Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md
- Plan: Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md

Scope for this Mission:
1. Milestone 1: Parametric BIM shell (walls with thickness/miters, doors, storefront glass, Rx pass-through windows, polygon floors, 2'x4' ACT ceiling grids & soffits), imperial/metric units, scan-optional blueprint trace model, 14-category modular Pharmacy Fixture Catalog, PBR material & lighting schemas, multi-room spatial graph, and live ADA / pharmacy workflow clearance validator in RoomScanCore (zero external dependencies in Package.swift).
2. Milestone 2: Watertight 3D BIM CSG mesh extruder, detailed procedural 3D pharmacy fixture & signage mesh generators, and bundled CC0 commercial PBR textures & daylight HDRIs.
3. Milestone 3: Pin Hi-Rez/Satin (MIT) and jpcy/xatlas (MIT) in RoomScanStudio.xcodeproj (updating Docs/dependencies.md and Scripts/verify_xcode_scaffold.py EXPECTED_RESOLVED_PINS + tests), build the unified 60-120fps PBR + IBL + shadow + xatlas lightmap viewport (with optional LiDAR ghost underlay), and build the on-device Metal hardware-ray-traced progressive path tracer + denoiser for 4K stills, 360 panoramas, and AVAssetWriter MP4 walkthrough videos, verified by headless offscreen Metal render XCTests.
4. Milestone 4: Replace the raw text-field editor with the touch-first 2D/3D Pharmacy Design Studio (Scan Space OR Trace Lease PDF/Image with 1-wall calibration, touch wall drawing, 3D Satin BVH drag/rotate gizmos, snap-in Pharmacy Fixture browser, commercial material & lighting presets, live ADA clearance rings, and eye-level collision walkthrough with Pharmacist Sightline preset and 3D laser tape measure).
5. Milestone 5: Implement composed, textured USDZ and binary GLB scene exporters plus a multi-page scaled vector Architectural Presentation PDF (floor plan, ADA diagram, fixture schedule, 4K renders) and top-level Share & Export UI.

Mandatory Repository Invariants:
- Read AGENTS.md, Docs/AGENTS.md, and Scripts/AGENTS.md first.
- Preserve local-first authoritative packages, append-only CAS revisions, and strict zero-network guest launch isolation (ProfessionalTransportBoundary.swift).
- Add every new app/test/resource file to RoomScanStudio.xcodeproj/project.pbxproj target build phases.
- Always invoke Python with -B (python3 -B Scripts/verify_xcode_scaffold.py, python3 -B Scripts/verify_agent_guides.py, python3 -B -m unittest discover -s Scripts -p 'test_*.py').
- Verify every milestone with swift test, verify_xcode_scaffold.py, unsigned iOS build, and dynamically selected iPhone + iPad Simulator XCTest/XCUITest runs. Do not modify HostedService/ in this Mission (reserved for Milestone 6).
```

---

### Step 4: Copy-Paste Prompt for Optional Follow-Up Mission 2 (3D Web Walkthrough — Milestone 6)

Whenever you want shareable browser walkthrough links via `HostedService`, start a fresh `/missions` session and paste:

```text
Execute Milestone 6 of the approved Pharmacy ArchViz Studio specification and mission plan:
- Spec: Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md
- Plan: Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md

Scope for this Mission:
1. Add versioned scene_glb (model/gltf-binary) and scene_usdz (model/vnd.usdz+zip) publication assets plus multi-room roomToPropertyTransform support across RoomPublishedSnapshotContracts.swift, PostgreSQL migration 0010 (regenerating HostedService/infra/assets/migration-manifest.json), and HostedService/service/src/publication/archive-validator.ts with strict binary glTF validation and safe PNG color-chunk sanitization.
2. Upgrade HostedService/web (both client portal /p and professional workspace /p?workspace=1) with self-hosted, CSP-hash-verified Three.js WebGL2/WebGPU PBR rendering, Orbit + Dollhouse + First-Person walkthrough navigation, browser point-to-point measurement, optional three-gpu-pathtracer progressive rendering, and iOS/visionOS AR Quick Look (<a rel="ar">).
3. Pass all native and hosted verification gates (swift test, HostedService test/typecheck/build, HostedService/db test, HostedService/infra run verify, HostedService/web test/build/test:e2e, Tools/Quality run lint, verify_xcode_scaffold.py, and verify_agent_guides.py).
```
