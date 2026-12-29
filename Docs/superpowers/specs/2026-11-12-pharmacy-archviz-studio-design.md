# RoomScanStudio Commercial & Pharmacy ArchViz Studio Design

Date: 2026-11-12
Status: approved implementation baseline (design specification; not execution or release evidence)

## 1. Authority, Scope, and Non-Destructive Evolution

This specification defines the architecture and user experience required to evolve RoomScanStudio from a residential LiDAR room-measurement and 2D external-AI concept handoff app into a **self-contained, architect-grade 3D commercial interior design, photorealistic rendering, interactive walkthrough, and cross-device export studio** optimized for **iPhone 17 Pro** (and compatible LiDAR iPhone Pro / iPad Pro hardware).

The primary reference workflow is **planning, designing, lighting, compliance-checking, rendering, and sharing a commercial retail and dispensary pharmacy** inside either a LiDAR-scanned existing shell or an unbuilt lease floor plan, without requiring external architectural visualization firms or paid cloud inference.

If this specification expands scope beyond historical restrictions in `ROOMSCANSTUDIO_MASTER_BUILD_PLAN.md` or `Docs/superpowers/specs/2026-08-12-ai-redesign-platform-design.md` (specifically regarding parametric structural authoring, 3D fixture catalogs, PBR materials, architectural lighting, composed USDZ/GLB exports, multi-room spatial registration, and WebGL/WebGPU 3D portal walkthroughs), this specification controls for the ArchViz Studio track.

### Preserved Non-Negotiable Repository Invariants

1. **Local-First Authoritative Packages:** Local room and property packages remain the source of truth; SwiftData and 3D render scenes remain disposable, rebuildable projections.
2. **Immutable Append-Only Revision Lineage:** Every structural, fixture, material, or lighting edit commits a new immutable revision via expected-head compare-and-swap (CAS) and staged manifest-last promotion in `LocalRoomProjectStore`. Prior scan evidence (`evidence/native/RoomScan.usdz`, raw capture bundles) is never overwritten in place.
3. **Zero Guest Network or Auth Initialization:** Launching the app, scanning, tracing a blueprint, designing a pharmacy, walking through in 3D, ray-tracing 4K renders on-device, and exporting `.usdz`, `.glb`, `.mp4`, or `.pdf` via the iOS Share Sheet require **zero** account, **zero** network calls, and **zero** hosted SDK initialization (`ProfessionalTransportBoundary.swift` isolation remains intact).
4. **Honest Measurement & Regulatory Disclaimers:** Dimensioned plans, fixture schedules, and ADA / pharmacy clearance overlays assist space planning and contractor coordination; outputs retain explicit disclaimers that final construction documents, structural engineering, MEP, life-safety, and State Board of Pharmacy approvals require licensed sign-off where mandated by jurisdiction.

---

## 2. Target Hardware & Rendering Baseline (iPhone 17 Pro)

The visual and interactive architecture targets the **iPhone 17 Pro** hardware envelope while degrading gracefully on older iOS 18+ devices and Simulator test targets:

- **SoC & Memory:** Apple A19 Pro (6-core GPU with hardware-accelerated ray tracing, Neural Accelerators, **12 GB unified LPDDR5X RAM**, vapor-chamber thermal sustain).
- **Graphics & Compute Stack:** Metal (iOS 18 baseline with runtime feature detection for hardware ray tracing `device.supportsRaytracing`, `MTLAccelerationStructure`, MetalFX spatial/temporal upscaling, and iOS 26 Metal 4 / MetalFX ray-tracing denoising where available; software BVH compute fallback on Simulator / non-RT devices).
- **Display & Background Execution:** 120Hz ProMotion HDR display; `BGContinuedProcessingTask` (already wired in `RoomScanStudio/Infrastructure/Rendering/RoomMeshBackgroundProcessing.swift`) for multi-second 4K path-traced renders, lightmap bakes, and MP4 video exports.

To deliver architect-grade visuals without sacrificing touch responsiveness, the studio provides **two complementary local rendering modes** over the exact same scene graph:

1. **Mode A — 60 to 120 fps Real-Time PBR Walkthrough & Design Viewport:**
   - Crisp parametric BIM shell + high-detail modular 3D fixtures + 2K/4K compressed PBR materials + HDRI Image-Based Lighting (IBL) + area/troffer lighting + soft shadows + screen-space or baked `xatlas` ray-traced ambient occlusion/global illumination + AgX/ACES filmic tone mapping.
2. **Mode B — On-Device GPU Path-Traced "Hero Render" Studio:**
   - Progressive Monte Carlo path tracer using Metal ray-tracing acceleration structures (`MTLAccelerationStructure`, 64 to 512 samples per pixel) + denoiser + 2-point vertical perspective correction, outputting photorealistic **4K PNG/JPEG stills** (target 5 to 15 seconds on iPhone 17 Pro), **360-degree equirectangular panoramas**, and **1080p/4K 60fps MP4 cinematic flythroughs** via `AVAssetWriter`.

---

## 3. Unified Parametric BIM + PBR Scene Graph (`RoomScanCore`)

Today, `RoomScanStudio` suffers from a three-way split between translucent semantic boxes (`RoomViewerRealityView`), unlit coarse LiDAR meshes (`RoomMeshViewer`), and unedited `RoomScan.usdz` exports. All design, walkthrough, rendering, and export pipelines will instead read from one **Unified Architectural Scene Graph** stored deterministically in `RoomScanCore`.

### 3.1 Display Units & Precision
- Internal storage remains canonical **meters** (`Double`, right-handed Y-up coordinate space).
- `RoomUnitFormatter` supports instant user switching between **US Imperial Architectural (`ft'-in"`, fractional `1/4"` or decimal inches)** and **Metric (`m` / `cm`)** across every dimension label, floor plan, fixture picker, clearance badge, and PDF schedule.

### 3.2 Parametric Architectural Shell (BIM Layer)
Raw `ARMeshAnchor` triangles are never used as final finished wall or counter surfaces; instead, LiDAR/RoomPlan scans (or traced blueprints) initialize a clean parametric shell:

- **Wall Graph (`RoomArchitecturalWall`):**
  - Start/end 2D floor nodes (`RoomWallNode`), height, thickness (default `0.121m` / `4.75"` interior partition; `0.152m`–`0.203m` / `6"`–`8"` exterior shell), base elevation, automatic corner mitering/butt-joins, optional vinyl/wood cove base (`4"` / `0.102m`), and independent left/right face material assignments.
  - Full authoring support in `RoomRevisionEditor`: **add wall, split wall, drag wall/corner, change thickness/height, demolish/hide scanned wall**.
- **Hosted Wall Openings & Glazing (`RoomWallOpening`):**
  - Parametric CSG boolean cutouts hosted on parent walls that move automatically when the wall moves:
    - Single and double swing doors (with configurable swing side, 90-degree arc symbol in 2D, hollow-metal/wood/glass frame in 3D).
    - Aluminum commercial storefront glazing systems with configurable mullion grid spacing and transom height.
    - Pharmacy **Rx Drop-Off / Pick-Up / Counseling Pass-Through Windows** and **Drive-Thru Service Windows** (with sill height, header height, counter ledge, and clear/frosted/security glazing).
    - Cased/open portals connecting adjacent rooms.
- **Floors, Ceilings & Soffits (`RoomSlabRegion`, `RoomCeilingSystem`):**
  - Closed 2D polygon regions honoring `polygonCorners` (supporting L-shaped, angled, and multi-bay commercial floorplates rather than collapsing to bounding boxes).
  - **Ceiling Systems:** Flat drywall ceiling, exposed painted commercial plenum, or **2'x4' (`0.61m x 1.22m`) / 2'x2' Suspended Acoustic Ceiling Tile (ACT) T-bar grid**, plus lowered perimeter **soffits / bulkheads** (used above Rx counters and signage zones).
- **Columns & Core Obstructions (`RoomStructuralColumn`):**
  - Rectangular or round structural columns and wet-wall/plumbing chases preserved from LiDAR scans so gondola runs and dispensary benches avoid real building obstructions.
- **Optional LiDAR Ghost Underlay:**
  - Users can toggle the captured colored LiDAR mesh (`scene-mesh-photoreal-v3`) on or off at adjustable opacity (`15%–100%`) inside the 3D studio to verify existing outlets, sprinkler heads, columns, or storefront conditions, while hiding it for final architectural renders.

### 3.3 Multi-Room Property Registration & Blueprint-First Authoring
- **Blueprint / No-Scan Creation Flow:** Users can create a project without LiDAR scanning by either entering room dimensions, drawing walls freehand on a snapped grid, or importing a **PDF / PNG / JPEG landlord lease plan**, tapping two points on a known wall, entering its real length (e.g., `42' 6"`), and tracing walls and doors directly over the scaled underlay.
- **Shared-Coordinate Multi-Room Properties:** `RoomPropertySpatialGraphV1` upgrades `RoomPropertyContainerV1` with optional per-room `roomToPropertyTransform` (`RoomTransform4x4`) aligned either via continuous `ARWorldMap` relocalization or interactive 2D doorway/wall snapping, enabling continuous first-person walkthroughs across the Retail Floor, Consultation Room, Rx Dispensary, Compounding Lab, Narcotics Storage, Breakroom, and Restroom.

---

## 4. Commercial & Pharmacy Fixture Catalog Specification

`RoomPlacedFixture` replaces generic untextured `Manual cabinet` boxes with asset-backed, parametrically resizable commercial and pharmacy 3D assemblies:

### 4.1 Front-of-Store Retail & Waiting Area Fixtures
1. **Double-Sided OTC Gondola Shelving (`pharmacy.gondola.double`):** Modular `36"` or `48"` bay widths, `36"`–`48"` base depths, `54"`, `60"`, or `72"` heights (sightline-safe heights), pegboard/slatwall backer, base deck + 4 adjustable angled/flat upper shelves with price-channel rails and optional subtle stocked-product proxy blocks.
2. **Gondola Endcap Unit (`pharmacy.gondola.endcap`):** `36"` or `48"` promotional endcap snapping cleanly to gondola run ends.
3. **Single-Sided Perimeter Wall Shelving (`pharmacy.shelving.wall`):** `72"`–`84"` tall perimeter OTC/vitamin shelving bays with top canopy header.
4. **Retail POS / Checkout Island (`pharmacy.counter.pos`):** Register stand, bag well, impulse front rack, and payment terminal mount.
5. **Patient Waiting Area Seating & Brochure/Wellness Kiosk (`pharmacy.waiting.seating`, `pharmacy.kiosk.bp`):** Wipeable commercial tandem chairs (with arm clearances), blood-pressure/immunization check-in kiosk, and beverage/vaccine waiting cooler.

### 4.2 Dispensary (Rx Core), Clinical & Back-of-House Fixtures
1. **Modular Rx Drop-Off / Pick-Up Counter (`pharmacy.rx.counter`):**
   - Straight or L-shaped customer-facing millwork with transaction top (`42"` standing height) **plus mandatory parametric `34"` max height x `36"` min width ADA accessible counter section** with knee/approach clearance, privacy dividers, and under-counter vial/bag storage.
2. **HIPAA Private Consultation Booth / Partition (`pharmacy.rx.consultation`):**
   - Acoustic half-enclosed consultation desk with frosted tempered glass privacy screen, seating for two, or full-height consultation room door/glazing preset.
3. **Will-Call Ready-Prescription Bin / Hanging Rack System (`pharmacy.rx.willcall`):**
   - Numbered cubby/hanging-bag retrieval bays positioned behind the pick-up register.
4. **Pharmacist Verification & Dispensing Island (`pharmacy.rx.workstation`):**
   - `36"` ergonomic bench height, dual-monitor verification arms, counting tray zone, label/laser printer shelf, and trash/sharps pullout.
5. **High-Density Drug Bays / Stepped Fast-Mover Shelving (`pharmacy.rx.drugbay`):**
   - `84"` tall x `16"`–`18"` deep pharmacy bay shelving with angled bottle dividers.
6. **Non-Sterile Compounding Station & Stainless Sink Bench (`pharmacy.rx.compounding`, `pharmacy.rx.sink`):**
   - Powder containment hood enclosure, chemical-resistant countertop, gooseneck faucet, eye-wash indicator, and stainless-steel double-bowl sink millwork.
7. **Medical-Grade Cold Storage (`pharmacy.rx.refrigerator`, `pharmacy.rx.freezer`):**
   - Glass-door upright vaccine/insulin pharmacy refrigerator (with interior LED glow and digital temp header) and under-counter medical refrigerator/freezer units.
8. **DEA Schedule II Narcotics Safe (`pharmacy.rx.safe`):**
   - Heavy steel single- or double-door floor/under-counter controlled-substances safe with clearance swing arc.
9. **Commercial Architectural Signage (`pharmacy.signage.bulkhead`):**
   - Extruded 3D backlit channel letters / bulkhead plaques (`PHARMACY`, `PRESCRIPTION DROP-OFF`, `PICK-UP`, `CONSULTATION`, `IMMUNIZATIONS`, `RESTROOM`, `EXIT`).

### 4.3 Live ADA & Pharmacy Workflow Clearance Engine (`RoomClearanceValidator`)
- Computes real-time 2D polygon minkowski/distance clearances on the floor plan and projects subtle toggleable rings in 3D:
  - **Public Retail Aisles & Accessible Routes:** Minimum `36"` (`0.914m`) continuous clear width; warning below `42"` (`1.067m`); green optimal at `48"+` (`1.219m`).
  - **Wheelchair Turning Spaces:** Draggable and auto-verified `60"` (`1.524m`) clear diameter circles in front of the ADA Rx counter section, inside the HIPAA consultation room, and inside restrooms.
  - **Rx Dispensary Workflow Lanes:** Minimum `42"`–`48"` clear pass-behind distance between pharmacist verification benches and drug bays / Will-Call racks, plus door/safe/refrigerator swing-arc collision warnings.

---

## 5. PBR Materials, Photometric Lighting & Camera Composition

### 5.1 PBR Material System (`RoomPBRMaterial`)
Every structural surface face and fixture slot references a deterministic material record supporting:
- Base color (`sRGB` tint + optional 2K/4K tileable Albedo map with real-world meter UV scale so floor planks and ceiling tiles always render at exact physical size),
- Normal map + strength,
- Roughness & Metallic factors/maps,
- Opacity / Index-of-Refraction transmission + roughness (for clear storefront glass, vaccine fridge doors, and frosted HIPAA consultation partitions),
- Emissive color + intensity (in nits/lumens for LED troffer lenses, under-shelf strips, and backlit signage).

Bundled **CC0 Public-Domain Commercial Library** (sourced from Poly Haven / ambientCG, compressed to ASTC / KTX2 / PNG for crisp quality within a small app bundle footprint):
- *Flooring:* Commercial Light Oak LVP, Warm Walnut LVP, Matte Gray Porcelain Tile (`24"x24"`), Terrazzo, Seamless Clinical Epoxy, Charcoal Entrance Walk-Off Mat, Dark Gray Vinyl Cove Base.
- *Walls & Ceilings:* Matte Pure White (`LRV 85`), Warm Greige Eggshell, Clinical Sage/Teal Accent Paint, Acoustic Fissured 2'x4' Ceiling Tile, Brushed Aluminum Grid.
- *Millwork & Metals:* White High-Pressure Laminate (HPL), Natural Maple Millwork, Quartz Solid-Surface Countertop, Brushed 304 Stainless Steel, Powder-Coated Retail Gondola Steel (Alabaster White / Matte Charcoal), Clear & Frosted Tempered Glass.

### 5.2 Commercial Architectural Lighting (`RoomLightingRig`)
- **Ceiling Grid Auto-Layout:** One-tap generator places **2'x4' or 2'x2' Recessed LED Troffers** snapped to the ACT ceiling grid (`4000K` neutral clinical white at `500–750 lux` target over the Rx dispensary bench; `3500K` balanced retail white at `350–500 lux` over OTC aisles).
- **Accent & Millwork Task Lighting:** Linear `4000K` under-cabinet/under-shelf LED strips on Rx counters, compounding hoods, and feature wall bays, plus suspended cylindrical pendants over Drop-Off / Pick-Up signage.
- **Daylight & Exterior Environment:** Bundled CC0 outdoor daylight HDRIs (Morning, Midday Clear, Overcast Soft, Golden Hour, Evening Interior Showcase) entering through storefront glazing and exterior windows with sun azimuth/elevation controls.
- **Baked + Ray-Traced Illumination:**
  - `jpcy/xatlas` generates non-overlapping lightmap UVs (UV1) on walls, floors, ceilings, and static millwork so GPU ray-traced bounce light and ambient occlusion can bake on-device in seconds, giving the 120fps walkthrough authentic corner contact shadows and soft indirect bounce.

### 5.3 Architectural Camera Rules
- **2-Point Perspective Lock (Default On in Render Studio & Eye-Level Presets):** Keeps vertical wall corners and gondola uprights strictly vertical (`pitch = 0` with vertical lens shift or post-projection architectural tilt correction), matching professional V-Ray / Enscape / D5 architectural photography.
- **Focal Length Presets:** `24mm` (wide interior), `28mm` (natural architectural eye), `35mm` (detail/millwork vignette), plus **Pharmacist Sightline Camera** (`1.62m` height behind the primary Rx verification station looking out across the retail floor and entrance).

---

## 6. Touch-First UI/UX Transformation (`RoomScanStudio`)

The developer form editor (`RoomEditorView.swift` raw meter/radian text fields and hidden `"i"` export sheet) is replaced by a unified four-mode workspace:

1. **Plan (2D CAD & Blueprint Trace):**
   - Smooth pan/zoom 2D architectural canvas with imperial/metric dimension strings, wall drawing tool, door/window/pass-through stamps, fixture drag-and-drop with magnetic wall/grid/end-to-end gondola snapping, and live green/amber/red **ADA & Workflow Clearance** toggle.
2. **Design 3D (Split or Full-Screen Interactive PBR Studio):**
   - Tap any wall, floor, ceiling, or fixture to reveal contextual **3D Move / Rotate / Length Handles** (powered by `Satin` BVH raycasting) and a clean bottom sheet for exact `ft / in` dimensions, material swatches, and lighting presets.
3. **Walkthrough (60–120 fps Eye-Level Experience):**
   - Dual-thumb joystick or tap-on-floor teleport + look-around at `5'3"`–`5'8"` configurable eye height, **real capsule collision** against walls and gondolas (`isNoClip = false` by default, with an overhead Dollhouse quick-jump map), interactive door opening, **Pharmacist Sightline Jump**, and two-tap **3D Laser Tape Measure**.
4. **Render & Share (On-Device Metal Ray Tracer + Cross-Device Exports):**
   - Saved camera strip, 2-point perspective toggle, lighting time-of-day preset, **"Render 4K Photo"**, **"Render 360° Panorama"**, **"Record Walkthrough MP4"**, and top-level **"Export & Share"** cards (no longer buried under an info button).

---

## 7. Cross-Device Export & Interactive Web Portal Contracts

Every export reads from the **composed head revision** (parametric shell + openings + ceilings + placed 3D pharmacy fixtures + PBR materials + lights), never just the raw initial scan:

| Deliverable | Format | Target Devices & Recipients |
| --- | --- | --- |
| **Apple Native 3D / AR Scene** | Composed `.usdz` (`UsdPreviewSurface` PBR + embedded textures) | Instant AirDrop / iMessage / Mail preview on any iPhone, iPad, Mac (Finder/Preview), or Apple Vision Pro with zero app install. |
| **Universal CAD / Contractor 3D** | Binary `.glb` (glTF 2.0 + PBR metallic-roughness + lights) | Windows PCs, SketchUp, Blender, Revit/Rhino importers, millwork fabricators, and web 3D engines. |
| **Photorealistic Stills & 360s** | `3840x2160` (4K) PNG/JPEG + `4096x2048` 360° Equirectangular JPEG | Partner decks, landlord approval emails, contractor packets, VR/360 viewers. |
| **Walkthrough Video** | `1080p` / `4K` 60fps H.264/HEVC `.mp4` (`AVAssetWriter`) | Instant playback in WhatsApp, iMessage, email, or PowerPoint on any phone or PC. |
| **Architectural Presentation Packet** | Multi-page Vector `.pdf` (`PDFKit` / `CoreGraphics`) | Scaled dimensioned 2D floor plan, ADA clearance diagram, itemized Pharmacy Fixture & Finish Schedule, and 4K hero renders. |
| **Interactive Browser Walkthrough** | Upgraded `HostedService/web` (`Three.js` + `three-gpu-pathtracer` + `<model-viewer>`) | Shareable PIN/revocable URL opening a textured 3D first-person walkthrough, progressive browser path tracer, and AR Quick Look on Windows, Mac, iPad, iPhone, and Android. |

### HostedService Contract Evolution (Milestone 6)
To support the interactive 3D web portal while preserving `HostedService`'s security posture:
- Add explicit versioned publication asset kinds `scene_glb` (`model/gltf-binary`, up to `128 MiB`) and `scene_usdz` (`model/vnd.usdz+zip`, up to `128 MiB`) alongside strict binary glTF 2.0 magic/chunk/JSON-bounds validation (`0x46546C67` header, closed extension allowlist, zero external URI references).
- Serve immutable hashed static engine bundles (`portal-3d.js`, self-hosted with `sha256` SRI/CSP hashes, `worker-src 'self' blob:`, zero third-party CDNs) so `GET /p` remains fast while unlocking WebGL2/WebGPU rendering, first-person walkthrough controls, and `<a rel="ar">` Quick Look.

---

## 8. Approved Open-Source Dependencies & Licensing Gate

Only permissively licensed (**MIT**, **Apache-2.0**, **BSD**, or **CC0-1.0**) dependencies are authorized. Viral **GPL / AGPL** packages (including `WebODM/OpenSplat`) are strictly prohibited from linking into or shipping with the repository.

| Package / Source | License | Role in Upgrade |
| --- | --- | --- |
| `Hi-Rez/Satin` | **MIT** | Swift + Metal PBR 3D scene graph, Disney Physical materials, HDR IBL generator, shadow mapping, and BVH raycasting for 3D touch gizmos. |
| `jpcy/xatlas` | **MIT** | Zero-dependency C++11 lightmap UV parameterization and chart packer for on-device GPU ray-traced lightmap/AO baking. |
| `scier/MetalSplatter` + `scier/spz-swift` | **MIT** | Already pinned in `Package.resolved`; retained for optional Gaussian Splat exterior/context layers. |
| `google/filament` (shader math / BRDF reference) | **Apache-2.0** | Reference mobile PBR area-light, contact-shadow, and AgX/ACES tone-mapping shader math. |
| `three`, `three-mesh-bvh`, `gkjohnson/three-gpu-pathtracer`, `@google/model-viewer` | **MIT / Apache-2.0** | Self-hosted, CSP-pinned WebGL2/WebGPU 3D walkthrough, browser path tracer, and AR Quick Look in `HostedService/web`. |
| `ArthurBrussee/brush` (optional external/companion CLI) | **Apache-2.0** | Safe Rust/WebGPU Gaussian Splat trainer if companion splat training is ever automated (replaces AGPL `OpenSplat`). |
| Poly Haven & ambientCG curated commercial pack | **CC0-1.0** | Royalty-free commercial PBR floor/wall/ceiling/millwork textures and outdoor daylight HDRIs. |

Any addition to `RoomScanStudio.xcodeproj` (`Package.resolved`) or `HostedService/web/package.json` (`package-lock.json`) must be accompanied by synchronized updates to `Docs/dependencies.md` and `Scripts/verify_xcode_scaffold.py` (`EXPECTED_RESOLVED_PINS`) plus passing negative/positive verifier unit tests.
