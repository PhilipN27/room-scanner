# Dependencies

The root Swift package has no third-party dependency. `RoomScanCore` uses
Foundation plus the standard `simd` module for portable vector math, and
remains portable across its declared macOS 13/iOS 17 targets. It does not import
Apple UI, capture, cloud, or persistence frameworks. The iOS app uses Apple
frameworks at isolated boundaries: SwiftUI, SwiftData local indexing,
RoomPlan/ARKit capture, RealityKit non-AR viewing, UIKit export/share, and
CloudKit private backup transport. Slice 3 additionally uses `ImageIO` and
`CoreGraphics` for bounded image decode/re-encode and derivatives, `Vision` for
advisory sensitive-content analysis, and `UniformTypeIdentifiers` for the
JPEG/PNG/ZIP document-picker allowlist. These are local Apple-framework
boundaries; they are not provider or hosted dependencies.

The iOS app target has two intentionally pinned remote Swift packages:
[`MetalSplatter`](https://github.com/scier/MetalSplatter) at revision
`2b965de1934de38dda1c71cf90bf798aa948a14c` and
[`Satin`](https://github.com/Hi-Rez/Satin.git) at revision
`a91c469f517cef1946d5ed4dd9771df4843a30ef`. Its committed Xcode workspace
resolution also pins MetalSplatter's transitive packages (`spz-swift` 2.1.0 at
`e2410c91bceba2539c11157ad92e488ef6e16416` and `swift-argument-parser` 1.8.2
at `6a52f3251125d74daf04fcbd5e6f08a75d074382`), while Satin resolves with zero
transitive package dependencies. The structural verifier permits only those
exact remote URLs and revisions and checks the full resolved pin set; it does
not generally allow remote packages.

The Slice 3 production `AIRedesign` path adds no ZIP library, analytics SDK,
login SDK, provider/model SDK, authentication client, direct HTTP client,
converter, or server dependency. ZIPFoundation was considered earlier but is
not used; deterministic AI Room Package and Concept Set archives reuse the
bounded in-repository classic ZIP32 STORE implementation and strict extractors.
Slice 3 adds no Swift package. The scoped AIRedesign production-source scan
rejects injected network/auth clients, with an in-memory `URLSession` control
proving the detector reaches that boundary. This is not a claim that the entire
app is network-free: the separately scoped, explicit private CloudKit backup
transport remains. Future converters, hosted sync, or provider adapters require
license, offline-scope, privacy, artifact-inspection, and platform proof review
before adoption.

## Slice 4 hosted-service inventory

The optional professional service is a separate Node/TypeScript workspace. The
iOS app and `RoomScanCore` import none of these packages. Versions are exact in
the committed npm lockfiles; transitive packages and integrity hashes remain
authoritative in those lockfiles.

| Package/runtime | Pinned version | License | Purpose and network/privacy boundary |
| --- | --- | --- | --- |
| Node.js | 24.x runtime target; local evidence used 24.15.0 | MIT | Lambda/service runtime and deterministic local tests; not embedded in iOS. |
| TypeScript | service 5.9.3; infrastructure 7.0.2 | Apache-2.0 | Strict compilation/declarations only; no runtime network behavior. |
| `@types/node` | 24.13.3 | MIT | Development-only Node declarations. |
| `pg` | 8.16.3 | MIT | Disposable PostgreSQL 16 integration/runtime-harness client; connects only to the explicitly supplied Unix-socket/TLS database target. Production Lambda uses the RDS Data API port instead of shipping `pg` to iOS. |
| `@aws-sdk/client-cloudtrail` | 3.1113.0 | Apache-2.0 | Infrastructure/operational CloudTrail integration only; no guest/iOS use. |
| `@aws-sdk/client-cloudwatch` | 3.1113.0 | Apache-2.0 | Infrastructure/operational alarm integration only; no guest/iOS use. |
| `aws-cdk-lib` | 2.265.0 | Apache-2.0 | Infrastructure definitions and offline synthesis. Synthesis does not prove deployed AWS behavior. |
| `constructs` | 10.8.1 | Apache-2.0 | CDK construct model. |
| `aws-cdk` | 2.1137.0 | Apache-2.0 | Development-only CDK CLI; deployment is not authorized by Slice 4. |
| `esbuild` | 0.28.2 | MIT | Development-only Lambda asset bundling. |

Provider calls are isolated behind app-owned adapters for Apple, Cognito, SES,
S3, RDS Data API, Stripe, CloudWatch, and CloudTrail. No general AWS, database,
service-role, or provider credential is shipped to iOS or included in public
contracts. Deterministic tests use injected clocks/transports/clients and
offline/dummy infrastructure values. A lockfile or SDK type does not establish
provider correctness, availability, privacy terms, or deployed IAM behavior.

## Update and SBOM policy

- Review direct and transitive license/security changes before every release
  and before changing any locked version. Do not use floating ranges in the
  hosted workspaces.
- Upgrade in a dedicated change with service/database/infrastructure tests,
  mutation controls, offline synth, emitted-artifact inspection, and a fresh
  official-provider behavior review where an API contract changed.
- Perform a live vulnerability/advisory lookup only in an authorized release
  environment; the recorded offline `npm` result is not a current registry or
  ecosystem audit.
- At the 2026-08-19 checkpoint, the top-level verification runner was intended
  to generate the CycloneDX file
  `.artifacts/slice4-hosted/sbom.cdx.json` and the paired artifact manifest.
  Those then-pending paths are historical; the dated reconciliation below
  records the executed `slice4-hosted-final` outputs and digests.

## 2026-08-21 dependency/evidence reconciliation

The accepted local runtime is Node.js **24.15.0**. Under that runtime the
service passed strict typecheck, 277/277 tests and build; the disposable
PostgreSQL package passed its 43-command matrix; and the current offline
infrastructure package passed 104/104 tests plus 17/17 mutations. These results
use the checked-in lockfiles and do not constitute a fresh online advisory,
license-registry or provider-runtime lookup.

The post-IAM-fix synthesized infrastructure template SHA-256 is
`9309d2c294b9672ddc9e83462c658401acb5c5523cefac20b5cfdd7b5b3a7b12`;
its assets-manifest SHA-256 is
`b45dbd74005db34ba2c1c4a4b7f086e04f4043e5a3033edb75b9757a8d013030`.
The fresh hosted verifier emitted CycloneDX 1.6 at
`.artifacts/slice4-hosted-final/sbom.cdx.json`: **148 components** (145
libraries and three lockfiles), SHA-256
`d0c07261c0149dfa63c1a8083a0247ab64de9f28873151bfec3a4ba7312e175e`.
Its current 128-file artifact manifest passed the secret scan and has SHA-256
`42b2679d33b239185d73ed096302bd0e33f319f22361858acd26e6cf1789a878`.
No external dependency service was contacted and no price was researched or
recorded.

## ArchViz CC0 resource library

Reviewed 2026-11-18 for the ArchViz mission feature `m2-cc0-resource-integration`. Surface
textures were re-encoded as lossless PNG on 2026-11-19 for `m2-texture-png-format-correction`, which
replaced the interim JPEG containers. The manifest is the reviewed record for every file.
The files live in `RoomScanStudio/Resources/ArchViz/`, are listed one by one in the app
target's Resources build phase, and are copied flat into the app bundle. The reviewed record
for each file is `ArchVizResourceManifest.json`: resource ID, role, byte count, SHA-256
digest, format class, source identity, CC0-1.0 license record, and physical scale. The license
text is `CC0-1.0.txt`. The app reads these files only from its bundle. It does not download them
at run time, and it never substitutes a placeholder for a missing or corrupt file.

### Sources and licenses

| Provider | Assets used | License recorded per file |
| --- | --- | --- |
| ambientCG (https://ambientcg.com) | Concrete034, Marble012, Metal009, Metal011, OfficeCeiling001, PaintedPlaster017, Plaster001, Plaster002, Plastic010, Plastic013A, Rubber001, Terrazzo013, Tiles040, WoodFloor051, WoodFloor064 | CC0-1.0 |
| Poly Haven (https://polyhaven.com) | belfast_sunset, kloofendal_43d_clear, kloofendal_overcast_puresky, qwantani_dusk_2, qwantani_morning, white_maple_veneer | CC0-1.0 |

Poly Haven states on its license page (https://polyhaven.com/license, fetched 2026-11-18) that all
of its assets "are licensed as CC0". The five HDRIs are byte-identical copies of the 2K Radiance
downloads. The maple veneer albedo is re-encoded from the 2K diffuse download, and its normal and
roughness maps are resized from the 2K downloads. Each source MD5 and derivation is recorded in the manifest.
ambientCG's official license page (https://docs.ambientcg.com/license/, fetched 2026-11-18) states:
"All ambientCG assets are provided under the Creative Commons CC0 1.0 Universal License." The page says
this applies to the downloadable asset files and permits copying, modification, distribution, and
commercial use, including raw files in a project. Attribution is optional. CC0 does not waive
trademark, patent, or third-party rights, and it does not prove title or non-infringement.

### Finish inventory (proxy labels)

No finish is an exact product match. Each row names what the bundled CC0 texture stands in for.
The epoxy, quartz, and walnut rows are proxies, and their names say so.

| Finish ID | Display name | Match kind | Albedo resource | Source asset | Physical size (m) |
| --- | --- | --- | --- | --- | --- |
| finish.floor.lvp-commercial-light-oak | Commercial Light Oak LVP (proxy: CC0 light oak plank floor) | proxy | builtin.floor.lvp-light-oak | WoodFloor051 | 1.2192 x 1.2192 |
| finish.floor.warm-walnut-lvp | Warm Walnut LVP (proxy: CC0 dark brown plank floor, not an exact walnut LVP) | proxy | builtin.floor.lvp-walnut-tone | WoodFloor064 | 1.2192 x 1.2192 |
| finish.floor.matte-gray-24-porcelain | Matte Gray 24x24 Porcelain Tile (proxy: CC0 light gray tile) | proxy | builtin.floor.porcelain-gray-24 | Tiles040 | 4.8768 x 4.8768 |
| finish.floor.terrazzo | Terrazzo (CC0 Terrazzo 013 pattern) | type-match | builtin.floor.terrazzo | Terrazzo013 | 1.2192 x 1.2192 |
| finish.floor.seamless-clinical-epoxy | Seamless Clinical Epoxy (proxy: CC0 smooth concrete, not an epoxy product) | proxy | builtin.floor.epoxy-proxy-concrete | Concrete034 | 2.4384 x 2.4384 |
| finish.floor.charcoal-walk-off-mat | Charcoal Entrance Walk-Off Mat (proxy: CC0 black rubber, tinted dark gray) | proxy | builtin.floor.walkoff-mat | Rubber001 | 0.9144 x 0.9144 |
| finish.base.dark-gray-vinyl-cove | Dark Gray Vinyl Cove Base (proxy: CC0 black rubber) | proxy | builtin.vinyl.cove | Rubber001 | 0.9144 x 0.9144 |
| finish.wall.matte-pure-white-lrv85 | Matte Pure White, LRV 85 (proxy: CC0 painted plaster) | proxy | builtin.paint.white | PaintedPlaster017 | 1.2192 x 1.2192 |
| finish.wall.warm-greige-eggshell | Warm Greige Eggshell (proxy: CC0 plaster, declared warm tint) | procedural-proxy | builtin.paint.greige | Plaster001 | 1.2192 x 1.2192 |
| finish.wall.clinical-sage-teal-accent | Clinical Sage/Teal Accent Paint (proxy: CC0 plaster, declared sage-teal tint) | procedural-proxy | builtin.paint.sage-teal | Plaster002 | 1.2192 x 1.2192 |
| finish.ceiling.fissured-2x4-act-tile | Fissured 2x4 ACT Ceiling Tile (proxy: CC0 office ceiling tile) | proxy | builtin.ceiling.fissured-2x4 | OfficeCeiling001 | 3.6576 x 7.3152 |
| finish.metal.brushed-aluminum-grid | Brushed Aluminum Grid (proxy: CC0 brushed aluminum) | proxy | builtin.metal.frame | Metal011 | 1.2192 x 1.2192 |
| finish.laminate.white-hpl | White High-Pressure Laminate (proxy: CC0 smooth white plastic) | proxy | builtin.laminate.counter | Plastic013A | 1.2192 x 1.2192 |
| finish.millwork.natural-maple | Natural Maple Millwork (proxy: CC0 white maple veneer) | proxy | builtin.wood.maple | white_maple_veneer | 1.2192 x 1.2192 |
| finish.countertop.quartz-solid-surface | Quartz Solid-Surface Countertop (proxy: CC0 gray marble, not quartz) | proxy | builtin.countertop.quartz-proxy-marble | Marble012 | 1.2192 x 1.2192 |
| finish.metal.brushed-304-stainless | Brushed 304 Stainless Steel (proxy: CC0 brushed steel) | proxy | builtin.metal.satin | Metal009 | 1.2192 x 1.2192 |
| finish.fixture.gondola-steel-alabaster-white | Powder-Coated Gondola Steel, Alabaster White (proxy: CC0 smooth matte plastic, declared tint) | procedural-proxy | builtin.fixture.gondola-steel | Plastic010 | 1.2192 x 1.2192 |
| finish.fixture.gondola-steel-matte-charcoal | Powder-Coated Gondola Steel, Matte Charcoal (proxy: CC0 smooth matte plastic, declared tint) | procedural-proxy | builtin.fixture.gondola-steel | Plastic010 | 1.2192 x 1.2192 |
| finish.glass.clear-tempered | Clear Tempered Glass (proxy: CC0 neutral albedo carrier; optics procedural) | procedural-proxy | builtin.glass.clear | Plastic013A | 1.2192 x 1.2192 |
| finish.glass.frosted-tempered | Frosted Tempered Glass (proxy: CC0 neutral albedo carrier; optics procedural) | procedural-proxy | builtin.glass.frosted | Plastic013A | 1.2192 x 1.2192 |

Match notes:

- `finish.floor.lvp-commercial-light-oak`: CC0 light oak plank floor standing in for the design LVP; not a specific LVP product.
- `finish.floor.warm-walnut-lvp`: CC0 brown plank floor is a walnut-tone stand-in; it is not a walnut LVP product match.
- `finish.floor.matte-gray-24-porcelain`: CC0 light gray tile with grout lines stands in for the 24-inch matte gray porcelain; lighter than the design gray.
- `finish.floor.terrazzo`: Same material type; the chip pattern is the CC0 sample, not a specific supplier product.
- `finish.floor.seamless-clinical-epoxy`: Smooth CC0 concrete stands in for seamless epoxy; no epoxy product match exists in the library.
- `finish.floor.charcoal-walk-off-mat`: Black CC0 rubber with a declared dark-gray tint stands in for a woven entrance mat; not a mat product.
- `finish.base.dark-gray-vinyl-cove`: Black CC0 rubber stands in for vinyl cove base; the cove base uses albedo only with a declared roughness factor.
- `finish.wall.matte-pure-white-lrv85`: LRV 85 is the design target; the proxy reflectance was not measured and no LRV claim is made for the texture.
- `finish.wall.warm-greige-eggshell`: CC0 off-white plaster with a declared warm greige tint; the tint is a procedural parameter, not a measured paint.
- `finish.wall.clinical-sage-teal-accent`: CC0 plaster with a declared sage-teal tint; the tint is a procedural parameter, not a measured paint.
- `finish.ceiling.fissured-2x4-act-tile`: CC0 office ceiling tile stands in for a fissured 2x4 ACT tile; the source is not a fissured-tile product.
- `finish.metal.brushed-aluminum-grid`: CC0 brushed aluminum stands in for the grid finish; metallic response is a declared factor of 1.0.
- `finish.laminate.white-hpl`: CC0 smooth white plastic stands in for white HPL; it is not a laminate product match.
- `finish.millwork.natural-maple`: CC0 white maple veneer stands in for natural maple millwork; the veneer is paler than a natural maple stain.
- `finish.countertop.quartz-solid-surface`: CC0 gray marble is a stone proxy and is not a quartz solid-surface product; it is never labeled as quartz.
- `finish.metal.brushed-304-stainless`: CC0 brushed steel stands in for brushed 304 stainless; metallic response is a declared factor of 1.0.
- `finish.fixture.gondola-steel-alabaster-white`: CC0 smooth matte plastic with a declared alabaster tint stands in for powder coat; no coating measurement exists.
- `finish.fixture.gondola-steel-matte-charcoal`: CC0 smooth matte plastic with a declared charcoal tint stands in for powder coat; no coating measurement exists.
- `finish.glass.clear-tempered`: Transmission (IOR 1.52, smooth) is procedural; the CC0 smooth plastic is only a neutral albedo carrier and is not a glass photo.
- `finish.glass.frosted-tempered`: Frosted transmission (IOR 1.52, roughness 0.35) is procedural; the CC0 smooth plastic is only a neutral albedo carrier.

### Daylight HDRIs

| Core case | Label | Resource ID | Poly Haven asset | Geometry |
| --- | --- | --- | --- | --- |
| `morning` | Morning | `builtin.hdri.morning` | qwantani_morning | 2048 x 1024 equirectangular Radiance RGBE, 360 x 180 degrees |
| `midday-clear` | Midday Clear | `builtin.hdri.midday-clear` | kloofendal_43d_clear | 2048 x 1024 equirectangular Radiance RGBE, 360 x 180 degrees |
| `overcast-soft` | Overcast Soft | `builtin.hdri.overcast-soft` | kloofendal_overcast_puresky | 2048 x 1024 equirectangular Radiance RGBE, 360 x 180 degrees |
| `golden-hour` | Golden Hour | `builtin.hdri.golden-hour` | belfast_sunset | 2048 x 1024 equirectangular Radiance RGBE, 360 x 180 degrees |
| `evening-interior-showcase` | Evening Interior Showcase | `builtin.hdri.evening-interior-showcase` | qwantani_dusk_2 | 2048 x 1024 equirectangular Radiance RGBE, 360 x 180 degrees |

The Evening Interior Showcase preset keeps its raw value and resource ID. Its source is an exterior
natural-light dusk environment: an open hilltop over a lake and dam under a partly cloudy sky. The
provider page lists the categories outdoor, natural light, skies, and sunrise-sunset, with time of day
dusk, light type natural, and sky view open. The reviewed category is recorded per file in the manifest
as `environmentReview`. The HDRI replaces an earlier indoor artificial-night restaurant interior, and the
manifest records that retirement. The HDRI carries environment geometry only, and its brightness is
not a physical light fixture.

### Scale, color, and budget

- Texture physical sizes are curator-declared repeat sizes, and each size and its basis are written per
  file in the manifest. Each finish's UV scale equals its albedo file's physical size.
- Provider dimensions are kept apart from these curated sizes. The retained ambientCG responses report
  dimensions with no unit. Tiles040 reports 0 x 0 and OfficeCeiling001 reports 385 x 385. Other library
  assets report a mix of zero and nonzero values, for example WoodFloor051 at 180 x 180 and Rubber001 at
  75 x 75. None of these provider values is used as a physical scale.
- Calibrated sheets. The porcelain sheet (Tiles040) holds 8 x 8 measured 24 in motifs, so its 4.8768 m
  square repeat gives a 0.6096 m (24 in) motif pitch. The fissured ACT sheet (OfficeCeiling001) holds
  6 x 6 measured 2 ft x 4 ft motifs, so its 3.6576 x 7.3152 m repeat gives a 0.6096 x 1.2192 m module.
  The counts come from the bundled 2048-pixel albedo maps, measured by FFT and autocorrelation of their
  column and row luminance profiles (8 and 6 cycles per image). The pixels were not changed. Each channel
  records its count in a `motifGrid` field, and the verifier checks it.
- Core declarations take their repeat from `RoomArchitecturalResourceRepeat`: 4 ft (1.2192 m) for the
  other applicable non-cove finishes, 3 ft (0.9144 m) for vinyl cove base, and the calibrated repeats
  above for porcelain and ACT. A persisted scene keeps the repeat it declares. A repeat change does not
  alter positions, indices, UV0, or tangents.
- Albedo PNGs are 8-bit RGB, 2048 x 2048, encoded losslessly from the original provider downloads
  (ambientCG 2K-JPG archives and Poly Haven 2K downloads), not transcoded from the interim JPEGs. Each
  carries an sRGB chunk and no ICC profile, so the sRGB interpretation is declared by convention. The
  renderer must treat albedo as sRGB. Two ambientCG sources of 2048 x 1024 (Concrete034 and
  PaintedPlaster017) are stretched to the square manifest size with Lanczos. The grayscale
  OfficeCeiling001 source is replicated to equal RGB channels.
- Normal maps are 1024 x 1024 8-bit RGB PNG with gAMA 1.0 (linear), resampled from the 2K sources with
  Lanczos and not renormalized after resizing. Roughness maps are 1024 x 1024 8-bit grayscale PNG with
  gAMA 1.0 (linear). Normal and roughness maps carry no ICC profile.
- No ambient-occlusion or displacement maps ship. Baking belongs to the rendering milestone.
- The approximate 97 MiB budget is a target, not a pass/fail threshold. The measured compiled
  inventory is recorded in `Docs/verification-log.md`.

### Verification boundaries

- `Scripts/verify_archviz_resources.py` checks the manifest, files, digests, PNG chunk structure
  (CRC, IHDR, sRGB or gAMA color chunk, no metadata chunks), Radiance geometry, PBX membership, proxy
  labels, UV scale, calibrated motif grids, channel scale sync, the Core repeat table and its
  declaration rule, Core references, HDRI identity, this inventory, and (with `--compiled-app`) the
  compiled bundle. It rejects JPEG content, a JPEG container, stray JPEG files, and JPEG references in
  the project or this document. It does not decode pixels.
- The app XCTest `ArchVizResourceLibraryTests` decodes every texture with ImageIO and every HDRI
  with the app's RGBE decoder. It also covers typed failures for unknown, missing, truncated, altered,
  JPEG-substituted, and non-PNG files. It also checks that each Core record's repeat equals its catalog
  albedo scale, that the Core repeat table matches the manifest, and that normal and roughness channels
  share their albedo's scale. Simulator results do not establish physical-device behavior.
- Visual review covers the 256-pixel contact sheets only. It is not a color-accurate or production
  sign-off.

## ArchViz rendering dependencies

Reviewed 2026-12-12 for Milestone 3 feature `m3-dependency-adapters`. `RoomScanCore` and the root
`Package.swift` remain dependency-free; both ArchViz rendering dependencies live strictly inside
the iOS app target behind narrow app-owned adapters (`ArchVizRenderContracts.swift` and
`ArchVizRenderFault.swift`) so no vendor types escape into Core, features, or public APIs.

### Pinned remote Swift package: Satin

| Field | Value |
| --- | --- |
| Identity | `satin` |
| Repository URL | `https://github.com/Hi-Rez/Satin.git` |
| Exact revision | `a91c469f517cef1946d5ed4dd9771df4843a30ef` |
| License | MIT |
| Transitive Swift packages | None |
| Isolation boundary | `RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomSatinRendererAdapter.swift` (sole `import Satin` file) |

Satin is pinned by exact revision (`kind = revision`, never a floating branch or version range)
in `RoomScanStudio.xcodeproj/project.pbxproj` and locked in
`RoomScanStudio.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`. Existing
pins (`metalsplatter` at `2b965de1934de38dda1c71cf90bf798aa948a14c`, `spz-swift` 2.1.0 at
`e2410c91bceba2539c11157ad92e488ef6e16416`, and `swift-argument-parser` 1.8.2 at
`6a52f3251125d74daf04fcbd5e6f08a75d074382`) remain unchanged. Because upstream Satin is archived
and read-only, all Metal context/geometry/material calls are confined to
`RoomSatinRendererAdapter.swift` and translated into app-owned `ArchVizRenderFault` values.

### Vendored C++ source: xatlas

| Field | Value |
| --- | --- |
| Upstream repository | `https://github.com/jpcy/xatlas` |
| Exact revision | `f700c7790aaa030e794b52ba7791a05c085faf0c` |
| License | MIT (`RoomScanStudio/Infrastructure/ArchViz/Vendor/xatlas/LICENSE`) |
| Provenance manifest | `RoomScanStudio/Infrastructure/ArchViz/Vendor/xatlas/XAtlasProvenanceManifest.json` |
| Integration method | Vendored C++17 source in app target (upstream has no `Package.swift`) |
| Isolation boundary | `RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomXAtlasBridge.cpp`, `RoomXAtlasBridge.h`, and `RoomXAtlasUVAdapter.swift` |

Upstream `jpcy/xatlas` does not ship a `Package.swift`, so exact upstream source files and its
verbatim MIT `LICENSE` are vendored under `RoomScanStudio/Infrastructure/ArchViz/Vendor/xatlas/`
with explicit PBX target membership (`CLANG_CXX_LANGUAGE_STANDARD = "gnu++17"` and
`SWIFT_OBJC_BRIDGING_HEADER = "RoomScanStudio/Infrastructure/ArchViz/Adapters/RoomScanStudio-Bridging-Header.h"`).
`RoomXAtlasBridge.cpp` exposes a pure C ABI (`RoomXAtlasBridge.h`, never exposing `xatlas.h` to
Swift), copies all chart/vertex/index outputs into app-owned buffers before destroying the
`xatlas::Atlas` instance, guarantees zero-initialized output on every failure path, and translates
all status codes into `ArchVizRenderFault` inside `RoomXAtlasUVAdapter.swift`.

#### Reviewed xatlas file inventory

| Vendored file | Upstream path | Bytes | SHA-256 |
| --- | --- | ---: | --- |
| `LICENSE` | `LICENSE` | 1075 | `2c16d5b1c2808277fe975b4f70f0fd9afc9b3bcf04e6c676665a82cb2d5579e3` |
| `xatlas.h` | `source/xatlas/xatlas.h` | 9904 | `e7675335ad8ab1c1cc9060ad153cf6b8ba2ee914282044eb5f02c49590218fbd` |
| `xatlas.cpp` | `source/xatlas/xatlas.cpp` | 332735 | `0ed0283aad005c94738cb0cc4612dba264379d29dea5b3c9b242f2d4752d5df4` |

### Dependency verification controls

- `Scripts/verify_archviz_dependencies.py` (invoked directly and from
  `Scripts/verify_xcode_scaffold.py`) verifies exact `Package.resolved` and PBX pins, vendored
  xatlas provenance/license/inventory/digests/symlinks/unexpected-file exclusion, strict adapter
  isolation (`import Satin` and `#include "xatlas.h"` confined to their sole adapters), explicit
  PBX target membership, and synchronization with this document.
- `Scripts/test_verify_archviz_dependencies.py` runs positive and negative mutation controls
  (pin, URL, branch, source byte, digest, license, inventory, symlink, unexpected-file, and
  vendor-leak mutations) plus restored-state passes.
- Native XCTest (`ArchVizDependencyAdapterTests`) and an ASan/UBSan C++17 bridge probe verify
  owned buffer lifetime, failure cleanup, and typed fault mapping.
