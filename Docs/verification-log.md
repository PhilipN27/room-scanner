# Verification log

## 2026-08-08 — Phase 0 host inspection

Scope: Windows-host static inspection only.

Commands run before scaffold creation:

    Get-Command xcodebuild, xcrun, swift, swiftc
    git -c safe.directory=C:/room-scanner/room-scanner status --short
    Get-ChildItem -Force .\StarterFolder

Observed raw results:

    xcodebuild: absent
    xcrun: absent
    swift: absent
    swiftc: absent
    git status: ROOMSCANSTUDIO_MASTER_BUILD_PLAN.md was untracked
    StarterFolder: empty

Implication: no Xcode build, Swift package test, Simulator run, physical iPhone
or iPad run, LiDAR capture, CloudKit test, or export inspection can be claimed
from this machine. The Phase-0 verifier will check only static source/project
structure and will state this limitation in its result.

## Planned subsequent host checks

    python Scripts/verify_xcode_scaffold.py
    python -m json.tool <each fixture JSON>
    plistlib parse for Info.plist and PrivacyInfo.xcprivacy
    git -c safe.directory=C:/room-scanner/room-scanner status --short

The exact resulting outputs will be appended after the scaffold exists.

## 2026-08-08 — Scaffold structural oracle

Command:

    python Scripts/verify_xcode_scaffold.py

Raw result:

    static structure passed
    evidence limitation: static host checks only; no Xcode build, Swift tests, Simulator, device, LiDAR, CloudKit, or export inspection was performed.

This proves only that the verifier found the expected classic-group project
metadata, target/build phase membership, scheme references, plist/privacy
structure, fixture identifiers, portable core imports, and lack of active
team/profile/iCloud-entitlement configuration.

## 2026-08-08 — JSON/plist parsing and repository status

Command:

    Python standard-library json/plistlib parse over MockRoom-v1 JSON and app plists
    git -c safe.directory=C:/room-scanner/room-scanner status --short

Raw parse result:

    fixture JSON parsed: 6
    plist parsed: 2

Repository-status snapshot after scaffolding (before this log append) showed
only newly created, untracked scaffold files/directories plus the pre-existing
master plan. No files were staged, committed, built, or published.

## 2026-08-08 — Static negative control

The project text was altered in memory only (no file write) to append a
DEVELOPMENT_TEAM setting, then passed to the structural verifier's project
check. The probe returned:

    negative control detected forbidden signing setting: true

This demonstrates that the host checker can detect the signing configuration it
asserts is absent. It does not constitute Xcode signing or Apple-platform
validation.

## 2026-08-08 — Phase 1 local-library static checkpoint

Scope: host-static structure and fixture parsing after the Phase-1 local package
store, local SwiftData index, package wiring, library UI, and MockRoom review
contracts were authored.

Commands run:

    python Scripts/verify_xcode_scaffold.py

    $fixtureFiles = Get-ChildItem -LiteralPath 'RoomScanStudio\Fixtures\MockRoom-v1' -Recurse -File -Filter *.json
    foreach ($fixtureFile in $fixtureFiles) { Get-Content -LiteralPath $fixtureFile.FullName -Raw | ConvertFrom-Json | Out-Null }
    [xml] (Get-Content -LiteralPath 'RoomScanStudio\Resources\Info.plist' -Raw) | Out-Null
    [xml] (Get-Content -LiteralPath 'RoomScanStudio\Resources\PrivacyInfo.xcprivacy' -Raw) | Out-Null

Raw result:

    static structure passed
    evidence limitation: static host checks only; no Xcode build, Swift tests, Simulator, device, LiDAR, CloudKit, or export inspection was performed.
    fixture JSON parsed: 7 files
    plist XML parsed: 2 files

The verifier also executes memory-only negative controls that prove its package
wiring and duplicate-XCTest-declaration checks can fail. It verifies the seven
flat MockRoom-v1 JSON resources, app/test resource membership, the
repository-root local `RoomScanCore` product reference, `cloudKitDatabase:
.none`, no active signing/iCloud settings, and no Python cache artifacts.

The XCTest and XCUITest sources are authored but unexecuted. No `swift test`,
Xcode build, Simulator launch, app launch, device interaction, LiDAR capture,
CloudKit operation, or export inspection occurred on this host.

macOS proof still required:

    xcodebuild -resolvePackageDependencies -project RoomScanStudio.xcodeproj -scheme RoomScanStudio
    xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -destination 'platform=iOS Simulator,name=iPhone 15' test
    swift test

Known unverified compile/API points are the precise current Xcode serialization
and resolver behavior for the local package reference, the SwiftData
`ModelConfiguration` overload with `cloudKitDatabase: .none`, and all
SwiftUI/XCTest selector behavior. Those require the macOS commands above.

## 2026-08-09 - Phase 1 local-only/index, lineage, and thumbnail repair

Scope: host-static checks after the local SwiftData policy seam, stored
revision-lineage validation, effective-freshness model, and bundled thumbnail
contracts were authored.

The generated fixture bitmap was copied once with `Copy-Item` from the
operator-supplied generated-image path into
`RoomScanStudio/Fixtures/MockRoom-v1/assets/thumbnail.png`. The source was not
modified or deleted. Copy-time evidence was:

    fixture thumbnail copied: 2494646 bytes; SHA256 matched

Commands run:

    python Scripts/verify_xcode_scaffold.py

    python -c "import json, pathlib, plistlib; fixture = pathlib.Path('RoomScanStudio/Fixtures/MockRoom-v1'); json_files = sorted(fixture.rglob('*.json')); [json.loads(path.read_text(encoding='utf-8')) for path in json_files]; plist_files = [pathlib.Path('RoomScanStudio/Resources/Info.plist'), pathlib.Path('RoomScanStudio/Resources/PrivacyInfo.xcprivacy')]; [plistlib.loads(path.read_bytes()) for path in plist_files]; print(f'fixture JSON parsed: {len(json_files)} files'); print(f'plist parsed: {len(plist_files)} files')"

    PowerShell recursive check for __pycache__, *.pyc, and *.pyo

Raw result:

    static structure passed
    evidence limitation: static host checks only; no Xcode build, Swift tests, Simulator, device, LiDAR, CloudKit, or export inspection was performed.
    fixture JSON parsed: 7 files
    plist parsed: 2 files
    python cache scan: none

The verifier now checks the explicit local-only SwiftData source policy
(`groupContainer: .none` and `cloudKitDatabase: .none`), stored-lineage and
effective-freshness source contracts, thumbnail PNG signature and fixture/PBX
membership, narrow thumbnail-read/render contracts, and their author-time
test names. Its pass is not Swift/Xcode execution evidence.

New XCTest contracts cover stored on-disk later-initial/missing/self/future
revert rejection, valid duplicate roots, effective freshness after append and
restore without immutable revision changes, thumbnail byte round trip, fixture
thumbnail resource decoding, controller publication, explicit mock Save, and
Discard. They are authored but unexecuted: this Windows host has no Swift,
Xcode, Apple SDK, or Simulator.

macOS proof still required:

    xcodebuild -resolvePackageDependencies -project RoomScanStudio.xcodeproj -scheme RoomScanStudio
    xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -destination 'platform=iOS Simulator,name=iPhone 15' test
    swift test

The most important remaining API uncertainty is the selected Xcode SDK's
acceptance of the `ModelConfiguration` initializer with both
`groupContainer: .none` and `cloudKitDatabase: .none`; SwiftData, UIKit image
decoding, SwiftUI thumbnail rendering, and XCTest behavior remain unverified
until those macOS commands run.

## 2026-08-09 - Phase 2A Core/evidence static checkpoint

Scope: Foundation-only RoomScanCore spatial/provenance values, immutable
revision evidence plans, capture reducer, and atomic initial-capture staging.
No RoomPlan, ARKit, UIKit, SwiftUI, SwiftData, CloudKit, capture UI, or PBX
adapter was added in this slice.

The focused XCTest contracts were authored before their production contracts.
On this host they could not be run. The first Phase-2A structural oracle run,
before the new source files/contracts existed, returned:

    static structure failed
    - missing required file: RoomScanCore\Sources\RoomScanCore\RoomCaptureReducer.swift
    - Phase-2A core contract is missing: spatial point
    - Phase-2A core contract is missing: four-by-four transform
    - Phase-2A core contract is missing: classification confidence
    - Phase-2A core contract is missing: element provenance
    - Phase-2A core contract is missing: mobility assessment
    - Phase-2A core contract is missing: revision evidence plan
    - Phase-2A core contract is missing: revision evidence attachment
    - Phase-2A core contract is missing: atomic initial capture commit
    - Phase-2A core contract is missing: revision evidence file validation
    - Phase-2A core contract is missing: evidence-aware duplicate
    - Phase-2A core contract is missing: capture phase reducer
    - Phase-2A core contract is missing: attempt-token capture state
    - Phase-2A core contract is missing: discard cleanup effect

Commands run after the contracts were authored:

    python Scripts/verify_xcode_scaffold.py

    python -c "... phase2_core_contract_errors(models.replace('sha256Hex', 'missingDigest'), store, reducer, sha) ..."

    python -c "... json/plistlib parse seven fixture JSON files and two plists; assert PNG signature ..."

    PowerShell recursive check for __pycache__, *.pyc, and *.pyo

    rg source absolute-path/secret scan over RoomScanCore, RoomScanStudio,
    RoomScanStudio.xcodeproj, Scripts, and Package.swift

    git -c safe.directory=C:/room-scanner/room-scanner status --short --untracked-files=all

Raw results:

    static structure passed
    evidence limitation: static host checks only; no Xcode build, Swift tests, Simulator, device, LiDAR, CloudKit, or export inspection was performed.
    negative control detected removed evidence contract: true
    negative control detected removed live evidence digest guard: true
    negative control detected removed evidence-directory closure call: true
    fixture JSON parsed: 7 files
    plist parsed: 2 files
    fixture PNG signature parsed: true
    python cache scan: none
    source absolute-path/secret scan: none

The host verifier now checks the Foundation-only Core source boundary, spatial
and mobility contracts, canonical `objectElements` migration with legacy
`movableElements` decoding, capture/coordinate provenance, immutable evidence
digest/directory closure, scanning-only single-flight reference-photo behavior,
capture teardown/cancellation effects, and author-time test contract names.
The in-memory negative controls prove that this verifier path would report a
missing digest declaration, a removed live digest comparison, or a removed
evidence-directory closure call.

Apple documentation identifies `CapturedRoomData.encode(to:)` and
`CapturedRoomData.init(from:)` as the intended persistence APIs, and documents
the RoomPlan instruction/capture-error and ARKit tracking categories mirrored
by the Core values. No Apple API was invoked here. The raw-mesh/world-map
branches remain optional physical-device gates, and all Swift/XCTest/Xcode,
Simulator, LiDAR iPhone/iPad, CloudKit, and export evidence remains open.

The repository is still a fresh, entirely untracked scaffold; status listed
the pre-existing `ROOMSCANSTUDIO_MASTER_BUILD_PLAN.md` and all authored project
files. Nothing was staged, committed, published, built, or executed on Apple
hardware.

## 2026-08-09 - Phase 2A legacy-evidence, origin, and casing repair

Scope: Foundation-only RoomScanCore repair only. No PBX, app UI, RoomPlan,
ARKit, SwiftData, CloudKit, capture adapter, or export implementation changed.

Focused XCTest contracts were authored before the corresponding Core guards.
They cover public Save/append rejection of plan-less `evidence/` assets,
case-aliased `Evidence/` rejection on public write and load, legacy canonical
plan-less evidence load/restore/duplicate byte preservation, RoomPlan element
origin/provenance requirements, hard-coded SHA-256 boundary vectors and stream
chunk sizes, and same-token capture termination ignored after review. They were
not executable on this host because Swift/Xcode is absent.

Commands run:

    python Scripts/verify_xcode_scaffold.py

    Python in-memory mutation removing
    validateCanonicalEvidenceNamespace(revisionURL:revisionURL, root:root)
    before calling phase2_core_contract_errors

    Python standard-library parse of seven fixture JSON files, two plists, and
    the PNG signature

    PowerShell recursive check for __pycache__, *.pyc, and *.pyo

    rg source absolute-path/secret scan over RoomScanCore, RoomScanStudio,
    RoomScanStudio.xcodeproj, Scripts, and Package.swift

Raw results:

    static structure passed
    evidence limitation: static host checks only; no Xcode build, Swift tests, Simulator, device, LiDAR, CloudKit, or export inspection was performed.
    negative control detected removed case-aliased evidence guard: True
    fixture JSON parsed: 7 files
    plist parsed: 2 files
    fixture PNG signature parsed: true
    python cache scan: none
    source absolute-path/secret scan: none

The direct in-memory verifier import initially generated only
`Scripts/__pycache__/verify_xcode_scaffold.cpython-313.pyc`; its resolved path
was confirmed under the workspace `Scripts` directory and that exact generated
cache directory was removed with PowerShell before the final cache scan.

New writes reserve the lowercase `evidence/` namespace for declared,
digest-checked plans. Pre-Phase-2 packages may retain an existing canonical
plan-less evidence tree only through internal load/duplicate/restore migration
handling after regular-file and symlink checks; those legacy files have no
byte-count or SHA-256 integrity guarantee until a later migration. This is a
backward-compatibility boundary, not an assertion that legacy evidence is
verified.

No Swift build/test, Xcode resolution, Simulator, app launch, Apple API call,
or physical-device evidence occurred. The remaining risks are compile/runtime
verification of the authored Swift tests and APIs on a macOS/Xcode SDK, plus
actual filesystem casing behavior on Apple volumes. The static source checks
cannot prove either behavior.

## 2026-08-09 - Phase 2A v1/v2 evidence compatibility boundary

Scope: Foundation-only RoomScanCore compatibility repair only. No PBX, app UI,
RoomPlan, ARKit, SwiftData, CloudKit, capture adapter, or export implementation
changed.

Newly created package manifests now explicitly use and validate v2. A missing
revision `evidenceCompatibility` field is accepted only when the containing
manifest is the historical v1 format. New public initial and append writes
record `.strict`; a plan-less `evidence/` tree is therefore rejected in a new
v2 revision and in a strict appended revision of an otherwise historical v1
project. Internal duplicate/restore can retain an explicit
`.legacyV1Planless` mode only after its source package has already loaded and
validated as historical v1. That legacy evidence has no digest guarantee until
a later migration.

Focused XCTest contracts were authored before the corresponding Core changes.
They cover a new v2 plan-less evidence injection, a strict append to a v1
package followed by the same injection, and valid v1 load/restore/duplicate
byte preservation. They were not executable on this host because Swift/Xcode
is absent.

Commands run:

    python Scripts/verify_xcode_scaffold.py

    Python in-memory mutation replacing the historical-v1 compatibility gate
    before calling phase2_core_contract_errors

    Python standard-library parse of seven fixture JSON files, two plists, and
    the PNG signature

    PowerShell recursive check for __pycache__, *.pyc, and *.pyo

    rg source absolute-path/secret scan over RoomScanCore, RoomScanStudio,
    RoomScanStudio.xcodeproj, Scripts, and Package.swift

Raw results:

    static structure passed
    evidence limitation: static host checks only; no Xcode build, Swift tests, Simulator, device, LiDAR, CloudKit, or export inspection was performed.
    negative control detected removed historical-v1 compatibility gate: True
    fixture JSON parsed: 7 files
    plist parsed: 2 files
    fixture PNG signature parsed: true
    python cache scan: none
    source absolute-path/secret scan: none

The in-memory negative control demonstrates that the static oracle reports a
missing historical-v1 gate. It does not execute Swift storage behavior. No
Swift build/test, Xcode resolution, Simulator, app launch, Apple API call, or
physical-device evidence occurred; those remain macOS/Xcode and physical-device
gates.

## 2026-08-09 - Phase 2B deterministic capture subpass 1

Scope: app-level capability split, deterministic capture dependencies/driver,
attempt-local scratch, reducer coordinator, black semantic Canvas, source/PBX
wiring, and authored app/UI-test contracts. No live RoomPlan/ARKit adapter,
camera session, AR session, rescan, viewer, export, or CloudKit implementation
was added.

The capture gate now depends only on `RoomCaptureSession.isSupported`. Scene
mesh is shown as an optional raw-evidence capability: it does not suppress a
RoomPlan-capable capture path. `--use-simulated-capture` injects a deterministic
fixture-evidence driver that writes only attempt-local scratch outside the
authoritative project root. It follows explicit Prepare, Start, optional
reference photo, Stop, Review, Save, and Discard transitions through the Core
reducer. Save invokes `commitInitialCapture` only after review; Discard emits
cleanup and creates no profile. The normal app dependency branch intentionally
uses an unavailable-driver placeholder until a later Apple-adapter subpass.

Commands run:

    python Scripts/verify_xcode_scaffold.py

    Python -B standard-library parse of seven fixture JSON files, two plists,
    and the PNG signature; in-memory mutation removing the RoomPlan-only
    capture-availability return before calling the verifier contract helper

    PowerShell recursive check for __pycache__, *.pyc, and *.pyo

    rg source absolute-path/credential scan over RoomScanCore, RoomScanStudio,
    RoomScanStudio.xcodeproj, Scripts, and Package.swift

    git -c safe.directory=C:/room-scanner/room-scanner status --short --untracked-files=all

Raw results:

    static structure passed
    evidence limitation: static host checks only; Phase-2B coverage is deterministic simulated-capture wiring, not an Apple RoomPlan/ARKit adapter. No Xcode build, Swift tests, Simulator, device, LiDAR, CloudKit, or export inspection was performed.
    fixture JSON parsed: 7 files
    plist parsed: 2 files
    fixture PNG signature parsed: true
    negative control detected removed RoomPlan-only capture gate: true
    python cache scan: none
    source absolute-path/credential scan: none

The static oracle checks the new classic-PBX source membership, capability
contract, simulator switch, explicit store-commit wrapper, core capture
accessibility identifiers, deterministic evidence omissions, and an absence of
ARKit, RoomPlan, AVCaptureSession, and AR-session configuration/delegate calls
in the new deterministic capture sources. Its in-memory negative control proves
that removing the RoomPlan-only availability return is reported. This is source
wiring evidence only; it does not execute Swift or iOS behavior.

The XCTest and XCUITest additions are authored but unexecuted. This Windows
host has no Swift toolchain, Xcode, Apple SDK, Simulator, or physical LiDAR
hardware. Required later proof remains Xcode package resolution/build/tests,
Simulator execution of the deterministic route, and physical iPhone/iPad
verification of the real app-owned RoomPlan/ARKit adapter that is intentionally
not implemented in this subpass.

## 2026-08-09 - Phase 2B deterministic capture hardening

Scope: deterministic coordinator, scratch-workspace, lease, UI-test, PBX, and
host-oracle hardening only. No RoomPlan/ARKit adapter, camera session, AR
session, rescan, viewer, export, CloudKit, or live-device assertion was added.

The coordinator now treats the processed prepared review as the semantic truth:
the display changes to that snapshot as processing completes and later live
same-token snapshots are ignored outside starting/scanning/stopping/processing.
Discard cancels and awaits tracked scratch-writing start/photo/processing work
plus a driver writer barrier before cleanup. Cleanup failure stays in the
nonterminal cleanup state, exposes `capture.cleanupError`, and has an explicit
retry path. The deterministic environment recovers only owned scratch orphans,
rejects symbolic scratch roots/attempt leaves, uses a one-coordinator lease in
the V1 single-scene application, blocks back/interactive dismissal after an
attempt begins, and blocks Save while optional GPS is in flight.

Focused XCTest contracts were added for review snapshot freezing and persisted
semantic fidelity, cancellation-before-cleanup with a suspended writer,
cleanup retry, delayed GPS save/discard races, coordinator-lease construction
count, and scratch link/orphan behavior. XCUITest contracts cover Close/Discard
during scanning and processing, simulated photo failure, GPS denial with
manual-location Save, save failure then Discard, and fail-once/persistent
processing failures. These tests are authored only; they were not run.

Commands run:

    python -B Scripts/verify_xcode_scaffold.py

    Python -B standard-library parse of seven fixture JSON files, two plists,
    and the fixture PNG signature

    Python -B in-memory mutations removing the live-snapshot phase gate and
    scratch-writer barrier before calling phase2b_deterministic_capture_contract_errors

    PowerShell recursive check for __pycache__, *.pyc, and *.pyo

    Python -B source absolute-path/credential scan over RoomScanCore,
    RoomScanStudio, RoomScanStudio.xcodeproj, Scripts, and Package.swift

    git -c safe.directory=C:/room-scanner/room-scanner status --short --untracked-files=all

Raw results:

    static structure passed
    evidence limitation: static host checks only; Phase-2B coverage is deterministic simulated-capture wiring, not an Apple RoomPlan/ARKit adapter. No Xcode build, Swift tests, Simulator, device, LiDAR, CloudKit, or export inspection was performed.
    fixture JSON parsed: 7 files
    plist parsed: 2 files
    fixture PNG signature parsed: true
    negative control detected weakened live-snapshot phase gate: true
    negative control detected removed scratch-writer barrier: true
    python cache scan: none
    source absolute-path/credential scan: none

The fresh scaffold remains entirely untracked, including the pre-existing
master plan. Nothing was staged, committed, built, or executed on Apple
hardware. Remaining proof is a macOS/Xcode build, authored XCTest/XCUITest
execution on Simulator, and physical iPhone/iPad validation of the future real
RoomPlan adapter and scratch filesystem behavior on Apple volumes.

## 2026-08-09 - Phase 2B production RoomPlan adapter static checkpoint

Scope: compile-intended iOS 17 production camera/location providers and an
Apple RoomPlan adapter, plus the Foundation-only semantic mapper, PBX/test
membership, source oracle, and documentation. No rescan, raw mesh collection,
world-map persistence, viewer, CloudKit, or alternate-export work was added.

Focused XCTest contracts were authored before their production source: the
portable `RoomPlanSemanticMapperTests` cover surface/object separation,
attempt-local stable app IDs, provenance, conservative mobility, zero
out-of-plane surfaces, and invalid geometry. `AppleCaptureDependencyTests`
cover pure permission mapping and production-factory declarations without
opening a camera. These tests are authored but unexecuted because this host has
no Swift toolchain or Apple SDK.

The first integration verifier run was intentionally red after production
injection replaced the deterministic unavailable-driver placeholder:

    static structure failed
    - Phase-2B deterministic contract is missing: production placeholder

The source oracle was then updated to require the production adapter rather
than the obsolete placeholder. It requires a single injected `ARSession`,
RoomCaptureSession-only delegation, final `stop(pauseARSession: true)`, raw and
processed JSON plus USDZ evidence paths and hashes, same-session reference
photo API, documented identifier/category mapping, PBX membership, and bans on
AVCaptureSession, RoomCaptureView, ARSession.run/delegate, raw descriptive
identifier persistence, and photo fallbacks. Its in-memory negative controls
remove ARSession injection/high-resolution capture or add ARSession.run and
must produce contract errors.

Commands run after the source and oracle changes:

    python -B Scripts/verify_xcode_scaffold.py

    PowerShell standard-library parsing of seven fixture JSON files, two plist
    files, and the fixture PNG signature

    PowerShell scans for __pycache__, *.pyc, *.pyo, absolute workspace paths,
    credential-like strings, and forbidden camera/AR-session API paths

    git -c safe.directory=C:/room-scanner/room-scanner status --short --untracked-files=all

The final host-only oracle result was:

    static structure passed
    evidence limitation: static host checks only; Phase-2B source wiring includes a compile-intended Apple RoomPlan/ARKit adapter and deterministic simulated capture, but no Xcode build, Swift tests, Simulator, device, LiDAR, CloudKit, or export inspection was performed.
    fixture JSON parsed: 7 files
    plist parsed: 2 files
    fixture PNG signature parsed: true
    python cache scan: none
    source absolute-path/credential scan: none
    forbidden production capture API scan: none

The production source uses one ARSession per driver and injects it into
RoomCaptureSession. It never calls ARSession.run, assigns an ARSession delegate,
or starts a separate camera session. Camera permission occurs only after
Prepare, location only after explicit request, and reference photos use the
same session while scanning. Stop ends the V1 session with
`pauseARSession: true`; future rescan work therefore cannot assume coordinate
continuity. Raw mesh/world-map/provenance artifacts are explicit omissions,
not fabricated outputs.

Open gates: an installed macOS/Xcode iOS 17 SDK must compile the exact
RoomCaptureSession delegate signatures, `CapturedRoom` identifiers/categories,
RoomBuilder/export calls, and the isolated `try await
arSession.captureHighResolutionFrame()` spelling. Simulator must execute the
deterministic route. LiDAR iPhone and iPad must prove capability, permissions,
custom black canvas behavior, save/discard, native evidence bytes, same-session
photo behavior, and the optional mesh gate. No Apple API, simulator, XCTest,
XCUITest, or device behavior has run from this Windows host.

## 2026-08-09 - Phase 2B capture hardening static checkpoint

Scope: harden the existing deterministic and compile-intended Apple capture
paths without adding rescan, raw-mesh collection, world-map persistence,
CloudKit, or exports. The written XCTest contracts were extended before the
source changes. They cover the didUpdate-only RoomPlan full-snapshot policy,
the pure final-end ownership gate, semantic-plus-operational guidance recovery,
GPS cancellation before terminal routing, actionable termination copy, and an
authorized-GPS/reference-photo deterministic Save that reloads metadata, the
photo document, and copied photo bytes. They are authored but unexecuted: this
Windows host has no Swift toolchain, Xcode, Simulator, or Apple SDK.

The production adapter now treats `didAdd`, `didRemove`, and `didChange` as
partial RoomPlan deltas and never uses them to replace the normalized Canvas
snapshot. Only `didUpdate` enters that handler. It retains AR/RoomPlan session
ownership after `stop(pauseARSession: true)` until the matching asynchronous
`didEndWith` callback is observed. Cleanup uses a bounded polling wait with no
checked continuation; a timeout leaves the workspace and cleanup UI retryable.
The per-request location provider cancels and resumes only the matching
continuation, stops location updates defensively, and uses a fresh manager/
proxy identity so stale callbacks cannot attach to the next attempt. When mesh
support is present, the UI still states that V1 does not collect raw mesh.

While strengthening the oracle, one run correctly failed because its older
generic text check could not distinguish the live snapshot gate from the new
operational-observation gate:

    static structure failed
    - verifier self-test did not detect a weakened live-snapshot phase gate

The verifier was then narrowed to inspect the `acceptsLiveSnapshot` function
body itself. Its in-memory negative controls now detect a removed app-owned
ARSession injection, forbidden ARSession.run, a partial-delta full-snapshot
call, a removed final-end observation, a removed attempt-scoped GPS cancel,
and a removed same-session high-resolution photo call. This proves only the
static source oracle's sensitivity, not Apple runtime behavior.

Commands run after the repair:

    python -B Scripts/verify_xcode_scaffold.py
    PowerShell standard-library JSON/plist/PNG parsing and cache/path/credential scans
    git -c safe.directory=C:/room-scanner/room-scanner status --short --untracked-files=all

Final host result:

    static structure passed
    evidence limitation: static host checks only; Phase-2B source wiring includes a compile-intended Apple RoomPlan/ARKit adapter and deterministic simulated capture, but no Xcode build, Swift tests, Simulator, device, LiDAR, CloudKit, or export inspection was performed.

Still open: macOS/Xcode must compile the exact RoomPlan delegate and
high-resolution-frame API surface, then Simulator must run the deterministic
contracts and physical LiDAR iPhone/iPad devices must validate the custom
canvas, final-end cleanup timing, real permission/location behavior, optional
mesh messaging, evidence bytes, and reference-photo orientation.

## 2026-08-09 - Phase 3 V1-A fixture-only rescan and capture-cancellation repair

Scope: Foundation-only fixture rescan proposal/acceptance, app fixture provider
and review flow, sidecar resource/PBX wiring, host oracle, and four bounded
capture hardening repairs. No live rescan registration, ARWorldMap persistence,
additional camera/AR session, raw-mesh collection, viewer, CloudKit, or export
format work was added.

The governing safety clause is: “A rescan candidate is valid only if one of
these registrations is proven: 1. continuous capture in the original app-owned
ARSession, or 2. successful relocalization against a recorded ARWorldMap.” V1
production does not meet either condition: final capture uses
`stop(pauseARSession: true)` and no world map is recorded. Its provider is
therefore hard-unavailable and creates no camera/AR work. Only the explicit
`--use-deterministic-rescan-fixture` test route loads the stable sidecar.

Focused XCTest contracts were authored for the Core proposal engine before its
production source: exact base/candidate bijection, deterministic digest under
base/match/candidate order changes, source/provenance/geometry validation
(including finite usable affine candidate transforms with a non-singular basis), tamper,
stale/double acceptance, immutable parent bytes, photo copying, and
initial→rescan→revert lineage. App/XCUITest contracts cover production
unavailability and fixture preview, Undo, Accept, and Revert. They are authored
but unexecuted because this Windows host has no Swift toolchain, Xcode,
Simulator, or Apple SDK.

The accepted fixture path reloads the package and recomputes the proposal under
the existing same-process root lock. It preserves app-owned base element IDs,
uses candidate geometry/provenance only, preserves annotations/measurements/
photos, labels measurements unchanged and unrevalidated, and appends exactly
one immutable `.rescan` child with a deterministic-fixture evidence plan that
contains six explicit unavailable artifacts and no evidence directory. Generic
public `.rescan` append is rejected. Undo calls no store API and allocates no
revision ID. Candidate additions/deletions, wrong fixture/frame/proof,
layer/kind mismatch, duplicate mappings, nonfinite/invalid candidate geometry,
and tampering fail closed. This is not mesh fusion or a live registration claim.

The bounded capture repairs add an explicit reducer GPS-cancel effect on live
termination, cancellation/attempt/phase guards before queued camera, start,
GPS, processing, and photo dependency calls, a synchronous queued-effect fence
before cleanup, stale one-shot Core Location completion as nonfatal no-fix, and
a fake final-end cleanup-retry contract. A delayed GPS test resolves a late
location after termination and asserts it cannot attach or create a package.

Commands run after the source, PBX, verifier, and documentation changes:

    python -B Scripts/verify_xcode_scaffold.py
    python -B -c "standard-library JSON/plist/PNG parse"
    PowerShell cache, mojibake, absolute-path/credential, and forbidden-rescan scans
    git -c safe.directory=C:/room-scanner/room-scanner diff --check
    git -c safe.directory=C:/room-scanner/room-scanner status --short --untracked-files=all

Raw host results:

    static structure passed
    evidence limitation: static host checks only; Phase-3 V1-A verifies fixture-only rescan source/PBX wiring and the compile-intended Apple capture path, but no Xcode build, Swift tests, Simulator, device, LiDAR registration, ARWorldMap relocalization, CloudKit, or export inspection was performed.
    fixture JSON parsed: 8 files
    plist parsed: 2 files
    fixture PNG signature parsed: true
    python cache scan: none
    mojibake scan: none
    source absolute-path/credential scan: none
    rescan forbidden-implementation scan: none
    diff --check: no output / success

The successful verifier run also executed in-memory negative controls for
broken local-package wiring, duplicate XCTest classes, Phase-2 evidence and
capture barriers, removed queued-effect cancellation, removed unproven
registration rejection, and a weakened production rescan gate. Each would make
the validator fail if its source contract were removed. This establishes only
the static oracle's sensitivity.

Still open: macOS/Xcode must compile all new Swift sources and exact RoomPlan/
ARKit APIs, Simulator must execute the authored deterministic XCUITest flows,
and physical LiDAR iPhone/iPad tests must prove real capture, session-final-end
timing, reference photos, optional mesh behavior, and a production continuous-
session or ARWorldMap-relocalization registration before any live master rescan
is enabled.

## 2026-08-09 - Phase 4 saved-room viewer and immutable editor checkpoint

Scope: saved normalized-room viewing and copy-on-write semantic editing only.
No capture, live AR viewer, mesh fusion, native USDZ rendering, CloudKit, or
export behavior was added. Focused XCTest/XCUITest contracts were authored
before the implementation work, but were not executed: this Windows host has
no Swift toolchain, Xcode, Apple SDK, Simulator, or device.

The Core contracts cover backward-compatible spatial annotation/measurement
documents, finite and anchored spatial validation, camera presets/clamps and
incremental orbit inputs, first-person no-clip movement, copy-on-write element/
manual-object/annotation/measurement/photo edits, non-yaw transform-basis
preservation, expected-head rejection, fault/retry, parent-byte immutability,
and photo/evidence/future-attachment carry-forward. App contracts cover the
pure scene plan and a controller-backed optimistic edit. UI contracts cover
viewer controls, explicit no-clip disclosure, a Save that persists a typed
label without a separate Apply tap, Cancel, and invalid pending form input that
must not create a revision.

The iOS viewer source is deliberately `ARView` `.nonAR` with automatic session
configuration disabled, an explicit `PerspectiveCamera`, cached scene-plan
rebuilds, and separate visibility roots. It has no AR-session run/configuration
or camera-request path. RealityKit API compilation/rendering is still a named
macOS/Xcode gate. The editor only sends an in-memory payload to the locked
store-owned optimistic commit; Save advances the head with a new immutable
`.edit`, while the prior revision remains unchanged.

MockRoom-v1 was enriched without changing its stable project/revision/element
IDs or seven-document layout: it now has transforms/polygons, an anchored note,
paired measurement endpoints, and a photo pose marker. The deterministic
bundle PNG is deliberately staged both as the thumbnail and as the revision
photo asset on explicit Save; it is not a live camera artifact.

Commands run after Phase 4 source, PBX, verifier, fixture, and documentation
updates:

    python -B Scripts/verify_xcode_scaffold.py
    python -B - < standard-library fixture JSON/plist/PNG probe
    PowerShell cache, mojibake, absolute-path/credential, and viewer AR/camera scans
    git -c safe.directory=C:/room-scanner/room-scanner diff --check
    git -c safe.directory=C:/room-scanner/room-scanner status --short --untracked-files=all

Raw host results:

    static structure passed
    evidence limitation: static host checks only; Phase-4 verifies fixture-backed viewer/editor source/PBX wiring, non-AR source guards, and compile-intended Apple capture/rescan paths, but no Xcode build, Swift tests, Simulator, RealityKit render, device, LiDAR registration, ARWorldMap relocalization, CloudKit, or export inspection was performed.
    fixture JSON parsed: 8 files
    plist parsed: 2 files
    fixture PNG signature parsed: true
    python cache scan: none
    mojibake scan: none
    source absolute-path/credential scan: none
    viewer forbidden AR/camera scan: none
    diff --check: no output / success

The host verifier's in-memory negative controls now also remove the optimistic
edit expected-head guard, parent-asset carry-forward call, or `.nonAR` camera
mode; each mutation is required to produce a static contract error. This proves
the narrow source oracle is sensitive to those omissions, not that Apple APIs
compile or run.

Open gates: a macOS iOS-17-or-later Xcode build must compile the exact
RealityKit `ARView`, `PerspectiveCamera`, entity-child cleanup, mesh-box, and
transform APIs. Simulator must execute all authored viewer/editor tests. A
physical iPhone and iPad run must assess non-AR rendering, Dynamic Type/layout,
gesture behavior, and package edit recovery. No Apple-platform claim is made
from this checkpoint.

## 2026-08-09 - Phase 5 head-revision export checkpoint

Scope: bounded head-revision materialization, deterministic ZIP32 STORE,
manifest/source-map closure, UIKit-derived/share wiring, marker-proven export
lease recovery, PBX/test wiring, and host-static verification. This is not a
backup or full-history archive. No Phase 6/cloud behavior was added.

The store-owned export path reloads and validates the expected head under the
same-process package lock, streams a deep copy into an external owned workspace,
and releases the lock before derived work. It excludes the project manifest,
prior revisions, pending/ownership records, package exports, and unreferenced
files. Exported metadata, revision, and photos JSON use rewritten app-owned
paths; `source-map.json` records project-root versus revision-root references.
The tests include a scope-collision control so equal relative names cannot map
across authority roots.

The final ZIP permits at most 4096 entries. Materialization reserves the two
required derived entries and `manifest.json`, so it permits at most 4093 source
entries. Focused Core contracts cover that arithmetic, the injected ZIP boundary,
bounded CRC/SHA streaming, post-preflight mutation, source-package immutability,
attachments, unavailable/not-requested evidence, and a complete unique
`requestedOutputs` closure. App contracts cover retained share leases, combined
export/cleanup failure retry, source-reference decode, and marker-valid direct
orphan recovery while preserving unmarked lookalikes and links. These XCTest and
XCUITest sources are authored but were not executed because this host has no
Swift toolchain, Xcode, Apple SDK, Simulator, or device.

Commands run:

    python -B Scripts\verify_xcode_scaffold.py
    python -B - < standard-library fixture JSON/plist/PNG probe
    PowerShell recursive __pycache__/pyc/pyo scan
    rg source absolute-path/credential scan
    rg stale Phase-5 ZIP/defer wording scan
    python -B - < mojibake codepoint scan
    git -c safe.directory=C:/room-scanner/room-scanner diff --check
    git -c safe.directory=C:/room-scanner/room-scanner status --short --untracked-files=all

Raw host results:

    static structure passed
    evidence limitation: static host checks only; Phase-5 verifies fixture-backed head-export source/PBX wiring, deterministic ZIP/source-reference/lease contracts, and compile-intended UIKit/Apple capture/rescan paths, but no Xcode build, Swift tests, Simulator, RealityKit render, device, LiDAR registration, ARWorldMap relocalization, CloudKit, ZIP consumer inspection, PNG/PDF rendering, native USDZ export, or system share handoff was performed.
    fixture JSON parsed: 8 files
    plist parsed: 2 files
    fixture PNG signature parsed: true
    python cache scan: none
    source absolute-path/credential scan: none
    stale Phase-5 export wording scan: none
    mojibake codepoint scan: none
    diff --check: no output / success

The verifier also executes in-memory negative controls that remove the export
expected-head guard, outbound JSON rewrite, marker-proven cleanup, ZIP second-
pass equality, no-overwrite partial creation, final ZIP entry cap,
requested-output closure, or UIKit share-bridge boundary. Each must make the
static contract checker fail. This establishes static-oracle sensitivity only.

Still open: macOS/Xcode must compile and run the portable/app/UI test suites;
independent ZIP readers, Apple Files/Archive Utility, and Windows Explorer must
inspect a produced archive; UIKit must render the PNG/PDF and complete/cancel a
share sheet; and physical iPhone/iPad tests must inspect native USDZ when
present and marker-lease recovery. No archive was produced or independently
inspected on this Windows host.

## 2026-08-09 - Phase 6 optional private backup/recovery checkpoint

Scope: Foundation-only full-project snapshot/archive/recovery contracts;
explicit local CloudKit consent, isolated private-zone/CKAsset transport,
marker-owned backup scratch, app/UI/PBX/test wiring, and host-static checks.
This is conservative manual backup and recovery, not synchronization. Local
SwiftData remains explicitly `groupContainer: .none` and
`cloudKitDatabase: .none`.

The Core archive path covers the package manifest, metadata, all immutable
revisions, required v2 revision ownership records, and validated owned assets
while excluding links, special files, exports, pending, staging, and scratch
artifacts. Its canonical manifest is byte-bound to a deterministic snapshot ID.
Recovery performs bounded strict ZIP checks before isolated package validation;
an absent project restores exactly, an identical snapshot is a no-op, and a
divergent project requires explicit Recover as Copy. The copy rewrites all
project-ID-bearing documents while retaining revision IDs, lineage, and asset
bytes.

Cloud use is disabled by default. Enabling the preference does not contact
CloudKit; Check, List, Back up, and Recover are explicit operations. The only
CloudKit source uses an exact operator-supplied container identifier, private
zone `RoomScanStudioBackupsV1`, record type `RSSProjectBackupV1`, one
content-addressed `CKAsset`, individual bulk-operation Results, and
`.ifServerRecordUnchanged`. There is no committed entitlement, development
team, profile, guessed container, or `CKContainer.default()` fallback. Listing
retains no more than 200 valid records and counts/skips no more than 200
malformed successful descriptors, stopping paging at either cap and disclosing
that additional records were not loaded.

Authored XCTest/XCUITest contracts include archive determinism/full-history
closure, CRC/digest/manifest/ZIP-closure/canonical-byte failures, v1 ownership
compatibility, exact/no-op/copy recovery, explicit consent and retries,
bounded listing, cleanup retry, and explicit fake UI backup/recovery actions.
They were not executed on this host.

Commands run:

    python -B Scripts\verify_xcode_scaffold.py
    python -B -c <standard-library fixture JSON/plist/PNG probe>
    PowerShell recursive __pycache__/pyc/pyo scan
    python -B - <mojibake, source absolute-path, and credential scans>
    rg CloudKit/signing forbidden-source scan
    git -c safe.directory=C:/room-scanner/room-scanner diff --check
    git -c safe.directory=C:/room-scanner/room-scanner status --short --untracked-files=all

Raw host results:

    static structure passed
    evidence limitation: static host checks only; Phase-6 verifies fixture-backed prior-phase wiring plus Core full-project backup/recovery, strict ZIP/manifest/ownership boundaries, explicit local CloudKit consent/configuration, marker-owned scratch, and compile-intended private-zone/CKAsset source paths, but no Xcode build, Swift tests, Simulator, RealityKit render, device, LiDAR registration, ARWorldMap relocalization, CloudKit development-container call, entitlement/profile, CKAsset upload/download, ZIP consumer inspection, PNG/PDF rendering, native USDZ export, or system share handoff was performed.
    fixture JSON parsed: 8 files
    plist parsed: 2 files
    fixture PNG signature parsed: true
    python cache scan: none
    mojibake scan: none
    source absolute-path scan: none
    credential scan: none
    cloud/signing forbidden-source scan: none
    diff --check: no output / success

Open gates: macOS/Xcode must compile the isolated CloudKit API spellings and
execute the authored Swift/XCTest/XCUITest suites. A signed development
container must prove account state, missing-zone read behavior, explicit upload
and idempotency, retry/cancellation lookup, CKAsset size acceptance and bounded
download copy, exact/copy recovery, and cleanup retry. The local 512 MiB bound
does not assert Apple accepts a CKAsset of that size. No CloudKit call,
entitlement/profile, device, Simulator, ZIP consumer, or share-sheet behavior
was exercised on this Windows host.

### Phase-6 availability follow-up: bounded malformed backup records

The CloudKit list adapter now isolates a successful record only when its
descriptor fails local validation: valid descriptors remain listable, while a
bounded skipped-malformed count is published and visibly disclosed. A per-record
CloudKit `Result.failure` still maps to a failed explicit List action. Pagination
stops as soon as either the 200 valid-record or 200 malformed-record
representation is full, so it does not fetch a further page merely to discard
it. The canonical full-backup archive mapping is also now enforced as sequential
app-owned `package/files/file-####.<safe-ext>` names at both build and recovery;
the signed package-relative mapping remains the restoration authority.

Additional authored, unrun contracts cover valid-plus-malformed publication,
bounded paging, failure preservation, and build/recovery rejection of a forged
noncanonical archive path. `python -B Scripts\verify_xcode_scaffold.py` passed
after these source/verifier mutations. This remains host-static evidence only;
no CloudKit call or Swift/Xcode test execution occurred.

## 2026-08-09 - Phase 7 release/accessibility/CI checkpoint

Scope: release build substitutions, a mechanically resized opaque RGB AppIcon,
required-reason privacy manifest entries, semantic adaptive palette/action-row
source contracts, authored Dynamic Type UI test coverage, a pure dynamic
simulator selector, pinned macOS CI workflow, and release operating documents.

Commands run for this checkpoint:

    python -B Scripts\select_simulators.py --self-test
    python -B Scripts\verify_xcode_scaffold.py
    python -B -c <JSON/plist/PNG IHDR probe>
    PowerShell cache/mojibake/absolute-path/credential scans
    git -c safe.directory=C:/room-scanner/room-scanner diff --check
    git -c safe.directory=C:/room-scanner/room-scanner status --short --untracked-files=all

Raw host results:

    simulator selector self-test passed
    Phase-7 mutation controls detected: contrast, workflow pin, dark context, PNG truncation
    Privacy Policy HTTPS-guard mutation detected
    Privacy Policy build-setting channel parsed: blank default in Debug and Release
    static structure passed
    fixture JSON parsed: 8 files
    plist parsed: 2 files
    AppIcon PNG IHDR parsed: 1024x1024, 8-bit RGB, opaque
    python cache scan: none
    mojibake scan: none (master-plan file excluded)
    source absolute-path scan: none
    credential scan: none
    diff --check: no output / success
    git status: fresh scaffold files are untracked; no staging/commit occurred

The static verifier also executes in-memory negative controls for a reduced
contrast literal, an unpinned checkout action, fixed-dark palette misuse, and
truncated/corrupt icon PNG chunks. That proves oracle sensitivity only.

The parsed privacy manifest reflects the current unsigned-off empty
collected-data configuration only. Distribution remains blocked until the
Account Holder records either its private-only rationale or the applicable
four-category disclosure and Linked determinations.

The same release block now applies to the operator-owned
`ROOMSCANSTUDIO_PRIVACY_POLICY_URL`: the host contract accepts only a strict
absolute HTTPS value at runtime, and a blank or unresolved build setting is
shown as **Privacy Policy not configured for this build** rather than a
fabricated link. No owner-approved URL exists in this repository.

Authored, unrun app/UI contracts cover resolver rejection of blank, unresolved,
HTTP, credential-bearing, fragmented, and malformed values; valid HTTPS
acceptance; and the Home settings absence state. Swift/XCTest/XCUITest has not
run on this host.

At this checkpoint the Phase 7 CI workflow was authored but had not run. No
Swift/Xcode/Simulator/device/CloudKit/export/share test had run on this Windows
host. macOS CI,
private development-container, App Store privacy report/answers, asset catalog,
Accessibility Inspector, and physical iPhone/iPad validation remain open gates.

## 2026-08-10 - Complete hosted Xcode and Simulator matrix

Scope: the complete pinned GitHub Actions workflow at commit
`aa18d6bbedfc4525208653a330dfe216636f5b01` after the final capture, library,
cloud-settings, accessibility-selector, and asynchronous UI-test reliability
repairs.

Authoritative run:

- https://github.com/PhilipN27/room-scanner/actions/runs/31359458769
- Job: `Static, package, build, and UI tests` (`93365277913`)
- Result: `success`
- Runner: macOS 15.7.7, Xcode 16.4 (`16F6`), iOS SDK 18.5
- Dynamically selected destinations: iPhone 16 and iPad (10th generation),
  each using the installed iOS 26.2 Simulator runtime

Observed green steps:

1. Host structural verifier and pure simulator-selector self-test.
2. Portable `RoomScanCore`: 122 tests, 0 failures.
3. Local Swift package resolution and unsigned generic iOS application build.
4. iPhone: 62 app tests and 25 UI tests, 0 failures; `TEST SUCCEEDED`.
5. iPad: 62 app tests and 25 UI tests, 0 failures; `TEST SUCCEEDED`.
6. XCTest result artifact upload.

This supersedes the preceding Phase-7 statement that the workflow had not run.
It is real macOS/Xcode/Simulator evidence, but it is not physical RoomPlan or
LiDAR evidence. Still open: Apple signing/archive validation; an owner-approved
privacy-policy URL and App Store Connect decisions; physical LiDAR iPhone/iPad
capture and permission paths; Accessibility Inspector/VoiceOver review;
CloudKit development-container account, upload, listing, recovery, cancellation,
and service-limit checks; independent ZIP/USDZ/PNG/PDF inspection; and system
share completion/cancellation.

## 2026-08-11 - Photoreal colored-mesh redesign

Scope: the approved photoreal colored-mesh design, including projection and
visibility math, frame analysis and calibration, deterministic texture baking,
mixed textured/fallback rendering, v3 derived caches, capture schema v3, and
the associated physical-device test contracts.

Focused TDD evidence:

- New projection, frame-analysis, visibility, coverage-fill, texture-baker,
  photoreal-cache, and colored-preview tests first failed against missing or
  incorrect production behavior, then passed after the corresponding changes.
- Safe mutation controls detected affine instead of reciprocal-depth
  interpolation, a reduced photometric-overlap floor, a relaxed coverage depth
  guard, a relaxed high-confidence LiDAR tolerance, disabled atlas dilation,
  bypassed sRGB decoding, non-Euclidean frame scoring, and disabled full-size
  checkerboard atlas sampling. Each live implementation was restored and its
  focused test rerun green.
- Restored focused RoomMesh sweep: 37 tests, 0 failures.

Fresh local verification:

1. Complete portable `RoomScanCore`: 160 tests, 0 failures.
2. Final iOS Simulator app-unit target: 86 tests, 0 failures; `TEST SUCCEEDED`.
3. Full iOS Simulator scheme: all 86 app tests passed; the 25-test UI target
   recorded one timing-sensitive failure in the pre-existing editor revision
   assertion (`revision-001` observed before `revision-002`). The exact failed
   UI test was rerun without code changes and passed, 1 test, 0 failures.
4. Unsigned generic iOS device build: `BUILD SUCCEEDED`.
5. Built-product byte inspection found `room_mesh_textured_fragment`,
   `scene-mesh-photoreal-v3`, `texture_valid`, and `exposureBias` in the device
   application binary.
6. Final whitespace, diff, and repository-status inspection completed without
   staging, committing, pushing, or opening a pull request.

These are source/build/Simulator results only. Still open and intentionally not
claimed: LiDAR-device subpixel RGB registration, 5 mm seam review, scan-health
latency and memory targets, thermal behavior, and photo-level visual quality.
The physical-device protocol and release gate remain in
`Docs/real-device-test-plan.md` and `Docs/release-checklist.md`.

## 2026-08-11 - Colored-mesh first-open hang regression

The first implementation built texture charts by comparing every projected
face against every other projected face. A focused 6,000-face regression took
8.13 seconds and failed its two-second boundedness oracle. Edge-indexed chart
construction reduced the same focused run to 0.03 seconds while preserving the
connected-chart/opposite-winding fixture.

Atlas padding was also changed from full `SIMD3<Double>` and native-`Int`
snapshots on every dilation pass to normalized linear UInt16 channels, Int32
owners, and deterministic frontier expansion. Negative controls proved the
chart-adjacency and compact-dilation tests fail when their live behavior is
neutralized.

Fresh restored verification: 9 texture-baker tests passed; complete
`RoomScanCore` passed 162 tests; the focused colored-mesh Simulator target
passed 5 tests; the complete RoomScanStudio app-unit target passed 86 tests;
and the unsigned generic iOS device build succeeded. A real captured room on a
physical LiDAR device remains the final latency and peak-memory oracle.

## 2026-08-11 - Measured colored-mesh progress and recovery UX

Scope: accurate measured progress for colored-mesh generation, cancellation,
30-second no-work detection, actionable failures, recoverable warnings, retry,
and stable accessibility wiring. The renderer alone publishes 100 percent so
the bar cannot claim completion before the textured mesh is ready.

Focused TDD evidence:

- Progress phase mapping, monotonic event sequencing, uncached and cached loader
  progress, cancellation without cache publication, recoverable fallback,
  controller completion ownership, stall timing, actionable errors, and stable
  accessibility identifiers each failed against absent or incorrect behavior
  before their production changes passed.
- Safe mutation controls changed the 30-second threshold to 31 seconds and
  prevented renderer readiness from reaching 100 percent. Both focused tests
  failed for the intended reason; the live behavior was restored and the
  surrounding viewer tests rerun green.
- Core atlas dilation work reporting and cancellation first failed against the
  old non-reporting signature, then passed with the cancellable implementation.

Fresh local verification:

1. Complete portable `RoomScanCore`: 163 tests, 0 failures.
2. Final iOS Simulator app-unit target: 94 tests, 0 failures, including 13
   `RoomMeshViewerAppTests`; `TEST SUCCEEDED`.
3. Full iOS Simulator scheme before the final accessibility-identifier-only
   correction: 93 app tests and 25 UI tests, 0 failures; `TEST SUCCEEDED`.
   After that correction, the focused identifier regression passed and the
   complete 94-test app-unit target passed as recorded above.
4. Final unsigned generic iOS device build with signing disabled:
   `BUILD SUCCEEDED`.
5. Final device-product inspection found `room_mesh_textured_fragment`,
   `scene-mesh-photoreal-v3.json`, `meshViewer.progress`,
   `meshViewer.percent`, `meshViewer.stall`, and `meshViewer.retry` in the
   application binary.
6. Final whitespace, diff, and repository-status inspection completed without
   staging, committing, pushing, or opening a pull request.

The Simulator cannot establish real-room progress pacing, cancellation latency
under device load, LiDAR registration, memory/thermal behavior, seam quality,
or photo-level appearance. Those remain physical-device gates in
`Docs/real-device-test-plan.md` and `Docs/release-checklist.md`.

## 2026-08-11 - Large-room colored-mesh analysis optimization

Scope: remove redundant linear-light conversion during 1,024-pixel sharpness
analysis and avoid exhaustive sample scans between photograph pairs that cannot
share the required photometric overlap. Frame eligibility, the 128-sample
threshold, robust ratios, calibration objective, image bounds, visibility,
atlas resolution, and cache format remain unchanged.

Focused red/green evidence:

- The original 1,024 x 768 sharpness workload took 0.90 seconds and failed its
  0.60-second core-operation bound. A 256-entry immutable sRGB-byte lookup and
  one-pass luminance buffer made the focused test pass. All 256 encoded values
  match the explicit sRGB transfer function within `1e-15`, and buffered
  sharpness matches the direct repeated formula within `1e-15`.
- The original 192-frame, 4,096-samples-per-frame unrelated-view calibration
  workload took 4.83 seconds and failed its two-second initial bound. Exact
  sample-range pruning plus a deterministic inverted occurrence index reduced
  the restored test to approximately 0.50-0.62 seconds under its final
  one-second bound. Existing robust-overlap, gain-clamp, anchor, and
  disconnected-frame tests remain green.
- Mutation controls replaced buffered sharpness with repeated nonlinear
  conversion (1.06 seconds, focused failure) and forced disjoint frames into
  the occurrence index (1.93 seconds, focused failure). Both optimized paths
  were restored and the complete frame-analysis suite passed 10 tests.

Fresh local verification:

1. Complete portable `RoomScanCore`: 167 tests, 0 failures.
2. Full iOS Simulator scheme: 94 app tests and 25 UI tests, 0 failures;
   `TEST SUCCEEDED`.
3. Final unsigned generic iOS device build with signing disabled:
   `BUILD SUCCEEDED`.
4. Device-product symbol inspection found
   `RoomMeshFrameAnalysis.luminanceSharpness`,
   `RoomMeshFrameAnalysis.solvePhotometricCalibration`, and
   `RoomMeshColor.sRGBToLinear`, plus `room_mesh_textured_fragment`,
   `scene-mesh-photoreal-v3.json`, and `meshViewer.progress`.
5. Final whitespace, diff, and repository-status inspection completed without
   staging, committing, pushing, or opening a pull request.

Host timing proves the redundant-work regressions and their local improvement;
it does not prove wall-clock speed, memory, or thermal behavior on a LiDAR
device. The updated physical-device plan requires a same-bundle phase-by-phase
comparison on the minimum supported device.

## 2026-08-11 - Adaptive background colored-mesh processing

Scope: one app-owned coloring worker, iOS 26 continued-processing admission,
foreground fallback, measured system progress, generation-scoped background
notifications, durable derived-state recovery, notification routing, and
viewer-independent progress/cancellation UI.

Focused TDD evidence:

- Capability, notification milestone, generation, atomic-record, recovery,
  one-worker, detach, expiration, cache-publication, relaunch, submission
  fallback, and cache-ready attachment tests first failed against missing or
  incorrect behavior and then passed after the corresponding production work.
- Mutation controls proved the 50-percent boundary, viewer-detach ownership,
  cache-publication success guard, and delivered-active-task recovery guard are
  exercised. Each focused test failed with its live guard neutralized, then
  passed after restoration.
- Final restored `RoomMeshColoringJobTests`: 14 tests, 0 failures.

Fresh local verification:

1. Complete portable `RoomScanCore`: 172 tests, 0 failures.
2. Full iOS Simulator scheme on iPhone 16 Pro / iOS 26.3.1: all 108 app tests
   passed; 24 of 25 UI tests passed. The sole failure was the existing
   capture-discard navigation timing assertion. Its exact test was rerun
   unchanged after removing disposable DerivedData that had filled the host
   volume and passed, 1 test, 0 failures.
3. Unsigned generic iOS device build with signing disabled: succeeded.
4. Built-product inspection found the wildcard continued-task identifier,
   `RoomMeshColoringJobCoordinator`, notification adapter/milestone symbols,
   `Room coloring is halfway done`, `room_mesh_textured_fragment`, and the
   `scene-mesh-photoreal-v3` asset names. Source/configuration inspection found
   no background-GPU resource request or entitlement.
5. Final whitespace, scoped diff, capture-ordering, and repository-status
   inspection completed without staging, committing, pushing, or opening a
   pull request. JPEG quality remains unchanged, and reconstruction remains
   enabled before scene depth is added after the observed mesh-anchor gate.

These results prove local policy, persistence, integration, Simulator UI, and
delivery wiring only. Scheduler admission, sustained background execution,
system progress UI, notification timing, force-quit behavior, battery/thermal
behavior, LiDAR registration, scan health, and photo-level quality remain the
physical-device gates in `Docs/real-device-test-plan.md`.

## 2026-08-12 - AI redesign platform Slice 0

Scope: feasibility and contract inventory, five strict v1 contract families,
malformed/cross-version fixtures, threat model, and a conditional hosted-service
ADR. No hosted service, account, credential, endpoint, entitlement, upload,
billing path, or production infrastructure was created. Private CloudKit
backup remained separate from future professional sync.

The required baseline was not initially green: static expectations were stale,
the project carried a team identifier, the masthead used a fixed display size,
and existing UI checks had off-screen/timing failures. Those baseline issues
were repaired without changing the redesign product boundary. A detached
worktree at exact commit `362c8cd862f38b1d159647d901ba75c6ef749efd`
contains the repairs but no redesign source, fixtures, or tests. Its final
oracles were:

1. Static verifier and simulator-selector self-test passed.
2. Portable `RoomScanCore`: 178 tests, 0 failures.
3. iPhone 16 Pro / iOS 26.3.1 Simulator: 120 app + 25 UI tests, 0 failures.
4. iPad (10th generation) / iOS 26.3.1 Simulator: 120 app + 25 UI tests,
   0 failures.
5. Exact package resolution and unsigned generic-device build succeeded with
   0 errors; the build input, objects, and linked symbols contain no redesign
   contract. The integrated build is the positive artifact control.

This proves baseline-source independence retrospectively. It is not rewritten
as a claim that the initially failing baseline passed earlier in wall-clock
time.

Focused redesign TDD first failed for absent types, then for unsupported source
schemas, canonical slash escaping, unsafe paths, missing Concept Set content
identity, duplicate JSON members, case/Unicode path aliases, and a filename-
only portal download description. Restored guards reject those cases before
typed materialization and validate actual bounded portal package archives.
Safe live mutations proved raw-default exclusion, exact AI/sync ledgers,
portal allowlisting, Concept attachment identity, and top-level decoder
protection are exercised. Final focused result: 27 tests, 0 failures.

The guest/offline oracle now combines two controls. An in-process iPhone
Simulator test bootstraps the real app environment and completes simulated
capture, explicit Save, local load/edit, actual legacy export preparation, and
lease cleanup; it passed 1/1. An explicit fail-fast transport catches a
deliberately injected HTTP request. Because global `URLProtocol` registration
did not intercept new default/ephemeral sessions on this Simulator, the static
production-boundary oracle separately rejects HTTP/auth/hosted clients and a
memory-only injected `URLSession` proves that detector fails closed. Future AI
package/import and physical Share Sheet paths are not claimed.

Fresh final integrated verification:

1. Static verifier, selector self-test, SDK arm64 iOS 18 type-check, and
   `git diff --check`: passed.
2. Complete portable `RoomScanCore`: 205 tests, 0 failures; focused redesign
   subset: 27/27.
3. iPhone 16 Pro / iOS 26.3.1 Simulator: 121 app + 25 UI tests, 0 failures;
   `/private/tmp/roomscanstudio-ai-redesign-final4-iphone.xcresult`.
4. iPad (10th generation) / iOS 26.3.1 Simulator: 121 app + 25 UI tests,
   0 failures;
   `/private/tmp/roomscanstudio-ai-redesign-final4-ipad.xcresult`.
5. Exact package resolution and unsigned generic-device build succeeded with
   0 errors. The build Swift file list and object output contain
   `RoomRedesignContracts`; linked symbols include the AI-package validator and
   portal snapshot types.
6. Same-family contract, security, integration, and final sign-off reviews
   ended with no high- or medium-severity finding. This got no cross-model pass.

An earlier full iPhone run was a useful red control: its long metadata lifecycle
completed after 64.096 seconds but exceeded the generic one-minute test
allowance; another two-launch test transiently failed app termination before an
automatic retry. The repaired focused pair passed, then both final full
matrices passed. Superseded in-flight Xcode runs were interrupted only after
later evidence changes; their resolved process trees exited and orphan checks
were clean.

Installed declarations and builds are not physical-device or hosted-service
evidence. RoomPlan/ARKit/LiDAR behavior, Face ID/passcode states, Share Sheet
destinations and lifecycle, hosted identity/authorization/revocation/deletion,
and representative operating cost remain explicit gates in the real-device
plan, release checklist, threat model, and ADR.

## 2026-08-12 - AI redesign platform Slice 1

Scope: additive spatial-truth/orientation v2 contracts, six deterministic
canonical cameras, Stage/Renovate/Reimagine intent and per-feature permissions,
Concept Set provenance, provider-neutral orientation readiness, nine semantic
presentations, and local property containers. Companion documents remain
separate from authoritative packages; existing revisions and fixtures are not
rewritten. No Slice 2 quality work or hosted workflow was added.

Red-green proof began with missing production APIs, then pinned the restored
canonical-camera digest at
`46c43c43604edf57dc8c35dc20ec8cef461ca9f3ce2b8249838d8ed733937edb`.
Focused Slice 1 Core passed 12/12; complete Core passed 217/217. Neutralizing
the live suggested-orientation guard made the intended negative test fail with
`XCTAssertThrowsError failed: did not throw an error`; restoring the guard made
all 8 surrounding spatial tests pass.

Fresh final local verification:

1. iPhone 16 Pro / iOS 26.3.1 Simulator: 123 app + 27 UI tests, 0 failures;
   `/private/tmp/RoomScanStudio-Slice1-iPhone-isolated-final-20260812-1855.xcresult`.
2. iPad (10th generation) / iOS 26.3.1 Simulator: 123 app + 27 UI tests,
   0 failures;
   `/private/tmp/RoomScanStudio-Slice1-iPad-isolated-final-20260812-1911.xcresult`.
3. The focused screenshot matrix passed on both form factors and retained all
   eight light/dark/default/accessibility attachments after a nonblank-frame
   oracle. Visual critique confirmed all nine semantic roles differ by name,
   symbol, border/pattern, selection treatment, accessibility text, and color.
4. Exact package resolution and the unsigned generic iOS build succeeded.
   Device-build inputs, objects, schema strings, and demangled symbols prove
   the new Core and app sources were delivered.
5. Static verifier and its hosted-client/weakened-guard controls, simulator
   selector self-test, guest offline oracle, and `git diff --check` passed.

One connected iPhone 17 Pro was unavailable and no physical iPad was present.
RoomPlan/ARKit/LiDAR suggestion quality and coordinate conventions therefore
remain unverified under the exact Slice 1 protocol in the real-device plan.
Slice 1 is locally complete but not complete end to end. This got no
cross-model pass.

## 2026-08-13 - Slice 1 device-discovered orientation-plan parity correction

An iPhone 17 Pro fresh capture proved that the orientation review's top-down
plan was vertically reflected relative to the semantic viewer. The root cause
was a display-only `+Z` convention mismatch; saved RoomPlan transforms were not
mutated. The default plan now uses viewer parity and display-only Rotate 90°,
Mirror, and Reset controls. An optional local presentation transform round
trips in the Slice 1 companion while canonical orientation, cameras, feature
IDs, captured geometry, measurements, evidence, lineage, coordinate epoch, and
revision bytes remain unchanged.

Fresh evidence from the final source state:

1. Complete Core: 220 tests, 0 failures; restored surrounding spatial suite:
   11 tests, 0 failures.
2. Complete app-unit target: 126 tests, 0 failures.
3. Strengthened orientation/property/semantic UI flow passed on iPhone and
   iPad, including rotate, mirror, save, reopen, persisted values, reset,
   property grouping, and all semantic roles.
4. Complete iPhone 16 Pro / iOS 26.3.1 Simulator scheme: 153/153.
5. Complete iPad (10th generation) / iOS 26.3.1 Simulator scheme: 153/153.
6. Package resolution and unsigned generic iOS build passed; built-artifact
   inspection contained `RoomTopDownPresentationTransform` and
   `RoomOrientationPlanDisplayTransform` symbols.
7. Guard mutation: removing the suggested-orientation guard made the focused
   negative test fail with `XCTAssertThrowsError failed: did not throw an
   error`; restoring it made the test pass. Static mutation controls detected
   both a weakened guard and an injected HTTP client. Simulator-selector
   self-test and `git diff --check` passed.
8. The normal static verifier reports only the intentionally local,
   uncommitted `DEVELOPMENT_TEAM` required for physical-device installation.

An earlier full iPad attempt is excluded: the host had only 116 MiB free, Xcode
timed out collecting Simulator diagnostics, and its result writer failed with
an I/O error. Only disposable RoomScanStudio DerivedData created by verification
was removed; the worktree and evidence files were untouched. The clean rerun
with adequate space passed 153/153.

The corrected UI still needs a physical iPhone parity/control/persistence
retest, and all Slice 1 behaviors remain required on a supported physical LiDAR
iPad. The user deferred the Norwalk YMCA example until the whole app is
complete. No Slice 2 code, hosted system, account, upload, or production change
was made.

## 2026-08-13 - AI redesign platform Slice 2

Implemented provider-neutral, revision/epoch-bound quality records for visual
sharpness, spatial/visual coverage, AR tracking, and semantic identification
confidence. The optional immutable-revision report preserves legacy decoding;
post-stop analysis reuses posed keyframes and existing sharpness scoring while
the live path remains scalar/pose-only. The app adds bounded deduplicated
coaching, patterned accessible overlays, advisory Finish review, exact explicit
Save Anyway provenance, and reopened quality summary. The future carrier is a
contract hook only; no Slice 3 archive or hosted route was added.

Red-green and mutation proof: missing APIs failed compilation; the canonical
golden placeholder failed with digest
`f5757df1fc17596c3b3ab47fc63709a4bca2bafd3d5dc48f36990beedd63ab36`.
Neutralizing both weak-Finish/save checks failed the focused coordinator test;
neutralizing required acknowledgement failed the Core throw assertion.
Restored focused tests passed. Static controls detected injected live
`luminanceSharpness` and injected production `URLSession` calls.

Fresh final evidence:

1. Complete Core 230/230; quality tests 10/10; complete app-unit target
   131/131.
2. Complete iPhone 16 Pro / iOS 26.3.1 Simulator scheme 160/160 at
   `/private/tmp/RoomScanStudio-Slice2-iPhone-full.xcresult`.
3. Complete iPad (10th generation) / iOS 26.3.1 Simulator scheme 160/160 at
   `/private/tmp/RoomScanStudio-Slice2-iPad-full.xcresult`.
4. Focused screenshot runs passed with 16 retained images per form factor over
   four states, light/dark, and default/accessibility XXXL Dynamic Type.
5. Exact package resolution, unsigned generic iOS build, built-artifact
   source/schema/symbol inspection, selector self-test, `git diff --check`, and
   all non-signing static checks passed. Branch/HEAD remained exact and the
   staged diff was empty. The ordinary verifier reports only the preserved
   local `DEVELOPMENT_TEAM`.

At this checkpoint, the paired iPhone 17 Pro was unavailable and no physical
iPad was present. Controlled physical Slice 2 iPhone behavior therefore
remained unverified. Physical iPad was owner-waived and explicitly unverified.
The Norwalk YMCA example remained deferred. No external system changed,
nothing was staged or committed, and Slice 3 had not started at this
checkpoint. Full evidence is in
`Docs/evidence/2026-08-13-ai-redesign-slice-2-verification.md`.

## 2026-08-16 - Slice 2 physical-iPhone owner-acceptance reconciliation

The owner accepts Slice 2 on the physical LiDAR iPhone based on direct
observation. The retained physical evidence is limited to three screenshots;
it is not a complete independent artifact/device-metadata matrix for the
seven-case protocol. This records owner acceptance without claiming that exact
region/evidence, Finish, Save Anyway, and reopen results can be independently
reproduced from retained artifacts. The generic `regions` label and repeated
tracking guidance remain known limitations.

Physical iPad remains owner-waived and unverified, not passed or failed. The
Norwalk YMCA example remains deferred until the entire application is complete.
This reconciliation changes documentation only and does not change Slice 2
code. Slice 3 work is governed by
`Docs/superpowers/plans/2026-08-16-ai-redesign-platform-slice-3.md`.

## 2026-08-17 - AI redesign platform Slice 3 (local/Simulator complete)

Slice 3 completes the local/offline AI Room Package, disclosure review, Share
Sheet preparation/cleanup, and revision-bound Concept Set scope. It adds no
hosted provider call, account, upload, direct-chat insertion, or Slice 4 work.

Fresh final local/Simulator evidence is recorded in
`Docs/evidence/2026-08-17-ai-redesign-slice-3-verification.md`:

1. Complete `RoomScanCore` passed 266/266 tests.
2. The complete Xcode scheme passed 219/219 on each iPhone 16 Pro and iPad
   (10th generation) Simulator: 185 app tests and 34 UI tests per form factor.
3. The final focused Slice 3 UI evidence passed 5/5 on each form factor.
4. Deterministic AI-ready and Complete production archives independently
   extracted and closed their canonical manifest, ledger, digest, and source/
   profile bindings before becoming shareable.
5. Concept automatic mapping required an authenticated finalized-package binding
   (the exact local canonical manifest and complete view ledger, not account
   authentication); otherwise it remained manual or unmatched. The local Share
   Sheet lifecycle cleaned only its exact owned lease.
6. The scoped production AIRedesign path has no provider/model/authentication/
   direct-HTTP client. This is not a claim that the entire target is
   network-free: explicit private CloudKit backup remains separately scoped.
7. The known pre-existing ordinary static-verifier exception remains local
   `DEVELOPMENT_TEAM`; it is not a Slice 3 change or release approval.

The supported physical LiDAR iPhone was unavailable, so physical Share Sheet,
Files/AirDrop/external-app handoff, actual device media import, and device
lease-cleanup behavior remain unverified. All physical-iPad checks remain
waived and unverified. Current external-provider behavior, privacy/account
terms, instruction following, and output quality are unverified. Slice 4 and
later checklists remain unchecked.

## 2026-08-19 — Slice 4 professional-service documentation checkpoint

Slice 4 introduces the optional/default-off professional-service foundation;
it does not add Slice 5 project synchronization, Slice 6 portal/publication
product behavior, or Slice 7 production lifecycle/release behavior. The
dedicated evidence ledger is
`Docs/evidence/2026-08-19-ai-redesign-slice-4-verification.md`.

This checkpoint records accepted lane evidence without inventing a whole-slice
completion result:

1. Task 1 authentication/identity/session domain: 97/97.
2. Task 5 focused policy/billing: 73/73; the controller's clean pre-final shared
   service checkpoint was 178/178, superseding the stale 179 count in its
   original report.
3. Task 6 provider/API adapters under Node 24.15.0: 35/35 focused and 205/205
   clean full service, zero failures/suites; typecheck and clean declaration/
   JavaScript build exited 0. Built evidence proved scanner GET 200 → deliberate
   POST 200 with server-derived `apigw:artifact-click-1`, missing Stripe content
   type 400, and 14/14 manifest/OpenAPI parity.
4. The 32 emitted adapter/handler/contract `.js`/`.d.ts` artifacts have
   aggregate SHA-256
   `fca16e9d305ab5f6127516a8f40ef38ab94391f1f7d1e31f770bf073e53f5c30`;
   serialized OpenAPI was 9,398 bytes. Credential/raw-SQL/later-route scans were
   clean.
5. The final compiled-only Cognito mutation bypassed the atomic challenge
   session-issuance port; both focused controls failed (0/2), and a clean build
   restored them. Earlier adapter mutations and red→green outputs remain in the
   Task 6 report.
6. Accepted PostgreSQL 16.13 `0001`–`0006` evidence records 53/53 integration
   cases, 166 malformed auth cases, forced RLS/ACL/pool reuse and 14/14 restored
   auth-persistence mutations. Staged `0007` checkpoints A–D are green, but the
   frozen full catalog/mutation/integration acceptance is pending.
7. Offline infrastructure lane: 56/56 tests, 16/16 mutation restorations, 154
   synthesized resources, 31 outputs and eight inspected Node 24 Lambda assets;
   no AWS call/deployment.
8. iOS professional/default-off lane: 26/26 focused Simulator tests plus clean
   build/artifact inspection. Physical Face ID/passcode remains unverified.
9. CI/static tools: 12/12 unit tests and guest-network/structured-secret scans
   passed; final top-level SBOM/artifact outputs remain pending a frozen run.

No AWS, Apple, Cognito, SES, Stripe, DNS, hosting, email or CloudKit account/
resource was created or changed; no credential was created/rotated; no endpoint
was deployed; no production/shared database or customer/room/biometric/GPS/
billing data was used; and no commit, push, PR or merge occurred. The only
database mutation was the explicitly authorized disposable local PostgreSQL
role/schema/function test work.

Required status at this checkpoint:

- local implementation: **incomplete pending frozen composition/acceptance**;
- local PostgreSQL/integration: **incomplete for the whole slice**;
- non-production provider/infrastructure: **incomplete**;
- physical Face ID: **incomplete**;
- production provisioning/release: **pending**.

Rollback disables `professional_sign_in_enabled`,
`hosted_operations_enabled`, and `publication_enabled`, revokes affected app
sessions and restores approved immutable Lambda aliases while preserving local
packages, AI Room Package export, Concept Sets, legacy export and Share Sheet
behavior. Immediate portal-link revocation remains Slice 6; full deletion/
restore/backup lifecycle remains Slice 7.

## 2026-08-21 — Slice 4 local closure reconciliation

This dated addendum supersedes the 2026-08-19 *current-state* summary without
rewriting its historical commands, counts or hashes. It records only results
supplied by the current controller/authority reviews. Documentation searches
and diff checks are the only commands run for this addendum itself.

### Current verified local lanes

1. Hosted service used Node 24.15.0. From `HostedService`, the clean sequence
   `npm run typecheck && npm test && npm run build` passed: typecheck, **277/277
   tests**, and build. Emitted route inspection found OpenAPI/manifest version
   `roomscan-slice4-routes-v3` with **19 paths / 19 routes**. Accepted proof
   records pre-resolution context clearing. No current aggregate service hash
   is claimed; the final umbrella artifact manifest will provide per-file
   hashes.
2. From `HostedService/db`, the exact accepted command was:

   ```sh
   env PATH=/Users/philipnora/.nvm/versions/node/v24.15.0/bin:/opt/homebrew/opt/postgresql@16/bin:/usr/local/bin:/usr/bin:/bin npm test
   ```

   It passed all **43 commands**, **53/53** integration cases, **14/14** legacy
   mutations and **46/46** `0007` mutations. Catalog proof records seven
   `LOGIN NOINHERIT NOBYPASSRLS` runtime roles and no role-membership/`SET ROLE`
   authority edges. Every disposable cluster reported no surviving process,
   removed its temporary root and rejected TCP. The accepted `0007` SHA-256 is
   `c2a3af7db980d3d32933f008c17da6b68e8bdf94408e10c8bc694c5968841030`.
3. From `HostedService/infra`, the synthetic-only `npm run verify` lane passed
   **103/103** tests and **16/16** restored mutations. Artifact inspection found
   exactly nine manifest assets across **28 files**, complete migration,
   VPC and IAM roots, no orphan/stub markers, and no Slice 7 resources. No AWS
   credential or provider call was used.

### Current immutable hashes

| Item | SHA-256 or exact asset ID |
| --- | --- |
| synthesized template | `488efce8596d921d95b7e1f2d7200b09c2538f66f63c1d82a1271f8e05464f11` |
| assets manifest | `281237aa9507d7cde711628d041b471694c4234b36bb7f019ccc69a705c53848` |
| artifact-inspection evidence | `17c6b87ebc690b26c22d91aaa9bce191d5cb3b12c411e4945d80bb0e0ed10915` |
| migration asset directory | `asset.1b9fa2385d0bf4ba98694e268c7c852a82e6ec6c3047135191e244d6ffc4798a` |
| migration operator index | `c32b3118a9a7bf12557bf22888ff5663aed28d6be097d49239044fa85bf7de2c` |
| migration runner | `4997808a9a8cd13937e6bb7f6f72a414250acde822c651c1f25ebc433da47acf` |
| migration manifest | `26e9cccd080979b3d57d2f88be6debff7184ab1a61f5d1fedf038fb3997c46c9` |
| migration CA bundle | `e5bb2084ccf45087bda1c9bffdea0eb15ee67f0b91646106e466714f9de3c7e3` |
| migration `0001` | `9b4fbd3e2e07c327dcfe226a8de118b789d2ee173c85a2e537dd3c128967264b` |
| migration `0002` | `ad468112d8705b4f96cc9cb4c2f2d4bc01214b01b11bb30b057a9e4ab6dc3187` |
| migration `0003` | `0875c1ac73b6e25207dcf885ef5f8df7ee912d815385519cf7a6b796a9ea0d6a` |
| migration `0004` | `82c11e83e588b964a1dd07c05d1d092f040fe940c92307a7b93cf69b5f583fb8` |
| migration `0005` | `3546e39eb8b8e9685a0c48f418dbcf3b6817666e232ecd2b9d0b412be75f7f29` |
| migration `0006` | `1227036e53acf3709ccb4fa472e2b40a796eb7dcd8083a40304453be3b0e4250` |
| migration `0007` | `c2a3af7db980d3d32933f008c17da6b68e8bdf94408e10c8bc694c5968841030` |

### Pending local proof slots

Current source predicts **266 Core tests** and **259 tests per full iPhone/iPad
Simulator scheme**: 225 app-unit tests, including 32
`ProfessionalBoundaryTests` and eight `MagicLinkCompletionTests`, plus 34 UI
tests. These are source expectations only. Fill these slots only from fresh
commands/xcresults supplied by the controller:

- Core command/result/duration: `PENDING`;
- full iPhone destination, command, count and xcresult SHA-256: `PENDING`;
- full iPad destination, command, count and xcresult SHA-256: `PENDING`;
- 32-test professional-boundary selector/result/xcresult: `PENDING`;
- eight-test magic-completion selector/result/xcresult: `PENDING`;
- DEBUG-only physical harness build/artifact inspection: `PENDING`;
- full umbrella result at `.artifacts/slice4-hosted/verification.json`: `PENDING`;
- `.artifacts/slice4-hosted/sbom.cdx.json` and SHA-256: `PENDING`;
- `.artifacts/slice4-hosted/artifact-manifest.json` and SHA-256: `PENDING`;
- per-step log inventory/digests and current service per-file hashes: `PENDING`;
- separately provisioned cross-model verdict: `PENDING`.

### Formal status and action boundary

1. Local implementation: **pending final proof** listed above.
2. Local PostgreSQL: **complete** for the disposable PostgreSQL scope.
3. Provider/infrastructure: **external evidence pending authorization**.
4. Physical Face ID/passcode: **pending owner worksheet**.
5. Production provisioning/release: **pending by design**.

The repository is not production-ready or release-approved. This
reconciliation performed no AWS, Apple, Cognito, SES, Stripe, DNS, email,
hosting or CloudKit action, used no real customer/room/biometric/GPS/email/
billing data or credential, added no Slice 5 implementation or Slice 7
resource, and made no commit, push, PR or deployment.

## 2026-08-21 — fresh Slice 4 closure evidence follow-up

This follow-up advances only the current local-implementation proof. It
preserves the preceding addendum as the state before these executions.

### Hosted umbrella

Exact repository-root command:

```sh
python3 -B Scripts/verify_slice4_hosted.py \
  --artifacts-dir .artifacts/slice4-hosted-final
```

Result under Node v24.15.0: **exit 0 / PASS, 13 steps**. Generated evidence:

| Artifact | Exact result | SHA-256 |
| --- | --- | --- |
| `.artifacts/slice4-hosted-final/verification.json` | terminal PASS / 13 steps | `52c7bc7dcbb6879b05b2115870cba641f10272e190930a428a315e7fb7a84074` |
| `.artifacts/slice4-hosted-final/sbom.cdx.json` | CycloneDX 1.6; 148 components = 145 libraries + 3 lockfiles | `d0c07261c0149dfa63c1a8083a0247ab64de9f28873151bfec3a4ba7312e175e` |
| `.artifacts/slice4-hosted-final/artifact-manifest.json` | 128 files; secret scan PASS | `99aebd447b5984adb8204ae055298dcae56c3b21b4467bad5d650cee09e380b3` |
| final infrastructure artifact-inspection evidence | template/assets hashes unchanged | `eeb64e6fe51049b9330f04bd2e8215068c33327e77a8ca70770094af9144a762` |

The current template remains
`488efce8596d921d95b7e1f2d7200b09c2538f66f63c1d82a1271f8e05464f11`;
the assets manifest remains
`281237aa9507d7cde711628d041b471694c4234b36bb7f019ccc69a705c53848`.

### Fresh Core

From `RoomScanCore`, the first sandboxed attempt failed only because the sandbox
denied `~/.cache/clang`. The exact same command was then authorized outside that
sandbox and passed **266/266 with zero failures**:

```sh
swift test --package-path . \
  --scratch-path /private/tmp/roomscan-slice4-closure-core \
  --disable-sandbox --no-parallel
```

The initial permission failure is not a product-test failure and is not counted
as a green run.

### Fresh full iPhone Simulator

Exact repository-root command:

```sh
xcodebuild -project RoomScanStudio.xcodeproj \
  -scheme RoomScanStudio \
  -destination 'platform=iOS Simulator,id=B8FBE9EA-81AD-4134-BC1D-A67A7747271E' \
  -derivedDataPath /private/tmp/roomscan-slice4-closure-full-iphone-derived \
  -resultBundlePath /private/tmp/roomscan-slice4-closure-full-iphone.xcresult \
  -clonedSourcePackagesDirPath /Users/philipnora/Library/Developer/Xcode/DerivedData/RoomScanStudio-dkbducgrejgtngdaiombjiuygbrs/SourcePackages \
  -disableAutomaticPackageResolution \
  -onlyUsePackageVersionsFromResolvedFile \
  -parallel-testing-enabled NO test
```

The iPhone 16 Pro Simulator on iOS 26.3.1 build 23D8133 passed **259/259** with
zero failed, skipped or expected tests: 225 app-unit plus 34 UI tests. The
xcresult is
`/private/tmp/roomscan-slice4-closure-full-iphone.xcresult`; its deterministic
manifest SHA-256 is
`fd96cff96dec26c466695745f63cd202f4e69def1ff841af7a3b473bf96dec98`.
The exported tests JSON SHA-256 is
`c0e082197fd690f1fde419e66377146e2f0b7ba89401d834d4641725f6cc0398`.

### Bounded cross-model review

Terra reviewed the service/infrastructure boundary and the iOS/documentation
boundary. Final re-review reported no Critical or Important finding. One
Important worksheet finding was corrected by requiring the exact physical RVI/
`tcpdump` packet capture, owner-controlled positive canary, marked guest window
and cleanup now recorded in `Docs/real-device-test-plan.md`; Terra re-reviewed
that correction. This is bounded cross-model review, not certification or an
independent security audit.

### Remaining local-implementation slots

- full iPad command/result/xcresult and hashes: `PENDING`;
- focused 32-test professional-boundary result/xcresult and hashes: `PENDING`;
- focused eight-test magic-completion result/xcresult and hashes: `PENDING`;
- final DEBUG built-app artifact inspection and hashes: `PENDING`;
- final documentation search/diff closure: `PENDING`.

Formal status 1 therefore remains **local implementation pending final proof**.
Statuses 2–5 are unchanged: local PostgreSQL complete; external provider/
infrastructure evidence pending authorization; physical Face ID/passcode
pending owner worksheet; production provisioning/release pending by design.
No external action, real data, Slice 5 implementation, Slice 7 resource,
commit, push, PR or deployment is claimed, and the repository remains not
production-ready or release-approved.

## 2026-08-21 — final local iOS/artifact/static closure

This final local follow-up closes the remaining status-1 implementation slots.
The controller retains a final diff/docs/cleanup handoff audit; that audit is
not an unrun implementation matrix.

### Complete iPad scheme

Exact repository-root command:

```sh
xcodebuild -project RoomScanStudio.xcodeproj \
  -scheme RoomScanStudio \
  -destination 'platform=iOS Simulator,id=FDDEC0DB-DB75-4FBA-8344-69E2A2819531' \
  -derivedDataPath /private/tmp/roomscan-slice4-closure-full-ipad-derived \
  -resultBundlePath /private/tmp/roomscan-slice4-closure-full-ipad.xcresult \
  -clonedSourcePackagesDirPath /Users/philipnora/Library/Developer/Xcode/DerivedData/RoomScanStudio-dkbducgrejgtngdaiombjiuygbrs/SourcePackages \
  -disableAutomaticPackageResolution \
  -onlyUsePackageVersionsFromResolvedFile \
  -parallel-testing-enabled NO test
```

The iPad (10th generation) Simulator on iOS 26.3.1 build 23D8133 passed
**259/259**, zero failed/skipped/expected: 225 app-unit plus 34 UI tests.

```text
/private/tmp/roomscan-slice4-closure-full-ipad.xcresult
b07196c43c9b37ba818ca0eb4a810d29b9ad98473e772932c9c16812c0a290f8  xcresult deterministic manifest
/private/tmp/roomscan-slice4-closure-full-ipad-tests.json
0d75a26f8f6474b8bf2cdcf2d1956ad544f0623e49ef93545feac01adf411d11  exported tests JSON
```

### Focused professional and magic-completion boundaries

Exact professional command:

```sh
xcodebuild -project RoomScanStudio.xcodeproj \
  -scheme RoomScanStudio \
  -destination 'platform=iOS Simulator,id=B8FBE9EA-81AD-4134-BC1D-A67A7747271E' \
  -derivedDataPath /private/tmp/roomscan-slice4-closure-professional-derived \
  -resultBundlePath /private/tmp/roomscan-slice4-closure-professional.xcresult \
  -clonedSourcePackagesDirPath /Users/philipnora/Library/Developer/Xcode/DerivedData/RoomScanStudio-dkbducgrejgtngdaiombjiuygbrs/SourcePackages \
  -disableAutomaticPackageResolution \
  -onlyUsePackageVersionsFromResolvedFile \
  -parallel-testing-enabled NO \
  -only-testing:RoomScanStudioTests/ProfessionalBoundaryTests \
  -quiet test
```

Result on iPhone 16 Pro / iOS 26.3.1: **32/32 passed**.

```text
/private/tmp/roomscan-slice4-closure-professional.xcresult
03c794f295598266f33eefe2f8378ea1e7ec0cd5a15416ae04172a5e98304720  xcresult deterministic manifest
/private/tmp/roomscan-slice4-closure-professional-tests.json
d3471339e4a162dbdf600002d1f2f6decefcd359d219e7b5edd0d13e0b51fb64  exported tests JSON
```

Exact magic-completion command:

```sh
xcodebuild -project RoomScanStudio.xcodeproj \
  -scheme RoomScanStudio \
  -destination 'platform=iOS Simulator,id=B8FBE9EA-81AD-4134-BC1D-A67A7747271E' \
  -derivedDataPath /private/tmp/roomscan-slice4-closure-magic-derived \
  -resultBundlePath /private/tmp/roomscan-slice4-closure-magic.xcresult \
  -clonedSourcePackagesDirPath /Users/philipnora/Library/Developer/Xcode/DerivedData/RoomScanStudio-dkbducgrejgtngdaiombjiuygbrs/SourcePackages \
  -disableAutomaticPackageResolution \
  -onlyUsePackageVersionsFromResolvedFile \
  -parallel-testing-enabled NO \
  -only-testing:RoomScanStudioTests/MagicLinkCompletionTests \
  -quiet test
```

Result on iPhone 16 Pro / iOS 26.3.1: **8/8 passed**.

```text
/private/tmp/roomscan-slice4-closure-magic.xcresult
5abf20d4e407e304e30cb98d63c0678797d9f78f1828ec9a8b465d0953ec63b7  xcresult deterministic manifest
/private/tmp/roomscan-slice4-closure-magic-tests.json
50902cb532234454efa1cd95589c38686302d9e8cdd15c870442149eedae601d  exported tests JSON
```

### Artifact and configuration separation

The fresh clean Simulator artifact build passed. Inspector evidence at
`/private/tmp/roomscan-slice4-closure-artifact-inspection.json` has SHA-256
`8306aae8bf23d571fc25bc323c41c931099ecd74edebfb9b86bf225d05f63277`.
It records bundle `org.roomscanstudio.app`, Face ID PASS,
`missingSymbols=[]`, 9/9 professional symbols, 2/2 magic symbols, the physical-
harness symbol present, and:

```text
00cb6f2c850162f3a3a4c7449ca2764201c93698ca967e824f1ea89a5f5b34b8  Simulator launcher
2bdd4dffe3b393c29c3c71d0780f2e50e0a089c6863dd0b2356a7139457ee662  Simulator DEBUG dylib
4ae82118854e21adc8f99a293babc10427f77c27d44a36b60a84e196a7ce441f  Simulator app manifest
```

Built `NSFaceIDUsageDescription` is exactly: “RoomScanStudio uses Face ID or
your device passcode only when you unlock a professional workspace or confirm a
sensitive professional action.” Inspection found zero forbidden package
entries, vendor-linked images, Associated Domains or credential canaries.

Unsigned generic arm64 device Debug and Release builds both passed. The
physical-harness marker, flag and type are present in Debug and all absent from
Release:

```text
1b0ea78ce64ba120fcc74b5baa9da2fa73400d1cdf1e4e1fafe07faf41dcc7e5  generic Debug app manifest
765c241f7cca62bc7f4f0ec8effaa9dc6454db2d8078ab34d3439daf2f6d9c7d  generic Release app manifest
```

Scoped Slice 4 static controls passed with both detector positive controls, and
the Python suite passed **30/30**. Direct
`python3 -B Scripts/verify_xcode_scaffold.py` ended with exactly the documented
pre-existing `DEVELOPMENT_TEAM` exception; it is not reported as a green full
scanner. Generated Python bytecode/cache was removed and confirmed absent.

### Final formal status

1. Local implementation: **complete**.
2. Local PostgreSQL: **complete**.
3. Provider/infrastructure: **external evidence pending authorization**.
4. Physical Face ID/passcode: **pending owner worksheet**.
5. Production provisioning/release: **pending by design**.

Local completion is not production readiness or release approval. No external
action, real data, credential, Slice 5 implementation, Slice 7 resource,
commit, push, PR or deployment is claimed.

## 2026-08-21 — post-closure IAM least-privilege repair

The final infrastructure review found an unconditional Lambda-role
`kms:Decrypt` grant on the SecretsKey. The repair removes that grant and adds an
exact Secrets Manager `ViaService` + `SecretARN` synth oracle plus a mutation.
The focused live test was observed failing RED against the pre-fix policy and
passing GREEN after the repair; this was not an analysis-only hypothetical.

Direct post-fix platform command from `HostedService/infra` under Node
v24.15.0:

```sh
PATH=/Users/philipnora/.nvm/versions/node/v24.15.0/bin:$PATH \
  node --test .test-dist/test/*.test.js
```

Result: **104 tests, 104 passed; fail/cancel/skip/todo all zero**. Full
`npm run verify` under Node v24.15.0 passed, including **17/17** restored
mutations.

Before the fresh umbrella rerun, the controller identified and cleared exactly
31 stale, unattached 56-byte PostgreSQL shared-memory segments left by prior
disposable tests. The active Homebrew PostgreSQL segment was identified
separately and left untouched. Exact umbrella command:

```sh
python3 -B Scripts/verify_slice4_hosted.py \
  --artifacts-dir .artifacts/slice4-hosted-final
```

Result: **Node v24.15.0, 13 steps, exit 0 / PASS**.

### Current post-fix hashes

```text
7bdc0b5cea360e6ed61622ac81ce42f8e637a86ec4a5426779af4f4bc7adbda4  .artifacts/slice4-hosted-final/verification.json
d0c07261c0149dfa63c1a8083a0247ab64de9f28873151bfec3a4ba7312e175e  .artifacts/slice4-hosted-final/sbom.cdx.json
42b2679d33b239185d73ed096302bd0e33f319f22361858acd26e6cf1789a878  .artifacts/slice4-hosted-final/artifact-manifest.json
9309d2c294b9672ddc9e83462c658401acb5c5523cefac20b5cfdd7b5b3a7b12  synthesized template
b45dbd74005db34ba2c1c4a4b7f086e04f4043e5a3033edb75b9757a8d013030  assets manifest
58d299972076259525d17bc24ea010f5133ab048153fce2f7936cf142465c303  infrastructure artifact-inspection evidence
```

The SBOM digest is unchanged. It remains CycloneDX 1.6 with 148 components
(145 libraries and three lockfiles). The new artifact manifest still closes
128 files and its secret scan passed.

Exact successful step-output digests:

```text
a7981ca0ab7e5877f9876cacf257f4f860046c48d6bb76ec11abc6b243b527df  service tests
996ca17815680dca391c30ab50f17b2b7c46a27514d78447fe0702d508d944c2  PostgreSQL
6c2a36563871c6cb6e4ec112537e4556f831088ce78d33d166ea623146589003  infrastructure assertions
2ca27656605e1402327da3b7269cb56d5686f8ef562a40e1657bf2228c9f7833  infrastructure mutations
295b0f111aa3449f6181d3b68367dc8cb9d0bda55cfd95603298360510f45d05  synth / artifact inspection
```

Formal statuses are unchanged: local implementation and local PostgreSQL are
complete; external provider/infrastructure evidence and physical Face ID/
passcode remain pending; production provisioning/release remains pending by
design. Offline synth proof is not live IAM/KMS evidence. No external action,
real data, credential, Slice 5 implementation, Slice 7 resource, commit, push,
PR or deployment is claimed.

## 2026-08-29 — Slice 5 immutable professional project synchronization

Slice 5 is locally complete from clean local `main` at `ee102b2`. The integrated
evidence is recorded in
[`Docs/evidence/2026-08-29-ai-redesign-slice-5-verification.md`](evidence/2026-08-29-ai-redesign-slice-5-verification.md).

The fresh matrix passed 304 Swift package tests, 304 hosted-service tests,
PostgreSQL 16.13 fresh/staged/full integration, 9/9 database and 32/32
infrastructure mutation restorations, 110 local infrastructure tests, the
13-step Slice 4 umbrella, unsigned generic iOS build/artifact inspection, and
282/282 unique tests on each full iPhone and iPad scheme. Nine iPhone, iPad,
and 1180×820 desktop-width screenshots were visually reviewed and digest-bound.
The final freshness-bound report is
`.artifacts/slice5-final-2026-08-29/slice5-sync/verification.json` with all eight
completion clauses `PASS`.

Local completion does not claim physical-device behavior, live AWS/provider
semantics, credentials, deployment, production policy values, or release
approval. No external account, customer data, commit, push, PR, Slice 6
publication/portal feature, or Slice 7 product feature was involved.

## 2026-09-01 — Slice 6 published snapshots, client portal, and professional web

Historical checkpoint, reopened by the 2026-09-20 closure audit. The claims
below are not current acceptance evidence; see the
[closure continuation](evidence/2026-09-20-ai-redesign-slice-6-closure.md) for
the implementation gaps, corrections, and current verification status.

Slice 6 is locally complete from unchanged local `main` HEAD
`9d213351b7e734968d82656fb86ca95affaac280`, the verified Slice 5 commit. The
sign-off record is
[`Docs/evidence/2026-08-31-ai-redesign-slice-6-verification.md`](evidence/2026-08-31-ai-redesign-slice-6-verification.md).

The final matrix passed 318 Swift package tests, 364 hosted-service tests,
PostgreSQL 16.13 fresh/staged/full integration with 31/31 Slice 6 database
mutation restorations, 118 infrastructure assertions with 37/37 mutation
restorations, 18 web unit tests, six Chromium desktop/mobile interaction tests,
51 Python verifier tests, the full Xcode scaffold oracle, and a 14-step hosted
umbrella. Each complete iPhone and iPad scheme passed 331/331 tests. The
unsigned generic-iOS build and schema-v3 compiled-artifact inspection passed.
After a final warning-only Swift trailing-closure disambiguation, the exact
final source also passed all 45 focused room-publication tests before that
generic build and artifact inspection were repeated.
Four browser and six native publication screenshots were visually reviewed;
the native screenshots are SHA-256-bound in the Slice 6 evidence manifest.

The retained Slice 5 component oracle also passed all seven immutable-sync
clauses with 318 current Swift tests; its guard oracle detected and restored
9/9 database and 37/37 infrastructure mutations. Slice 4 compatibility is
included in the passing hosted umbrella. New Slice 6 guards have recorded
fail-before/restore/pass evidence for snapshot closure, media carrier removal,
approval binding, native recovery ordering, upload-observer scrubbing,
post-read asset authorization, feedback capability isolation, browser fragment
scrubbing, database and infrastructure mutations, portal-asset byte binding,
CI wiring, and static delivery inspection.

The local result does not establish physical iPhone/iPad LiDAR, Face ID,
passcode, background/resume, or mobile Safari behavior; a browser-provider
matrix beyond Chromium; live email/AWS/KMS/S3/SQS/Lambda/API Gateway/CloudTrail,
CDN/domain, credential, deployment, pricing, load, signing, App Store, legal,
or release evidence. No provider/account mutation, real data, credential,
deployment, commit, push, PR, or Slice 7 implementation was performed.

## 2026-09-20 — Slice 6 formal local closure after reopened audit

The reopened Slice 6 audit is resolved and formally closed by the local commit
containing this entry. All 65 detailed task entries and seven Slice 6
master-plan items are checked against the
[current closure record](evidence/2026-09-20-ai-redesign-slice-6-closure.md).
The earlier checkpoint above is retained only as history.

The terminal report is
`.artifacts/slice6-closure-2026-09-20/publication-closure-final/publication-verification.json`:
all ten clauses `PASS`, no failed or incomplete evidence, and scoped runtime
freshness `PASS`. Its SHA-256 is
`4002ed0c4969aac971ad165a229a24701cd137aea50e58f4dbbbb80bd9e7a9e0`.

The observed final matrix passed 318 Swift package tests, 337 unique tests on
each full iPhone/iPad scheme (296 app plus 41 UI, no failures/skips), 368
service tests, full PostgreSQL 16.13 role/RLS/catalogue/staged/concurrency
coverage, 118 infrastructure tests, 32/32 database and 37/37 infrastructure
mutation restorations, 18 web unit tests, six Chromium flows, 72 Python tests,
the full scaffold, unsigned generic iOS build/compiled-artifact inspection,
all 15 hosted-wrapper stages, and all seven Slice 5 sync clauses. Slice 5
compatibility mutations remain green at 9/9 database and 37/37 infrastructure.
Five current browser and six current native captures were visually reviewed;
native bytes are matched to named attachments from the exact passing bundles.

The real composed service/database/worker chain promotes all 12 fixture assets,
delivers protected chunks and verified feedback, preserves the digest of
private project/revision/archive/membership rows, then denies the first
post-revocation requests. Its real private-row mutation control changes the
digest, and the skip-revoke control fails at the intended live-denial assertion.
This is synthetic-provider composition, not one deployed native/browser session.

Final source fixes include deterministic source-project locks, safe room
inventory and paging, worker JSON-null serialization, ordered browser curation
and snapshot selection, bounded optional Vision analysis with complete manual
privacy fallback, and strengthened evidence validation. Test-only native
corrections retain bounded failure captures, show the actual publication error,
and use three explicit 150-ms capture/GPS touches without retries or weaker
assertions. Failed/interrupted earlier runs remain diagnostic-only.

Graphform simulator testing was allowed to finish before the final native
matrix. RoomScan's final simulator runs were serialized and both devices are
shut down. Antigravity, Graphform's files/processes, and iPhone Mirroring were
not closed or modified by this work.

Freshness is an observed-local-run timestamp/source-inventory check, not an
execution-time source attestation. Review used source/runtime evidence and
same-family review; **this got no cross-model pass**. Physical-device, real
Safari/provider/email/AWS/CDN/domain, signing, deployment, cost/load, legal,
App Store, and production-release gates remain excluded. Publication remains
default-off. This closure makes a local commit only: no push, PR, provider
configuration, deployment, or Slice 7 implementation.

## 2026-09-30 — Repository agent instructions and workflow skills

Scope: documentation-only agent setup on macOS. Added a root `AGENTS.md`,
eight scoped guides for Core, native app, hosted service, database,
infrastructure, web, verification scripts and documentation, and three
project-local skills for native validation, hosted verification and fresh
Slice 5/6 acceptance. Long procedures are in `.factory/skills/`, not copied
into always-on instructions.

The command inventory was reconciled with `Package.swift`, the four npm
manifests, current Python verifiers, Xcode shared scheme, CI and setup docs.
Current source and the 2026-09-20 closure take precedence over historical
feature/count statements. No unsupported `start`, `dev` or lint command was
invented.

Observed environment: Node v24.15.0, npm 11.12.1, Python 3.12.6,
Apple Swift 6.2.4 and Xcode 26.3 (17C529). Tool availability is not a new
compilation or runtime acceptance claim.

Commands/results:

```sh
python3 -B -m unittest discover -s Scripts -p 'test_*.py'
# 72 tests passed, both before and after the new instruction files.
python3 -B Scripts/select_simulators.py --self-test
# simulator selector self-test passed, before and after.
python3 -B Scripts/verify_xcode_scaffold.py
# static structure passed before the edits and on the final standalone rerun.
python3 -B Scripts/verify_slice4_static_controls.py
# guestNetworkScanner=PASS; structuredSecretScanner=PASS after the edits.
git diff --check
# passed for tracked changes.
```

An inline Python documentation audit checked nine agent guides, three skill
entrypoints, 33 distinct npm/Python commands against actual package scripts
and argparse declarations, three Markdown links, required skill
name/description metadata and shell-block syntax. It passed. Whitespace
checks also included the new untracked files explicitly, since an ordinary
`git diff --check` does not inspect those.

The first combined post-edit check hit its 240-second execution budget during
the scaffold rerun, after all 72 tests and the selector had passed. That
interrupted scaffold result is not a pass. A standalone rerun with a longer
budget subsequently reported `static structure passed`; its structural-only
evidence limitation remains unchanged. Concrete scoped skill references and
the final change inventory were also checked: exactly 12 new instruction/skill
files plus this log update, with no unrelated changes.

No application code, package dependency, fixture, migration, CI behavior or
historical acceptance result was changed. Full Swift/native schemes,
service/database/infrastructure/browser matrices, physical hardware, live
providers, signing, deployment and release approval were not rerun or
claimed by this documentation task. No commit, push or PR was performed.

## 2026-09-30 — Slice 7 Core local-trash lifecycle

Evidence tier: macOS Swift package XCTest and static verification only.
Implemented optional `metadata.json.trashedAt`, summary projection, default-off
trash listing, metadata-only trash/restore, guarded permanent deletion, a pure
30-day retention policy, ownership-checked companion removal and property
membership detachment. No app sources, PBX settings, dependencies, fixture
bytes or privacy-manifest bytes changed. Core sources/tests are discovered by
the existing local Swift package, not app PBX source phases.

Commands from the repository root:

```sh
swift test --filter LocalRoomProjectStoreTrashTests
swift test --filter 'LocalRoomProjectStoreTrashTests|CompanionRemovalTests'
swift test
python3 -B -m unittest discover -s Scripts -p 'test_*.py'
python3 -B Scripts/verify_xcode_scaffold.py
git diff 81c3de6 --exit-code -- RoomScanStudio/Fixtures RoomScanCore/Tests/RoomScanCoreTests/Fixtures RoomScanStudio/Resources/PrivacyInfo.xcprivacy
git diff --check
```

TDD: the initial trash suite failed for missing APIs; with the lifecycle in
place but guards absent, 27 tests produced 50 failures, including successful
forbidden writes and changed SHA-256 closures. A final-promotion race control
failed with two assertions before the working-copy promotion recheck was added.
Companion tests initially failed for missing APIs; removing the concept
ownership check made the mixed-child control fail with two assertions, and the
guard was restored before the passing run.

Final results: 30 trash tests plus 14 companion tests passed; full `swift test`
passed 362/362 (318 existing plus 44 new), with zero failures in 33.688 seconds.
Python passed 72/72 in 34.110 seconds; scaffold reported
`static structure passed`. Fixture/privacy diff and whitespace checks were
empty. The deprecated `delete(projectID:)` alias remains for existing callers;
unchanged callers emit expected deprecation warnings on compilation.

The trash tests add keep-always text attachments named
`VAL-TRASH-001-core-trash` through `VAL-TRASH-007-core-trash`; absent companion
cleanup adds `VAL-TRASH-010-absent-companion-removal`. The package command does
not produce an Xcode `.xcresult`, so no xcresult attachment export is claimed.
Raw red/green and gate logs are retained under
`.artifacts/slice7-personal-release-2026-09-30/gates/m1-core-trash/`; their
SHA-256 inventory accompanies the worker handoff.

Simulator, unsigned app build, physical-device, CloudKit and release gates were
not run for this Core-only feature. App integration and UI portions of the
validation contract remain assigned to later mission features. Another
project's Simulator build was active during final verification and was left
untouched.

## 2026-09-30 — Slice 7 isolated token roots and relaunch infrastructure

Scope: static checks, macOS Core tests, unsigned iOS compilation and scoped
iPhone 16 Pro Simulator tests (iOS 26.3.1, Xcode 26.3). No physical-device,
LiDAR, real CloudKit or release evidence is claimed.

`IsolatedRootSuffix` gates token and keep arguments on the isolated launch
pair. All seven package/companion roots share its validated token or PID
suffix and guarded reset policy. Export/cloud scratch also use the suffix,
retaining marker-only lease recovery. Journal/fake-backup sibling kinds are
registered for the later backup feature; this change does not implement those
services. The stale sweep runs once after root resolution, preserves current
roots, and removes only known-prefix non-symlink directories older than
60 minutes. Containment tests use the now-internal
`removeIsolatedTestRootIfSafe` seam plus injected temporary/Application
Support directories through the public resolvers.

Commands from the repository root (the destination uses the mission's pinned
RoomScan iPhone Simulator; its ID is kept in the raw logs):

```sh
swift test
python3 -B Scripts/verify_xcode_scaffold.py
python3 -B -m unittest discover -s Scripts -p 'test_*.py'
xcodebuild build-for-testing -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "platform=iOS Simulator,id=$ROOMSCAN_IPHONE_SIMULATOR_ID" \
  -derivedDataPath /tmp/roomscan-slice7-work/DerivedData -jobs 4
xcodebuild test-without-building -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "platform=iOS Simulator,id=$ROOMSCAN_IPHONE_SIMULATOR_ID" \
  -derivedDataPath /tmp/roomscan-slice7-work/DerivedData \
  -only-testing:RoomScanStudioTests/IsolatedTestRootTests \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testIsolatedTokenKeepsSavedRoomAcrossRelaunchAndResetStartsEmpty \
  -parallel-testing-enabled NO -collect-test-diagnostics never \
  -resultBundlePath /tmp/roomscan-slice7-work/m1-isolated-final.xcresult
xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  -derivedDataPath /tmp/roomscan-slice7-work/DerivedData-unsigned -jobs 4 build
```

TDD: the baseline compiled, then four new unit tests produced 28 failed
assertions and the relaunch UI test failed when the saved row disappeared.
Additional safety/sweep tests initially failed compilation for missing APIs.
Negative controls bypassing containment and weakening the age threshold
produced 24 failed assertions across two tests. Both guards were restored;
the final nine root tests and relaunch UI test passed 10/10 with no skips.

The broader scoped run passed 87/87: 81 app tests (root, library, mesh job,
export, fake backup and production AI integration) plus six UI tests (empty
library, mock save/discard, metadata/duplicate/archive/delete, disabled backup,
explicit fake backup/recovery and token relaunch). No contention retries were
needed. Full Core passed 362/362; Python passed 72/72; scaffold reported
`static structure passed`; unsigned iOS build succeeded. Fixture/privacy and
whitespace diffs were empty. Full iPhone/iPad schemes remain milestone gates.

The final xcresult exported nine `VAL-TRASH-014-*`/`VAL-TRASH-015-*` text
attachments plus two screenshots:
`VAL-TRASH-014-saved-room-after-token-relaunch` and
`VAL-TRASH-014-token-relaunch-without-keep-is-empty`. Reviewed screenshots show
the saved Mock Studio Room under Active after the kept launch and the empty
Active library after reset. Logs, red/green/mutation/final xcresults and final
attachment manifest are retained under
`.artifacts/slice7-personal-release-2026-09-30/gates/m1-isolated-root-token/`;
the worker handoff includes SHA-256 log bindings.

Other projects' Xcode runs were allowed to finish before native work. Low
disk was recovered by shutting down the RoomScan Simulator and removing only
mission-owned generated DerivedData; retained results were not deleted.

## 2026-09-30 — Slice 7 app purge coordinator and foreground trash reaper

Evidence tiers: macOS Core XCTest, static verification, unsigned generic iOS
compilation, and scoped iPhone 16 Pro Simulator XCTest/XCUITest (iOS 26.3.1,
Xcode 26.3). No physical-device, real CloudKit, LiDAR or release proof is claimed.

Permanent deletion now delegates to one coordinator: the optional durable-local
request hook completes before package deletion; redesign state, ownership-checked
Concept Sets, property memberships and the professional sync record are removed
independently, then the local index row. Publication operation audit bytes remain
unchanged. Missing companions and repeat purges succeed. Unsafe companions remain
with a non-blocking library warning and never restore the deleted package.

The clock-injected reaper lists all states, removes expired trash in ascending
project-ID order and shares concurrent Home/scene sweeps. Home uses a utility-priority
task before library refresh. Scene activation keeps professional lifecycle forwarding
and awaits the reaper before refreshing through a unit-tested orchestration seam.
Neither coordinator nor reaper references a backup transport or background scheduler.
The isolated-only `--trash-clock` drives both the store timestamp and reaper clock.
The rebuildable index projects `trashedAt`; library trash/restore/delete actions
refresh their summaries/index, and Trash sorting uses purge date then project ID.
Home count and its most-recent room exclude trash while retaining prior archive and
fixture exclusions. The optional backup-deletion hook remains unwired until the
backup-deletion milestone; this feature performs no remote deletion.

Commands (the Simulator destination is the pinned RoomScan iPhone, represented
below by the same environment-variable convention as the preceding reconciliation):

```sh
swift test
python3 -B Scripts/verify_xcode_scaffold.py
python3 -B -m unittest discover -s Scripts -p 'test_*.py'
xcodebuild build-for-testing -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "platform=iOS Simulator,id=$ROOMSCAN_IPHONE_SIMULATOR_ID" \
  -derivedDataPath /tmp/roomscan-slice7-work/DerivedData -jobs 4
xcodebuild test-without-building -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "platform=iOS Simulator,id=$ROOMSCAN_IPHONE_SIMULATOR_ID" \
  -derivedDataPath /tmp/roomscan-slice7-work/DerivedData \
  -only-testing:RoomScanStudioTests/RoomTrashLifecycleTests \
  -parallel-testing-enabled NO -collect-test-diagnostics never \
  -resultBundlePath /tmp/roomscan-slice7-work/m1-purge-restored.xcresult
xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  -derivedDataPath /tmp/roomscan-slice7-gates/DerivedData-unsigned -jobs 4 build
```

The broader scoped run added `RoomScanStudioTests`, `RoomCloudBackupAppTests`,
`IsolatedTestRootTests`, `ProfessionalBoundaryTests` and
`RoomAIRedesignProductionIntegrationTests` plus six existing UI flows: Home actions,
empty library, token relaunch, metadata/duplicate/archive/delete confirmation,
default-off backup and explicit fake backup/recovery. It passed **112/112**
(106 app + 6 UI), with no failures, skips or contention retries. The restored
new suite passed **18/18**; Core passed **362/362**. Scaffold and unsigned iOS
build passed. The attachment export includes all 18 new keep-always text proofs,
covering `VAL-TRASH-008` through `VAL-TRASH-013`, and the unit clauses of
`VAL-TRASH-016`/`017`/`018`. The scene-refresh proof is unit-level, not a
background/foreground UI run. User-visible Trash controls and forced-expiry
relaunch flows remain assigned to subsequent UI features.

TDD: the initial build failed on missing purge/reaper/report APIs; the composition
test failed on its missing in-memory-index injection seam. A restored mutation
control disabled the pre-delete hook and post-reap refresh: both targeted tests
failed, with seven assertions detecting the removed fail-closed/request behavior
and stale summaries/index. Restoring both paths returned the full new suite to
18/18. Fixture and privacy-manifest bytes are unchanged. Another project's Xcode
test run was allowed to finish before Simulator work; its process/device were
never touched.

Logs, broad/mutation/restored xcresults and exported contract attachments are
retained under
`.artifacts/slice7-personal-release-2026-09-30/gates/m1-purge-coordinator-reaper/`.
Their SHA-256 log bindings are recorded in the mission handoff.

## 2026-10-01 — Slice 7 Library and room-detail Trash UI

Evidence tiers: static verification, macOS Core XCTest and iPhone 16 Pro
Simulator XCTest/XCUITest (iOS 26.3.1, Xcode 26.3). This is not physical-device,
real iCloud, LiDAR, Share Sheet or release evidence.

The library now offers Active, Archived and Trash through its adaptive action
row. Active/Archived exclude trash; Trash uses ascending purge-date order,
an amber TRASH badge and a wrapping “Deletes permanently on” line. Empty Trash
and confirmations state the 30-day window. Active detail offers confirmed
Move to Trash; trashed detail is read-only, with the banner, Restore and
Delete now in accessibility order. It exposes no revision restore, mutation,
viewer, export, backup or professional route. Restore/deletion refresh and
dismiss to the selected library filter. The backup-deletion choice is declared
but unavailable until the durable journal and explicit cloud action are wired.
No new fixed-size font, black/white literal or animation was added to the views;
buttons reuse the existing Reduce Motion-aware instrument style.

Commands (the pinned Simulator ID follows the preceding environment-variable
convention; exact expanded commands and complete selectors are in retained logs):

```sh
swift test
python3 -B -m unittest discover -s Scripts -p 'test_*.py'
python3 -B Scripts/verify_xcode_scaffold.py
xcodebuild build-for-testing -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "platform=iOS Simulator,id=$ROOMSCAN_IPHONE_SIMULATOR_ID" \
  -derivedDataPath /tmp/roomscan-slice7-work/DerivedData -jobs 4
xcrun simctl ui "$ROOMSCAN_IPHONE_SIMULATOR_ID" increase_contrast enabled
xcodebuild test-without-building -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "platform=iOS Simulator,id=$ROOMSCAN_IPHONE_SIMULATOR_ID" \
  -derivedDataPath /tmp/roomscan-slice7-work/DerivedData \
  -only-testing:RoomScanStudioTests/RoomTrashLifecycleTests \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testTrashAccessibilityXXXLKeepsFiltersRowsBannerAndActionsReachableInOrder \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testTrashForcedClockRendersExactlyThirtyDayPurgeDate \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testTrashDarkModeAndIncreaseContrastKeepListOrderAndDetailLegible \
  -parallel-testing-enabled NO -collect-test-diagnostics never \
  -resultBundlePath /tmp/roomscan-slice7-work/m1-trash-ui-appearance-green.xcresult
```

The broad scope passed **47/47** (34 app + 13 UI): the six new Trash flows,
the metadata/duplicate/archive/unarchive successor and six existing library,
revision, viewer and backup flows. Its single-process lifecycle proves cancel,
trash filter membership, read-only detail, restore order/head/companion bytes,
archived-flag preservation, default-off permanent deletion, actual seeded
companion removal and byte-identical retention of the second project. The
second disabled-backup case explicitly turns the already-enabled fake OFF.
Companions are UI-saved redesign documents and canonical marker-owned Concept
Set cleanup fixtures, not a claim of full Concept Set import.

Screenshot review found that the broad bundle's supposedly dark screenshots
were light: iOS 26 ignored the appearance launch default. Those images are not
accepted as dark evidence. A new pixel-level oracle failed on light paper
brightness 0.897. Debug isolated launches now explicitly honor the existing
Light/Dark argument; non-isolated and Release launches remain unchanged.
The corrected appearance/date/AXXXL scope passed **22/22** (19 app + 3 UI);
reviewed dark/high-contrast screenshots show dark paper, legible amber badges,
purge dates and banner. AXXXL screenshots retain the full purge date and banner,
with scroll-reachable 44-point actions and accessibility order
banner → Restore → Delete now. Bypassing the isolation guard produced three
expected unit failures; restoring it returned the trash suite to **19/19**.
Core passed **362/362**, Python **79/79**, and scaffold passed.
A final ordering evidence run passed **1/1**, explicitly framing all three
Trash rows (002, 001, 003) in one screenshot.

The initial UI red control detected the old active-detail delete action.
Deterministic test fixes cover virtualized Form/lazy rows, whole-target
scrolling, exact duplicate confirmation wrappers and CGFloat noise. One missed
Home tap under load was retried with the existing 150-ms touch convention.
A supplemental copy smoke was interrupted by worker Simulator shutdown and
stopped with exit 143; its date/AXXXL coverage subsequently passed in the
corrected 22-test scope. Full iPhone/iPad and unsigned gates remain milestone
work. No new Swift file or PBX membership was needed.

Retained logs, red/broad/appearance/mutation/restored xcresults and exported
attachments live under
`.artifacts/slice7-personal-release-2026-09-30/gates/m1-trash-library-detail-ui/`.
Use `m1-trash-ui-final.xcresult` for lifecycle/filter/cleanup proof, and
`m1-trash-ui-appearance-green.xcresult` for corrected dark/AXXXL/date evidence.
Use `m1-trash-ui-order-evidence.xcresult` for the complete three-row order image.
Their attachment manifests bind the `VAL-TRASH-*` screenshot/text names to
exported files; SHA-256 log bindings are in the mission handoff. Increase
Contrast was reset and the RoomScan Simulator shut down afterward.

## 2026-10-01 — Slice 7 relaunch test implementation, verification blocked

Scope: static, Core and partial iPhone 16 Pro Simulator evidence only.
`RoomTrashRelaunchUITests.swift` adds two tests to the existing UI test class,
with explicit PBX group/source membership and retained `VAL-TRASH-016/027`
screenshots, synthetic metadata, launch arguments and disk listings. The
durability test trashes a project, keeps the token root across relaunch, then
deletes the stopped isolated app's `RoomScanStudioIndex.store` and SQLite
companions and relaunches again. Package bytes and purge-date text must remain
identical. The existing index unit test now rebuilds an empty container from a
newly reopened disk store and checks unchanged package bytes.

The expiry test contains two independent token scenarios: the contract's
29-day-23-hour retention control followed by expiry at 30 days plus one second
(empty Trash, only project 002 active), and the feature's midday UTC +31-day
expiry with recent trash B and active C retained byte-for-byte. Redesign
companions are saved through UI; Concept Set companions are marker-owned
synthetic cleanup fixtures. Disk expiry is checked within ten seconds on
Home, before any library navigation or manual refresh.

Commands run from the repository root:

```sh
xcodebuild build-for-testing -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "platform=iOS Simulator,id=$ROOMSCAN_IPHONE_UDID" \
  -derivedDataPath /tmp/roomscan-slice7-work/DerivedData -jobs 4
xcodebuild test-without-building -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "platform=iOS Simulator,id=$ROOMSCAN_IPHONE_UDID" \
  -derivedDataPath /tmp/roomscan-slice7-work/DerivedData \
  -only-testing:RoomScanStudioTests/RoomTrashLifecycleTests/testFreshIndexRebuildAndExistingRowUpdateProjectTrashStateFromDisk \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testTrashSurvivesTokenRelaunchAndDeletedIndexWithIdenticalPurgeDate \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testTrashReaperOnTokenRelaunchHonorsBoundaryAndPreservesRecentTrashAndActiveProject \
  -parallel-testing-enabled NO -collect-test-diagnostics never \
  -resultBundlePath /tmp/roomscan-slice7-work/m1-trash-relaunch-red.xcresult
swift test
python3 -B Scripts/verify_xcode_scaffold.py
python3 -B -m unittest discover -s Scripts -p 'test_*.py'
```

Both Simulator builds succeeded. The initial test run deliberately suppressed
new index-row trash projection and reaping: **2 expected failures / 3 tests**
(exit 65). The index unit test detected missing `trashedAt`; the expiry UI
test detected the expired package/companions remaining on Home. The durability
UI test passed **1/1** in this bundle, including actual index-file deletion
and its unchanged February 14, 2027 purge date. Its screenshot was reviewed.
These runtime mutations are fully restored and are not committed.

Core passed **362/362** (exit 0). Scaffold initially rejected the shared
membership helper's access-level change; keeping its guarded private method
and using a thin shared wrapper restored scaffold success. Python passed
**79/79**. Static guards still show `cloudKitDatabase: .none`, no CloudKit,
transport or background-scheduler references in reaper/coordinator, and an
empty fixture diff.

**Not complete:** available disk fell from 6 GiB at startup to approximately
4.2 GiB after Simulator/memory pressure. The worker reclaimed its generated
DerivedData and shut down the RoomScan Simulator, but `df -g` still reported
4 GiB, below the mission's 6-GiB native-run minimum. One warm restored build
had already run before this decrease was noticed; no further native run was
attempted. Final wrapper edits are statically verified but await compilation.
The restored app/index unit suite, green expiry test (including its
three-project scenario), related UI regressions and unsigned generic build
are **blocked**, not passed. No contention retry, device, iPad or live
CloudKit claim is made.

Retained partial logs and negative-control bundle:
`.artifacts/slice7-personal-release-2026-09-30/gates/m1-trash-relaunch-tests/`.
The bundle is intentionally failing overall and must not be cited as a green
VAL-TRASH-016/027 acceptance run. Its attachment manifest and log SHA-256
bindings are recorded in the mission handoff.

## 2026-10-01 — Slice 7 relaunch tests, restored green verification

Continuation of the preceding partial checkpoint at `6d24a2a`. No runtime or
test changes were needed. Evidence tiers: Core/macOS, static structure, iPhone
16 Pro Simulator (iOS 26.3.1), and unsigned generic iOS compilation only.

The fresh Simulator `build-for-testing` passed. The restored
`RoomTrashLifecycleTests` passed **19/19**, including the reopened-disk,
fresh-index projection test and the composed fake-provider zero-transport
test. Durability UI passed after same-token relaunch and actual index-file
deletion, with unchanged package bytes and the February 14, 2027 purge line.
The first expiry UI run failed during setup: a Back tap left the first saved
room's Library visible instead of Home (`RoomScanStudioUITests.swift:1416`).
The one allowed unchanged retry passed the complete **21/21** selection
(19 app units, two UI tests). Both runs are retained; the failed run is not
green expiry evidence.

The passing expiry test proves the 29-day-23-hour retention control, Home
purge at 30 days plus one second with empty Trash and only 002 active, and
midday UTC +31-day purge of A while recent Trash B and active C remain.
Package, RedesignState and marker-owned Concept Set removal was checked on
Home before any library tap, within ten seconds. B/C package and companion
bytes and B's purge-date line stayed unchanged.

The separate existing Trash/Library/fake-backup UI regression selection
passed **13/13**, with Increase Contrast enabled for the appearance test and
reset afterward. Core passed **362/362**; Python verifier tests passed
**79/79**; scaffold and Simulator-selector self-test passed. Unsigned generic
iOS build passed. The local-only index still uses `cloudKitDatabase: .none`;
the reaper/coordinator contain no CloudKit, transport or background-scheduler
references.

Commands, from the repository root (the destination variable denotes only
the mission-owned RoomScan iPhone Simulator):

```sh
xcodebuild build-for-testing -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "platform=iOS Simulator,id=$ROOMSCAN_IPHONE_UDID" \
  -derivedDataPath /tmp/roomscan-slice7-work/DerivedData -jobs 4
xcodebuild test-without-building -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "platform=iOS Simulator,id=$ROOMSCAN_IPHONE_UDID" \
  -derivedDataPath /tmp/roomscan-slice7-work/DerivedData \
  -parallel-testing-enabled NO -collect-test-diagnostics never \
  -resultBundlePath /tmp/roomscan-slice7-work/m1-trash-relaunch-continuation-retry.xcresult \
  -only-testing:RoomScanStudioTests/RoomTrashLifecycleTests \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testTrashSurvivesTokenRelaunchAndDeletedIndexWithIdenticalPurgeDate \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testTrashReaperOnTokenRelaunchHonorsBoundaryAndPreservesRecentTrashAndActiveProject
```

The initial unchanged selection used
`m1-trash-relaunch-continuation-green.xcresult` and exited 65 (20 passed,
one setup failure). The retry above exited 0. Existing regressions used:

```sh
xcrun simctl ui "$ROOMSCAN_IPHONE_UDID" increase_contrast enabled
xcodebuild test-without-building -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "platform=iOS Simulator,id=$ROOMSCAN_IPHONE_UDID" \
  -derivedDataPath /tmp/roomscan-slice7-work/DerivedData \
  -parallel-testing-enabled NO -collect-test-diagnostics never \
  -resultBundlePath /tmp/roomscan-slice7-work/m1-trash-relaunch-regressions.xcresult \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testEmptyLibraryUsesIsolatedResetStore \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testIsolatedTokenKeepsSavedRoomAcrossRelaunchAndResetStartsEmpty \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testMockSaveCreatesOneProfileAndDiscardCreatesNone \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testMetadataDuplicateArchiveAndUnarchiveRemainExplicit \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testTrashLifecycleConfirmationRestoreArchiveAndDeleteNowPreserveOtherProject \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testTrashForcedClockRendersExactlyThirtyDayPurgeDate \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testTrashOrderingUsesTrashDateNotProjectIDOrLastRevision \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testTrashDeleteNowWithFakeBackupExplicitlyTurnedOffHasOneChoiceAndNoJournal \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testTrashAccessibilityXXXLKeepsFiltersRowsBannerAndActionsReachableInOrder \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testTrashDarkModeAndIncreaseContrastKeepListOrderAndDetailLegible \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testCloudBackupIsDisabledAndUnconfiguredWithoutAutomaticLaunchOperation \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testFakeCloudBackupRequiresExplicitListBackupAndRecoverCopyAction \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testFakeCloudAccountUnavailableIsVisibleOnlyAfterExplicitCheck
xcrun simctl ui "$ROOMSCAN_IPHONE_UDID" increase_contrast disabled
xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  -derivedDataPath /tmp/roomscan-slice7-gates/DerivedData-unsigned -jobs 4 build
swift test
python3 -B Scripts/verify_xcode_scaffold.py
python3 -B Scripts/select_simulators.py --self-test
python3 -B -m unittest discover -s Scripts -p 'test_*.py'
```

Retained root:
`.artifacts/slice7-personal-release-2026-09-30/gates/m1-trash-relaunch-tests/`.
Use `m1-trash-relaunch-continuation-retry.xcresult` for green
VAL-TRASH-016/027 evidence and `m1-trash-relaunch-regressions.xcresult` for
regressions. The exported `*-attachments/manifest.json` files bind test
identifiers and `VAL-*` attachment names to screenshots and text files.
Reviewed green screenshots show rebuilt Trash with the unchanged date, empty
Trash after boundary expiry, recent B alone in Trash with March 16, 2027
purge date, and C alone in Active. Metadata and isolated-root listings are
retained text attachments. The earlier deliberate red-control bundle remains
separate and intentionally failing.

SHA-256 log bindings:

- `m1-trash-relaunch-continuation-retry.log`:
  `1a78339ec74e4dc250846c86afdd27d631c7e56419cd619dac8950933314d320`
- `m1-trash-relaunch-regressions.log`:
  `8ab7823fabc35b37dcbbfff9667e96c90f77691abb584eb4f5619a1504ddd576`
- `m1-trash-relaunch-unsigned.log`:
  `de1170056321e14f1f2ca998e1add9ce990be35caf0c64d9bf36942efb2ab288`

Promoted scratch xcresults/attachments were byte-verified before removal.
The RoomScan iPhone Simulator was shut down and erased to reclaim space.
Full iPhone/iPad schemes, physical device, signed archive, LiDAR and real
CloudKit were **not run** in this feature; they remain separate mission gates.

## 2026-10-01 — Slice 7 full-scheme fixes, partial reconciliation

This reconciles the Milestone 1 scrutiny gate at `fa20373` (371 passed,
three failed out of 374). Evidence tiers: Core/macOS, static structure and
iPhone 16 Pro Simulator/iOS 26.3.1 only. **The required zero-failure full
iPhone gate is not closed.**

Both screenshot matrices now scroll the lazy Library project into view
immediately before waiting. Their assertions, all four Light/Dark/default/
AXXXL variants and all 20 screenshots remain. No filter layout, accessibility
identifier, Core primitive, fixture, PBX or privacy-manifest change was made.

Dark appearance is tested unconditionally, including real paper-brightness
controls, row order, badges, purge dates, banner and action targets. The
separate Increase Contrast test starts with `XCTSkipUnless` naming the
dedicated setting-enabled command. That command resets the setting even on
failure. A skip does not count as high-contrast evidence.

The purge coordinator re-reads disk trash state before the local deletion
request and again directly before permanent deletion, after any suspension
in that request. Active/restored projects return `skippedNotTrashed` without
package, companion or index cleanup; automatic purges also return
`skippedNotExpired` for a new, unexpired trash date. Manual Delete now still
requires trash but not expiry. The reaper requests automatic semantics and
counts skips separately from purges and failures. Store, coordinator and
reaper share the resolved clock in app composition.

| Dated reconciliation | Command/selection | Result |
| --- | --- | --- |
| 2026-10-01 | `swift test` | 362 passed, zero failures, including reruns in both completed full gates |
| 2026-10-01 | `python3 -B Scripts/verify_xcode_scaffold.py`; Python unittest discovery; Simulator-selector self-test | Static structure passed; 79 Python tests passed; selector self-test passed |
| 2026-10-01 | `build-for-testing-iphone`; `RoomTrashLifecycleTests` | Build passed; 23 app tests passed, zero failures |
| 2026-10-01 | `test-screenshot-matrices-iphone` | Both matrix tests passed; 20 original screenshots retained |
| 2026-10-01 | `test-trash-ui-iphone`, Increase Contrast off | 29 passed, zero failures, one expected contrast skip (30 total) |
| 2026-10-01 | `test-trash-relaunch-iphone` | 25 passed, zero failures |
| 2026-10-01 | `test-trash-library-backup-regressions-iphone` | 13 passed, one existing backup-error visibility timeout; that method passed 1/1 on its single unchanged retry |
| 2026-10-01 | `test-trash-contrast-iphone` | 1/1 passed; dark+Increase Contrast list/banner/actions and `isDarkerSystemColorsEnabled=true` text retained; setting reset to disabled |
| 2026-10-01 | Full `services.yaml: test`, first completed gate | 377 passed, one failed, one expected contrast skip (379 total); exit 65 |
| 2026-10-01 | Full `services.yaml: test`, one completed unchanged retry | 376 passed, two failed, one expected contrast skip (379 total); exit 65 |

The first completed full gate failed on XCTest's transient identity-binding
snapshot while enumerating accessibility order in
`testTrashAccessibilityXXXLKeepsFiltersRowsBannerAndActionsReachableInOrder`.
The original assertions passed in both scoped selections. Another project's
Simulator test session was running when this full gate finished; it was left
alone, and the retry waited for it to finish. The retry instead failed the
existing `testMetadataDuplicateArchiveAndUnarchiveRemainExplicit` and
`testTrashOrderingUsesTrashDateNotProjectIDOrLastRevision` visibility waits.
Those tests passed in the scoped runs. The two fixed matrices and all four
new purge tests passed in both completed full gates. No further full retry or
unrelated UI-test change was made.

The red-first stale-expiry test failed with seven assertions because the
restored package, real redesign/Concept Set/property/sync companions and
index were deleted. A temporary mutation removed both trash/expiry checks
from the disk-read helper: all three selected controls failed (19 assertions,
including the expected subsequent not-found error). The checks were restored
before rebuilding and running the green 23-test suite. Four keep-always
`VAL-TRASH-032-*` text attachments prove restored-after-listing survival,
restoration during the awaited hook, current-date automatic skip versus
manual deletion, and active manual skip.

Commands are the named selections above from mission `services.yaml`, from
the repository root. They use explicit pinned RoomScan iPhone destinations,
`/tmp/roomscan-slice7-work/DerivedData`, `-parallel-testing-enabled NO`,
`-collect-test-diagnostics never`, and timestamped result bundles. The full
command also runs Core and Python tests. It reuses the worker DerivedData
rather than allocating a second Simulator build. The failed backup method's
single retry used the same `test-without-building` flags and
`-only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testCloudBackupIsDisabledAndUnconfiguredWithoutAutomaticLaunchOperation`.

Retained root:
`.artifacts/slice7-personal-release-2026-09-30/gates/m1-full-scheme-fixes/`.
`full-iphone-first-summary.json` and `full-iphone-retry-summary.json` are
**failed-gate** summaries, not acceptance passes. Their attachment manifests
retain 183 and 171 contract/matrix attachments respectively, with test
identifiers, original attachment names and SHA-256 bindings. The dedicated
`contrast-attachments/manifest.json` has the actual system-setting evidence.
Reviewed screenshots show both ordered dark Trash rows, legible purge dates,
the full banner and Restore/Delete now actions.

Three pause-interrupted full attempts never finalized a readable result
bundle; only their partial logs are retained, and none is counted as a gate.
All completed raw xcresults were removed only after summary/attachment
promotion and byte verification. The interrupted session-created scratch
bundles were also removed after confirming their missing result Info.plist.
The iPhone Simulator was shut down with Increase Contrast disabled. The
final completed retry started with 18 GiB free, above the 8 GiB full-gate
floor. Earlier scoped work reclaimed only promoted scratch output and the
mission-owned iPhone Simulator.

The remaining full-gate failures are returned as a blocker for separate UI
stability investigation. No iPad, unsigned generic iOS build, physical device,
signed archive, LiDAR, real CloudKit or upload was performed in this feature.

SHA-256 bindings beneath the retained root:

- `core.log`: `d69baecfde183ff248f3e35f12ec406d8d621a421ca19f9f4a029003f490f288`
- `scaffold-final.log`: `d158a487710f46f6d70f53f12079a3bcd0d03a371be60ccfe2c1691091e6af60`
- `python-final.log`: `1d6ff19a772df33f5924fc005c9a6bf29150061f709fde76601c28b4ae723acc`
- `full-iphone-first.log`: `bc34053ad6f65972501c4196d85f9eb480301d183c2ce279d5722ce9ccda1c46`
- `full-iphone-retry.log`: `ab42ca9a93a0a41ee136627f6d24386f4fc02901c484f57511a76e672a3dbf85`
- `test-trash-contrast-iphone.log`: `1a47739d6b82bb6a17b51bc87c7b4d7fdfcd7ea8f634bb8e8ac4154734c4267b`
- `mutation-test.log`: `8b49d902018181351be8fa137ea0eb4c0f23ad80f1639aa7af7e805b41b1c44c`
- `red-test.log`: `b160b27e292f695f0d5cd2ab4ff5ff69a89cf932ba603b6b82301b0c94c4a6a6`

## 2026-10-01 — Slice 7 Milestone 1 UI synchronization, full gate still blocked

Evidence tier: iPhone 16 Pro / iOS 26.3 Simulator, macOS Core tests and static
checks only. This is **not full-scheme acceptance**.

Only `RoomScanStudioUITests.swift` changed. The single `navigationWait`
constant is 20 seconds and is used only for positive existence waits following
navigation or the explicit backup Check action. Info-panel opening waits for
its scroll view before the close button, with at most one activity-logged
re-tap when the panel remains absent and the toggle remains hittable.
Saving waits for `library.showActive` before scrolling to the project row.
Settings waits for its containing screen before the error and its hittability.
AXXXL checks re-query after scrolling, wait for hittability before frames, and
enumerate accessibility order by query index instead of stale identity bindings.

Development runs also exposed a filter tap that left Active selected and a
missed second mock-review tap. Filter helpers now check the whole target frame
and wait for selected state with a 10-second predicate. Mock-review navigation
re-queries after scrolling and uses the existing Home helper's 0.15-second
press pattern. No app/layout, identifier, fixture or screenshot source changed.
All 43 negative-assertion/absence-wait lines in the edited file are unchanged
from `44604e5`; `RoomTrashRelaunchUITests.swift`, including its disk-removal
oracles, is byte-unchanged. The retained `oracle-preservation.json` records
the comparison and every use of the shared constant.

| Command/selection | Result |
| --- | --- |
| `services.yaml: build-for-testing-iphone`, final source | Passed |
| Scoped `testTrashAccessibilityXXXLKeepsFiltersRowsBannerAndActionsReachableInOrder` | 3/3 passed |
| Scoped `testMetadataDuplicateArchiveAndUnarchiveRemainExplicit` | 3/3 passed |
| Scoped `testTrashOrderingUsesTrashDateNotProjectIDOrLastRevision` | 3/3 passed |
| Scoped `testCloudBackupIsDisabledAndUnconfiguredWithoutAutomaticLaunchOperation` | 3/3 passed |
| `test-trash-ui-iphone` | 29 passed, zero failures, one expected contrast skip (30 total) |
| `test-trash-relaunch-iphone` | 25 passed, zero failures |
| `test-trash-library-backup-regressions-iphone` | 13 passed, one existing empty-Library visibility timeout (14 total); single unchanged scoped retry passed 1/1 |
| `test-screenshot-matrices-iphone` | 2/2 passed, all 20 original matrix attachments retained |
| `typecheck` | Scaffold and Simulator-selector self-test passed |
| Core / Python portions of `services.yaml: test` | 362 Core tests and 79 Python tests passed |
| Full iPhone portion of `services.yaml: test` | Interrupted, exit 73: 343 passed, one cancellation, zero skips (344 reported, not the complete 379-test scheme) |

The Library/backup retry was
`testIsolatedTokenKeepsSavedRoomAcrossRelaunchAndResetStartsEmpty`, with
Increase Contrast enabled as in the original selection and restored to disabled
afterward. Its first run timed out on `library.empty`; foreign builds were
observed during that selection. This disclosed retry is not a new full gate.
Two earlier development failures and the subsequent intermediate passes are
also retained, separately from the final twelve green scoped runs.

All Xcode tests used the pinned RoomScan iPhone, explicit destination and
`/tmp/roomscan-slice7-work/DerivedData`, `-parallel-testing-enabled NO`,
`-collect-test-diagnostics never`, and distinct result bundles. The twelve
repetitions used `test-scoped-iphone` with one method filter per invocation.
`commands.jsonl` retains the exact executed commands, exit codes and disk
checks; no output pipeline masked their exit status.

The full command was dispatched after five consecutive 60-second idle polls,
with 11 GiB free (above the 8 GiB gate floor). However, PlateLog builds started
again during the Core/Python prelude and later PlateLog Simulator tests overlapped
the RoomScan scheme. The 60-second snapshots in `concurrency.log` record both.
Only the worker-owned RoomScan `xcodebuild` was interrupted; foreign processes
were never signaled. The result's sole failure says **“Testing was canceled”**
in `testFakeCloudAccountUnavailableIsVisibleOnlyAfterExplicitCheck`, not a
completed behavioral failure. No full scoped retry or second full run was
attempted. A coordinated window with no foreign builds throughout the prelude
and scheme is still required to collect a valid 0-failure/1-skip full gate
(or the permitted single completed failure with its immediate scoped pass).

Retained root:
`.artifacts/slice7-personal-release-2026-09-30/gates/m1-ui-test-stability/`.
`scoped-*-final-N-summary.json` names the twelve final repetitions.
`full-iphone-summary.json` is explicitly an interrupted-run summary, not
acceptance. Exported attachment manifests include original names, test bindings
and SHA-256 digests. The interrupted full run retained 32 contract attachments.
AXXXL screenshots were inspected for the full purge date and unclipped banner;
the order attachment remains
`["detail.trashBanner", "detail.restore", "detail.delete"]`.
Summaries and attachments were promoted and byte-verified before deleting all
session-generated raw scratch xcresults and exports. `SHA256SUMS` binds retained
logs, summaries and attachment manifests. The RoomScan iPhone was shut down
with Increase Contrast disabled; reusable DerivedData remains.

No iPad, unsigned generic iOS build, physical device, signed archive, LiDAR,
real CloudKit, upload or hosted-service check was performed in this feature.

## 2026-10-01 — Slice 7 personal release Simulator gate, device gates pending

Evidence record:
`Docs/evidence/2026-10-01-ai-redesign-slice-7-personal-release.md`. Tiers:
static, macOS compilation and Simulator only. The physical-device, signed
archive and iCloud container gates were **not run** and await operator
approval, so Slice 7 is not closed as a personal release.

This run covers backup deletion (journal, explicit per-record and whole-project
deletion, pending retry, journal-only purge and reaper hooks), release
engineering (operator xcconfig channel, runpath, inherited privacy URL,
encryption flag, verifier controls) and the composed end-to-end XCUITest. It
also fixes a Slice 3 defect: the AI package workspace's Close button was never
rendered, which trapped the sheet once review started. The first end-to-end
run is the retained failing control.

Environment: macOS 26.3.1, Xcode 26.3 (17C529), iOS 26.3.1 Simulators. Full
schemes and builds used fresh DerivedData under `/tmp/roomscan-s7-final/`.
Retained root: `.artifacts/slice7-personal-release-2026-09-30/`. A 60-second
monitor saw no foreign `xcodebuild` during the final matrix.

| Check | Command | Result | Tier | Artifact |
| --- | --- | --- | --- | --- |
| Scaffold verifier | `python3 -B Scripts/verify_xcode_scaffold.py` | `Static structure passed` | static | `gates/final-2026-10-01/scaffold.log` |
| Python unit tests | `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | `Ran 89 tests`, `OK` | static | `gates/final-2026-10-01/python-unittest.log` |
| Core | `swift test` | 366 tests, 0 failures | macOS | `gates/final-2026-10-01/swift-test.log` |
| Unsigned generic iOS build | `xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath /tmp/roomscan-s7-final/generic CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO -jobs 4 build` | `** BUILD SUCCEEDED **`; inspector exit 0; `LC_RPATH @executable_path/Frameworks` | macOS compile | `gates/final-2026-10-01/unsigned-generic-build.log` |
| Full iPhone scheme | `xcodebuild test -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -destination 'platform=iOS Simulator,id=9BF8FA07-B824-4C7A-AD7C-A7C09B4D23A1' -derivedDataPath /tmp/roomscan-s7-final/sim -parallel-testing-enabled NO -collect-test-diagnostics never -resultBundlePath <bundle> CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO` | 403 total, 402 passed, 0 failed, 1 skipped (Increase Contrast) | Simulator, iPhone 16 Pro | `gates/final-2026-10-01/iphone-full.xcresult` |
| Full iPad scheme | same with `-destination 'platform=iOS Simulator,id=FDDEC0DB-DB75-4FBA-8344-69E2A2819531'` | 403 total, 402 passed, 0 failed, 1 skipped (Increase Contrast) | Simulator, iPad (10th generation) | `gates/final-2026-10-01/ipad-full.xcresult` |
| Device runpath proof | `xcodebuild build-for-testing ... -destination 'id=<device-udid>'` plus one scoped UI test | not run, awaiting approval | physical device | `m1-device-runpath/` (empty) |
| Milestone 3 device lifecycle | signed `build-for-testing` and scoped lifecycle UI tests with `-destination 'id=<device-udid>'` | not run, awaiting approval | physical device | `m3-device-lifecycle/` (empty) |
| Release archive | `xcodebuild archive -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -destination 'generic/platform=iOS' -allowProvisioningUpdates ...` | not run, awaiting approval | signed archive | `archive/` (empty) |

Additional runs:

- End-to-end single method
  (`-only-testing:RoomScanStudioUITests/RoomSlice7EndToEndUITests/testSlice7PersonalReleaseEndToEnd`,
  iPhone 16 Pro Simulator): 1 passed, 0 failed, 18 valid `slice7-e2e-01`
  through `-18` PNG attachments, promoted with a SHA-256 manifest to
  `Docs/evidence/2026-10-01-ai-redesign-slice-7-screenshots/`. Attempt 1
  failed at its first navigation (a launch-time press was dropped; no foreign
  build ran) and is retained as diagnostic. The test now re-presses only while
  the source control is still on screen.
- Pre-change baseline, same iPhone scheme: 379 total, 378 passed, 0 failed,
  1 skipped (`gates/baseline-2026-10-01/`). The final total adds 17 deletion
  unit tests and 7 UI tests.
- Mutation controls (`mutations-2026-10-01/summary.json`): treating every
  deletion outcome as complete, skipping the journal's symlinked-ancestor
  check, journaling after package removal, and performing a remote delete
  from the purge requester each failed their target test. Every file was
  restored by digest and the restored class passed 17/17.

The concept-import step of the end-to-end test relaunches the same isolated
root with `--slice3-ui-fixture`, because the production import needs the
system file picker. No LiDAR capture, Face ID, live iCloud, physical erasure,
system share, TestFlight upload, App Store submission, CloudKit Production
schema change or hosted-service change was performed.

## 2026-10-02 — Slice 7 device lifecycle, signed archive and device storage defect

Evidence record: the 2026-10-02 reconciliation in
`Docs/evidence/2026-10-01-ai-redesign-slice-7-personal-release.md`. Tiers:
static, macOS compilation, Simulator, physical device and signed archive. With
operator approval this pass ran the Milestone 3 device lifecycle tests and the
end-to-end test on the operator's iPhone 17 Pro (iOS 26.6, 23G71), and built a
Release archive without export or upload. No real iCloud operation was
performed.

The device run found a production defect the Simulator cannot show. On a
device every storage root passes through the system link `/var ->
private/var`, and six private ancestor walkers rejected any symlinked
ancestor: the cloud-backup deletion journal, the AI package provenance
registry, the professional sync journal, recovery coordinator and sync
service, and the publication operation journal. Delete now with backup removal
failed and the AI workspace never opened. All six now use
`RoomStorageAncestorSafety`, which trusts only a root-owned link directly
under `/`. Red control: 6 of 7 new tests failed with the device errors.
Green: app unit suite 352/352 on Simulator. Mutations M5 (accept all links),
M6 (drop the top-level condition) and M7 (drop the root-owner condition) each
failed their target tests; M7 survived a first round until a fake-`FileManager`
test was added. The helper was restored by digest.

| Check | Command | Result | Tier | Artifact |
| --- | --- | --- | --- | --- |
| Device lifecycle, 3 tests | `xcodebuild test-without-building -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -destination 'id=<paired-device>' -derivedDataPath /tmp/roomscan-s7-device <only-testing list>` | 3 passed in attempt 8 (also in attempts 5 and 7) | physical device | `m3-device-lifecycle/attempt8-lifecycle-3-passed-e2e-device-moved.log` |
| Device end-to-end | same with `-only-testing:RoomScanStudioUITests/RoomSlice7EndToEndUITests/testSlice7PersonalReleaseEndToEnd` | 1 passed (350.7 s), same build as attempt 8 | physical device | `m3-device-lifecycle/attempt9-device-e2e.xcresult` |
| Device cleanup | `xcrun devicectl device uninstall app --device <paired-device> <bundle id>` for the app and the UI test runner | both uninstalled; no RoomScan app listed after | physical device | `m3-device-lifecycle/device-uninstall.txt` |
| Release archive | `xcodebuild archive -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -configuration Release -destination 'generic/platform=iOS' -archivePath <archive> -derivedDataPath /tmp/roomscan-s7-archive -allowProvisioningUpdates` | `** ARCHIVE SUCCEEDED **`; strict signature valid, team matches the local xcconfig, CloudKit container entitlement, encryption flag false, 0 `@rpath` dependencies; development-signed (`get-task-allow` true); not exported | signed archive | `archive/archive-inspection.txt` |
| Scaffold, Python, Core | `python3 -B Scripts/verify_xcode_scaffold.py`; `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`; `swift test` | `Static structure passed`; `Ran 89 tests`, `OK`; 366 tests, 0 failures | static, macOS | `gates/final-2026-10-02b-repo-config/` |
| Unsigned generic iOS build | root `AGENTS.md` command with `-derivedDataPath /tmp/roomscan-s7-final3/generic -jobs 4` | `** BUILD SUCCEEDED **`; no signing lines; inspector exit 0 | macOS compile | `gates/final-2026-10-02b-repo-config/unsigned-generic-build.log` |
| Full iPhone scheme | `xcodebuild test -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -destination 'platform=iOS Simulator,id=9BF8FA07-B824-4C7A-AD7C-A7C09B4D23A1' -derivedDataPath /tmp/roomscan-s7-final3/sim -parallel-testing-enabled NO -collect-test-diagnostics never -resultBundlePath <bundle> CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO` | 412 total, 411 passed, 0 failed, 1 skipped (Increase Contrast) | Simulator, iPhone 16 Pro, iOS 26.3.1 | `gates/final-2026-10-02b-repo-config/iphone-full.xcresult` |
| Full iPad scheme | `xcodebuild test-without-building` with the same flags and `-destination 'platform=iOS Simulator,id=FDDEC0DB-DB75-4FBA-8344-69E2A2819531'` | 412 total, 411 passed, 0 failed, 1 skipped (Increase Contrast) | Simulator, iPad (10th generation), iOS 26.3.1 | `gates/final-2026-10-02b-repo-config/ipad-full.xcresult` |

Artifact paths are relative to `.artifacts/slice7-personal-release-2026-09-30/`;
`gates/final-2026-10-02b-repo-config/SHA256SUMS` (SHA-256
`9e37011bc359a523180e658663e1d5e85f3625050f9a5a78d74c7857a86475b6`) binds 56
retained files. The matrix process was killed from outside during the iPad
lane's last test (411 of 412 reported, none failed). The iPad lane was rerun in
full with `test-without-building` on the same build products, and the
interrupted log is retained. The end-to-end test passed in both full schemes.

Nine device attempts were made. Attempts 1–4 and 6 were blocked or invalid
(test-bundle entitlements, a locked phone, defect 2, an incoming call, a
landscape phone). Attempts 5 and 7 failed the end-to-end test at its
raw-consent switch, whose knob sat below the screen edge while XCUITest
reported the row hittable. The test now scrolls the whole switch into view and
waits for the value to change before one retry; the assertion is unchanged.
Attempt 8 passed that step but lost the device mid-test. Bundles that showed
content outside the app were deleted with operator approval after review,
keeping redacted logs. The device identifier is redacted from all retained
text files.

The archive's provisioning profile lists `iCloud.org.roomscanstudio.app`, so
the container is assigned to the App ID. A first Simulator matrix that ran
with the git-ignored operator xcconfig present failed one test: the unsigned
build had the container identifier but no entitlement, so Check account
trapped in `CKContainer(identifier:)` (412 total, 410 passed, 1 failed,
1 skipped on iPhone; retained as
`gates/final-2026-10-02-diagnostic-operator-config-present/`). The final
matrix hid that file, matching CI, and `Docs/setup.md` now warns about it.

Not verified: real iCloud account, upload, recovery or deletion; physical
erasure; LiDAR capture; Face ID; system share; TestFlight or App Store
distribution; CloudKit Production schema. The privacy-policy URL is still not
configured.

## 2026-11-13 — Baseline backup-control scroll-direction reconciliation

Evidence tier: static structural verification, macOS compilation through
`build-for-testing`, and iOS 26.3.1 Simulator tests only. Environment: macOS
26.3.1 (25D771280a), Xcode 26.3 (17C529), dynamically selected RoomScan ArchViz
Mission iPhone 17 Pro (`BC0E6259-B2CB-4E36-A813-EF7398EAA472`) and iPad A16
(`CBC5D200-5196-452D-A89E-6DD3349DFAD9`). No physical-device, LiDAR, live
CloudKit, signing, provider or release evidence is claimed.

This test-only change gives `tapBackupControl` a `ScrollDirection` parameter
that defaults to `.forward` and passes it to `waitForHittable` without
`searchBothDirections`. Only the three post-operation/recovery List call sites
in `testBackupRecordDeletionRequiresConfirmationAndReportsHonestOutcome` and
`testReaperPurgeOnlyJournalsBackupDeletionUntilExplicitRun` select `.backward`.
Other backup controls remain forward-only. Production code, assertions,
identifiers and timeouts are unchanged.

The pre-change evidence is retained, not rewritten. Earlier interrupted lanes
under
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/simulator-baseline/run.SXAzjj/`
have incomplete result bundles without finalized `Info.plist` files; their
focused method completed on both devices, but neither interrupted lane is
counted as a full gate. The completed pre-change run under
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/full-baseline/run.dolhfg/`
passed iPhone with 412 total, 411 passed, zero failures and one skip in
4530.72 seconds. Its iPad lane reported 412 total, 410 passed, one failure and
one skip in 4077.26 seconds:
`testBackupDeletionControlsStayReachableAtAccessibilityXXXL` failed at
`XCTAssertTrue failed - cloudBackup.check` after 56.444 seconds. The retained
failure hierarchy is
`ipad-attachments/4C728BBA-4BA3-4747-B380-2E3362BCB899.txt`; it shows the app
back at `detail.scroll` rather than the backup sheet. These are diagnostic
runs, not acceptance evidence for the corrected helper.

Simulator selection used:

```sh
python3 -B Scripts/select_simulators.py \
  --github-output /Users/philipnora/room-scanner/room-scanner-archviz-readiness/baseline-scroll-fix/simulators.txt
```

The focused selector was
`-only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testBackupDeletionControlsStayReachableAtAccessibilityXXXL`.
The exact focused commands were:

```sh
xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination 'platform=iOS Simulator,id=BC0E6259-B2CB-4E36-A813-EF7398EAA472' \
  -derivedDataPath /Users/philipnora/room-scanner/room-scanner-archviz-readiness/baseline-scroll-fix/focused-derived \
  -resultBundlePath /Users/philipnora/room-scanner/room-scanner-archviz-readiness/baseline-scroll-fix/focused-iphone.xcresult \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testBackupDeletionControlsStayReachableAtAccessibilityXXXL \
  -parallel-testing-enabled NO -collect-test-diagnostics never \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO test

xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination 'platform=iOS Simulator,id=CBC5D200-5196-452D-A89E-6DD3349DFAD9' \
  -derivedDataPath /Users/philipnora/room-scanner/room-scanner-archviz-readiness/baseline-scroll-fix/focused-derived \
  -resultBundlePath /Users/philipnora/room-scanner/room-scanner-archviz-readiness/baseline-scroll-fix/focused-ipad.xcresult \
  -only-testing:RoomScanStudioUITests/RoomScanStudioUITests/testBackupDeletionControlsStayReachableAtAccessibilityXXXL \
  -parallel-testing-enabled NO -collect-test-diagnostics never \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO test
```

Focused iPhone passed 1/1 with zero failures/skips in 227.294 seconds of test
time and 318.05 seconds wall time. Focused iPad passed 1/1 with zero
failures/skips in 164.677 seconds of test time and 211.55 seconds wall time.

One shared build then supplied both unfiltered, serial full-scheme lanes:

```sh
xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination 'platform=iOS Simulator,id=BC0E6259-B2CB-4E36-A813-EF7398EAA472' \
  -derivedDataPath /Users/philipnora/room-scanner/room-scanner-archviz-readiness/baseline-scroll-fix/full-derived \
  -resultBundlePath /Users/philipnora/room-scanner/room-scanner-archviz-readiness/baseline-scroll-fix/build-for-testing.xcresult \
  -parallel-testing-enabled NO -collect-test-diagnostics never \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build-for-testing
```

Result: `** TEST BUILD SUCCEEDED **`, 46.15 seconds wall time. Each following
full lane had a 6000-second external timeout and no `-only-testing` filter:

```sh
xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination 'platform=iOS Simulator,id=BC0E6259-B2CB-4E36-A813-EF7398EAA472' \
  -derivedDataPath /Users/philipnora/room-scanner/room-scanner-archviz-readiness/baseline-scroll-fix/full-derived \
  -resultBundlePath /Users/philipnora/room-scanner/room-scanner-archviz-readiness/baseline-scroll-fix/full-iphone.xcresult \
  -parallel-testing-enabled NO -collect-test-diagnostics never \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO test-without-building

xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination 'platform=iOS Simulator,id=CBC5D200-5196-452D-A89E-6DD3349DFAD9' \
  -derivedDataPath /Users/philipnora/room-scanner/room-scanner-archviz-readiness/baseline-scroll-fix/full-derived \
  -resultBundlePath /Users/philipnora/room-scanner/room-scanner-archviz-readiness/baseline-scroll-fix/full-ipad.xcresult \
  -parallel-testing-enabled NO -collect-test-diagnostics never \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO test-without-building
```

| Lane | Result | XCTest duration | Wall duration | Result bundle |
| --- | --- | --- | --- | --- |
| Full iPhone | 412 total, 411 passed, 0 failed, 1 skipped | 4138.786 s | 4522.82 s | `full-iphone.xcresult` |
| Full iPad | 412 total, 411 passed, 0 failed, 1 skipped | 3807.195 s | 4196.58 s | `full-ipad.xcresult` |

The sole skip on each device was
`testTrashIncreaseContrastKeepsListOrderAndDetailLegible`, because Increase
Contrast was off; this is the known conditional contrast-lane skip. No other
failure or skip occurred.

Final artifacts are rooted at
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/baseline-scroll-fix/`.
The table's bundles, `full-*-summary.json`, `full-*.log`,
`build-for-testing.log`, focused bundles/summaries/logs and exported
`full-iphone-attachments/` and `full-ipad-attachments/` are retained there.
Attachment review covered the final `VAL-BACKUP-025` Accessibility XXXL pending
control screenshots and `axxxl-control-frames` on both devices. iPhone control
heights were 77.33, 139.33 and 201.33 points; iPad heights were 77.5 and 139.5
points. The final iPhone capture shows Retry and Delete pending backups
visible. The final iPad captures show the pending actions reached at the sheet
edges, including partial clipping at a captured scroll position; the existing
hittability and minimum-target assertions passed, and no visual assertion was
changed. Successful bundles contain no failure hierarchy; the prior failed
hierarchy cited above was inspected separately.

Core tests, Python unit tests and an unsigned generic device build were not
rerun for this test-only scroll correction. The full build-for-testing supplied
the compilation check. No HostedService file was touched.

After the test and reconciliation edits,
`python3 -B Scripts/verify_xcode_scaffold.py` returned `static structure
passed` in 210.06 seconds. Its output is retained as `scaffold-final.log` in
the same external evidence root.

## 2026-11-13 — ArchViz Milestone 1 exact architectural units (`m1-exact-units`)

Scope is Foundation-only Core code: `RoomArchitecturalUnits` (exact
`0.0254 m/in` conversion, finite and bounded validation), `RoomUnitFormatter`
with `RoomDisplayUnit` (US fractional quarter-inch, US decimal-inch, metric
meters, metric centimeters), `RoomUnitError`, and internal exact-decimal
parsing. No app, PBX, `Package.swift`, `HostedService/`, or professional
boundary file changed. Scene persistence and app wiring remain for later
features.

Canonical storage is a finite `Double` in meters. Thirty-six, 42, 48, and 60
inches convert to the exact literals `0.9144`, `1.0668`, `1.2192`, and `1.524`.
The naive product `48 * 0.0254` rounds to `1.2191999999999998`, so the
conversion multiplies by 254 and divides by 10,000 once. Parsed decimal text
uses the same exact path. Display labels round only the printed text and never
change the stored value.

Commands run from the repository root, on macOS with Swift 6.2.4:

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter 'RoomArchitecturalUnitsTests\|RoomUnitFormatterTests'` | 0 | 30 new tests passed, 0 failures. Covers exact thresholds, JSON literals, golden labels, parse cases, malformed and overflow inputs, precision failures, and unit-switch identity. |
| `swift test` | 0 | 396 Core tests passed, 0 failures. Log: `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-exact-units/swift-test-full.log`. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed`. Log: `.../m1-exact-units/scaffold.log`. |
| `git diff --check` | 0 | No whitespace errors. |

Mutation controls were applied temporarily, then the source files were restored
byte-for-byte. A naive `inches * 0.0254` conversion failed two threshold test
methods. Accepting a bare fraction in metric mode failed one malformed-input
test method. Removing the non-finite guard failed two test methods, with six
assertion failures.

Evidence tier is Core XCTest only. No Simulator, device, Xcode app build, or
live-provider check was run for this feature, because it changes no app or PBX
membership. The unsigned generic iOS build is owed by the first app-integrating
feature.

Parser and formatter choices for later reviewers: bare numbers use the display
unit, explicit `m`/`cm`/`mm`/`'`/`"` markers win, fractions allow only
denominators 2, 4, 8, and 16, and `3'-13"` is accepted as 49 inches. Labels use
`3'-6 1/4"`, `0'-0 1/4"`, `3'-6.25"`, `0.914 m`, and `91.4 cm`. Canonical values
must stay within 100,000 m in magnitude.

## 2026-11-13 — ArchViz Milestone 1 architectural scene schema (`m1-architectural-scene-schema`)

Scope is Foundation-only Core code for the versioned `roomscan-arch-scene-v1`
contract: `RoomArchitecturalScene` with canonical sorted encoding and SHA-256
digests, `RoomArchitecturalSceneCodec` (fail-closed byte scan for duplicate
members, non-finite numbers, control characters, invalid escapes, trailing
content, and nesting beyond 64), closed-key and closed-discriminator decoding,
stable identifiers, the wall graph (`RoomArchitecturalWall`, floor nodes, miter
and butt joins, independent face materials, 4-inch vinyl or wood cove base),
hosted openings (`RoomWallOpening` with single and double swing doors,
storefronts, Rx pass-throughs, drive-thru windows, and cased portals), and BIM
families (slabs, ceilings, soffits, rectangular and round columns, wet-wall and
plumbing chases) with contour and hole polygons. No app, PBX, `Package.swift`,
`HostedService/`, or professional boundary file changed. Persistence
(`architectural-scene.json`), wall editing operations, and opening
move or split behavior remain for later features.

Exact-value evidence: 4.75 in stores as `0.12065` m, 6 in as `0.1524` m, 8 in as
`0.2032` m, a 4-inch cove as `0.1016` m, a 2 ft by 4 ft ACT pitch as exactly
`0.6096` by `1.2192` m, and a 2 ft by 2 ft ACT pitch as exactly `0.6096` by
`0.6096` m. A minimal scene encodes to a pinned golden byte string, and repeated
encodes are byte-identical with a digest equal to `RoomSHA256.hexDigest`.

Commands run from the repository root, on macOS with Swift 6.2.4:

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter 'RoomArchitecturalScene\|RoomArchitecturalWallGraph\|RoomArchitecturalBIM'` | 0 | 51 tests passed, 0 failures across the scene, opening, wall-graph, and BIM classes. The first run of this set had nine failures, all from a fixture that gave pharmacy-bay walls a material missing from its own table. The fixture was corrected; no validator changed. Log: `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-architectural-scene-schema/focused-3.log`. |
| `swift test --filter 'testByteLevelMalformationsFailClosedBeforeTypedDecoding'` | 0 | 1 test passed. Duplicate members, trailing content, unterminated objects, raw control characters, invalid escapes, and nesting beyond the limit each throw `malformedDocument`. |
| `swift test` | 0 | 448 Core tests passed, 0 failures (396 baseline plus 52 new). Log: `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-architectural-scene-schema/full-swift-test.log`. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed`. Log: `.../m1-architectural-scene-schema/scaffold.log`. |
| `git diff --check` (new files included via intent-to-add, then reset) | 0 | No whitespace errors. The index was restored to its prior state. |

Mutation controls were applied one at a time to a scratch copy of the source
file, the focused architectural tests ran, and the original bytes were restored
and compared with `cmp`. Each control failed the test written for that rule:

| Control | Rule disabled | Test that failed |
| --- | --- | --- |
| M1 | Non-adjacent polygon edge crossing check | `testSelfIntersectingAndDegeneratePolygonsFailClosed` |
| M2 | Shared-node overlap rejection for walls | `testCrossingTJunctionsAndOverlappingWallsFailClosed` |
| M3 | ACT and grid pitch variant match | `testCeilingPitchMustMatchItsVariantExactly` |
| M4 | Exact 4-inch cove height (loosened to 0.01 m) | `testCoveBaseIsExactlyFourInchesAndStaysBelowItsWall` |
| M5 | Hole-on-hole overlap rejection | `testHolesMustLieStrictlyInsideTheirContourAndMayNotOverlap` |
| M6 | Duplicate JSON member rejection | `testByteLevelMalformationsFailClosedBeforeTypedDecoding` |
| M7 | JSON nesting limit | `testByteLevelMalformationsFailClosedBeforeTypedDecoding` |

Policy choices for later reviewers: slab elevations may be zero but not
negative; ceiling elevations must be positive; soffit bottoms may be zero but
top must exceed bottom; holes must lie strictly inside their contour and touch
no contour edge; a ceiling pitch must equal its variant exactly, and flat or
plenum ceilings carry no pitch. Openings may stack vertically but may not
overlap in both span and height. Identifiers are ASCII, 1 to 128 characters.

Evidence tier is Core XCTest only. No app or PBX file changed, so no Xcode
build, Simulator, or device check applies to this feature. The pre-existing
deprecation and unused-result warnings in older Core tests were not touched.

## 2026-11-13 — ArchViz Milestone 1 additive architectural scene persistence (`m1-additive-scene-persistence`)

Scope is the optional revision-owned `architectural-scene.json` in
`LocalRoomProjectStore`. Changed files are `LocalRoomProjectStore.swift`,
`RoomModels.swift` (an optional `architecturalScene` on `RoomRevisionPackage`
with a defaulted initializer, and the `invalidArchitecturalScene` error case),
and the new `LocalRoomProjectStoreArchitecturalSceneTests.swift`. No app, PBX,
`Package.swift`, `HostedService/`, professional boundary, publication, or CI
file changed. Raw capture, native USDZ, evidence, and legacy head ZIP bytes
are not written by any new code path.

Behavior, by the validation assertions it serves:

- Absent scene: a legacy revision loads with `architecturalScene == nil`. Loading
  writes nothing. Scene creation happens only through
  `commitArchitecturalSceneRevision`, which is the explicit initialization path.
- Present scene: must be a regular file, decode under the closed schema, and
  re-encode to identical bytes. Truncated, unsupported-version, rule-violating,
  and non-canonical (pretty-printed) documents throw
  `invalidArchitecturalScene` and leave head and bytes unchanged. Non-canonical
  bytes are rejected so copies and digests keep one scene identity.
- Reserved name: `architectural-scene.json` at the revision root is rejected as
  an input asset, including `Architectural-Scene.json` and Unicode-normalized
  aliases. Nested `attachments/architectural-scene.json` stays an ordinary
  attachment. A root alias found in a package is rejected rather than copied.
- Expected-head CAS: `commitArchitecturalSceneRevision` checks the head under the
  root lock before staging. A stale head throws `parentDoesNotMatchHead`. Each
  accepted call creates exactly one `.edit` child that copies the parent's
  non-scene files and captures the parent's evidence plan unchanged.
- Carry rules: semantic edits (`commitEditRevision`, `appendEditRevision`,
  `appendRevision` without a restore, and fixture rescan) carry the head scene.
  Duplicate copies the source head's scene bytes into the new project. Revert
  and restore (`restoreAsNewRevision`, and `appendRevision` with a
  `restoredFromRevisionID`) carry the selected source's scene. A legacy source
  yields a scene-free child.
- Faults: two points are added. `afterRevisionStagingBeforeMarker` leaves no
  marker and no staging residue, and the head stays at the parent.
  `afterRevisionManifestBeforeMarkerRemoval` fires after the manifest names the
  child. The call reports `injectedFailure`, but reconciliation keeps the child,
  removes the marker, and a retry with the old expected head is rejected rather
  than duplicating the child.
- Backup and recovery: backups bind each revision's `architectural-scene.json`
  byte-for-byte. Legacy backups keep their previous closure. Recovery validates
  the restored scene through the staged package load. A malformed archived scene
  promotes nothing and reports
  `storageFailure("Recovered architectural scene failed validation: invalidArchitecturalScene(...)")`.

Commands run from the repository root, on macOS, with output retained under
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-additive-scene-persistence/`:

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter LocalRoomProjectStoreArchitecturalSceneTests` (red, before store changes) | 1 | 10 new scene tests failed on the unimplemented commit stub: `Executed 10 tests, with 10 failures (9 unexpected)`. Log: `red-phase-scene-tests.log`. |
| `swift test --filter LocalRoomProjectStoreArchitecturalSceneTests` (during development, 12 tests) | 0 | 12 tests passed after the malformed-archive and concurrent-completion tests were added. Earlier development runs are not retained. |
| `swift test --filter LocalRoomProjectStoreArchitecturalSceneTests` (final) | 0 | `Executed 13 tests, with 0 failures (0 unexpected)`. Log: `focused-scene-tests.log`. |
| `swift test` | 0 | `Executed 461 tests, with 0 failures (0 unexpected)`. This is the 448-test Core count recorded at HEAD `f4098c3`, plus the 13 new tests. Log: `full-swift-test.log`. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed`. Log: `scaffold.log`. |
| `git diff --check` | 0 | No whitespace errors. |

Mutation controls were applied one at a time to the store file, the target test
ran, and the original bytes were restored and compared byte-for-byte. Each
control failed the test written for its rule:

| Control | Rule disabled | Test that failed |
| --- | --- | --- |
| M1 | Canonical-bytes check on load | `testMalformedPresentSceneFailsClosedWithoutHeadOrByteChange` |
| M2 | Duplicate carries the source scene | `testDuplicateRevertAndEditCarryExactSceneBytesWithAppendOnlyLineage` |
| M3 | Case/Unicode alias rejection for asset input | `testReservedSceneFilenameIsRejectedAsAssetInputWithoutPromotion` |
| M4 | Backup binds the scene document | `testBackupRecoveryRetainsExactSceneBytesAndLineage` |
| M5 | Fault before the marker | `testSceneCommitFaultMatrixLeavesTruthfulRecoverableState` |
| M6 | Fault after the manifest, before marker removal | `testSceneCommitFaultMatrixLeavesTruthfulRecoverableState` |
| M7 | Generic revert inherits the head scene | `testGenericRevertAppendCarriesTheRestoredSourceSceneNotTheHead` |
| M8 | Typed scene diagnostic in recovery | `testBackupRecoveryFailsClosedForMalformedSceneInArchive` |

Log: `mutation-controls.log`. Evidence tier is Core XCTest and static checks only.
No Simulator, device, Xcode app build, or live-provider check was run. The unsigned
iOS build was not run because no app or PBX file changed. The app has no
exhaustive switch over `RoomProjectStoreError`, and its two
`RoomRevisionPackage(manifest:payload:)` call sites still compile against the
defaulted initializer.

Limits and deferred work for later reviewers:

- `VAL-CORE-016` is only partly covered. No scene-to-semantic compatibility
  projection is derived in this feature. Architectural commits carry the parent's
  legacy semantic snapshot byte-for-byte, and the scene is never written through
  the payload. Projection regeneration and the projection write-path rejection
  are owned by later Milestone 1 features.
- The same-process actor and root lock serialize the racing-writer test. The
  test makes no cross-process claim.
- A `afterRevisionManifestBeforeMarkerRemoval` failure returns an error even
  though the child is committed. Callers should reload before retrying.

### 2026-11-13 addendum — validation-stage fault seam and projection correction

Added `RoomProjectStoreFaultPoint.afterRevisionStagingBeforeValidation`. The
store throws it after the staged asset copy and before the staged revision is
validated and the ownership marker is written. The fault matrix now covers four
points: staging before validation, validated staging before the marker,
promotion before the manifest, and manifest before marker removal. The earlier
M5 row above refers to the validated-staging point.

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter testSceneCommitFaultMatrixLeavesTruthfulRecoverableState` (red, new point declared but not thrown) | 1 | `Expected an injected failure at afterRevisionStagingBeforeValidation`; the commit succeeded and the case failed on five assertions. Log: `red-phase-validation-seam.log`. |
| `swift test --filter LocalRoomProjectStoreArchitecturalSceneTests` (green) | 0 | `Executed 13 tests, with 0 failures (0 unexpected)`. Log: `focused-scene-tests-validation-seam.log`. |
| Mutation control: throw line removed from `appendRevisionLocked`, store restored and compared byte-for-byte | 1 | `RESTORED_BYTE_IDENTICAL=True`; the matrix test failed with `Expected an injected failure at afterRevisionStagingBeforeValidation`. Log: `mutation-validation-seam-removed.log`. |
| `swift test` | 0 | `Executed 461 tests, with 0 failures (0 unexpected)`. Log: `full-swift-test-validation-seam.log`. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed`. Log: `scaffold-validation-seam.log`. |
| `git diff --check` | 0 | No whitespace errors. |

Correction to the limits above: `VAL-CORE-016` is assigned only to
`m1-additive-scene-persistence` in `features.json`, and no later feature lists
it. The statement that later Milestone 1 features own projection regeneration
was wrong. Scene-to-semantic projection derivation is not implemented in this
feature. Choosing the mapping rules, the provenance labels, and whether
projections are persisted in the payload or derived on read needs an
orchestrator decision. This is recorded as an open item for that decision, not
as a passing check.

### 2026-11-13 addendum — read-only compatibility projection (`m1-additive-scene-persistence`)

Scope: a scene-bearing revision exposes a derived semantic compatibility view,
and every generic semantic write on it is rejected before staging. Core only. No
app, PBX, publication V1, HostedService, raw-evidence, or legacy-archive code
changed.

Implemented:

- `RoomProjectStoreError.readOnlyArchitecturalProjection(revisionID:)`, naming
  the revision whose raw semantics a write tried to change.
- A guard in `appendRevisionLocked`, after the expected-head and restore checks
  and before any directory or staging work. For a scene-bearing child, the
  candidate semantic snapshot must equal the raw snapshot of the supplying
  revision (`restoredFromRevisionID`, or the head), after projectID and
  revisionID are normalized. The guard covers `appendRevision`,
  `appendEditRevision`, `commitEditRevision`, and `acceptFixtureRescan`.
  `commitArchitecturalSceneRevision` and `restoreAsNewRevision` pass the
  supplying revision's raw payload, so they remain allowed. Scene-free children
  keep unrestricted legacy behavior.
- `RoomArchitecturalSemanticProjection.structuralSnapshot(scene:projectID:revisionID:captureEvidence:)`
  and `RoomRevisionPackage.compatibilitySemanticSnapshot`. A scene-free revision
  returns `payload.semanticSnapshot` exactly. A scene-bearing revision
  regenerates the view on every call, and nothing is cached or written. The
  mapping follows architecture §3.3: walls to `wall`; doors to `door`; windows
  and drive-thru windows to `window`; Rx pass-throughs and cased portals to
  `opening`; slabs to `floor`; ceilings to zero-height `ceiling`; columns to
  `column`. Elements use manual origin, structural mobility, unknown
  classification confidence, empty flattened attributes, and the
  `RoomArchitecturalScene` framework. Capture IDs are copied only as a pair from
  the revision's evidence plan. `objectElements` stays empty.

Tests added:

- `LocalRoomProjectStoreArchitecturalSceneTests` (8 new):
  `testSemanticWritesOnSceneBearingHeadFailBeforeStagingWithTypedError`,
  `testNonsemanticEditAndArchitecturalCommitRemainSupportedOnSceneBearingHead`,
  `testSceneFreeHeadKeepsUnrestrictedSemanticEditsAndStaysSceneFree`,
  `testProjectionGeometryPassesTheStoreSemanticRulesOnceIdentifiersUseStoreGrammar`,
  `testSceneChildStoresRawSemanticsAndReadingTheViewWritesNothing`,
  `testConcurrentReaderDuringStagedPromotionObservesOnlyCompleteChild`,
  `testFixtureRescanCannotChangeSemanticsOfSceneBearingHeadAndStagesNothing`,
  `testFixtureRescanOnSceneFreeHeadKeepsUnrestrictedLegacySemantics`.
- `RoomArchitecturalSemanticProjectionTests` (new file, 13 tests): structural
  mapping and omissions, manual provenance, wall, opening, slab, ceiling, and
  column transforms and contours, a raised host base, determinism through a
  canonical round trip, an empty scene, capture binding, and the compatibility
  view for scene-free and scene-bearing revisions.

Commands run from the repository root. Output is under
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-additive-scene-persistence/`:

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter 'LocalRoomProjectStoreArchitecturalSceneTests\|RoomArchitecturalSemanticProjectionTests'` (first run) | 1 | Test target did not compile: missing `await` on actor calls and awaits inside autoclosures. Log `focused-green-1.log`. This is a compile failure, not a behavioral red. |
| same, second run | 1 | 3 failures. Two were test bugs (a stale revision ID in an expected value and a material name missing from the fixture table). One showed that dotted scene IDs are rejected by the store grammar. Log `focused-green-2.log`. |
| same, third run | 1 | Only the two rescan tests failed: the hand-built candidate lacked fixture origin and provenance, so it threw `invalidCandidateGeometry`. Log `focused-green-4.log`. |
| same, fourth run | 0 | `Executed 34 tests, with 0 failures`: 21 store tests and 13 projection tests. Log `focused-green-5.log`. |
| Mutation G1: guard disabled with `if false, resolvedScene != nil`, filter `testSemanticWritesOn\|testFixtureRescanCannot\|testNonsemanticEdit\|testProjectionGeometry\|testSceneFreeHead` | 1 | 15 failures in `testSemanticWritesOnSceneBearingHeadFailBeforeStagingWithTypedError` and `testFixtureRescanCannotChangeSemanticsOfSceneBearingHeadAndStagesNothing`. The other three passed. Log `mutation-guard-disabled.log`. The file was restored from a saved copy and compared byte-for-byte (`RESTORED_IDENTICAL`). |
| `swift test` | 0 | `Executed 482 tests, with 0 failures (0 unexpected)`. Log `full-swift-test.log`. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed`. Log `scaffold.log`. |
| `git diff --check` | 0 | No whitespace errors. |

Evidence tier: macOS Core XCTest and static checks only. No Simulator, device,
Xcode app build, or live-provider check was run, and no app or PBX file changed.

Limits and open items:

- Payload versus derived. The implementation derives the view on read and
  never persists it, as architecture §3.3 specifies. That section also gives the
  mapping rules, so the earlier open item is answered by the architecture
  document. No separate orchestrator confirmation was obtained. Treat the
  decision as unconfirmed until one is recorded.
- Identifier grammar mismatch. Scene IDs contain dots, for example
  `wall.north.west`. The legacy semantic grammar,
  `RoomPathValidation.isSafeStableIdentifier` (`[A-Za-z0-9_-]`), rejects them.
  `RoomViewerEditor` element validation rejects them too. The projection keeps
  scene IDs, following the spec's "stable architectural IDs". No current path
  persists a projection, so the mismatch is not hit. A future consumer that
  validates projected elements with the legacy grammar will reject them. This
  needs an orchestrator decision: keep dotted IDs, or map them to store-grammar
  IDs.
- Oracle change. The first version of the store-rule control test expected the
  full projection to persist. It failed on the identifier mismatch above. The
  test now asserts that dotted IDs are rejected, and that the same geometry with
  normalized IDs passes the other store rules. The change is disclosed here.
- Order of work. The guard and projection were written before these tests.
  The behavioral control is mutation G1, not a run before implementation.
- No app code reads `compatibilitySemanticSnapshot` yet.
- The rescan tests build their own deterministic proposal, because the helpers
  in `RoomRescanTests` are private.
- The concurrent-reader test uses the same-process lock and makes no
  cross-process claim.
- The new tests compare raw evidence and `semantic-model.json` bytes with
  `byteSnapshot`. They do not compare legacy ZIP bytes directly. The full-suite
  pass covers the existing legacy export tests.

## 2026-11-14 — ArchViz Milestone 1 projection compatibility evidence (`m1-projection-compatibility-evidence`)

Scope: reconciles `VAL-CORE-016` with the two decisions the orchestrator
approved after the 2026-11-13 entries. Core only. No app, PBX, publication V1,
HostedService, raw-evidence, or legacy-archive code changed. The earlier entries
stay as written. Their open items are answered here, not rewritten.

Decisions reconciled:

- Derive-on-read model. A scene-bearing revision exposes a semantic view derived
  from `RoomArchitecturalScene` on each read. The view is never written to
  `semantic-model.json`, publication inputs, raw evidence, or legacy archives. This
  answers the "payload versus derived" open item in the 2026-11-13 addendum.
- Identifier mapping. Each projected element ID is `arch-` plus the lowercase
  SHA-256 hex of the exact architectural ID's UTF-8 bytes. That is 69 characters
  and passes `RoomPathValidation.isSafeStableIdentifier` unchanged. Punctuation
  and case variants such as `wall.a`, `wall-a`, and `wall_a` stay distinct, with
  no dot-to-dash alias. This answers the "identifier grammar mismatch" open item.
  The exact architectural ID stays in `provenance.sourceIdentifier`, and host-wall
  or scene parents stay exact in `parentSourceIdentifier`.

Implemented:

- `RoomArchitecturalSemanticProjection.semanticIdentifier(forArchitecturalIdentifier:)`
  and `identifierPrefix`, both public and pure. Every element builder passes its
  raw architectural ID to the shared `element(architecturalID:...)` helper, which
  applies the mapping. Elements sort by projected ID.
- Capture binding, geometry, omissions, and read-only behavior are unchanged.
  The legacy validators are not relaxed. `RoomRevisionEditor` and
  `LocalRoomProjectStore` accept the projection unmodified.

Tests:

- `RoomArchitecturalSemanticProjectionTests` (16 tests, 4 new or rewritten for
  this feature). Golden mapped IDs for every projected element, plus omitted and
  punctuation variants, were computed outside Swift with
  `printf '%s' '<id>' | shasum -a 256`. The file checks each mapped ID against
  those goldens, its 69-character length, its `arch-` prefix, and the store grammar.
  Also covered: sorting by mapped ID, exact `sourceIdentifier` and
  `parentSourceIdentifier` provenance, a punctuation-variant collision control, and
  a consumer smoke path. `RoomRevisionEditor` renames, resizes, and annotates by
  mapped ID, and the same editor rejects a raw dotted ID. `RoomFloorPlanProjection`
  reads the same IDs.
- `LocalRoomProjectStoreArchitecturalSceneTests.testProjectionGeometryPassesTheStoreSemanticRulesWithoutIdentifierRewriting`
  (renamed from `...OnceIdentifiersUseStoreGrammar`). It persists the projection
  directly through `appendRevision`, with no dot rewrite, and it keeps a raw dotted
  ID as a rejected control.
- `RoomArchitecturalProjectionZIPEvidenceTests.testLegacyHeadZIPIsByteIdenticalAroundProjectionAccessAndRejectedProjectionWrites`
  (new). It exports the legacy head with its archive bytes, SHA-256, manifest
  digest, entry list with per-entry digests, and native `RoomScan.usdz` digest,
  both before and after projection access and rejected writes. Rejected writes
  cover the derived projection, the removed object, the relabeled structure, the
  append-edit path, and the generic append path, and each must fail with
  `readOnlyArchitecturalProjection`. The store's file bytes are compared before
  and after those writes. The scene child is exported separately. Its archive and
  manifest must differ from the parent's, while its native digest must match the
  parent's, and its exported `revision/semantic-model.json` must match the stored
  raw file.

Oracle change disclosed: the earlier store control asserted that the projected
dotted IDs were rejected, then normalized dots to dashes to pass. That oracle is
retired. Projected IDs now pass directly, and the raw dotted ID stays the
rejected control.

Commands run from the repository root. Output is under
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-projection-compatibility-evidence/`:

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter RoomArchitecturalSemanticProjectionTests` against the committed projection source (`git show HEAD:` restored temporarily, then the edited file restored and compared byte-for-byte) | 1 | Red. `Executed 16 tests, with 12 failures (1 unexpected)`. Failures are missing mapped IDs such as `Missing wall.north.west`, and the `RoomRevisionEditor` rejection of raw dotted IDs. Log `red-projection-tests.log`. |
| `swift test --filter 'RoomArchitecturalSemanticProjectionTests\|LocalRoomProjectStoreArchitecturalSceneTests\|RoomArchitecturalProjectionZIPEvidenceTests'` | 0 | `Executed 38 tests, with 0 failures (0 unexpected)`: 16 projection, 21 store, and 1 ZIP evidence test. Log `green-focused-1.log`. |
| Mutation M-alias: `_` hashed as `-` in `semanticIdentifier`, filter `testPunctuationWallVariantsInOneSceneProjectToDistinctElementsWithExactSources`, source restored and compared byte-for-byte | 1 | `RESTORED_BYTE_IDENTICAL`. The collision test failed at its distinct-ID assertions, lines 184 and 588. Log `mutation-underscore-alias.log`. |
| `swift test` (full Core suite) | 0 | `Executed 486 tests, with 0 failures (0 unexpected)`. Log `full-swift-test.log`. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed`. Log `scaffold.log`. |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | `Ran 120 tests`, `OK`. Log `verifier-unittest.log`. |
| `git diff --check` | 0 | No whitespace errors. Log `diff-check.log`. |

Evidence tier: macOS Core XCTest and static checks only. No Simulator, device,
Xcode app build, or live-provider check was run, and no app or PBX file changed.

Limits and open items:

- Single-project limit. `materializeHeadForExport` exports only the current head,
  and rejected projection writes need a scene-bearing child to exist. A legacy
  head therefore cannot be exported again after a scene child is committed in the
  same project. The legacy before/after comparison uses a separate legacy project
  in the same store and process, and the scene chain runs in its own project. This
  shows that projection access and rejected writes do not change the legacy head's
  ZIP. It does not cover a legacy project that becomes a scene child in place.
- Public API added: `semanticIdentifier(forArchitecturalIdentifier:)` and
  `identifierPrefix`. Consumers that need an element's projected ID call the
  first one. No app code reads `compatibilitySemanticSnapshot` yet.
- Golden digests come from `shasum`, not from `RoomSHA256`, so the mapping rule is
  checked independently of the code under test.
- The existing `RoomExportTests` helpers are `private`. The new ZIP test copies
  them, which keeps this feature's test file self-contained.

## 2026-11-13 M1 blueprint revision editor (Core)

Scope: Core and store only. This adds calibrated PDF, PNG, and JPEG underlay
models, and Core editing for dimension, template, freehand, and calibrated-tracing
rooms. It covers walls, openings, ceilings, soffits, and underlays, with no LiDAR
or capture evidence. Core never decodes underlay files. App decoding, UI, and
PBX files are out of scope and did not change. Base HEAD: `7f9a63f`.

What changed:

- `RoomArchitecturalUnderlay.swift` (new): underlay kind, two-point calibration
  (exact meter scale from the entered length, rotation, and residuals), source
  identity with a safe `underlays/` resource path, and opacity from 0 to 1.
- `RoomArchitecturalScene.swift`: `underlays` field. It is sorted and omitted
  from encoding when empty, so legacy scene bytes do not change.
- `RoomArchitecturalSceneValidation.swift`: underlay validation and new reasons
  `coincidentFloorNodes`, `openingStraddlesSplit`, `coincidentCalibrationPoints`,
  `unsafeResourcePath`, `resourceKindMismatch`, and `invalidDigest`. The
  coincident-floor-node check runs after wall validation, so a collapsed wall
  still reports `zeroLengthWall`.
- `RoomArchitecturalSceneEditor.swift` (new): wall thickness presets (interior
  4.75 in = 0.12065 m; exterior 6 to 8 in = 0.1524 to 0.2032 m), add, split
  (hosted openings are rehosted, and straddling openings are rejected), move
  floor node (a coincident target is rejected before rebuild), resize, finishes,
  delete (removes hosted openings and orphaned nodes), opening, ceiling, soffit,
  and underlay set/remove. `RoomArchitecturalGridSnap` snaps freehand points to a
  3-inch pitch.
- `RoomArchitecturalRoomFactory.swift` (new): rectangular template and empty scene.
- `RoomBlueprintDraft.swift` (new): metadata, scene, and underlay resource inputs.
- `LocalRoomProjectStore.swift`:
  - `saveBlueprintDraft(_:decision:)` validates metadata, scene, and underlay
    inputs before any root read or write. A discard returns nil before ID
    generation. A save commits one `.initial` revision with no capture evidence,
    through the existing staged promotion.
  - `commitArchitecturalSceneRevision` gains `assets:` (default `[]`). A parent
    underlay file stays in the child only while the new scene names it. A supplied
    input at the same path replaces the child's copy. Inputs must be under
    `underlays/`, be named by the scene, and match its bytes.
  - `loadRevision` checks each declared underlay file's size and SHA-256, and it
    rejects undeclared `underlays/` files.

Red and green history. Logs are under
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-blueprint-revision-editor/`.

- `full-model.log` (exit 1): 531 tests, 2 failures in `RoomArchitecturalWallGraphTests`.
  The coincident-node rule ran before `zeroLengthWall`. Fixed by moving the check
  after wall validation.
- `focused-3.log` (exit 1): compile errors in the new store tests. The cause was
  actor-isolated `load` calls inside `XCTUnwrap` and `XCTAssertEqual` autoclosures,
  plus a wall length accessor that does not exist. Fixed by hoisting the loads and
  computing plan length from floor nodes.
- `focused-5.log` (exit 1): 1 failure left after the earlier test fixes. Test-side
  defects only: the expected package list named a project-level ownership file the
  store never writes, and the mismatched-digest case staged bytes that matched the
  recorded digest. The test was corrected. The implementation did not change.
- `focused-6.log` (exit 0): 19 of 19 for wall graph and blueprint store.
- `full-2.log` (exit 1): 531 tests, 1 failure. Moving a node onto another reported
  `zeroLengthWall` rather than `coincidentFloorNodes`. Fixed with an explicit target
  check in `moveFloorNode`.
- `focused-7.log` (exit 1): 2 failures in `testCalibrationRoundTripsThroughCodableWithoutDrift`.
  A bare `JSONEncoder` produced different key order across encodes in one process.
  The test now uses `.sortedKeys`, as the production scene codec does.
- `focused-8.log` and `focused-8b.log` (both exit 0): 54 of 54 for wall editing,
  wall graph, blueprint store, opening, and underlay suites, run twice in a row.
- `full-3.log` (exit 0): 532 tests, 0 failures. The baseline before this work was 486.

Mutation controls. Each mutation changed one source line, ran the 54 tests above,
and then restored the file. The restored file was compared byte-for-byte with its
pre-mutation copy, and every restore matched. Summary:
`mutation-summary.txt`; per-mutation logs: `mutation-M*.log`.

| Mutation | Result |
| --- | --- |
| M1: interior thickness 0.12065 to 0.121 | Detected: 4 failures in exact-thickness tests |
| M2: coincident free-node check disabled | Detected: `testFreeFloorNodeCannotSharePlanPositionWithAnotherNode` fails |
| M3: underlay resource prefix check removed | Detected: 2 failures in unsafe-reference tests |
| M4: split opening rehost offset left uncut | Detected: 2 failures with `openingOutsideHost` |
| M5: load-time SHA-256 check disabled | Detected: tampered underlay accepted, load-failure test fails |
| M6: pre-write digest check disabled | Not detected: 0 failures. The load-time digest check rejects the same input before promotion, so the pre-check is a redundant fail-fast layer. |
| M7: undeclared `underlays/` file accepted on load | Detected: undeclared-file load test fails |
| M8: calibration scale multiplied by 1.0001 | Detected: 6 failures against exact 3.6576 m and 4.2672 m |
| M9: move-onto-node pre-check disabled | Detected: `zeroLengthWall` instead of `coincidentFloorNodes` |
| M10: parent file not dropped at a supplied path | Detected: `duplicateAssetDestination` in the replacement test |
| M11: parent underlay files always carried | Detected: removal test rejects the stale resource |

Validators, run from the repository root:

- `swift test` (full Core suite), exit 0: 532 tests, 0 failures (`full-3.log`).
- `python3 -B Scripts/verify_xcode_scaffold.py`, exit 0: `static structure passed` (`scaffold.log`).
- `python3 -B Scripts/verify_agent_guides.py`, exit 0: 9 tracked guides, 0 findings (`agent-guides.log`).
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`, exit 0: 120 tests, OK (`verifier-unittest.log`).
- `git diff --check`, exit 0 (`diff-check.log`). No trailing whitespace in the new Swift files.

Evidence tier: macOS Core XCTest and static checks only. No app build, Xcode
project build, Simulator, device, or live-provider run was performed.

Limits and open items:

- "Hide" is not implemented. The scene schema has no hidden state, and this change
  adds none. The only removal is delete, which removes hosted openings and orphaned
  nodes. A non-destructive hide needs a schema decision first.
- Core has the individual operations for rescaling geometry and for underlay-only
  recalibration. The app choice between the two, and its UI, is out of scope.
- Freehand snapping is the Core helper `RoomArchitecturalGridSnap` (3-inch pitch).
  Gesture handling is app-side.
- Export and backup handling of underlay resources is not exercised by these tests.
- Debug `print` lines in the new tests (`RECTANGLE`, `SPLIT`, `OPENING`,
  `CALIBRATION`, `COINCIDENT_FREE_NODE`, `BLUEPRINT_PACKAGE_FILES`) are kept as
  identity evidence.

## 2026-11-13 M1 blueprint revision editor reconciliation (re-verification)

Scope: Core and store verification for `m1-blueprint-revision-editor`, assertions
VAL-CORE-004, 005, 007, 008, and 009. The implementation commit `d6f4197` (base
`7f9a63f`) was reviewed at HEAD and re-verified. This reconciliation adds two
store-boundary regression tests and capture-free package assertions. No app, UI,
PBX, or HostedService file changed. The entry above is unchanged.

Commands, run from the repository root. Build output went to an external
scratch path, `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-blueprint-revision-editor/worker-build`.
Logs are in the same directory, named `worker-*`.

- `swift test --scratch-path <scratch>`: exit 0. 534 tests, 0 failures. Before the
  two new tests were added, the same command reported 532 tests, 0 failures.
- `swift test --filter LocalRoomProjectStoreBlueprintTests`: exit 0. 14 tests,
  0 failures.
- Mutation M12: the orphaned-node removal in `deleteWall` was disabled on a
  scratch edit. `testDeletingAHostedWallRemovesItsOpeningAndOrphanedNodesOnlyInTheChild`
  failed with the partition endpoints still present. The editor file was restored
  and compared byte-for-byte with its pre-mutation copy.
- `swift build --target RoomScanCore --triple arm64-apple-ios17.0 --sdk iPhoneOS26.2.sdk`:
  exit 0. The Core library compiles for an iOS device.
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, `static structure passed`.
- `python3 -B Scripts/verify_agent_guides.py`: exit 0, 9 tracked guides, 0 findings.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, 120 tests, OK.
- `git diff --check`: exit 0.

Exact-value check. `RoomArchitecturalUnits.meters(fromInches:)` computes
`(inches * 254) / 10000`, one correctly rounded division. That yields 0.12065 m for
4.75 in, 0.1524 m for 6 in, 0.2032 m for 8 in, and 0.9144, 1.0668, 1.2192, and
1.524 m for 36, 42, 48, and 60 in. Plain `inches * 0.0254` does not give the 6 in
or 48 in values exactly (it gives 0.15239999999999998 and 1.2191999999999998), so
the multiply-then-divide form is required.

Evidence tier: macOS Core XCTest, static checks, and a Core-only iOS device
compile. No app build, Simulator, physical device, or live-provider run was
performed.

Limits and open items:

- VAL-CORE-004 names "delete/hide". Delete is implemented. Hide is not: the scene
  schema has no hidden state, and this change adds none. A non-destructive hide
  needs a schema decision first.
- Core provides both rescale and underlay-only recalibration operations. Choosing
  between them is app UI work.
- Underlay decoding and rendering are app-side and are not exercised here.
- Underlay resources in export and backup paths are not exercised by these tests.

## 2026-11-14 — ArchViz Milestone 1 pharmacy fixture catalog (`m1-pharmacy-catalog`)

Scope is Foundation-only Core code for the approved pharmacy catalog:
`RoomPharmacyFixtureGroup` (14 groups), `RoomPharmacyFixtureID` (18 stable
identifiers, exact raw values, no decoding of cased, padded, or decorated
strings), per-family dimension and option contracts (`RoomPharmacyFixtureCatalog`,
`RoomPharmacyFixtureRules`), standard variants (`RoomPharmacyFixtureVariant`,
`RoomPharmacyStandardVariant`, `RoomPharmacyOptionValue`), the straight and
L-shaped Rx counter contract (`RoomPharmacyRxCounter`), and placed fixtures
(`RoomPlacedFixture`) with one material assignment per catalog slot. The scene
gains an additive `fixtures` member. Scene validation registers fixture
identifiers in the shared identifier space and checks every assigned material as
a scene material. Wall and opening edits carry fixtures forward. No app, PBX,
`Package.swift`, `HostedService/`, publication, or professional boundary file
changed. Fixture editing, placement UI, assembly geometry, and clearance checks
against other elements remain for later features.

Precondition note. `m1-architectural-scene-schema` was marked complete, but its
code had no placed-fixture or material-slot model. This change adds that model
additively. A scene with no fixtures omits the `fixtures` member, so existing
scene bytes and digests do not change.

Exact-value evidence. The Rx counter's 42-inch transaction level is
`1.0668` m, its accessible section is at most `0.8636` m high (34 inches) and at
least `0.9144` m wide (36 inches), and the tests assert those exact canonical
values. Drug-bay depth accepts the inclusive 16–18 inch range, and the
workstation height is exactly 36 inches.

Commands run from the repository root on macOS, with scratch output in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-pharmacy-catalog/`:

| Command | Exit | Observation |
| --- | --- | --- |
| `swift build --build-tests --scratch-path .../m1-pharmacy-catalog/build` | 0 | Core and Core tests compiled. Only pre-existing deprecation and unused-result warnings in older test files appeared. |
| `swift test --skip-build --scratch-path .../build --filter RoomPharmacy` | 0 | 57 tests passed, 0 failures: 9 catalog, 23 variant, 19 Rx counter, 6 scene. The first run had one failure, a counter test whose 36-inch run failed the 48-inch minimum first. The test input was corrected to a 48-inch run; the production rule was not changed. |
| `swift test --skip-build --scratch-path .../build` | 0 | 591 Core tests executed, 0 failures, including the 57 pharmacy tests. Log: `.../m1-pharmacy-catalog/test-full-1.log`. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed`. Core sources are discovered by SwiftPM, so no PBX change was needed. |
| `git diff --check` | 0 | No whitespace errors in tracked changes. |

The golden inventory test (`testCatalogExposesExactlyTheFourteenApprovedGroups`
and `testCatalogExposesExactlyTheEighteenGoldenIdentifiersInOrder`) hand-writes
the 14 group names and 18 identifiers from the approved contract and prints both
lists to the test log. It checks set equality and order, and it separately asserts
`pharmacy.waiting.cooler` as a waiting-kiosk entry with its own signature.

Mutation controls. Each mutation changed one rule in the worktree, ran its target
test, and restored the file with a byte comparison (`cmp`). Every control failed
the intended test:

| Control | Rule disabled or loosened | Test that failed |
| --- | --- | --- |
| M1 | Transaction level must equal exactly 42 inches | `testTransactionLevelMustBeExactlyFortyTwoInches` (3 failures) |
| M2 | Accessible section maximum 34 inches loosened to 35 | `testAccessibleSectionHeightAboveThirtyFourInchesIsRejectedAndTheLimitIsAccepted` |
| M3 | Under-counter storage must stay behind the knee volume | `testUnderCounterStorageCannotEnterTheKneeClearance` |
| M4 | Fixture material references are not checked against scene materials | `testFixtureMaterialReferencesMustNameSceneMaterials` (2 failures) |
| M5 | Drug-bay depth maximum 18 inches loosened to 20 | `testDrugBayDepthIsExactlyInclusiveFromSixteenToEighteenInchesAndEightyFourInchesHigh` |

After the restores, the build compiled and the 57 focused tests passed again.

Evidence tier. macOS Core XCTest, mutation controls, and the static scaffold
check. No Xcode app build, Simulator, physical device, or live-provider run was
performed, and none applies to a Core-only model change.

Limits and open items:

- Placed fixtures are data only. Their assemblies, Plan and Design rendering, and
  placement or variant editing belong to later milestones.
- Rx counter validation covers the counter's own geometry: run, depth, section,
  approach, knee-clearance minimums, storage, and divider limits. It does not yet
  test the approach volume against walls, columns, or other fixtures. That is
  `RoomClearanceValidator` work.
- A placed fixture's `rotationRadians` is checked only for finiteness and for an
  absolute value of at most 2π.
- Gondola, endcap, and other standard families use the inclusive bounds in
  specification section 4 as written. Where the specification gives a single
  value, only that value is accepted.

## 2026-11-14 — ArchViz Milestone 1 PBR, lighting, and camera schemas (`m1-pbr-lighting-camera-schemas`)

Scope is Foundation-only Core models, validation, and tests for the approved
material, lighting, and camera contracts (VAL-CORE-020, -021, -022):

- `RoomPBRMaterial` replaces the earlier flat `RoomArchitecturalMaterial`. It
  carries sRGB base tint and albedo, normal strength and map, roughness and
  metallic factors and maps, opacity, index of refraction with transmission and
  transmission roughness, emission color, intensity, and map, and a physical
  UV0 scale in meters. Resource references are local identifiers. An empty
  reference is missing, and a URL, traversal, or separator is unsafe.
- `RoomLightingRig` holds daylight, troffers, strips, and pendants.
  `RoomHDRI` has the five approved environments. Sun azimuth is in [0, 360) and
  elevation is in [0, 90]. Troffers are 2-by-4 or 2-by-2 modules snapped to ACT
  module centers. The Rx preset is 4000 K with 500–750 lux targets, and the
  retail preset is 3500 K with 350–500 lux targets. Strips are 4000 K under-shelf
  or under-cabinet runs. Pendants are suspended cylinders that must clear the floor.
  `RoomLightingAutoLayout.applyingPreset` derives troffers from the ceiling grid
  and keeps authored strips, pendants, and daylight.
- `RoomArchitecturalCamera` covers the 24, 28, and 35 mm presets and the
  eye-level, render, and free compositions. Eye-level and render default to
  two-point correction. Lens shift is limited to ±1. Saved cameras persist in the
  scene. `RoomCameraNavigationState` is a transient pose that never reaches the scene.
- `RoomPharmacistSightline` puts the camera at the center of the primary
  verification station (`pharmacy.rx.workstation`) with its eye at exactly
  1.62 m. The target is the center of the first storefront, or the first door
  when there is none, chosen by identifier order. Missing and ambiguous states
  are explicit: `missingPrimaryStation`, `ambiguousPrimaryStation(candidates:)`,
  and `missingTarget`.
- The scene gains optional `lightingRig` and `savedCameras` members. A scene with
  neither keeps its earlier bytes except for the material shape below. Validation
  adds lighting and camera paths to the existing fail-closed rules.

Reconciliation notes:

1. Spec §5.3 describes the sightline camera as "1.62m height behind the primary
   Rx verification station." VAL-CORE-022, which controls here, says 1.62 m is
   eye height, not a spatial offset. The camera therefore stands at the station
   center. The spec wording is unchanged and still needs a later reconciliation.
2. The material encoding inside `roomscan-arch-scene-v1` changed to PBR records
   (`albedoResourceID` and channel objects). The schema version is unchanged
   because no scene shipped outside this branch. Scene bytes written with the
   earlier `resourceID` shape now fail closed on decode. No migration was written.
   The inline golden in `RoomArchitecturalSceneTests` was updated to the new shape.
3. `RoomPharmacyFixtureTestSupport.defaultPlaced` assigns `mat.test.finish`, a
   material the pharmacy bay does not define. New tests use
   `RoomArchitecturalSceneFixtures.bayPlaced`, which assigns `mat.wall.paint`.
   The shared helper was not changed.
4. Pre-existing flaky oracle fixed. `testProjectionIsDeterministicAndIdenticalAfterCanonicalRoundTrip`
   compared default `JSONEncoder` output, and that output orders keys by a
   per-process hash seed. Two of five isolated runs failed on reordered keys. The
   same line exists unchanged at `HEAD`. The test now compares `.sortedKeys`
   output. Production bytes are unchanged. Ten isolated processes passed after the fix.

Commands run from the repository root on macOS. Scratch logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-pbr-lighting-camera-schemas/`:

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter 'RoomPBRMaterialTests\|RoomLightingRigTests\|RoomArchitecturalSceneTests\|RoomArchitecturalCameraTests'` | 1, then 0 | The first run failed to compile on a helper argument order. Later runs exposed the fixture gap in note 3. The final run executed 73 tests with 0 failures (`focused-5.log`). |
| `swift test --filter LocalRoomProjectStoreArchitecturalSceneTests` | 0 | 24 tests, 0 failures. The three new tests cover one expected-head revision per preset edit with a stale second edit, malformed lighting and daylight failing closed on load with unchanged bytes, and saved cameras persisting while navigation creates no revision. |
| `swift test` (first full run) | 1 | 649 tests, 1 failure: the projection oracle in note 4. |
| `swift test` (after the oracle fix) | 0 | 649 tests, 0 failures (`full-swift-test-2.log`). |
| `swift test` (final, after the mutation restores) | 0 | 649 tests, 0 failures, no compile errors (`full-swift-test-3.log`). |
| `swift test --filter RoomArchitecturalSemanticProjectionTests` (ten repeated processes) | 0 | 0 of 10 isolated runs failed after the oracle fix. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed`. Core sources are discovered by SwiftPM, so no PBX change was needed. |
| `git diff --check` | 0 | No whitespace errors. |

The Core count rose from 591 to 649. The 58 new tests are 19 PBR, 21 lighting,
15 camera, and 3 store tests.

Mutation controls. Each control changed one rule in the worktree, ran the
camera tests, and restored the file. Each restore was confirmed with `cmp`:

| Control | Rule changed | Result |
| --- | --- | --- |
| M1 | Sightline eye height 1.62 → 1.6 | 3 sightline tests failed (5 assertion failures). |
| M2 | Render default correction two-point → none | `testEyeLevelAndRenderDefaultToTwoPointCorrectionAndFreeDoesNot` failed. |
| M3 | Maximum lens shift 1.0 → 2.0 | `testCameraDomainsAreEnforcedWithExactPaths` failed. |

Evidence tier. macOS Core XCTest, mutation controls, and the static scaffold
check. No Xcode app build, Simulator, physical device, or live-provider run was
performed. The app does not reference these types, and this change touched no
app or PBX file, so the unsigned iOS build was not required.

Limits and open items:

- These are schemas and derivation only. There is no rendering, mesh output,
  Simulator, or UI in this change.
- The sightline target rule (first storefront, else first door) is deterministic
  but fixed. A later placement UI may need an author-selected target.
- Auto-layout covers only full ACT modules inside the ceiling footprint. Partial
  modules are rejected. Lux values are design targets, not computed illuminance.
- Strip and pendant placement is not yet checked against other elements. That
  belongs to clearance work.
- The index-of-refraction range (1 to 3) and the emission cap (1,000,000 nits)
  are validator bounds chosen for this schema. They are not quoted from the spec.
- Camera poses are not yet checked against room geometry.

## 2026-11-14 — ArchViz Milestone 1 multi-room registration (`m1-multi-room-registration`)

Scope is Foundation-only Core registration for VAL-CORE-023 and VAL-CORE-024.
Nothing in the app, PBX, `HostedService/`, or publication V1 changed.

- `RoomPropertyContainerV1` gains an optional `spatialGraph`
  (`RoomPropertySpatialGraphV1`, schema `roomscan-property-spatial-graph-v1`).
  Synthesized optional encoding omits it when nil, so legacy property bytes are
  unchanged. Property identity, name, membership, and room references are unchanged.
- A room registration holds a finite, nonsingular room-to-property affine
  transform, the exact head revision ID, and the lowercase SHA-256 of that head's
  scene. Transforms are rejected as non-finite, non-affine, out of bounds
  (translation over 10 km), or singular (determinant at or below 1e-9). Each
  failure has its own `RoomPropertySpatialGraphError` case.
- Traversal walks registered portals only. A breadth-first search from a
  registered root composes each room once from its tree parent, visits neighbors
  in sorted order, and ignores closing edges. Inverses use the cofactor formula.
  An unregistered root throws `unregisteredRoom`. Unregistered portals produce no
  transform.
- `RoomPropertyPortalSnapper.snapTarget` places a target room from an opening
  already placed in property space. It needs no world map. The result is planar
  (yaw and translation), so floors stay level.
- `RoomPropertySpatialBinding.requireCurrent` checks each registration against the
  exact current head and scene digest. It also checks portal openings and, for
  registered portal pairs, coincidence within 1 mm and a facing dot product at or
  below -0.9999. `LocalRoomPropertyStore.saveSpatialGraph` verifies against the
  room store before any write. `verifiedSpatialGraph` repeats the check on read.
- `RoomPropertyOpaqueWorldMap` carries `Data` plus its SHA-256, up to 64 MiB.
  Core never decodes it. Validation rechecks the digest and rejects empty payloads.
- `LocalRoomPropertyStore.detach` prunes registrations and portals that name the
  detached room. A graph that becomes empty is dropped.

Reconciliation notes:

1. The first focused run after implementation (`green-run1.log`, exit 1) had one
   wrong expectation. `testSnapRejectsMissingOpeningsAndSingularSourceTransforms`
   expected `invalidValue` for an all-zero source transform. The code returns
   `singularTransform(roomProjectID:)`, which is the explicit singular case the
   contract needs. The assertion was made exact. Its oracle is stronger, not weaker.
2. Snapping and coherence tests use the factory rectangular room, whose wall
   direction puts the interior on the left of start-to-end. Other wall layouts
   have no test. The snapping rule assumes that convention.
3. Each room holds one property-space transform, so every closed portal loop
   composes to the same result as the direct path. The cycle test checks that the
   root stays bit-identical to identity. Mutation M1 below shows this catches a
   re-applied closing edge.
4. Core does not check portal coincidence during traversal. That check runs only in
   `requireCurrent`, which the store calls on save and read. Callers that traverse
   a graph from any other source must run it first.

Commands run from the repository root on macOS. Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-multi-room-registration/`:

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter 'RoomPropertySpatialGraphTests\|LocalRoomPropertySpatialGraphStoreTests'` (red, before production code) | 1 | Only missing-symbol compile errors, as expected (`red-run.log`). |
| same command (first run after implementation) | 1 | 15 of 16 passed. The one failure is note 1 (`green-run1.log`). |
| same command (after the assertion fix) | 0 | 16 tests, 0 failures: 10 contract tests, 6 store tests (`green-run2.log`). |
| `swift test` (full Core suite) | 0 | 665 tests, 0 failures (`full-swift-test.log`). The count was 649 before this feature, so 16 tests were added. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-verify.log`). No PBX change was needed. |
| `git diff --cached --check` | 0 | No whitespace errors in the staged set. |

Mutation controls. Each control changed one rule in the worktree, ran the 16
focused tests, and restored the file. Each restore was confirmed byte-identical:

| Control | Rule changed | Result |
| --- | --- | --- |
| M1 | Closing edge re-applied to an already composed room | Cycle test failed at line 48 (root drifted about 1.7e-16 from identity). |
| M2 | Inverse replaced by forward transform | 8 failures across chain, cycle, and store tests. |
| M3 | Scene digest comparison skipped | 3 failures in `testWrongSceneDigestIsRejectedBeforeAnyPropertyWrite`. |
| M4 | Exact head comparison skipped | `testNewRoomHeadInvalidatesRegistrationExplicitly` failed. |
| M5 | World-map digest recheck skipped | `testOpaqueWorldMapBytesRoundTripUnchangedAndAreNeverParsed` failed. |
| M6 | Singular determinant check skipped | Malformed-registration and singular-snap tests failed (2 failures). |
| M7 | Portal coincidence check skipped | `testRegisteredPortalMustCoincideAndFaceAcrossTheSharedOpening` failed. |
| M8 | Portal facing check skipped | The same test failed at a different assertion. |

Evidence tier. macOS Core XCTest, mutation controls, and the static scaffold
check. No Xcode app build, Simulator, physical device, or live-provider run was
performed. The app does not reference these types, and no app or PBX file
changed, so the unsigned iOS build was not required. World-map payloads in the
tests are sentinels and generated bytes. No ARKit or `ARWorldMap` parsing happened.

Limits and open items:

- Registration is a Core contract only. No capture, UI, or ARKit code produces
  registrations or world-map bytes yet.
- Snapping is verified on rectangular factory rooms only (note 2).
- Store tests run in one process. They make no cross-process writer safety claim.
- Stale-head and digest checks run in `LocalRoomPropertyStore`. Any other consumer
  must call `verifiedSpatialGraph` before it traverses a graph.

## 2026-11-14 — ArchViz Milestone 1 clearance engine (`m1-clearance-engine`)

Scope is Foundation-only Core clearance for VAL-CORE-025 through VAL-CORE-030.
The change adds `RoomClearance*` sources and tests. It also sets the approved
planning disclaimer in `RoomArchitecturalScene`, adds an optional swing field to
`RoomPlacedFixture`, and updates the golden scene test text. Nothing in the app,
PBX, `HostedService/`, publication V1, `Package.swift`, or CI changed.

- Public routes measure the clear width as polygon and segment distances. At each
  station, two rays run perpendicular to the leg. Walls with door or portal gaps,
  jambs, columns, Rx counter bodies, fixture footprints, and floor holes all limit
  the rays. The result is the minimum over every leg and station. Bands use
  canonical meters: red below 36 inches, amber minimum-compliant from 36 to below
  42, amber warning from 42 to below 48, and green optimal at 48 and above.
  Blocked, open-boundary, degenerate, zero-width, outside-waypoint, and missing-floor
  routes return not evaluated, never green.
- Turning spaces test a 60 inch circle with exact disk-polygon and circle-circle
  intrusion areas. Positive area above `areaTolerance` fails red and lists the
  obstruction IDs with each area. Zero-area tangency passes. The circle must lie in
  the room outline. The accessible Rx counter check centers the circle on the
  accessible section, tangent to the customer face, and rejects other fixtures in
  the approach.
- Rx workflow lanes take a configured minimum from 42 to 48 inches; values outside
  that range throw. The closest polygon-to-polygon distance runs between each
  `pharmacy.rx.workstation` and each `pharmacy.rx.drugbay` or `pharmacy.rx.willcall`.
  A distance at or above the minimum passes. Any shortfall is red minimum failure.
  Reports include endpoints, rack identity, and both footprints. Missing bench or
  rack geometry is not evaluated.
- Door swings sweep 90 degree leaves for wall doors (from `RoomDoorSpecification`)
  and for fixture doors (from the declared `RoomPlacedFixture.swing`). A collision
  is leaf-sector area overlap, above `areaTolerance`, with an obstacle or another
  door sweep. Missing or malformed parameters and an unknown room side are not
  evaluated, with a diagnostic.
- Every clearance result and the scene schema carry the approved planning disclaimer.

Reconciliation notes:

1. Disclaimer text changed. The scene schema and clearance results now use the
   approved wording. Scenes that carry the earlier "Planning help only" text fail
   to decode with `disclaimerMismatch`. A search of the repository found that text
   only in tests, so no checked-in fixture or evidence file is affected.
2. Fixture footprints are derived, not stored. The catalog has no footprint field.
   Each placed fixture uses its catalog width and depth at its placement center and
   rotation. An Rx counter uses its straight run plus its L return leg from
   `RoomPharmacyRxCounterVariant`.
3. Swing metadata has no catalog schema change. `RoomPlacedFixture.swing` is an
   optional additive field, omitted when nil, so existing scene bytes are unchanged.
   Wall doors take their swing from `RoomDoorSpecification`. A fixture door opens
   out of its front face. That face is local −Z before placement rotation, and the
   leaves hinge at its ends.
4. The first focused run found a real defect in the disk-polygon intrusion code.
   A segment that only touches the circle was classified by its midpoint, which lies
   on the circle, so the code treated it as inside. Tangent walls then reported
   about 0.6 to 1.6 square meters of false intrusion. The fix classifies each piece
   by its line parameter. Mutation M4 below reintroduces the old rule.
5. Route bands compare width plus 1e-9 m against the threshold. That tolerance
   absorbs binary rounding only. Mutation M1 below removes it and changes no tested
   outcome.
6. A route blocked by a column or wall returns not evaluated with `noClearance`.
   It does not return red. Red is reserved for a measured width below 36 inches.
7. The scene validator rejects T junctions. The partition fixtures therefore split
   the west and east walls at shared nodes. This affects test scenes only.

Commands run from the repository root on macOS. Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-clearance-engine/`:

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test` (full Core suite, final tree) | 0 | 724 tests, 0 failures, no compiler warnings. 59 of them are `RoomClearance*` tests (`full-swift-test.log`). The count was 665 before this feature, and 665 + 59 = 724. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-verify.log`). No PBX change was needed. |
| `git diff --check` | 0 | No whitespace errors in the working tree. |

Mutation controls. Each control changed one rule in a scratch copy of
`Package.swift` and `RoomScanCore/`, ran `swift test --filter RoomClearance`, and
restored the file from the repository. Each restore was confirmed byte-identical,
and the repository was never edited. Results are in `mutation-results.txt`, with
one log per control under `mutation-logs/`:

| Control | Rule changed | Result |
| --- | --- | --- |
| M1 | Length tolerance removed from the minimum-band comparison | Survived. 59 tests pass, because no tested width falls on the rounding boundary (note 5). |
| M2 | Warning band labelled as minimum-compliant | 4 tests fail: band matrix, continuous width, concave notch, golden snapshot. |
| M3 | Optimal threshold shifted by 0.001 inch | 2 tests fail: band matrix and golden snapshot. |
| M4 | Tangency classified by midpoint distance, the defect fixed here | 2 tests fail: tangent circles and closed-form intrusion areas. |
| M5 | Positive-area threshold relaxed to 1 mm² | 2 tests fail: both epsilon-intrusion tests. |
| M6 | Workflow exact minimum made strict | 3 tests fail: exact-and-above, endpoints, rotated bay. |
| M7 | Obstruction identities left unsorted | 3 tests fail: coincident ordering, band matrix, concave notch. |
| M8 | Wall-door hand flipped | 1 test fails: swing side change. |

Evidence tier. macOS Core XCTest, mutation controls on a scratch copy, and the
static scaffold check. No Xcode app build, Simulator, physical device, or
live-provider run was performed. The app does not reference these types, and no
app or PBX file changed, so the unsigned iOS build was not required.

Limits and open items:

- Footprints come from catalog dimensions and placement (note 2). No stored footprint
  or fixture-specific geometry exists yet.
- Swing leaves are quarter sectors with 256 chord segments. The sagitta is under
  5 micrometers at a 1 m leaf. A shallower intrusion along the arc could be missed.
  Turning-circle intrusion areas use the exact circle and are not affected.
- Round-column route widths use numerical refinement within each station interval.
  They are not closed-form.
- Results are not connected to the app UI, persistence reports, or screenshots yet.
- Test scenes never use a T junction (note 7). The validator's T-junction rejection
  stays covered by the existing wall-graph tests.

## 2026-11-14 — ArchViz Milestone 1 exact clearance thresholds (`m1-clearance-exact-thresholds`)

Scope is VAL-CORE-025 and VAL-CORE-028 in `RoomScanCore` only. The change
removes the decision tolerance from public-route bands and workflow-lane minima.
It adds canonical-meter decision functions, boundary tests, and this record. The
app, PBX, `HostedService/`, publication V1, `Package.swift`, and CI did not change.
Earlier entries stay as written. This entry supersedes their statements about the
route tolerance where they conflict.

- Public-route bands call `RoomClearanceValidator.publicRouteBand(widthMeters:)`.
  Each threshold is compared directly with the measured width in meters. The
  previous code compared `width + 1e-9 m` with each threshold. That tolerance
  could approve a shortfall of up to one nanometer.
- Workflow lanes call `RoomClearanceValidator.workflowLanePasses(distanceMeters:minimumMeters:)`.
  A distance equal to the configured minimum passes. Any shortfall is red minimum
  failure. The previous code added `1e-9 m` to the distance.
- The zero-width guard now rejects only a width that is not above zero. A touching
  seam still returns `noClearance`. A positive width below one nanometer is now
  red minimum failure instead of `noClearance`.
- Topology checks keep their tolerances: touching-edge classification, zero-length
  legs, zero-length segments, ray ties, and area thresholds. None of them moves a
  route width or lane distance across a band.

Reconciliation notes:

1. The previous entry recorded mutation M1 as surviving. Its note said no tested
   width fell on the rounding boundary. The new tests place widths and lane gaps
   1e-10 m either side of 36, 42, and 48 inches. A restored 1e-9 m tolerance now
   fails them (see M1 and M2 below).
2. Exact-boundary behavior at an angled footprint is limited by double precision.
   A 30 degree bay at a 42 inch gap measures about 4.4e-16 m below the limit, so
   direct comparison reports red. The earlier test expected green there. The
   rewritten test checks the decisions 1e-10 m either side and the measured
   separation to 1e-12 m. A quarter-turned bay, whose corners round exactly,
   passes at exactly 42 and 48 inches. Angled exact-boundary acceptance is not
   claimed.
3. The validator's public constants are unchanged. `publicRouteBand` and
   `workflowLanePasses` are internal decision functions. The tests reach them
   through `@testable import RoomScanCore`.

Commands run from the repository root on macOS. Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-clearance-exact-thresholds/`:

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter 'RoomClearance(Route\|WorkflowLane\|TurningSpace\|Swing\|Disclaimer\|ExactThreshold)Tests'` | 0 | 68 tests, 0 failures (`focused-run-1.log`). Includes 4 new canonical-meter tests, 2 new route geometry tests, and 3 new lane tests. |
| `swift test` (full Core suite, final tree) | 0 | 733 tests, 0 failures, no compiler warnings (`full-swift-test.log`). The previous entry recorded 724 tests. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-verify.log`). No PBX change was needed. |
| `git diff --check` | 0 | No whitespace errors. |

Red and mutation controls. The HEAD control ran the new geometry tests against
the original `RoomClearanceValidator.swift` from commit `402e9f6`. The file was
copied first, then restored and confirmed byte-identical. Mutation controls
changed one tolerant comparison in the current file, ran the route, lane, and
exact-threshold tests, and restored the file byte-identical:

| Control | Change | Result |
| --- | --- | --- |
| HEAD | Original tolerant validator with the new geometry tests | 22 failures in 6 tests. Route 1e-10 m shortfalls and lane 1e-10 m shortfalls fail (`head-red-run.log`). |
| M1 | `width + lengthTolerance < minimum` in the route minimum band | 7 failures in 31 tests: 4 in the canonical-meter band test, 3 in the 1e-10 m route geometry test (`mutation-logs/M1-route-minimum-tolerance.log`). |
| M2 | `distance + lengthTolerance >= minimum` in the lane minimum | 45 failures in 31 tests across the lane shortfall, exact-threshold, and quarter-turn tests (`mutation-logs/M2-lane-minimum-tolerance.log`). |

Evidence tier. macOS Core XCTest, mutation controls on the repository file with
byte-identical restores, and the static scaffold check. No Xcode app build,
Simulator, physical device, or live-provider run was performed. The app does not
reference these types, and no app or PBX file changed, so the unsigned iOS build
was not required.

Limits:

- Angled footprints are limited by double precision, as note 2 records. Their
  decisions near a boundary are not guaranteed to match the exact real-number
  separation.
- Route widths along round columns still use numerical refinement within each
  station interval, as the clearance-engine entry records.

## 2026-11-14 — ArchViz Milestone 1 exact threshold reconciliation, angled boundary (`m1-clearance-exact-thresholds`)

This entry reconciles the 2026-11-14 exact-threshold entry above. It does not
rewrite that entry. Its note 2 said exact acceptance at a 30 degree bay was not
claimed. This entry replaces that statement for a canonical-meter construction.
Arbitrary inch-space angled placements remain subject to double rounding.

Repository state. The validator, `Package.swift`, PBX, app, `HostedService/`,
publication V1, and CI are unchanged from commit `0f18bbd`. The validator matches
`HEAD` byte-for-byte after every mutation control. This pass changes only Core
test sources and this log:

- `RoomClearanceWorkflowLaneTests.swift`. The inch-space 30 degree test with
  1e-10 m offsets is replaced by four tests. Two build the bay from a canonical
  target. One keeps the inch-space 42 inch fixture red. One moves the stored
  bay one ULP toward the bench.
- `RoomClearanceExactThresholdTests.swift`. Adds one direct `closestPair` control.
- `RoomClearanceTestSupport.swift`. Adds a fixture overload that accepts a
  canonical center in meters and a rotation in radians.

Canonical 30 degree construction. The bench face is the stored south edge of the
bench footprint, 1.905 m. The target nearest corner is that face plus the
configured minimum in meters. The bay center is the target minus the stored
offset of the bay's nearest corner, using the same rotation terms as the plan
geometry. Results:

- 42 inch and 48 inch minima: the stored bay measures exactly 1.0668 m and
  1.2192 m. The lane is green and passes. The assertion uses exact equality.
- Target minus 1e-10 m: red, measured within 1e-12 m of the target.
- Target plus 1e-10 m: green, measured within 1e-12 m of the target.
- Inch-space 42 inch fixture at 30 degrees (`laneScene(gapInches: 42, rotationDegrees: 30)`):
  red, with measured exactly `1.0668.nextDown.nextDown`. This is a genuine
  shortfall of two ULP, and it stays red.
- Stored bay center moved one ULP toward the bench: red and below 1.0668 m.

A target one ULP below 1.0668 rounds back to 1.0668 at this placement, so
a sub-ULP stored shortfall is not built from the target. That boundary is shown
by the direct `closestPair` control, and by the one-ULP nudge above.

Direct `closestPair` control. The bench edge lies on z = 0. The rack is an
angled quadrilateral with explicit coordinates. Its nearest vertex is
`(0.25, 1.0668)`, and the closest pair is that vertex and its foot on the bench
edge. The distance equals `1.0668` exactly. With `1.0668.nextDown` as the
vertex z, the distance equals `1.0668.nextDown` exactly. The lane decision is
true for the first and false for the second. The control uses no scene, no
placement, no trigonometry, and no comparison tolerance.

Commands run from the repository root on macOS. Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-clearance-exact-thresholds/`:

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter 'RoomClearance(Route\|WorkflowLane\|TurningSpace\|Swing\|Disclaimer\|ExactThreshold)Tests'` | 0 | 72 tests, 0 failures (`focused-run-2.log`). Earlier focused run recorded 68. |
| `swift test` (full Core suite, final tree) | 0 | 737 tests, 0 failures, no compiler warnings (`full-swift-test-2.log`). Earlier entry recorded 733. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-verify-2.log`). No PBX change was needed. |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`python-verifier-unittest.log`). |
| `git diff --check` | 0 | No whitespace errors. |

Mutation controls. Each control edited the repository validator, ran the route,
lane, and exact-threshold tests, and restored the file from a backup. Each
restore was confirmed byte-identical to the backup and to `HEAD` with `cmp`:

| Control | Change | Result |
| --- | --- | --- |
| M1 | `width + lengthTolerance < publicRouteMinimumMeters` in the route minimum band | 7 failures in 35 tests (`mutation-logs/M1-route-minimum-tolerance-run.log`). Four are in the canonical band test. Three are in the 1e-10 m route geometry test. |
| M2 | `distanceMeters + lengthTolerance >= minimumMeters` in the lane minimum | 55 failures in 35 tests (`mutation-logs/M2-lane-minimum-tolerance-run.log`). Failures cover the lane shortfall tests, the closest-pair neighbor check, and the 30 degree canonical and inch-space tests. The inch-space 42 inch fixture turns green. |
| HEAD `402e9f6` validator | Pre-fix validator with the new tests | Compile failure (`mutation-logs/HEAD-402e9f6-validator-run.log`). The pre-fix file has no `publicRouteBand` or `workflowLanePasses`, so this is a compile-level red and not a behavioral one. |

Evidence tier. macOS Core XCTest, Python verifier tests, the static scaffold,
and repository mutation controls. No Xcode app build, Simulator, physical
device, or live-provider run was performed. The app does not reference these
types, and no app or PBX file changed, so the unsigned iOS build was not
required.

Limits:

- The 30 degree exact assertions depend on the platform `sin` and `cos` for the
  fixture's rotation. They are exact on this macOS host. Another libm could move
  a stored corner by an ULP, and that would fail the exact assertion.
- Other angled placements built from inch values are still subject to double
  rounding. A stored shortfall of one or two ULP reads red by design.
- Route widths along round columns still use numerical refinement within each
  station interval, as the clearance-engine entry records.

## 2026-11-14 — ArchViz Milestone 1 analytic swing sectors (`m1-clearance-analytic-swings`)

Scope is VAL-CORE-027 and VAL-CORE-029 in `RoomScanCore` only. Door, safe, and
refrigerator swings and turning-space checks now decide collisions with the exact
90 degree swept region. The change touches `RoomClearanceGeometry`,
`RoomClearanceSwings`, and `RoomClearanceValidator`, plus their Core tests. The app,
PBX, `HostedService/`, publication V1, `Package.swift`, and CI did not change.
This entry supersedes the clearance-engine limit that said a shallow intrusion along
the arc could be missed. The earlier entries stay as written.

- Each leaf is a `RoomClearanceGeometry.SweptSector`: the disk of its radius about
  its hinge, clipped to the quarter where its closed and open directions are
  nonnegative. `RoomClearanceSwingPlan.Leaf.swept` supplies it.
- Polygon obstacles are clipped to the quarter plane, then their overlap with the
  disk is the exact signed disk-triangle decomposition about the hinge.
- Circle obstacles, opposing sweeps, and turning circles use
  `convexIntersectionArea`. It splits each boundary where it crosses the other
  bounds, keeps the pieces whose midpoints lie inside every other bound, and sums
  them with Green's theorem. Arcs and edges are exact, so no chord approximation
  enters the result.
- The 256-segment inscribed polygon remains only in `Leaf.sector`, which fills the
  reported measurement polygons. No decision reads it.
- Turning spaces consume the same sectors. Their 60 inch tangency and the zero-area
  pass are unchanged.
- Numerical tolerances are limited to the existing `areaTolerance` decision,
  `lengthTolerance` for coincident bounds, and `1e-12` for parallel unit normals.
  Positive overlaps are never discarded as approximation.

Reconciliation notes:

1. The red run was taken on the unchanged validator. Four new tests failed there:
   the rectangular cap, the round cap, the opposing cap, and the turning cap. The
   two controls passed, as did the zero-area tangent turning circle.
2. The cap cases use a 1 m leaf. The rectangular column face and the round column
   sit between the 256-segment chord and the true arc, at a depth of about 2 to
   5 micrometers from the chord. The expected areas are about 6.8e-9 m² for the
   rectangle, 2.1e-9 m² for the round column, 1.3e-9 m² for the opposing lens, and
   4.5e-9 m² for the turning circle.
3. The expected values come from closed forms that do not use the new code: the
   circular segment beyond a chord, and the lens of two disks through the existing
   `diskOverlapArea`. The new routine matches each to 1e-12.
4. The opposing case places the hinges 2 m minus 1 micrometer apart, on the midpoint
   ray of chord 127 of each leaf. Before this change, both chord polygons missed
   each other and both doors reported green.
5. The full Core count is 744 tests, up from 737. Seven tests are new: the
   rectangular cap, the round cap, and the opposing cap (three cap regressions); the
   turning cap; the closed-form sector test; the rectangular control, which passes
   at a tangent and at an outside face depth; and the tangent turning control.

Commands run from the repository root on macOS. Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-clearance-analytic-swings/`:

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter 'RoomClearance(Swing\|TurningSpace)Tests'` before the change | 1 | 37 tests, 27 failures. The four new cap tests fail with `green` where `red` is expected. The controls pass (`red-run-1.log`). |
| `swift test --filter 'RoomClearance(Swing\|TurningSpace)Tests'` after the change | 0 | 37 tests, 0 failures (`green-run-1.log`). |
| `swift test` (full Core suite, final tree) | 0 | 744 tests, 0 failures, no compiler warnings (`full-swift-test.log`). The previous entry recorded 737. Its closed-form test ran after the focused run that recorded 37 tests. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-verify.log`). No PBX change was needed. |
| `git diff --check` | 0 | No whitespace errors. |

Mutation control. M1 replaces the decisions in all three analytic entry points
(`intrusionArea(of:in:)`, `intrusionArea(of:centeredAt:)` for sectors, and
`overlapArea`) with the inscribed chord polygon. The file was copied first, edited
by a scripted replacement with exactly one match per site, tested, restored, and
confirmed byte-identical with `cmp`:

| Control | Change | Result |
| --- | --- | --- |
| M1 | Decisions use the 256-segment chord polygon | 31 failures in 38 tests. Five tests fail: the rectangular cap, the round cap, the opposing cap, the turning cap, and the closed-form sector test (`mutation-logs/M1-inscribed-polygon-decisions.log`). |

Evidence tier. macOS Core XCTest, one mutation control on the repository file with
a byte-identical restore, and the static scaffold check. No Xcode app build,
Simulator, physical device, or live-provider run was performed. The app does not
reference these types, and no app or PBX file changed, so the unsigned iOS build was
not required.

Limits:

- The 256-segment inscribed polygon is still produced for presentation. Its reported
  vertices are not the exact boundary.
- Route widths along round columns still use numerical refinement within each
  station interval, as the clearance-engine entry records.
- An overlap below `areaTolerance` (1e-12 m²) remains zero by design. The cap cases
  are about 1e-9 m², well above that threshold.

## 2026-11-14 — ArchViz Milestone 1 scene hole identity (`m1-scene-hole-identity-fix`)

Scope: Core only. The change touches `RoomArchitecturalSceneValidation.swift` and adds
`RoomArchitecturalHoleIdentityTests.swift`. It fulfills VAL-CORE-003 and VAL-CORE-006 for
identifier registration. The app, PBX, `Package.swift`, `HostedService/`, publication V1,
schema version, footprint validation, sorting of distinct identifiers, and valid-document
encoding did not change.

Before this change, footprint holes in slabs were registered, but holes in ceilings,
soffits, and chases were not. A ceiling hole could therefore reuse a wall, floor-node,
material, column, or slab-hole identifier and still validate. Also, a list with a repeated
identifier in an out-of-order position reported `unsortedCollection`, while the same
identifiers in sorted order reported `duplicateIdentifier`. The error therefore depended on
input order.

Implementation:

- Each ceiling, soffit, and chase registers its footprint holes as `footprintHole` in the
  same family loop that registers the element, matching the existing slab loop. The change
  adds three nested loops: ceiling, soffit, and chase.
- `RoomArchitecturalCollectionOrder.requireSorted` reports a repeated identifier as
  `duplicateIdentifier` before it checks order. Distinct out-of-order identifiers still
  report `unsortedCollection`. A control confirms that a reversed document with distinct
  hole IDs still fails with `unsortedCollection(path: "footprint.holes")`.

Commands run from the repository root on macOS. Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-scene-hole-identity-fix/`.

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter RoomArchitecturalHoleIdentityTests` before any source change | 1 | 11 tests, 60 failures. Eight new tests fail with no error thrown. Three pass: the two order-independence and reversed-document controls, and the existing slab within-family test (`red-run-1.log`). |
| Same filter after the three registration loops, before the ordering change | 1 | 11 tests, 4 failures. The only failing test is the mixed equal/distinct decode test. Reversed orders reported `unsortedCollection` where `duplicateIdentifier` is required (`after-registration-run.log`). |
| `swift test --filter 'RoomArchitecturalHoleIdentityTests\|RoomArchitecturalSceneTests\|RoomArchitecturalBIMTests\|RoomLightingRigTests\|RoomPharmacyFixtureSceneTests\|RoomArchitecturalUnderlayTests'` | 0 | 78 tests, 0 failures (`green-focused-run-1.log`). |
| `swift test` (full Core suite, final tree) | 0 | 755 tests, 0 failures, no compiler warnings. The previous Core count was 744, so this adds the 11 new tests (`full-swift-test.log`). |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-verify.log`). The new file is under the existing Core test directory, so no PBX change was needed. |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 tracked guides, 0 findings (`agent-guides-verify.log`). |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`python-verifier-tests.log`). |
| `git diff --check` and whitespace scan of the new test file | 0 | No whitespace errors. |

Mutation controls. Each control edited the repository file once, with a scripted
replacement that required exactly one match. The original green file was saved first.
After each run, the saved copy was restored and confirmed byte-identical with `cmp`:

| Control | Change | Result |
| --- | --- | --- |
| M1 | Remove the ceiling hole registration loop | 26 failures. Six of 11 tests fail, including `testDuplicateCeilingHoleIdentifiersWithinFamilyFailClosed` (`mutation-M1-ceiling.log`). |
| M2 | Remove the soffit hole registration loop | 20 failures. Five tests fail, including `testDuplicateSoffitHoleIdentifiersWithinFamilyFailClosed` (`mutation-M2-soffit.log`). |
| M3 | Remove the chase hole registration loop | 20 failures. Five tests fail, including `testDuplicateChaseHoleIdentifiersWithinFamilyFailClosed` (`mutation-M3-chase.log`). |
| M4 | Remove the duplicate-first check in `requireSorted` | 4 failures in one test, `testMixedEqualAndDistinctHoleIdentifiersFailAsDuplicatesInEveryDecodedOrder` (`mutation-M4-duplicate-first.log`). |

Tests added in `RoomScanCore/Tests/RoomScanCoreTests/RoomArchitecturalHoleIdentityTests.swift`:
within-family duplicates for slab, ceiling, soffit, and chase holes; every ordered
family pair sharing an identifier; collisions with materials, floor nodes, walls, and
columns; equal-identifier holes in both input orders; mixed equal and distinct
identifiers in all six decoded orders; cross-family decode mutations for all twelve
ordered pairs; and distinct identifiers across all four families encoding to identical
bytes and digests in either order.

Evidence tier: macOS Core XCTest, static scaffold and guide checks, Python verifier tests,
and four mutation controls with byte-identical restores. No Xcode app build, Simulator,
physical device, or live-provider run was performed. The unsigned iOS build was not
required because no app or PBX file changed.

Limits:

- A standalone `RoomArchitecturalFootprint` can still be built and encoded on its own with
  repeated hole identifiers, because its initializer does not throw and sorts holes without
  checking duplicates. Any scene containing it fails with `duplicateIdentifier`, so no valid
  scene document can carry such a footprint.

## 2026-11-14 — ArchViz Milestone 1 route transversal crosscut clearance (`m1-route-transversal-clearance-fix`)

Scope: Core only. The change touches `RoomClearanceValidator.swift`, adds
`RoomClearanceCrosscut.swift`, updates `RoomClearanceRouteTests.swift`,
`RoomClearanceDisclaimerTests.swift`, and `RoomClearanceTestSupport.swift`, and adds
`RoomClearanceCrosscutTests.swift`. It fulfills VAL-CORE-025 and VAL-CORE-026 for route
width. The app, PBX, `Package.swift`, `HostedService/`, publication V1, schema version, and
the threshold constants did not change.

Before this change, route width came from perpendicular rays along each leg. A chord
perpendicular to the route is only one candidate, so the ray sum could overstate the
width. Two measured false greens: the staggered-column layout measured 73 inches (the true
width is sqrt(1040), about 32.25 inches), and a 50 degree leg across a 40 inch corridor
measured about 62 inches.

Definition now used. Route width is the minimum valid transversal crosscut of the
continuous route polyline. A crosscut is a nonzero segment that:

- has both endpoints on obstruction boundaries,
- has an interior that is entirely free of obstructions and inside the room, and
- crosses a route leg with its endpoints strictly on opposite sides of that leg.

Crossings at a route endpoint do not count. Same-side connectors, and connectors that
cross a third obstruction, are rejected. Opposite boundaries of one concave or L-shaped
body may form a valid crosscut, and their IDs are deduplicated.

Candidates come from atomic polygon edges and circles, with their owners. They include
route-independent vertex/vertex, vertex/projection, edge-pair, and circle connectors. They
also include route-constrained connectors through each leg's origin, end, and midpoint:
perpendicular crosscuts, lines from vertices, and the optimum between each two edges.

Selection is deterministic: smallest measured length, then sorted obstruction IDs, then leg
index, then normalized witnesses. Tied minimum IDs are unioned and sorted. Strict
threshold comparisons are unchanged. Route preflight is unchanged: degenerate,
outside-room, open-boundary, solid-blocked, and zero-width-seam inputs remain not
evaluated.

Results pinned by the new controls (`RoomClearanceCrosscutTests.swift`):

- Staggered columns: sqrt(1040) inches, red `minimumFailure`, exactly the two column IDs,
  witness endpoints (112,44) and (116,76). Unchanged under reversed scene ordering.
- True 40 inch corridor crossed by a 50 degree leg: 40 inches, amber `minimumCompliant`,
  IDs `hole.a` and `hole.b`. A second 50 degree leg fully inside the corridor (x 90) also
  measures 40 inches.
- Diagonal corridor with exact, nextDown, and nextUp faces for 36, 42, and 48 inches:
  each measures the threshold double exactly, and each lands in its band (red, amber
  minimum-compliant, amber warning, green optimal) with no tolerance.
- Same-side columns and the closest-pair decoy: 87 inches, green optimal, IDs `column.a`,
  `column.b`, and `wall.south`.
- Third obstruction on the diagonal: sqrt(328) inches, IDs `column.b` and `column.c`.
- Repeated route legs measure the same as one leg. A blocked later leg makes the whole
  route not evaluated with `noClearance`.

Evidence commands (logs in `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-transversal/`):

| Command | Exit | Result |
| --- | --- | --- |
| `swift test --filter RoomClearance` (final tree) | 0 | 88 tests, 0 failures (`clearance-filter-run.log`) |
| `swift test` (full Core suite, final tree) | 0 | 764 tests, 0 failures (`full-swift-test.log`) |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-verify.log`) |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 tracked guides, 0 findings (`agent-guides-verify.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`python-verifier-tests.log`) |
| `git diff --check` | 0 | No whitespace errors |

Mutation controls. Each control replaced one source line in the repository, with a scripted
replacement that required exactly one match. It then ran `swift test --filter RoomClearance`
and restored the saved file. Every restore was confirmed byte-identical with `cmp`:

| Control | Change | Result |
| --- | --- | --- |
| A | Former perpendicular-ray validator (HEAD version) restored | 38 failures, exit 1 (`mutation-full-run.log`) |
| B | Route-constrained anchored connectors removed | 33 failures |
| C | Free-space check dropped | 3 failures, all in `testZeroWidthSeamIsNeverApproved` |
| D | Same-side connectors accepted | 45 failures |
| E | Terminal leg crossings counted | 38 failures |
| F | Leg midpoint anchor removed | 32 failures |
| G | Turnaround vertex accepted | 1 failure, `testRepeatedRouteLegMeasuresTheSameResultAsOneLeg` (`mutation-G-turnaround-rerun.log`) |
| H | Tied owners reduced to the first tie | 1 failure, `testSameSideColumnsAreRejectedAndTheClosestPairDecoyNeverMeasures` (`mutation-H-tie-owners-rerun.log`) |
| J | Through-anchor optimum disabled | 27 failures |

Mutations G and H show 0 failures and 14 executed in `mutation-results.json`. That is a
parser artifact of the scratch runner. The reruns show 88 executed with 1 failure each.

Mutation J0 is an edge-perpendicular family of chords through each anchor, which was
an earlier connector family. Removing it alone left all 88 tests passing. Its results are
covered by the through-anchor optimum, which already includes parallel edge pairs. For
parallel polygon edges, the optimum through an anchor is the perpendicular chord. For
circles, the shortest perpendicular chord is the radial connector from the edge foot,
which is route-independent. The family was deleted rather than kept as dead code. Its
doc comments were corrected to say that the through-anchor optimum includes parallel edges.

Limits:

- Route-constrained anchored connectors are sampled (32 samples plus ternary refinement)
  for polygon edge pairs. The result is deterministic, but it is not proven to be the
  global minimum. Circles use radial and tangent connectors only.
- Terminal endpoints do not block. A crosscut that touches a route endpoint is not counted
  as a crossing. This is my reading of "crosses a route leg with endpoints on opposite
  sides."
- The perpendicular gap fixtures reach 42 and 48 inches exactly, but not 36 inches exactly.
  The 36 inch exact and nextDown cases are covered by the diagonal corridor test.
- Owner selection prefers edges that depart from the crosscut endpoints over edges that
  only touch them. This matches the doorway opening and notch identities in the current
  tests. Other shapes were not tested.
- Performance: a busy debug scene with 28 shapes and a 3-leg route took about 1.1 s in an
  earlier XCTest run. It was not re-measured after the edge-perpendicular family was
  deleted.
- Evidence tier: macOS Core XCTest, static scaffold and guide checks, Python verifier
  tests, and mutation controls. No Xcode app build, Simulator, physical device, or
  live-provider run was performed. The unsigned iOS build was not required because no app
  or PBX file changed.

## 2026-11-14 — ArchViz Milestone 1 route-global edge optimum (`m1-route-global-edge-optimum-fix`)

Reconciliation with the transversal-crosscut entry above. Two of its limits are superseded.
That entry stays as written.

- "Terminal endpoints do not block" is superseded. The first and last route waypoints are
  crossing stations on their incident legs, as `architecture.md` states. A crosscut through the
  first waypoint crosses the first leg there, and one through the last waypoint crosses the last
  leg there. Crossings behind the route start or past its end still do not count.
- "Route-constrained anchored connectors are sampled (32 samples plus ternary refinement)" is
  superseded. The sampler is deleted. Every anchored edge pair now uses the algebraic enumeration
  below.

Scope: Core only. Changed: `RoomClearanceCrosscut.swift` (sampler removed, terminal leg rule),
new `RoomClearanceThroughAnchor.swift`, new `RoomClearanceThroughAnchorTests.swift` (17 tests),
new `RoomClearanceTerminalStationTests.swift` (9 tests), and expectation updates in
`RoomClearanceCrosscutTests.swift`, `RoomClearanceDisclaimerTests.swift`, and
`RoomClearanceRouteTests.swift`. The app, PBX, `Package.swift`, `HostedService/`, publication V1,
schema version, and threshold constants did not change.

### Method

For a route station X and edges P(u) = A + uU and Q(v) = C + vV, both taken relative to X, a
crosscut through X has Q = mu P with mu < 0. Let M(u) = cross(P, V), N(u) = cross(P, C), and
alpha = cross(C, V). The partner parameter is v = -N(u) / M(u), and the length is
L(u) = |P(u)| (1 - mu(u)). The sign of L'(u) equals the sign of the cubic

    T(u) = q'(u) H(u) M(u) + 2 K q(u),  with q = |P|^2, H = M - alpha, K = alpha cross(U, V).

Candidates are the domain breakpoints (u = 0, u = 1, roots of N for v = 0, roots of N + M for
v = 1, roots of M for denominator zeros) and every real root of T in [0, 1]. Each candidate is
rebuilt from the original geometry. It is kept only if v is in [0, 1] (1e-12 slack), the partner
lies on the opposite ray from X, every value is finite, and the crosscut is collinear with X.
Roots are exact zeros or sign changes, refined by bisection. Critical points of T only split
intervals and are never returned. Parallel edges make M constant, so the stationary point is the
clamped quadratic projection. Collinear and degenerate pairs produce no candidate, and an anchor
on either closed edge produces none.

### Disclosed counterexample

The disclosed values do not survive a high-precision check.

| Quantity | Disclosed | High-precision result |
| --- | --- | --- |
| u | 0.2771064059618184 | 0.2772379878029561317635819598 (exact root of the degree-4 stationary polynomial) |
| Unit length | 2.431644828080108 | 2.186503911720120199568114 |
| dL/du | not given | about -4376.6 at the disclosed u; 0 at u* |
| v | not given | 0.5277849544718055 (the disclosed u gives 0.6811977240164941) |
| Length times 13 (inches) | 31.611382765 | 28.424550852361563 |

Findings:

1. At the disclosed u the length matches the disclosed value, and the crosscut is valid in the
   scaled, extruded scene. Its interior is free, it crosses the leg, and X lies strictly between P
   and Q. But L is not stationary there, so a shorter valid crosscut exists. The implementation
   returns that one.
2. u* is the only interior stationary point on the single valid run [0.27695, 0.28025] of edge AB.
   The 20,000-point scan at 40 digits found no other. u* is also free and valid in the scene.
3. The disclosed 31.611382765 inches is the length at the disclosed u, not the minimum. Any route
   that has the anchor as a station is at most 28.424550852361563 inches in this scene, so 31.61
   cannot be that route's minimum.

Route-level results in the scene (inches, owners `hole.a` and `hole.b`):

| Route | Result | Control |
| --- | --- | --- |
| Leg from (-0.013, 0) to (0, 0), ending at the anchor | red `minimumFailure`, 28.424550852361563 | `testScaledCounterexampleMeasuresTheTerminalStationMinimum`; ray-cast 28.4245517845 |
| Centered leg from (-0.0065, 0) to (0.0065, 0) | red `minimumFailure`, 28.422972478912664 at the east station | `testCenteredShortLegMeasuresTheEastStationOptimum`; mpmath 28.422972478912664; ray-cast 28.4229730361 |

For the centered leg, the west station measures 28.426129088306248 and the anchor measures
28.424550852361563. The minimum is at the east station, not the anchor. The centered leg is clear
of both holes (2,001-point check).

Behind-start scene: holes (1, 65) to (5, 69) and (15, 55) to (19, 51), route (12, 60) to
(228, 60). Swift measures 16.891483360074871 inches (`testCrosscutBehindTheRouteStartDoesNotCount`).
The independent ray-cast gives 16.89148346245 inches, which agrees to about 1e-7 inches.

### Independent oracles and cross-checks

Scratch scripts and logs are in `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/global-edge-optimum/`
(`logs/`). They are not committed.

- `sympy_oracle-final.log`: exact degree-4 stationary polynomial, root u*, v*, P*, Q*, L*, and
  the check that the origin is strictly between P* and Q*.
- `disclosed_mp-final.log`: 40-digit length and derivative at the disclosed u.
- `family-check-final.log`: 20,000-point scan at 40 digits, one valid run, one interior minimum.
- `oracle-centered-endpoints-free-final.log`: station optima for the anchor and both centered
  ends, with the free-space check.
- `scene-witness-check.log`: free-space and leg-crossing checks of the disclosed and computed
  witnesses.
- `raycast-*-final.log`: sampled ray-cast route brute force, independent of the Swift candidates.
- `scene-bruteforce-final.log`: a 301 by 301 edge-pair grid reports 55.02 inches. The grid misses
  the basin near u*, which is about 1e-4 wide, so it is not a minimum. Its through-origin value,
  28.424550852, agrees with the oracle. This is the sampling failure the old 32-sample
  implementation has.

### Mutation controls

Final tree, with all tests present. `run_mutations_final.sh` applied one rule change at a time,
ran `swift test --filter RoomClearance`, and restored the saved bytes. Each restore was confirmed
with `cmp` (exit 0).

| Control | Change | Exit | Failures | Restore |
| --- | --- | --- | --- | --- |
| A sampler | HEAD 32-sample plus ternary `throughAnchorOptimum` called in place of the enumeration | 1 | 16 assertions in 3 tests | cmp 0 |
| B noroots | Stationary roots omitted from `RoomClearanceThroughAnchor.candidates` | 1 | 141 assertions in 10 tests | cmp 0 |
| C interior | Interior-only leg crossing (terminal waypoints do not count) | 1 | 16 assertions in 5 tests | cmp 0 |

Under A the scaled counterexample returns green and optimal at 1.2999573 m (51.18 inches), not red
`minimumFailure` at 0.7219836 m (28.42 inches). The direct ThroughAnchor unit tests call the
enumeration itself and still pass under A. The connector-level tests catch it.

After restore, `swift test --filter RoomClearance` gave exit 0, 114 tests, 0 failures
(`final-restored.log`). Earlier controls, run before the centered-leg test was added, gave A 9
assertions in 2 tests, B 134 in 9, and C 11 in 4. They are superseded by the run above.

### Changed expectations

These follow from the terminal-station rule. Each is a route or expectation edit, not a threshold
change.

- `RoomClearanceRouteTests.gapRoom` and `RoomClearanceDisclaimerTests.routeResult`: endpoints
  moved from x = 12 and 228 to 60 and 180. Under the terminal rule, a corner chord through an
  endpoint 9 inches from a wall face measures about 41.25 inches. That is below the 42 inch column
  gap these tests measure. The gap expectations are unchanged.
- `RoomClearanceRouteTests` notch test: route start moved from 125 to 140 inches. A crossing through
  a station 5 inches from the notch face would otherwise measure about 27 inches.
- `RoomClearanceCrosscutTests` closest-pair decoy test: uses a new `decoyRoute()` (x = 72 to 168).
  On the shared staggered route (12 to 228), the terminal rule gives 67.23 inches through
  wall.west and column.a, so the decoy test would no longer test its target. The other staggered
  tests still use the shared route.
- `RoomClearanceTerminalStationTests` behind-start case: expectation is 16.891483360074871 inches.
  A draft expectation was discarded after the ray-cast and the mpmath root disagreed with it.

### Verification commands (final tree)

| Command | Exit | Result |
| --- | --- | --- |
| `swift test --filter RoomClearanceTerminalStationTests` | 0 | 9 tests, 0 failures (`centered-terminal-run.log`) |
| `swift test --filter RoomClearance` (after mutation restore) | 0 | 114 tests, 0 failures (`final-restored.log`) |
| `swift test` (full Core suite) | 0 | 790 tests, 0 failures (`final2-full.log`) |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`final2-scaffold.log`) |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 tracked guides, 0 findings (`final2-guides.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`final2-unittest.log`) |
| `git diff --check` | 0 | No whitespace errors |

Per-suite counts in the full run: CrosscutTests 9, DisclaimerTests 6, RouteTests 16,
TerminalStationTests 9, ThroughAnchorTests 17. The earlier full run before the centered-leg test
gave 789 tests and 0 failures (`final-full.log`). It is superseded.

### Limits

- Route-constrained connectors are evaluated at route stations: each leg's endpoints and midpoint.
  Other points on a leg are not enumerated. In the centered example the minimum was at a station.
  That is one scene, not a proof for every scene.
- Circles still use radial and tangent connectors only. Circle enumeration belongs to
  `m1-route-global-circle-optimum-fix`.
- The disclosed counterexample numbers are not the minimum, so the expected values in
  `features.json` need correction before those disclosed assertions can count as verified.
- Evidence tier: macOS Core XCTest, static scaffold and guide checks, Python verifier tests,
  mpmath and sympy oracles, and a sampled ray-cast. No Xcode app build, Simulator, physical device,
  or live provider was run. No app or PBX file changed, so the unsigned iOS build was not required.
- No timing was measured for this change.

## 2026-11-14 — ArchViz Milestone 1 route-global flat-family witnesses (`m1-route-global-edge-optimum-fix`, reconciliation)

Reconciliation with the entry above, which stays as written. Three statements there are superseded or
corrected here:

- The limit "route-constrained connectors are evaluated at route stations: each leg's endpoints and
  midpoint" is superseded. The leg midpoint anchor is removed. Flat families of parallel crosscuts now
  come from a cell decomposition of each leg.
- The table row for u, which calls 0.2772379878029561317635819598 the "exact root of the degree-4
  stationary polynomial", is corrected below. The exact root is of the reduced cubic, and that u is
  about 1e-17 from it.
- The full Core suite count is now 793 tests, up from 790.

Scope: Core only. Changed: `RoomClearanceCrosscut.swift` (midpoint anchor removed, flat-family witnesses
added, `lineHits` made internal), new `RoomClearanceFlatFamilies.swift`, new
`RoomClearanceFlatFamilyTests.swift` (3 tests), and comment and name edits in
`RoomClearanceThroughAnchorTests.swift` (cubic wording, accurate precision claim). The app, PBX,
`Package.swift`, `HostedService/`, publication V1, schema version, and threshold constants did not change.

### Method change

- Every leg is anchored at its origin and its end. Each interior waypoint is the end of one leg and the
  origin of the next, so every waypoint is an anchor. Through-anchor enumeration is unchanged.
- For each family normal n, where two non-collinear parallel edges share the direction, a leg is
  O + s d for s in [0, L]. The line through the leg point at station s in direction n contains a vertex
  w at s = cross(w - O, n) / cross(d, n). It is tangent to a circle (c, r) at
  s = (cross(c - O, n) -/+ r) / cross(d, n). A leg parallel to n is skipped.
- Those stations, with 0 and L, split the leg into cells. Each station gets the chord through it, which is
  the free interval containing the station. Each open cell gets the chord through its midpoint. In an open
  cell the line set is fixed, so every chord there has one length and one validity, and the midpoint
  represents the whole cell. Completeness comes from the decomposition. The midpoint is a representative,
  not a sample used as a proof.
- Every witness is only a candidate. `RoomClearanceCrosscut.minimum` still checks each one in the original
  geometry: free interior, room containment, and crossing the leg.

### Oracle

`oracle/cubic_check.py`, run this session (log in `logs/cubic-oracle.log`, exit 0):

- The raw d(L^2)/du numerator has degree 4. Its quotient by T(u) = q'(u)H(u)M(u) + 2Kq(u) has zero
  remainder, so the numerator is a linear factor times the reduced stationary cubic T.
- The only real root of T in [0, 1] is u* = 0.2772379878029561213272978740341907180730.
- T at the disclosed-feature u = 0.2772379878029561317635819598 is about 3.1e-17, and T' is about 3.0.
  That u differs from u* by about 1.0e-17, so it is not an exact root.
- The length at u* is 2.186503911720120121102041. The feature's 2.186503911720120199568114 differs by
  about 8e-17. Thirteen times the length gives 28.42455085236156..., which agrees with the feature's
  28.424550852361562594 to about 1e-15.
- Witness coordinates at u* differ from the feature's witnesses by about 4e-17 in unit coordinates.

The expected digits in the feature and the tests are accurate to about 16 places. The tests assert the
length to 1e-12 and the witnesses to 1e-9.

### Flat-family regression

Scene: `hole.a` at x 10.2 to 10.3, z 61 to 62 inches, and `hole.b` at x 10.2 to 10.3, z 58 to 59 inches,
with the route from (10, 60) to (11, 60). Both edges are at 10.2 to 10.3 inches.

- `testFlatFamilyWitnessAtInteriorStationIsGenerated` calls `RoomClearanceCrosscut.connectors`. It must
  contain a chord at station 10.25 inches, from z 59 to z 61, of length 2 inches. No vertex, projection,
  or waypoint connector produces it.
- `testFlatFamilyMeasuresTwoInchesThroughTheInteriorStation` checks the public route. The minimum is
  2 inches, owned by `hole.a` and `hole.b`. The reported witness starts at x 10.2 inches, the smallest-start
  tie among the chords at 10.2, 10.25, and 10.3 inches.
- Limit: the public minimum does not depend on the flat witnesses here. The chords at 10.2 and 10.3 inches
  are valid endpoint chords, so vertex connectors also give 2 inches. The public test still passed with
  every flat witness removed.

### Non-flat interior-station minimum

`testNonFlatInteriorStationMinimumIsARouteIndependentProjection`: a wall edge `hole.wall` at z 61 over
x 100 to 140, and a diamond `hole.diamond` whose top vertex is (120.3, 58.5), with the route from (119, 60)
to (121, 60). The minimum is 2.5 inches between (120.3, 58.5) and (120.3, 61), owned by the diamond and the
wall. No diamond edge is parallel to the wall edge, so the family is not flat. This test has not been run
as a mutation control.

### Mutation controls

`backup/mutate.py` applied one change at a time to the worktree sources. Each run used the focused filter
`RoomClearance(ThroughAnchor|TerminalStation|FlatFamily|Crosscut)Tests`, or the flat-family class for C.
Each restore was confirmed with `cmp` (exit 0 for all three files).

| Control | Change | Exit | Failures | Restore |
| --- | --- | --- | --- | --- |
| A sampler | d1e9eab 32-sample `throughAnchorOptimum` called in place of the enumeration | 1 | 12 assertions in 3 terminal-station tests (scaled counterexample, centered short leg, behind-start) of 38 | byte-identical |
| B roots | Stationary roots removed from `RoomClearanceThroughAnchor.candidates` | 1 | 118 assertions in 7 tests (3 terminal-station, 4 through-anchor) of 38 | byte-identical |
| C flat | `RoomClearanceFlatFamilies.connectors` call removed from `RoomClearanceCrosscut.connectors` | 1 | 2 assertions in 1 test (`testFlatFamilyWitnessAtInteriorStationIsGenerated`, 208 pairs, no 10.25 witness) of 3 | byte-identical |

The first version of the C regression called `RoomClearanceFlatFamilies.connectors` directly. Under C it
still passed, so it did not test the candidate set. It now calls `RoomClearanceCrosscut.connectors`, and C
fails as shown.

Removing only the midpoint anchor, before the flat file existed, left all 114 RoomClearance tests green
(`logs/midpoint-removed.log`). No existing test needed the midpoint.

### Verification commands (final tree)

| Command | Exit | Result |
| --- | --- | --- |
| `swift test --filter RoomClearance` (final code, before mutations) | 0 | 117 tests, 0 failures (`logs/roomclearance-flat-witnesses.log`) |
| `swift test` (full Core suite, final tree) | 0 | 793 tests, 0 failures (`full-swift-test-final.log`) |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 tracked guides, 0 findings |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK |
| `git diff --check` | 0 | no whitespace errors |

The scaffold, guide, unittest, and diff checks ran on the tree before this entry was added. The entry is
documentation only. The verifiers were rerun after the edit, and those results are in the handoff.

Artifacts are in `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-global-edge-optimum-fix/`
(`logs/`, `backup/`, `oracle/`). They are not committed.

### Limits

- Non-flat minima are argued to come from vertex, projection, edge-pair, and circle connectors, plus
  waypoint anchors. The argument is that non-parallel edge pairs have no interior stationary chord. One
  scene tests the vertex-projection case, and no mutation control was run for it.
- Circles still use radial and tangent connectors. Full circle enumeration belongs to
  `m1-route-global-circle-optimum-fix`.
- The public flat-family result does not change if the flat witnesses are removed in the tested scene.
  The candidate-level test is the regression that catches their removal.
- Evidence tier: macOS Core XCTest, static scaffold and guide checks, Python verifier tests, sympy and
  mpmath oracles, and the sampled ray-cast from the entry above. No Xcode app build, Simulator, physical
  device, or live provider was run. No app or PBX file changed, so the unsigned iOS build was not required.
- No timing was measured for this change.

## 2026-11-14 — ArchViz Milestone 1 route-global circle optimum (`m1-route-global-circle-optimum-fix`)

Reconciliation with the entries above, which stay as written. Three statements there are superseded or clarified here:

- "Circles still use radial and tangent connectors only" (route-global edge entry, Limits) is superseded.
  Circle-edge and circle-circle crosscuts through each leg endpoint now come from complete algebraic families.
- "This test has not been run as a mutation control" (non-flat section above) is superseded. The control ran and
  is recorded below. The test comment said that removing the vertex-to-projection connectors removes the minimum.
  That was incomplete. Three generators produce the chord, and the comment now names all three.
- Dated clarification, 2026-11-14: the edge-root and length constants in the route-global edge entry are
  approximate, not exact. The reduced cubic's root is u* = 0.2772379878029561213272978740, and the recorded
  0.2772379878029561317635819598 differs from it by about 1.0e-17. The length at u* is
  2.186503911720120121102041, and the recorded 2.186503911720120199568114 differs by about 8e-17. The constants
  are accurate to about 16 places. The tests assert lengths to 1e-12 and witnesses to 1e-9, so the constants are
  approximate at those recorded test tolerances.

Scope: Core only. Changed: `RoomClearanceCrosscut.swift` (anchored circle families at leg endpoints, rounding
bounds for circle-touching and root-isolated candidates, the `Result` enclosure, `Connector`),
`RoomClearanceResults.swift` (`uncertainWidth`), `RoomClearanceValidator.swift` (no band when the enclosure
contains a public-route threshold), and `RoomClearanceFlatFamilyTests.swift` (`Connector` API and comment).
New: `RoomClearancePolynomialRoots.swift` (double-double arithmetic and root isolation),
`RoomClearanceCircleAnchor.swift` (degree-8 circle-edge and degree-24 circle-circle polynomials), and tests
`RoomClearanceCircleFamilyTests.swift` (3), `RoomClearanceCircleRouteTests.swift` (7), and
`RoomClearancePolynomialRootTests.swift` (7). The app, PBX, `Package.swift`, `HostedService/`, publication V1,
schema version, and threshold constants did not change.

### Method

- Circle and edge. For the anchor X and edge point Q(s), the chord length is |Q - X| + t, where t is the distance
  from X to the circle on the ray away from Q. Every stationary point is a root of the degree-8 polynomial
  T(s) = Delta (a Q2 - c k0)^2 - k0^2 c^2 (q.v)^2 given in `RoomClearanceCircleAnchor.swift`. Candidates are the
  roots of T, of the discriminant, of the other breakpoint polynomials, and the edge endpoints. Both circle
  branches are used.
- Circle and circle. Directions are parametrised by the half-angle u. Squaring the unsquared stationary
  condition twice gives a degree-24 polynomial E(u). Its roots, the reciprocal roots for the chart at infinity,
  and the tangent directions give the candidate directions. Every root contributes both directions and every
  branch pair.
- Root isolation uses double-double arithmetic. Signs come from the double-double value. Sign changes are
  located between the knots of the derivative. A root of even multiplicity is a root of the derivative, so the
  derivative roots are candidates too. Bisection stops at adjacent doubles.
- Admission. Each candidate is rebuilt from the original circle and edge, and kept only if the anchor lies
  strictly between its endpoints. The free-space rule still decides validity. A candidate whose endpoint lies on
  a circle, or that comes from root isolation, carries a rounding bound of 1e-12 m.
- Band decision. `RoomClearanceCrosscut.minimum` returns the enclosure [lower, upper] of the exact minimum.
  `RoomClearanceValidator` returns `notEvaluated(.uncertainWidth)` when that enclosure contains a public-route
  threshold, so a width exactly on a threshold fails closed. A width 1e-6 inch away on either side is decided
  exactly.
- Anchored families are generated at each leg endpoint. Each interior waypoint is the endpoint of two legs.

### Independent oracles

- `oracle/family_oracle.py` (scratch, outside the repo) uses mpmath at 60 digits. It scans rays and circle
  intersections directly and refines each minimum by golden-section search. It uses no stationary polynomial.
  The 24 embedded rows in `RoomClearanceCircleFamilyTests` come from it. Two edge rows and one circle row have
  the anchor inside a circle. A temporary Swift stress file with 280 edge and 120 circle rows from the same
  generator passed at 1e-12. The file was deleted after the run.
- `oracle/regression_witnesses.py` (`logs/regression-witnesses.txt`) gives the 25-digit values in
  `RoomClearanceCircleRouteTests`. Scenario A (edge at z 70, column at (92, 46) inches, radius 9 inches): anchor
  minimum 0.4550914429436487421699494 m. A sampled global scan gives 0.45516278600366633 m, an upper estimate.
  Scenario B (two columns): minimum 0.6377188403806670574060321 m. A pair scan gives 0.6377214839245764 m.
- Third-obstruction scenario (scenario A plus a 1-inch square at (99.94 to 100.94, 60.93 to 61.93) inches):
  `family_oracle.edge_min` gives 0.207841326913080158668134552462 m for the square's bottom edge, the station
  X at (100, 60), and the column. Swift measures 0.20784132691307988 m, which agrees to about 3e-16 m.
- `oracle/circle_formulas.py` (scratch) has a known sign error in one derivative term, `dhatp`. It is not the
  source of any expected value.

### Results

| Command | Exit | Result |
| --- | --- | --- |
| `swift test --filter RoomClearance` before edits | 0 | 117 tests, 0 failures (`logs/baseline-roomclearance.log`) |
| `swift test --filter RoomClearance` final tree | 0 | 134 tests, 0 failures (`logs/focus-4.log`) |
| `swift test` full Core suite, final tree | 0 | 810 tests, 0 failures (`logs/full-swift-test.log`). Before this change the count was 793, so 17 tests were added. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`logs/scaffold.log`) |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 tracked guides, 0 findings (`logs/agent-guides.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`logs/python-unittest.log`) |
| `git diff --check` | 0 | no whitespace errors (`logs/diff-check.log`) |

### Mutation controls

`oracle/mutate.py` (scratch, outside the repo) applies one named change after checking that each old text occurs
the expected number of times. It saves the original bytes and their SHA-256, runs `swift test --filter RoomClearance`,
and restores. Restore checks the SHA-256 and the bytes. After the final run, `cmp` matched all ten saved
originals against the source files. Every row below is on the final tree of 134 tests.

| Control | Change | Exit | Failures | Restore |
| --- | --- | --- | --- | --- |
| radial-only circle-edge | Anchored circle-edge chords removed. Radial foot connectors remain. | 1 | 8 assertions in 3 tests: `testInteriorCircleEdgeMinimumThroughStationIsNotRadial`, `testReversedRouteGivesTheSameInteriorCircleEdgeMinimum`, `testThirdObstructionRejectsTheBlockedChordAndFindsTheStationChord` | byte-identical |
| center-line-only circle-circle | Anchored circle-circle chords removed. The center-line pair remains. | 1 | 5 assertions in `testCircleCircleMinimumThroughStationIsNotCenterLine` | byte-identical |
| sampled-basin | 513 edge parameters and 720 directions sampled in place of the roots | 1 | 26 assertions in 7 tests: both oracle-row tests, the tangent test, and the route regressions | byte-identical |
| root-omission | Stationary polynomials dropped from both circle families | 1 | 25 assertions in 6 tests: both oracle-row tests and the route regressions | byte-identical |
| even-multiplicity omission | `candidateRoots` does not return derivative roots | 1 | 1 assertion in `testIrrationalDoubleRootIsIncluded` | byte-identical |
| projection removal, all generators | Vertex-to-edge projections, edge-pair closest points, and flat-family vertex stations removed | 1 | 6 assertions in 3 tests: the non-flat 2.5-inch test, `testFlatFamilyWitnessAtInteriorStationIsGenerated`, and `testRotatedColumnLimitsWidthAtItsNearestCorner` | byte-identical |
| uncertain width fail-open | Band decision ignores the enclosure (`if false`) | 1 | 3 assertions in `testWidthOnTheMinimumThresholdFailsClosedThroughCircleStation` | byte-identical |

Two partial removals of projection generators were not controls:

- Vertex-to-edge projections alone (`RoomClearanceFlatFamilyTests`, 3 tests): exit 0. The non-flat test still passes.
- Vertex-to-edge projections and edge-pair closest points (`RoomClearance`, 131 tests then): exit 0, all pass.

The minimum has more than one generator, so the full removal above is the control. The earlier runs of
radial-only, center-line-only, sampled-basin, and root-omission on the 131-test tree gave the same intended
failures, with 5, 5, 22, and 22 assertions. The final tree gives the counts above.

The first even-multiplicity test used a double root at 1/3. It passed under the mutation, so it did not detect
the change. It was replaced by the irrational double root at sqrt(2), which fails under the mutation and passes
on the final tree.

### Limits

- Anchored circle and circle families are generated at leg endpoints only. Interior points of a leg are not
  enumerated, as in the route-global edge entry.
- Free-space contact optima are not enumerated. A minimum constrained by a third obstacle can touch that
  obstacle's vertex, or be tangent to a third circle, at an interior point of the chord. Chords through obstacle
  vertices are enumerated only for flat parallel families and route endpoints, and no family covers tangency to a
  third circle. The argument in the route-global edge entry covers unconstrained stationary pairs and waypoint
  anchors. It does not cover these contacts. No counterexample has been built, so this gap is unverified, not
  shown to overestimate.
- Regression scenes are single scenes. They are not a proof for every scene.
- Evidence tier: macOS Core XCTest, static scaffold and guide checks, Python verifier tests, mpmath oracles, and a
  temporary Swift stress run. No Xcode app build, Simulator, physical device, or live provider was run. No app or
  PBX file changed, so the unsigned iOS build was not required.
- No timing was measured for this change. The full Core suite ran in 37.4 seconds on this machine
  (`logs/full-swift-test.log`).

Artifacts are in `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-global-circle-optimum-fix/`
(`logs/`, `oracle/`). They are not committed.

## 2026-11-14 — ArchViz Milestone 1 exact route certification reconciliation (`m1-route-exact-certification-fix`)

This entry reconciles the circle-route threshold statements above. It does not rewrite them. Scope is
VAL-CORE-025 (exact 36, 42, and 48 inch bands) and VAL-CORE-026 (the uncertain-width fail-closed path, which is
unchanged). Core only: `RoomClearanceCrosscut.swift`, `RoomClearanceCircleRouteTests.swift`, and
`RoomClearanceTestSupport.swift`. The app, PBX, `Package.swift`, `HostedService/`, publication V1, schema
version, and threshold constants did not change.

### Corrected statements

- The circle-optimum entry's "Band decision" bullet says "a width exactly on a threshold fails closed". That is
  true only for a root-isolated or non-axis chord. An axis-aligned chord whose endpoints are exact is now
  certified at exactly 36, 42, and 48 inches.
- The same bullet says "a width 1e-6 inch away on either side is decided exactly". That came from the inch-built
  tests `testWidthJustAboveTheMinimumThresholdIsExactlyCompliant` (36.000001 inch) and
  `testWidthJustBelowTheMinimumThresholdIsExactlyAFailure` (35.999999 inch). Those tests are removed. A 1e-6 inch
  offset is not a binary neighbor of 0.9144, so it was not a representable-neighbor test.
- The circle-optimum entry's mutation row "uncertain width fail-open" names
  `testWidthOnTheMinimumThresholdFailsClosedThroughCircleStation`. That test was replaced. Its control is now
  `testTiltedRootChordAtThirtySixInchesStaysUncertain`, which is recorded below.
- The circle-optimum entry lists `RoomClearanceCircleRouteTests.swift` with 7 tests. It now has 9.
- "Invalid contact" does not appear in this log, in `Docs/`, or in `RoomScanCore/`, so no statement with that
  wording was found. The nearest open statement is the "Limits" bullet in the circle-optimum entry about
  free-space contact optima. It is unchanged by this fix. That gap remains unverified, not shown to overestimate.

### Cause

The former inch-built fixture (column center 30 inches, diameter 40 inches, edge 86 inches) measures
0.9144000000000001 m, not 0.9144. Under the original crosscut, every circle-touching candidate carried the
1e-12 m root bound, including the axis-aligned chord. Its enclosure then straddled the threshold, so the route
returned `uncertainWidth`. The red-control run shows the same mechanism on canonical exact fixtures. The 36-inch
nextDown fixture measured 0.9143999999999997 instead of 0.9143999999999999. Every 36, 42, and 48 inch enclosure
was about 2e-12 m wide, so each one straddled its threshold.

### Change

`RoomClearanceCrosscut.minimum` now reconstructs an axis-aligned chord before it measures the chord. A chord is
axis-aligned when both endpoints share one coordinate exactly. An endpoint within the family's `rootUncertainty`
(1e-12 m) of a circle boundary on that circle's center line is replaced by `center ± radius` on the free axis.
That bound only identifies the endpoint. The replacement is exact. The chord is exact when each endpoint's free
coordinate is exact: a reconstructed circle point, a polygon vertex, or a point on a polygon edge that is constant
along the free coordinate. Exact chords carry zero enclosure. Every other candidate keeps its previous bound, so a
non-axis straddle still fails closed. No enclosure check was removed, and no tolerance was added to a width or a
threshold.

### Fixtures

The threshold fixtures are canonical-meter geometry with no inch conversion. The column radius is 0.25 m and the
center is near 0.6 m, so the top stays in [0.5, 1) m. A search over whole ulps of the center finds the first
center for which `edge − top == width` in binary arithmetic. The search covers 36, 42, and 48 inches at nextDown,
exact, and nextUp. Each test asserts the stored width, the zero lower and upper enclosure, and the measured width
before it asserts the band. A first attempt centered near 1.02 m found no exact edge for the 36-inch exact target
(`circle-route-tests-1.log`). Its top sat in the coarser [1, 2) binade, so the search failed. The center was
moved to 0.6 m.

Two tilted fixtures use a unit normal of (0.28, 0.96). The first places the minimum radial chord at 36 inches
plus or minus rounding. Its enclosure contains the threshold for exact, nextDown, and nextUp, so the route must be
`uncertainWidth`. The second places it 1e-10 m below or above 36 inches. Its enclosure lies outside the
threshold, so the band decides: red for the shortfall and amber for the excess.

### Tests

- `RoomClearanceCircleRouteTests.swift`: removed three inch-built tests (the `uncertainWidth` 36-inch test and the
  two 1e-6 inch tests). Added `testThirtySixInchBandIsExactAtTheThresholdAndItsNeighbours`,
  `testFortyTwoInchBandIsExactAtTheThresholdAndItsNeighbours`,
  `testFortyEightInchBandIsExactAtTheThresholdAndItsNeighbours`,
  `testTiltedRootChordAtThirtySixInchesStaysUncertain`, and
  `testTiltedRootChordOutsideTheEnclosureDecidesItsBand`. The file now has 9 tests. Four of them are unchanged.
- `RoomClearanceTestSupport.swift`: added `roundColumn(_:centerMeters:diameterMeters:)`, which takes canonical
  meters.

### Commands and results

Commands run from the repository root on macOS. Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-exact-certification-fix/`.

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter RoomClearance` before edits | 0 | 134 tests, 0 failures (`baseline-clearance.log`) |
| `swift test --filter RoomClearanceCircleRouteTests` (new tests, original crosscut) | 1 | 10 failures in the three exact-band tests (`red-control-original-crosscut.log`) |
| `swift test --filter RoomClearanceCircleRouteTests` final | 0 | 9 tests, 0 failures (`circle-route-tests-2.log`) |
| `swift test --filter RoomClearance` final | 0 | 136 tests, 0 failures (`clearance-after-fix.log`) |
| `swift test` (full Core suite, final tree) | 0 | 812 tests, 0 failures (`core-swift-test-full.log`). The circle-optimum entry recorded 810. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-verify.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`python-unittest.log`) |
| `git diff --check` | 0 | No whitespace errors |

`Scripts/verify_agent_guides.py` was not run because no guide changed.

### Mutation controls

A scratch helper applied one textual change to one file. It first checked that the old text occurred exactly once,
saved the file's bytes, ran `swift test --filter RoomClearance`, and restored the saved bytes. It then compared
the restored file with the saved bytes. The helper and its backups were deleted after the run.

| Control | Change | Exit | Result | Restore |
| --- | --- | --- | --- | --- |
| Original crosscut | Pre-fix `RoomClearanceCrosscut.swift` from `HEAD`, with the new tests | 1 | 10 assertion failures in the three exact-band tests. Stored widths were not the targets, and enclosures straddled the thresholds. | Byte-identical (`red-control-original-crosscut.log`) |
| M1 | `width + 1e-9 < publicRouteMinimumMeters` in `publicRouteBand` | 1 | 13 assertion failures in 5 tests: the new 36-inch band test, the tilted shortfall test, and existing `RoomClearanceExactThresholdTests`, `RoomClearanceRouteTests`, and `RoomClearanceCrosscutTests` tests (`mutation-M1-band-tolerance.log`) | Byte-identical; validator matches `HEAD` |
| M2 | Exact reconstruction removed: `uncertainty: uncertainty(of: connector, shapes: shapes)` | 1 | 9 assertion failures in the three exact-band tests (`mutation-M2-no-exact-reconstruction.log`) | Byte-identical |
| M3 | Enclosure guard disabled: `if false, crosscut.lowerBoundMeters < …` | 1 | 9 assertion failures in `testTiltedRootChordAtThirtySixInchesStaysUncertain` (`mutation-M3-no-enclosure-check.log`) | Byte-identical |
| M4 | Non-axis candidates marked exact: `isExact: true` in the fallback | 1 | 17 assertion failures in the two tilted tests (`mutation-M4-nonaxis-marked-exact.log`) | Byte-identical |
| M5 | Root bound dropped: `if false {` in `uncertainty(of:)` | 1 | 17 assertion failures in the two tilted tests (`mutation-M5-no-root-bound.log`) | Byte-identical |

Every restore was confirmed byte-identical, and the production file matched its saved copy after the last run.

### Evidence tier

macOS Core XCTest, red and mutation controls on repository files with byte-identical restores, Python verifier
tests, the static scaffold, and `git diff --check`. No Xcode app build, Simulator, physical device, or
live-provider run was performed. No app or PBX file changed, so the unsigned iOS build was not required.

### Limits

- Exact certification applies to axis-aligned chords whose endpoints are circle-axis points or exact polygon or
  edge points. Other placed geometry, including inch or trigonometric values, keeps its rounding bound and can
  still fail closed.
- The exact fixtures rely on IEEE double rounding on this macOS arm64 host. The expected binary edges would need
  rechecking on another platform. The same caveat applies to the 30-degree fixture in the exact reconciliation.
- The free-space contact optima limit in the circle-optimum entry is unchanged and still open.
- Regression scenes are single scenes. They are not a proof for every scene.

## 2026-11-14 — ArchViz Milestone 1 route exact provenance fix (`m1-route-exact-provenance-fix`)

This entry adds a provenance fix to the exact axis-chord reconstruction. It does not rewrite the entries above.
Scope is VAL-CORE-025 (exact band decisions) and VAL-CORE-026 (no false approval from a rebound endpoint). Core
only: `RoomClearanceCrosscut.swift` and `RoomClearanceCircleRouteTests.swift`. The app, PBX, `Package.swift`,
`HostedService/`, publication V1, schema version, and threshold constants did not change.

### Disclosed case

Lower circle A, horizontal edge B, and nearby circle C all sit on the station's x line at 100 inches (2.54 m).

- Circle A: radius 0.25 m, center near 0.6 m, so its top is at z 0.85 m.
- Edge B: a floor-hole edge at z 1.7643999999999997 m, one ulp below the bottom of C.
- Circle C: radius 0.05 m, bottom at z 1.7644 m.

The exact distance from A's top to B is 0.9143999999999998 m. That is a true shortfall from 0.9144 m (36 inches).
The correct result is red `minimumFailure`, with identical lower and upper enclosures.

The original geometry was not in the report that started this work. The test rebuilds it from the disclosed
numbers and asserts the edge z value and the width, so the rebuilt fixture is pinned to them.

### Cause

Two defects combined in `resolvedAxisChord` and `circleAxisPoint`.

1. Provenance order. Each endpoint tried `circleAxisPoint` before `hasExactFreeCoordinate`. B's endpoint lies
   within `rootUncertainty` of C's bottom, so it was rebound to 1.7644 m. That turned the 0.9143999999999998 m
   shortfall into a 0.9144 m exact chord, which is amber. An endpoint whose polygon provenance is already exact must
   keep its own coordinates.
2. Axis drift. A's top and B's endpoint sit on the shared x line at about 2.5400000000000014 m and
   2.5399999999999996 m, a few ulps apart. The exact `==` axis test rejected the pair as non-axis. The lower
   enclosure kept a 1e-12 m bound, so HEAD returned lower 0.9143999999989998, upper 0.9144, and
   `notEvaluated(uncertainWidth)`.

The false amber is therefore latent in HEAD. HEAD's exact-equality guard hides it by returning `uncertainWidth`.
Any axis tolerance that admits this pair exposes it. The drift was found by measurement, not from the disclosed
numbers.

### Change

1. `resolvedAxisChord` keeps an endpoint whose free coordinate `hasExactFreeCoordinate` proves. Only an unproven
   endpoint tries `circleAxisPoint`. Otherwise the chord is not exact.
2. Both axis comparisons use `abs(difference) <= rootUncertainty`: the chord's shared fixed coordinate, and the
   circle center line in `circleAxisPoint`.
3. `circleAxisPoint` sets the fixed coordinate to the center's exact coordinate, so the reconstructed point lies
   exactly on the center line.

The tolerance only decides whether two coordinates lie on one line. It does not change a width, a threshold, or an
enclosure check. The earlier statement that no tolerance was added to a width or a threshold still holds.

### Tests

- Added `testNearbyCircleCannotRebindSubThresholdEdgeEndpoint` to `RoomClearanceCircleRouteTests.swift`. It asserts
  the stored width, the lower and upper enclosures (each 0.9143999999999998), the measured width, red,
  `minimumFailure`, and that a segment endpoint keeps z 1.7643999999999997. The file now has 10 tests.
- `bandScene` gained a `nearbyColumns` parameter with an empty default, so existing callers are unchanged.
- No existing test was edited or weakened.

### Commands and results

Commands ran from the repository root on macOS (arm64). Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-exact-provenance-fix/`.

| Command | Exit | Observation |
| --- | --- | --- |
| Focused new test on the HEAD crosscut (red control) | 1 | 3 failures: lower enclosure 0.9143999999989998, upper enclosure 0.9144, and `notEvaluated(uncertainWidth)`. Not amber (`red-control-before-fix.log`) |
| Focused new test after the fix | 0 | 1 test, 0 failures (`green-attempt-2.log`) |
| `swift test --filter RoomClearance` after the fix | 0 | 137 tests, 0 failures (`clearance-after-fix.log`) |
| `swift test` (full Core suite, final tree) | 0 | 813 tests, 0 failures, 39.6 s (`core-swift-test-full.log`). The entry above recorded 812 |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`python-unittest.log`) |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 guides, 0 findings (`agent-guides.log`). This verifier file was already untracked before this change and is not part of this commit |
| `git diff --check` | 0 | No whitespace errors |

### Mutation controls

A scratch helper changed one production file. It checked that the old text occurred exactly once, ran the filtered
test, and restored the saved bytes. It then compared the restored file with the saved copy. The helper, its specs,
and its backups were deleted after the run. Their logs remain.

| Control | Change | Exit | Result | Restore |
| --- | --- | --- | --- | --- |
| M-prov, provenance removed | `circleAxisPoint` tried before `hasExactFreeCoordinate` | 1 | Width 0.9144, amber, `minimumCompliant`. 7 assertion failures in the new test. The false amber returns (`mutation-M-prov-removal.log`) | Byte-identical, SHA-256 matched |
| M-tol, exact axis matching restored | Both `<= rootUncertainty` checks changed back to `==` | 1 | Lower enclosure 0.9143999999989998. 1 failure (`mutation-M-tol-exact-axis.log`) | Byte-identical, SHA-256 matched |

The production file matched the saved fixed copy after the last control.

### Clarification: open-segment third-obstacle contacts

The Limits bullet in the circle-optimum entry says a minimum constrained by a third obstacle "can touch that
obstacle's vertex, or be tangent to a third circle, at an interior point of the chord." That wording is imprecise.
Such contacts are invalid crosscuts, not free-space optima.

`isFreeCrosscut` rejects a candidate when its open segment, for 0 < t < 1, meets any obstruction boundary. A polygon
edge that crosses or touches the segment at an interior parameter (within tolerance) rejects it, and so does a
collinear overlap. A circle rejects it when the segment passes within its radius plus tolerance of the center. A
third obstacle that touches a chord's interior, at a vertex or tangent to a circle, therefore makes that chord
invalid. It cannot be the free-space minimum.

What stays open is narrower. `isFreeCrosscut` allows contact at chord endpoints, because endpoints need only lie
outside obstruction interiors. The enumeration covers only some of those endpoint contacts, as the circle-optimum
entry's Limits states. If the minimum over valid chords is reached only in a limit where the chord touches a third
obstacle, the reported value could differ from that infimum. That case is unverified. No counterexample has been
built, and this entry does not claim it is covered.

### Evidence tier

macOS Core XCTest on the final tree, Python verifier tests, the static scaffold, the guide verifier, and
`git diff --check`. No Xcode app build, Simulator, physical device, or live provider run was performed. No app or
PBX file changed, so the unsigned iOS build was not required.

### Limits

- The disclosed fixture is rebuilt from the disclosed numbers. The test pins the edge z and the width, but the
  original geometry was not available to check against.
- The axis tolerance is the crosscut's `rootUncertainty` (1e-12 m). It was chosen to cover the few-ulp drift found
  by measurement on this host.
- Expected binary values rely on IEEE double rounding on this arm64 host, as in the exact-certification entry.
- Regression coverage is a single scene. It is not a proof for every scene.
- The free-space contact limit above is narrowed. It remains open and unverified.

Artifacts are in `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-exact-provenance-fix/`.
They are not committed.

## 2026-11-14 — ArchViz Milestone 1 swing tangent partition fix (`m1-swing-tangent-partition-fix`)

This entry fixes tangent-contact partitioning in the convex-sector intersection. It does not rewrite the entries
above. Scope is VAL-CORE-027 (60-inch turning circles) and VAL-CORE-029 (door, safe, and refrigerator swing
arcs). Core only: `RoomClearanceGeometry.swift`, plus two new test files,
`RoomClearanceTangentPartitionTests.swift` and `RoomClearanceTangentMatrixTests.swift`. The app, PBX,
`Package.swift`, `HostedService/`, publication V1, schema version, and threshold constants did not change.

### Defect

`RoomClearanceGeometry.convexIntersectionArea` decides swing, opposing-sweep, and turning collisions. Two defects
combined.

1. No breakpoint at a tangent contact. `circleIntersections` returned nothing unless the circles crossed strictly,
   and `lineCircleIntersections` returned nothing unless the discriminant was positive. A tangent point therefore did
   not split its boundary.
2. Strict midpoint classification. Each piece counted only when its midpoint lay strictly inside every other bound
   (`dot < r²`, `dot > 0`). When a piece midpoint landed on a tangent point, the result depended on float rounding.
   A round column flush with a leaf line could report zero area. A disk tangent at the 45 degree bisector could
   report a quarter-disk area, which is a false failure.

### Change

1. Tangent circle–circle contacts, external or internal within `lengthTolerance` (1e-9 m), return one breakpoint.
   Tangent line–circle contacts return the foot of the center, once.
2. Breakpoints are deduplicated. On a circle, angles that meet across the 0 and 2 pi seam count as one contact. Zero
   length pieces are skipped, and the enclosing loop is kept.
3. Pieces are classified against closed bounds. A disk counts a point within `lengthTolerance` of its boundary, and
   a half-plane counts a point at or beyond its line minus `lengthTolerance`. Because tangent points are breakpoints,
   a midpoint lies on another bound only where two bounds coincide. Coincident bounds are still merged first.
4. Transverse intersections, the Green's-theorem sums, and the `emptyLine` case are unchanged.

### Tests

- `RoomClearanceTangentPartitionTests.swift` adds 14 geometry tests. They cover external and internal circle
  tangency at every seam, line tangency on each side, corner contacts with duplicate breakpoints, the exact bisector
  (interior, exterior, and epsilon lens), both leaf lines against cap closed forms, sub-`areaTolerance` epsilon that
  stays unclamped, identical sectors, nested and shared-hinge sectors, opposite and adjacent quarters, opposing
  sector contacts, and the 60-inch matrix.
- `RoomClearanceTangentMatrixTests.swift` adds 5 validator tests with semantic IDs. They cover a round column at the
  bisector (interior, exterior, and both epsilon lenses), a round column flush with the open leaf line and with the
  closed leaf line (interior and exterior, with epsilon), an opposing-sweep matrix at exact external tangency, moved
  apart, and moved together (lens), and a 60-inch turning circle on a 2 m door at the bisector and the open leaf line.
- Expected areas are closed forms written in the tests: a full disk, zero, a circular segment, or the two-circle lens.
  The lens is written out in the test file, not taken from `diskOverlapArea`.
- No existing test was edited or weakened. The red run first exposed one closed-form error in my own new
  fixture, a zero expectation for a contained quarter. That expectation was corrected to pi r² / 4 before the
  fix was applied, and the production code was not changed to match it.

### Commands and results

Commands ran from the repository root on macOS (arm64). Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-swing-tangent-partition-fix/`.

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter RoomClearanceTangentPartitionTests`, before the fix (red) | 1 | 14 tests, 13 assertion failures in 7 methods (`red-tangent-partition.log`) |
| Same filter after the fix | 0 | 14 tests, 0 failures (`green-attempt1-tangent-partition.log`) |
| `swift test --filter RoomClearanceTangentMatrixTests` after the fix | 0 | 5 tests, 0 failures (`matrix-attempt1.log`) |
| `swift test --filter RoomClearance` after the fix | 0 | 156 tests, 0 failures. The baseline was 137 (`fixed-roomclearance.log`) |
| `swift test` (full Core suite, final tree) | 0 | 832 tests, 0 failures, 39.6 s (`full-swift-test.log`). The entry above recorded 813 |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold.log`) |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 tracked guides, 0 findings (`agent-guides.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`unittest.log`) |
| `git diff --check` | 0 | No whitespace errors |

No compiler warnings appeared for `RoomClearanceGeometry.swift` or the new test files in the full run.

### Mutation controls

Each control copied a generated variant over the production file. It ran the filtered test class
`RoomClearanceTangent`, then restored the fixed file. Every restore was checked with `cmp` and SHA-256. The fixed
file's SHA-256 is `0aeb4e92a8c60050…`, which was matched after every control.

| Control | Change | Exit | Result | Log |
| --- | --- | --- | --- | --- |
| M0, original code | HEAD geometry: strict classification and no tangent breakpoints | 1 | 19 assertion failures in 8 of 19 methods. The false red and false pass both reproduce | `control-M0-original.log` |
| M1, strict classification restored | Closed tests changed back to `< r` and `> 0`, tangent breakpoints kept | 0 | 19 tests, 0 failures | `control-M1-strict-classification.log` |
| M2, tangent breakpoints omitted | Both tangent branches return `[]`, closed classification kept | 1 | 58 assertion failures in 13 of 19 methods | `control-M2-omit-tangent-breakpoints.log` |

M1 is not a red control for this fix, and I am reporting that as found. With tangent breakpoints present, no piece
midpoint sits on another bound's boundary, so strict and closed tests agree. Strict classification only matters
when the breakpoints are missing, which M0 and M2 show.

### Evidence tier

macOS Core XCTest on the final tree, Python verifier tests, the static scaffold, the guide verifier, and
`git diff --check`. No Xcode app build, Simulator, physical device, or live provider run was performed. No app or
PBX file changed, so the unsigned iOS build was not required.

### Limits

- Strict classification is not a red control on its own once tangent breakpoints exist (M1). The red controls
  are M0 and M2.
- The opposing-sweep external tangency passes on the original code because rounding happened to classify it
  correctly. It guards the fix but does not reproduce the defect. The round-column and turning-circle bisector and
  leaf-line matrices do reproduce it.
- Closed-leaf-line round-column cases sit in a wall-hung door's host wall thickness. The scene validator accepted
  them, and the swing predicate ignores walls, so they test the predicate, not a realistic placement. Closed-leaf
  turning-circle contacts are omitted, because they would intrude the host wall.
- Internal arc tangency between two opposing sweeps is covered at geometry level by the nested and opposite-quarter
  cases, not in the validator matrix.
- `lengthTolerance` is an absolute 1e-9 m. A displacement larger than that is a crossing, not a tangent. The 1e-8 m
  epsilon case is therefore a crossing. Its positive area stays unclamped and is measured below `areaTolerance`.
- The helper files for the controls were deleted after the run. Their logs remain.

Artifacts are in `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-swing-tangent-partition-fix/`.
They are not committed.

## 2026-11-14 — ArchViz Milestone 1 route waypoint contact fix (`m1-route-waypoint-contact-fix`)

This entry fixes the scrutiny round 2 blocker M1R2-B1 for interior waypoints and for route contact with obstruction
boundaries. It does not rewrite the entries above. Production changes are in `RoomClearanceCrosscut.swift`,
`RoomClearanceValidator.swift`, and the new `RoomClearanceRouteContact.swift`. New test support and tests are listed
below. The app, PBX, `Package.swift`, `HostedService/`, publication V1, schema version, and threshold constants did not
change. M1R2-B2 and M1R2-B3 (rounded circle arithmetic and circle identity rebinding) are owned by
`m1-route-exact-arithmetic-identity-fix` and are not addressed here.

### Defect

1. The interior-waypoint rule required the waypoints on both sides of a chord to straddle its line. A route that turns
   back at a waypoint therefore skipped its limiting crosscut. The turn-back route returned 2.8953 m, green. The
   limiting chord is 0.8 m, from the column top at z = 0.3 m to the triangle base at z = 1.1 m, through the waypoint.
   The two-circle variant returned `openBoundary`.
2. Route contact with an obstruction boundary was not classified. A leg tangent to a circle, or lying on or touching a
   polygon edge or vertex, was measured as a clear width. A route on a flush column face measured 3.5 m, green, in a
   probe at HEAD. The reviewer reported 1.5 m for a tangent column and 95.3 in for an inch-grid tangent column, both
   green. The red run above reproduces the green results for the tangent and flush scenes. The flat-family witnesses
   also dropped stations where a line met a boundary at its own parameter zero, so a touching leg produced no witness.

### Change

1. `RoomClearanceCrosscut.crossedLeg`: an interior waypoint on the chord yields a valid crosscut when the chord's
   endpoints lie strictly on opposite sides of the supporting line of at least one incident leg (`separates`). The
   neighboring waypoints need not straddle the chord. The per-leg rule and the terminal-waypoint behavior are unchanged.
   The `crossingSide` helper was removed.
2. `RoomClearanceRouteContact.touchingOwners` returns the sorted set of obstruction owners that a route leg touches
   within `RoomArchitecturalPlanGeometry.lengthTolerance`. Three kinds count: circle tangency (closest point of the leg
   on the circle); flush contact (both edge endpoints on the leg's line, with overlapping projections); and every other
   vertex or edge contact (segment distance within the tolerance, which includes leg ends and waypoints on a boundary).
   A leg that enters an obstruction is still a penetration, which `blockingOwners` reports first.
3. `RoomClearanceValidator.evaluatePublicRoute`: after the penetration check, a touching route returns
   `notEvaluated(.noClearance, "The route touches <sorted IDs>, so no clear width is measured.")`. The IDs appear in
   the message, because `RoomClearanceOutcome.notEvaluated` carries diagnostics only. Positive separation, including
   1 mm, is measured. No tolerance is added to any width.

### Tests

- `RoomClearanceRouteWaypointTests.swift` (5 tests): turn-back 0.8 m with the vertical witness at x = 0 and
  z in [0.3, 1.1] m; waypoint x = -1e-6, 0, and +1e-6 controls; two-circle and diamond variants; terminal and crossing
  controls.
- `RoomClearanceRouteContactTests.swift` (17 tests): tangent circle, flush column, inch-grid tangent column, route along
  the middle of a long wall face, vertex, interior-waypoint edge contact, interior-waypoint tangency, terminal waypoint
  on an edge, positive-length collinear overlap with a floor-hole edge, identity-ordered multi-owner message,
  sub-tolerance intrusion (5e-10 m), penetration blocked (`blocked by`), micrometer penetration, and positive-separation
  controls at 1 mm for the tangent circle, flush column, and inch-grid column, plus a 1e-8 m gap.
- `RoomClearanceRouteDifferentialTests.swift` (13 tests): whole-route comparison with the independent oracle on the
  turn-back scene (base, micrometer, multi-leg, reversal, repeated waypoint, 1 mm near contact, micrometer-perturbed),
  1 mm tangent and flush controls, the diamond, two-circle, terminal, and crossing variants, the aligned-column
  limitation (strict expected failure), and the aligned-column witness check.
- Test support: `RoomClearanceRouteBruteForce.swift`, a test-only oracle that never reads the engine's candidate
  families. It walks a station grid of 200 per leg over 360 half-turn directions, takes the nearest-hit chord per station,
  refines by compass search to 1e-13, and checks witnesses against its own validity rules.
  `RoomClearanceRouteSceneSupport.swift` builds meter-based scenes.
- Expected values are derived from the scene geometry, not from the engine. Examples: 1.1 m minus 0.3 m for the
  turn-back chord, 0.501 m for a 1 mm gap to a circle or flush face above a wall edge at z = -0.5 m, and 34 in plus 1 mm
  for the inch-grid column.

### Commands and results

Commands ran from the repository root on macOS (arm64). Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-waypoint-contact-fix/`.

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter 'RoomClearanceRoute(Waypoint|Contact|Differential)Tests'`, after the fix | 0 | 35 tests, 0 failures (`focused-final-green.log`) |
| Same filter, HEAD `RoomClearanceCrosscut.swift` and `RoomClearanceValidator.swift` swapped in (red) | 1 | 35 tests, 59 assertion failures (`red-head-sources.log`). The new contact and turn-back tests fail on HEAD. |
| `swift test` (full Core suite, final tree) | 0 | 867 tests, 0 failures, 49.5 s (`full-core-1.log`). The prior baseline was 832, and 832 + 35 = 867 |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold.log`) |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 tracked guides, 0 findings (`agent-guides.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`python-unittest.log`) |
| `git diff --check` | 0 | No whitespace errors (`diff-check.log`) |

No compiler warnings came from the new or changed route files.

### Mutation controls

Each control copied a mutated variant of one production file over the fixed file, ran
`RoomClearanceRoute(Waypoint|Contact|Differential)Tests`, and restored the fixed file from a SHA-256 snapshot. Every
restore was checked with `cmp`. The fixed files' SHA-256 values are in `fixed-sources/SHA256SUMS.txt`. The final tree
matched them after every control.

| Control | Change | Exit | Executed | Failures | Log |
| --- | --- | --- | --- | --- | --- |
| Red, HEAD sources | Pre-fix crosscut and validator | 1 | 35 | 59 | `red-head-sources.log` |
| M1, neighbor predicate restored | Straddle test of neighboring waypoints (HEAD rule) | 1 | 35 | 17 in 11 methods | `mutation-neighbor-straddle.log` |
| M2, tangent contact disabled | Circle branch returns `false` | 1 | 35 | 20 in 5 methods | `mutation-tangent-off.log` |
| M3, vertex and edge contact disabled | Segment-distance branch returns `false` | 1 | 35 | 12 in 3 methods | `mutation-vertex-edge-off.log` |
| M4, flush contact disabled | Collinear overlap branch returns `false` | 1 | 35 | 2 in 1 method | `mutation-flush-off.log` |
| M5, over-broad contact | Contact tolerance 2e-3 m instead of 1e-9 m | 1 | 35 | 8 in 4 methods | `mutation-tolerance-broad.log` |

Each mutated run executed the same 35 tests as the unmutated run, so no mutation was a filter or compile failure.

M4 needed a second test. Its first run found no failure, because a flush column's corners lie on the route line,
and the vertex and edge rule catches them. Only a route inside the middle of a long edge with no corner on the route
reaches the flush rule alone. The wall-face test covers that case, and the mutation then fails it.

### Evidence tier

macOS Core XCTest on the final tree, the mutation controls on scratch copies, the static scaffold, the guide verifier,
the Python verifier tests, and `git diff --check`. No Xcode app build, Simulator, physical device, or live provider
run was performed. No app or PBX file changed, so the unsigned iOS build was not required.

### Limits

- Blocking, not fixed here: two aligned round columns on the route line. The axis chord is collinear with the route and
  is not a crosscut, so the true minimum is an infimum. Tilted chords with endpoints at z = -0.001 m and +0.001 m cross
  the route inside its extent and measure about 1.2000025 m. The oracle reaches 1.1999999999999997 m. The engine
  returns 1.2232174907 m, so a green result is shown where the 47.24 in width falls in the amber band. The strict
  expected failure in `RoomClearanceRouteDifferentialTests` marks this. The witness test checks the counterexample
  with the oracle's validity rules alone. A follow-up should add candidates for collinear limits, from obstacle hits
  on each leg's supporting line, with a validity rule for limit chords.
- The flush branch is not redundant. A flush column is also caught by its adjacent edges' corners, but a route inside a
  long flush edge is caught only by the flush branch.
- The oracle is independent of the engine's candidate families, but it shares the nearest-hit chord model and the
  validity rules. Its compass search can stall at a kink. The agreement bound is 1e-6 m. Agreement on these scenes is
  evidence, not a proof.
- The reviewer's 5.59 m flush scene was not reconstructed. The flush test uses a 1 m square column on the route face,
  which measured green at HEAD. Its value is not pinned to 5.59 m.
- A leg that enters an obstruction by no more than 1e-9 m counts as contact, under the geometric tolerance. A deeper
  entry is blocked.
- The helper scripts for the controls were deleted after the run. Their logs remain.

Artifacts are in `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-waypoint-contact-fix/`.
They are not committed.

## 2026-11-14 — ArchViz Milestone 1 closure-limit completion (`m1-route-waypoint-contact-fix`, round 2 reconciliation)

This dated entry completes the round 2 correction for `m1-route-waypoint-contact-fix` after the entry above. It does not
rewrite that entry. The entry above recorded the aligned-column false green as a blocking limitation. This entry
resolves it. Public-route width is now treated as an infimum, and a closure-limit path measures collinear limit segments
through the same pipeline as ordinary crosscuts. The app, PBX, `Package.swift`, `HostedService/`, publication V1, schema
version, and threshold constants did not change. M1R2-B2 and M1R2-B3 remain owned by
`m1-route-exact-arithmetic-identity-fix` and are not marked resolved here.

### Defect

1. Two round columns on the route line, centers at (-1, 0) and (1, 0), diameter 0.8 m, with route (-0.5, 0) to
   (0.5, 0). The axis chord between their tangent points is collinear with the route and is not an ordinary crosscut.
   The engine returned 1.2232174907 m as green. The independent infimum is 1.2 m, approached by tilted chords. The
   correct band is amber, with a warning label.
2. Interior waypoints, route contact, and the other items recorded above were fixed in the previous commit. This entry
   adds independent regression pins for them, listed under Tests.

### Change

1. `RoomClearanceClosureLimits.swift` (new). For each leg, the boundary hits on its supporting line are gathered from
   `RoomClearanceCrosscut.lineHits`, plus both endpoints of each collinear polygon edge. They are sorted and
   deduplicated at `lengthTolerance`. Only consecutive hits form candidates. A candidate needs positive length, a closed
   overlap of positive length with the leg's extent, and the ordinary free-crosscut rule for its open interior. Each
   endpoint must also be approachable from strictly opposite sides. Boundary witnesses leave each endpoint along each
   polygon edge through it, or along each circle tangent through it. For each opposite-side witness pair, an offset ratio
   is solved so the chord crosses the leg's midpoint of overlap. That ratio is limited to 1e3, and the chord must pass
   `crossesLeg` and `isFreeCrosscut`. The witness offset is 1e-7 m.
2. `RoomClearanceCrosscut.minimum` appends those candidates, marked `isLimit`, to the ordinary candidates. They go through
   the same `resolvedAxisChord`, uncertainty, sort, tie, and owner pipeline. No exact marker or parallel threshold
   decision was added. The result carries `isLimitWitness`. `crossedLeg` for ordinary candidates is unchanged, and it
   stays strict.
3. The waypoint and contact code from the previous commit is unchanged.

### Tests

- `RoomClearanceClosureLimitTests.swift` (15 tests, 11 added in the earlier pass and 4 added here). Aligned columns
  return 1.2 m as amber/warning with sorted owners `column.left` and `column.right` and a normalized witness. Engine and
  oracle witness agree. Column order does not change the result. A micrometer-shifted column keeps the limit. The
  limit oracle accepts the infimum and rejects off-line, endpoint-in-free-space, and inside-column segments. Diagonal
  aligned columns keep the root-uncertainty enclosure. A diagonal limit inside the rounding band fails closed to
  `uncertainWidth`. A limit 1e-9 m above or below the 48 inch threshold is decided green or amber. A turn-back width is not
  reported as a limit. Facing edges on the route line form a 2 m limit. Facing flush edges on one side only have no
  limit. A circle and a wall face form a 1.6 m limit. A 0.2 m column between two outer columns gives a 0.9 m limit that
  runs from the left column's right tangent point to the small column's left tangent point, with owners `column.left`
  and `column.small`, red. Staggered collinear edges on opposite sides give a 2 m limit. A collinear interior waypoint
  gives one sorted owner set, not two.
- `RoomClearanceRouteDifferentialTests.swift` (6 added, and the aligned-column test is now an assertion, not an expected
  failure). Whole-route comparison with the independent oracle covers the two-triangle waypoint controls at x = -1e-6, 0,
  and +1e-6 m, aligned columns across a reversal, through an interior collinear waypoint, with a partial overlap, with a
  micrometer-shifted route, and the intervening 0.2 m column. The stale "expected failure" wording was removed from the
  witness test's documentation.
- `RoomClearanceRouteWaypointTests.swift` (1 added). The two-triangle controls return their derived limiting minima.
  The triangles are (-0.3, -0.3), (-0.3, -1), (-1, -0.3) and (0.3, 0.3), (1, 0.3), (0.3, 1). Their nearest
  corners are 0.6 sqrt(2) m apart. For x = 0 and x = +1e-6 m, the corner chord is valid, so the minimum is 0.6 sqrt(2)
  m. For x = -1e-6 m, the corner chord passes 1e-6 m beyond the waypoint and is not valid. The best chord through the
  waypoint reaches the upper edge at x = 0.3 and z = 0.3 + 2e-6 m, giving 0.6 sqrt(2) + sqrt(2) * 1e-6 m to first order.
  This result is 1.4e-6 m above the corner value, not a jump to 1.3435 m. These controls already pass at HEAD, so they
  are regression pins, not red controls.
- `RoomClearanceRouteBruteForce.swift` is the independent oracle. It gains `isLimitWitness`, which checks boundary
  endpoints, a free interior, room containment, collinearity with a leg, and approach by boundary samples at offsets
  1e-3, 1e-4, and 1e-5. It reads no engine candidate family.

### Red control

Against HEAD sources (`git archive` of 04c9086), with the new and changed test files, plus a shim that stubs
`Result.isLimitWitness` to `false`. The run executed 213 tests and failed 34 assertions in 15 test methods, exit 1
(`red-head-2.log`). The failing methods are the 10 closure-limit tests and 5 differential tests. The earlier red run
at 202 tests had 19 failures (`red-head-closure-tests.log`), kept as history. Methods that pass at HEAD are pins: the
waypoint micrometer controls, the two-triangle controls, the turn-back width, aligned-column column order, the
micrometer-shifted column, and the one-sided flush case.

### Commands and results

Commands ran from the repository root on macOS (arm64). Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-waypoint-contact-fix/`.

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter RoomClearance`, after the approach rewrite | 0 | 202 tests, 0 failures (`focus-2.log`) |
| `swift test --filter RoomClearance`, after the new tests | 0 | 213 tests, 0 failures (`focus-3.log`) |
| Same filter, HEAD sources plus the shim (red) | 1 | 213 tests, 34 assertion failures in 15 methods (`red-head-2.log`) |
| `swift test` (full Core suite, final tree) | 0 | 889 tests, 0 failures, 57.0 s (`full-core-2.log`). The prior count was 867, and 867 + 22 = 889 |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-2.log`) |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | Local targets and code references checked, 0 findings (`agent-guides-2.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`python-unittest-2.log`) |
| `git diff --check` | 0 | No whitespace errors (`diff-check-2.log`) |

The four verifiers were run again after the last edit to this log. Each exited 0 (`scaffold-final.log`,
`python-unittest-final.log`, `agent-guides-final.log`, `diff-check-final.log`).

### Mutation controls

Each control ran on a scratch copy of the final tree (`/private/tmp/m1-mut`, deleted afterwards). One rule changed per
run, and the run used `swift test --filter RoomClearance`. Each file was then restored from the repository and checked
with a byte comparison. Every restore was byte-identical. The unmutated baseline executed 213 tests with 0 failures.

| Control | Change | Exit | Executed | Failures | Log |
| --- | --- | --- | --- | --- | --- |
| Baseline | None | 0 | 213 | 0 | `mutation2-baseline.log` |
| M1, neighbor predicate restored | Waypoints before and after must straddle the chord | 1 | 213 | 24 in 14 methods | `mutation2-neighbor-straddle.log` |
| M2, tangent contact off | Circle branch returns `false` | 1 | 213 | 20 in 5 methods | `mutation2-tangent-contact-off.log` |
| M3, flush branch falls through | Collinear branch skipped, segment distance decides | 0 | 213 | 0 | `mutation2-flush-contact-off.log` (equivalent, see below) |
| M3b, flush decision off | Collinear branch returns `false` | 1 | 213 | 2 in 1 method (wall face) | `mutation2-flush-contact-returns-false.log` |
| M4, vertex and edge contact off | Segment-distance branch returns `false` | 1 | 213 | 12 in 3 methods | `mutation2-vertex-edge-contact-off.log` |
| M5, supporting-line family removed | No limit candidates | 1 | 213 | 34 in 15 methods | `mutation2-supporting-line-family-removed.log` |
| M6, nonconsecutive pairs permitted | All hit pairs enumerated | 0 | 213 | 0 | `mutation2-nonconsecutive-pairs-permitted.log` (equivalent, see below) |
| M7, opposite-side approachability omitted | `isLimit` skips `isApproachable` | 1 | 213 | 2 in 1 method | `mutation2-opposite-side-approachability-omitted.log` |
| M8, collinear polygon endpoints omitted | Edge endpoints not added as hits | 0 | 213 | 0 | `mutation2-collinear-polygon-endpoints-omitted.log` (equivalent, see below) |
| M9, crossedLeg relaxed | Touching endpoints count as separated | 1 | 213 | 4 in 4 methods | `mutation2-crossedLeg-relaxed.log` |
| M10, over-broad contact | Contact tolerance 5e-3 m instead of 1e-9 m | 1 | 213 | 12 in 8 methods | `mutation2-contact-tolerance-broadened.log` |

Results are in `mutation2-results.json` and `mutation2-results-b.json`.

Three controls survive, and each is equivalent under the current rules, as follows.

- M6. `RoomClearanceCrosscut.isFreeCrosscut` rejects any segment whose open interior contains another supporting-line
  boundary hit. Such a hit is a point on a polygon edge or on a circle, so `touchesInterior` flags it. A nonconsecutive
  pair therefore never passes the free-interior check. The consecutive restriction does not change the candidate set,
  and it is kept as the specified enumeration.
- M8. `lineHits` already includes each endpoint of a collinear edge through its non-parallel neighboring edge. The only
  endpoints missed are interior vertices of a collinear chain. Such a vertex has no witness with a nonzero slope, so it
  cannot be a limit endpoint. Any segment through it overlaps a collinear edge, so it is not free. It is kept as specified.
- M3. The collinear-overlap case is also caught by `segmentDistance`, because an endpoint of one segment lies on the
  other. Returning `false` inside the branch (M3b) is killed by the wall-face test. The earlier Limits statement in the
  previous entry, that the flush branch is not redundant, is therefore not supported by this run. The wall-face test
  still pins the flush outcome.

### Evidence tier

macOS Core XCTest on the final tree, scratch mutation controls, the static scaffold, the guide verifier, the Python
verifier tests, and `git diff --check`. The differential oracle is test-side and independent of the engine's candidate
families, but it shares the nearest-hit chord model and the validity rules, so its agreement bound is 1e-6 m. No Xcode
app build, Simulator, physical device, or live provider run was performed. No app or PBX file changed, so the unsigned
iOS build was not required.

### Limits

- Randomized probing. A scratch probe ran 400 disjoint random scenes against the grid oracle, and its files were deleted
  afterwards. Its logs are `probe-random-2.log` and `probe-random-3.log`. The engine never returned a width above the
  oracle. Its 33 lower engine values were 1e-4 to 5e-3 m under a coarse oracle, and each witness passed the validity
  rules. A finer oracle agreed with the engine or lay between them. One scene (scene 48) returned 2.886 m from the engine
  while the grid oracle found no valid crosscut at all. That witness was not validated, and the generator was not kept.
  This is an open item for the next review.
- A second-order witness gap for tangent circles is theoretical. No binding case was found in the probes. It is not
  implemented.
- M1R2-B2 and M1R2-B3 (rounded circle arithmetic and circle identity rebinding) remain owned by
  `m1-route-exact-arithmetic-identity-fix`.
- The three equivalent controls above are documented, not killed.

Artifacts are in `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-waypoint-contact-fix/`.
They are not committed.

## 2026-11-14 — ArchViz Milestone 1 reproducible route differential (`m1-route-reproducible-differential-fix`)

This dated entry replaces the discarded randomized route probe with a checked-in, fixed-seed differential. It does not
rewrite the entries above. No production source changed. The app, PBX, `Package.swift`, `HostedService/`, publication
V1, schema version, and threshold constants did not change. Only Core test files and this log changed.

### Scene 48 of the discarded probe

- The prior entry's scene 48 (engine 2.886 m, grid oracle found no crosscut) is recorded as unrecoverable. The probe was
  unseeded, its generator was not kept, and no scene file was saved, so the scene cannot be rebuilt.
- It is not evidence of a passing differential, and it is not a confirmed production defect. This entry does not claim
  it was fixed.
- It is superseded by the checked-in seeded sweep and the regression scenes below. The discarded probe is not cited as
  passing differential evidence.

### Change

1. `RoomClearanceRouteSeededScenes.swift` (new, test-side). A SplitMix64 generator draws scenes from one fixed seed.
   Each scene is a walled rectangular or L-shaped room, with 6-inch miter walls on every edge as in production. It has
   2 to 4 waypoints and 1 to 4 obstacles: triangle and rotated-rectangle floor holes, round columns, and rectangular
   columns. Two in five scenes start with an aligned pair of round columns with a free gap, and one leg runs across the
   gap. That is the closure-limit configuration. Half the scenes snap to 1/8 inch. Every scene must pass production
   scene validation. `Spec.reproduction` prints Swift that rebuilds a scene from full-precision literals.
2. `RoomClearanceRouteDifferentialHarness.swift` (new, test-side). The shared engine-versus-oracle comparison.
   - The engine witness is checked first. The check dispatches on `Result.isLimitWitness`: an ordinary witness goes to
     `isValidCrosscut`, and a closure-limit witness goes to `isLimitWitness`. The reported length must match the witness
     length to 1e-12.
   - Then the sparse oracle is compared. An oracle chord that is shorter than the engine by more than 1e-9 m fails. An
     engine above the oracle by more than 1e-6 m fails. The original hand-picked comparison used these same tolerances.
   - An oracle chord that fails its own ordinary check is `oracleInconclusive`, not a failure. The check tolerates 1e-9 m
     along the leg, and a chord nearly parallel to a leg can fail it by rounding alone (see Findings).
   - When the oracle finds no chord, the comparison is `oracleInconclusive`. The harness never densifies the grid or
     reseeds the search to reach agreement.
3. `RoomClearanceRouteSeededDifferentialTests.swift` (new). Fixed seed 20261114, 16 scenes. The sweep fails on any
   engine or harness discrepancy. It also asserts at least 8 agreed scenes and at least one closure-limit witness.
   Controls cover generator determinism, an invalid ordinary witness, closure-limit dispatch, inconclusive without an
   oracle chord, a missing engine crosscut, a shorter oracle crosscut, an unvalidated oracle chord, and a witness length
   mismatch.
4. `RoomClearanceRouteSeededRegressionTests.swift` (new, permanent). Two scenes, rebuilt from their reproduction literals:
   - Seed 7, scene 1 of the exploratory run. Two round columns on z = 2.6416 leave a 1.08585 m gap. The engine's
     closure-limit witness is 1.08585 m. Ordinary chords at heights 1e-4, 1e-6, and 1e-8 are valid, and their lengths
     approach 1.08585 m from above. The regression requires the oracle to approve the witness and to agree with the sparse
     oracle.
   - Seed 20261114, scene 7 of the checked-in sweep. The sparse oracle's chord is nearly parallel to the leg. The
     regression requires the verdict to be `oracleInconclusive`, not a failure or an agreement.
5. `RoomClearanceRouteBruteForce.swift` (test-side oracle). `isLimitWitness` gains a targeted approach. Each start sample on
   the first endpoint's boundary is joined through a station across the overlap of the segment with the leg. The chord is
   extended to the far boundary hit nearest the second endpoint. The candidate must pass `isValidCrosscut`, be at most
   `L + 10 * offset` long, and end within `10 * offset` of the second endpoint. The earlier grid check is kept. `Outcome`
   now carries the chord endpoints.
6. `RoomClearanceRouteDifferentialTests.swift`. `compare` now routes through the harness. Hand-picked scenes that yield no
   validated oracle crosscut still fail. `refinementMeters` moved into the harness.
7. `RoomClearanceRouteSceneSupport.swift`. Adds `walledScene`, which wraps the outline in production-style walls.

### Findings

- A walls-less draw left 20 of 32 scenes without an oracle crosscut. The generator now builds walled rooms, and waypoints
  and obstacles keep the wall clearance.
- A closure-limit witness was rejected by the independent oracle. Exploratory seed 7, scene 1: the engine reports 1.08585 m
  and the explicit ordinary chords approach it from above. The earlier `isLimitWitness` grid of endpoints could not reach
  the narrow window of crossing positions on the leg, so it rejected a correct witness. This is an oracle false negative,
  not an engine defect. No production change was made. The oracle now includes the targeted approach, and its red control
  is listed below.
- Checked-in seed 20261114, scene 7. The sparse oracle's chord crosses the first leg 1.5e-8 m before the leg's start,
  and the ordinary check tolerates 1e-9 m. The engine and the oracle lengths agree (0.6195282891477154 m and
  0.619528289147715 m), so the case is a rounding boundary, not a length discrepancy. An earlier version of this
  harness reported it as a harness-defect failure. That verdict is now `oracleInconclusive`. No production code was
  involved in the change.
- No engine defect was confirmed. No second-order tangent machinery was added, because no reproducer exists.

### Tests

- `RoomClearanceRouteSeededRegressionTests.swift`: 2 added (the seed 7 scene 1 witness and the seed 20261114 scene 7
  rounding boundary).
- `RoomClearanceRouteSeededDifferentialTests.swift`: 9 added (the fixed-seed sweep and 8 harness controls).
- `RoomClearanceRouteDifferentialTests.swift`: 19 existing hand-picked tests now compare through the harness.
- The full Core suite grew from 889 to 900 tests, which is the 11 added above.

### Red and mutation controls

Each control changed one rule in place. Each restore was checked with `cmp` against a backup in `/private/tmp`, which
was deleted afterward.

| Control | Change | Exit | Executed | Failures | Log |
| --- | --- | --- | --- | --- | --- |
| Targeted limit approach off | `isLimitWitness` skips the targeted branch | 1 | 2 (regression class) | 2 assertions in the scene 1 test | `mutation-targeted-approach-off.log` |
| Witness dispatch ordinary-only | Harness validates every witness with `isValidCrosscut` | 1 | 11 (regression and sweep) | 5 assertions; the sweep reports 2 failed closure-limit scenes | `mutation-dispatch-ordinary-only.log` |

The targeted-approach control is the red control for the oracle fix. The dispatch control shows the sweep depends on
closure-limit dispatch. Both restores were byte-identical.

### Commands and results

Commands ran from the repository root on macOS (arm64). Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-reproducible-differential-fix/`.

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test` with a filter for the three route differential classes (seeded regression, seeded differential, hand-picked differential) | 0 | 30 tests, 0 failures (`focus-4.log`). The checked-in sweep reported agreed=15, oracleInconclusive=1, noCrosscut=0, failed=0, closureLimitWitnesses=8 |
| `swift test` (full Core suite, final tree) | 0 | 900 tests, 0 failures, 162.6 s (`full-core-final.log`) |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-final.log`) |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 guides, 0 findings (`agent-guides-final.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`python-unittest-final.log`) |
| `git diff --check` | 0 | No whitespace errors (`diff-check-final.log`) |

Exploratory, not checked in: after the oracle fix, a scratch sweep covered seeds 7, 11, 13, 17, and 23 with 12 scenes each.
It reported 60 agreed, 0 inconclusive, 0 no-crosscut, 0 failed, and 17 closure-limit witnesses (`scratch-sweep-3.log`).
Before the oracle fix, a 48-scene scratch run of seeds 7, 11, 13, and 17 (`scratch-sweep-2.log`) rejected one closure-limit
witness, the seed 7 scene 1 case above. The scratch test file was deleted after the run. Its scenes are not permanent
evidence. A failure in a future run would have to be promoted into a regression first.

### Evidence tier

macOS Core XCTest on the final tree, scratch mutation controls, the static scaffold, the guide verifier, the Python
verifier tests, and `git diff --check`. The oracle and harness are test-side and independent of the engine's candidate
families. They still share the nearest-hit chord model and the validity rules, so the agreement bound is 1e-6 m. No
production source changed, so the mutation evidence in the previous entry for the production rules still applies and was
not rerun. No Xcode app build, Simulator, physical device, or live provider run was performed.

### Limits

- Scene 48 of the discarded probe is unrecoverable and remains an open item in the record above.
- The checked-in sweep covers 16 scenes. The seeded differential class, which holds the sweep and eight controls, took
  about 69 seconds in the focused debug run (`focus-4.log`). The 60-scene exploratory run is not checked in.
- An oracle chord that the ordinary check rejects is reported as inconclusive, not validated. A bogus chord of that kind
  would be reported as inconclusive rather than as a failure.
- A second-order witness gap for tangent circles is still theoretical. No binding case was found, and it is not
  implemented.
- M1R2-B2 and M1R2-B3 (rounded circle arithmetic and circle identity rebinding) remain owned by
  `m1-route-exact-arithmetic-identity-fix`.

Artifacts are in `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-reproducible-differential-fix/`.
They are not committed.

## 2026-11-14 — ArchViz Milestone 1 exact arithmetic identity addendum (`m1-route-exact-arithmetic-identity-fix`)

This dated addendum closes the arithmetic part of M1R2-B2 (rounded circle arithmetic) and M1R2-B3 (circle identity
rebinding). It does not rewrite the entries above. Scope is VAL-CORE-025 (exact band decisions) and VAL-CORE-026 (no
false approval from an unproven or rebound endpoint). Core only. The app, PBX, `Package.swift`, `HostedService/`,
publication V1, schema version, and threshold constants did not change. Scrutiny round 2 owns the final closure
decision. This entry supplies the evidence listed below.

### Correction

The entry headed `m1-route-exact-certification-fix` (line 4758) says, in its Change section, "That bound only identifies
the endpoint. The replacement is exact." That statement is not correct as written. A circle replacement is exact only
when all three of these hold:

1. The endpoint matches exactly one circle. Two or more matches decline reconstruction, in either order.
2. `center ± radius` has a zero compensated residual, so the sum is a stored double.
3. The chord's free-coordinate subtraction has a zero compensated residual, so the difference is a stored double.

Condition 3 also applies to polygon-only axis chords. A rounded subtraction is never taken as exact. The round-1 rule
that "exact chords carry zero enclosure" stands only under these three proofs. The earlier entry's text is left as it
was.

### Defect

Scrutiny round 2 supplied exact-rational counterexamples. Each one was rebuilt and checked against the integer oracle.

- Circle center plus radius: center 69 in, radius 10 in, face 115 in. The exact stored width is `nextDown(0.9144)`,
  which is red. The rounded `center + radius` gave 0.9144000000000001 and amber.
- Polygon-only subtraction: faces at 1 in and 37 in. The exact stored difference is `0.9144` minus 12 units of 2^-59 m,
  which is red. The rounded subtraction gave exactly 0.9144 and amber.
- Circle identity: two overlapping circles whose boundaries both match the chord endpoint. First-match
  reconstruction gave an amber result that depended on column order.

The red-phase run (`red-identity.log`) failed the 69-inch, polygon 1/37, inch-grid, overlap, circle-gate,
multi-match, fixed-coordinate, and polygon-subtraction gates before the production change.

### Change

Production, `RoomClearancePolynomialRoots.swift`:

- `RoomClearanceDoubleDouble.isExactSum(a, b)` is true when TwoSum has zero error.
- `RoomClearanceDoubleDouble.sumEnclosure(a, b)` returns the one or two adjacent doubles that bracket the exact sum.

Production, `RoomClearanceCrosscut.swift`:

- `resolvedAxisChord` is internal, as a test seam. A chord is exact only when the fixed coordinates are identical, both
  endpoints have eligible provenance, and the free subtraction passes `isExactSum`.
- `uniqueExactCircleAxisPoint` gathers every circle whose center shares the fixed coordinate and whose boundary matches
  the endpoint within `rootUncertainty`. It reconstructs only when exactly one circle matches and the residual is zero.
  Polygon provenance is checked first and is never overridden by a circle.
- Enclosure, for a chord that is not exact:
  - Exact provenance with identical fixed coordinates, and an inexact subtraction: the exact difference is enclosed by
    `sumEnclosure`, one unit in the last place. No 1e-12 bound is applied.
  - Otherwise: the computed length keeps its `rootUncertainty` bound, and the lower bound is raised to the separation
    of the endpoints along one coordinate. Each endpoint has an interval on that coordinate. A polygon or edge
    coordinate is a point. A circle endpoint's interval is the hull of the `center ± radius` extents of the circles it
    matches. Each separation is a rigorous lower bound on the exact length. The enclosure only narrows; the upper
    bound does not move down.
- `Candidate` carries `lowerLength` and `upperLength`. `minimum` takes the minimum of the lower bounds and the upper
  bounds over valid candidates.

Test side:

- `RoomClearanceExactOracle.swift` (new). Decides stored-double widths in integer units of 2^-59 m, with `difference`
  and `band`. It shares no arithmetic with the production code.
- `RoomClearanceExactIdentityTests.swift` (new, 13 tests): the 69-inch counterexample; the polygon 1/37 shortfall; the
  inch-grid starts 1, 2, 3, 5, 8, 13, and 21 inches at 36, 42, and 48 inches; the overlapping circles in both orders;
  the near-only red and far-only amber controls; the ambiguous circles that keep the polygon edge; the zero-residual
  gate; the multi-match gate in both orders; the polygon-only subtraction gate; the fixed-coordinate gate; the exact
  polygon endpoint gate; and a single exact circle one ulp from an exact polygon edge, which must not rebind it.
- `RoomClearanceCircleRouteTests.swift`: `bandEdge` now requires `centerUnits + radiusUnits == topUnits` and
  `edgeUnits - topUnits == widthUnits` in the oracle, not a rounded `edge - top == width`. The assertions are unchanged.
- `RoomClearanceCrosscutTests.swift`: `diagonalCorridor` selects its faces with the oracle difference, not a rounded
  `$0 - northFace == width`. The assertions are unchanged.

### Decision: stored doubles and sub-ulp

- Zero uncertainty requires that the chord's stored endpoints are exact and that the free subtraction has zero TwoSum
  error. A rounded subtraction is never proof.
- An exact-provenance axis chord whose subtraction is not exact has an exact stored-double width within one ulp of its
  rounded value. Its enclosure is the pair of adjacent doubles that bracket that width. A threshold inside that
  enclosure is reported as `uncertainWidth`. For example, the polygon 1/37 case encloses
  `[nextDown(0.9144), 0.9144]`, which contains the 36-inch threshold. The test accepts red or `uncertainWidth`. No
  tolerance is added to a width or a threshold, and the route never reports amber or green on an unproven width.
- The decision is recorded here. It does not change the M1R2 history above.

### Tests

- `RoomClearanceExactIdentityTests.swift`: 13 added, as listed above.
- `RoomClearanceCircleRouteTests.swift`: 0 added, 1 oracle predicate changed (`bandEdge`). The nearby-circle test
  `testNearbyCircleCannotRebindSubThresholdEdgeEndpoint` is green with its original assertions.
- `RoomClearanceCrosscutTests.swift`: 0 added, 1 fixture predicate changed (`diagonalCorridor`). Its 9 tests pass.
- The full Core suite is 913 tests, 0 failures.

### Red and mutation controls

Each control changed one rule in place on the production file. The file was backed up first, and after each run it was
restored and checked with `cmp` and SHA-256. Every restore matched the pre-mutation digest
`15a21fac508fd6d90d01c509a97c71c0f2d9e5d285876f566c2c48ca58c25c9d`. The focused filter is
`RoomClearanceExactIdentityTests|RoomClearanceCircleRouteTests|RoomClearanceCrosscutTests`. The unmutated run has 31
tests, and 32 after the single-circle gate was added.

After the mutation runs, two `///` doc comments in `RoomClearanceCrosscut.swift` were reworded. The code is unchanged.
A diff against the pre-mutation backup shows only comment lines differ. The final full suite below runs on the
reworded file, so the mutation digests above describe the code the controls tested, not the file's final bytes.

| Control | Change | Exit | Executed | Failures | Log |
| --- | --- | --- | --- | --- | --- |
| Unmutated baseline | none | 0 | 31 | 0 | `mutation-unmutated.log` |
| M1 unchecked center plus radius | Removes the zero-residual guard | 1 | 31 | 4 | `mutation-M1-unchecked-center-radius.log` |
| M2 omitted subtraction proof | `isExact` ignores `isExactSum` on the free coordinate | 1 | 31 | 55 | `mutation-M2-omit-subtraction-proof.log` |
| M3 first-match circle | Accepts the first of several matches | 1 | 31 | 8 | `mutation-M3-first-match-circle.log` |
| M4 circle first, first run | Reconstructs from a circle before polygon provenance | 0 | 31 | 0 | `mutation-M4-circle-first.log` |
| Unmutated after new gate | none | 0 | 32 | 0 | `mutation-unmutated-2.log` |
| M4 circle first, retest | Same as M4 | 1 | 32 | 1 | `mutation-M4-circle-first-retest.log` |
| M5 separation bound removed | Drops the endpoint-interval lower bound | 1 | 32 | 3 | `mutation-M5-no-separation-bound.log` |

M4 survived its first run. No existing test had a single exact circle one ulp from an exact polygon edge. The residual
and uniqueness guards hid the rebind. The new gate test catches it, and M4 is red on the retest. Its logs are the first
run and the retest. M1 includes the 69-inch case reproducing `0.9144000000000001` and amber. M2 includes the polygon
1/37 case reproducing amber. M3 includes the overlap case reproducing amber in both orders. M5 shows that the separation
bound is required for the nearby-circle, ambiguous-circle, and diagonal fixtures.

### Commands and results

Commands ran from the repository root on macOS (arm64). Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-exact-arithmetic-identity-fix/`.

| Command | Exit | Observation |
| --- | --- | --- |
| `swift test --filter 'RoomClearanceExactIdentityTests\|RoomClearanceCircleRouteTests'` | 0 | 22 tests, 0 failures (`green-identity-3.log`), before the single-circle gate was added |
| `swift test --filter RoomClearance` | 0 | 236 tests, 0 failures (`clearance-run-3.log`), before the single-circle gate was added |
| `swift test --filter RoomClearance` (final tree) | 0 | 237 tests, 0 failures, 133.5 s (`clearance-run-final.log`) |
| `swift test --filter RoomClearanceCrosscutTests` | 0 | 9 tests, 0 failures, with the oracle fixture (`crosscut-oracle-fixture.log`) |
| `swift test` (full Core suite, final tree) | 0 | 913 tests, 0 failures, 164.6 s (`full-swift-test.log`) and 168.5 s on the final rerun (`full-swift-test-final.log`) |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-final-2.log`, run after the final doc edit) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`verifier-tests-final-2.log`) |
| `git diff --check` | 0 | No whitespace errors in tracked files |
| `rg` for trailing whitespace in the new and edited Core files | 1 | No matches |

The 22-test and 236-test runs (14:22 and 14:24) came before the single-circle gate test was added at 14:27. The
237-test row is the clearance filter on the final tree. Both full-suite runs (14:29, and the final rerun) started after
that test was added, and each executed 913 tests with 0 failures.

### Evidence tier

macOS Core XCTest on the final tree, scratch mutation controls on production source with byte-for-byte restore,
the static scaffold, the Python verifier tests, and `git diff --check`. The exact-rational oracle is test-side and
integer-based. It does not reuse the engine's candidate families. The enclosure logic is the engine's, so the oracle
checks stored-double values, not the enclosure rules. No Xcode app build, Simulator, physical device, or live provider
run was performed. No app or PBX file changed, so the unsigned app build was not required.

### Limits

- The arithmetic gates cover the named counterexamples, the inch-grid starts listed above, and the circle and polygon
  fixtures in the new test files. No randomized exact-rational differential for slanted circle chords was added. The
  seeded differential from the entry above still runs in the full suite and passed.
- An endpoint's circle interval assumes that the stored endpoint lies within `rootUncertainty` of the circle that
  generated it. A candidate that breaks that assumption would lose its interval and fall back to the symmetric bound.
- A threshold within one ulp of an inexact subtraction fails closed, as described in the decision above.
- Scene 48 of the discarded probe is still unrecoverable and remains open, as recorded above.

## 2026-11-14 — M1 route constructive-approach infimum fix (partial)

Evidence tier: macOS Swift package XCTest on the working tree based on `827c4b2`, a pre-feature red control from
`git archive 827c4b2`, scratch-free in-place mutation controls with byte-for-byte restore, static scaffold, Python
verifier tests, and `git diff --check`. No app, PBX, dependency, HostedService, or professional-boundary file changed,
so no Xcode build was run.

What changed: `maximumOffsetRatio` (1e3) and `slopeFloor` (1e-12) are removed. A free boundary connector that ordinary
crossing rejects is offered to the closure-limit path with its own endpoints, and it is a limit only when a free chord
with endpoints sliding on the actual incident edges or circles crosses the leg strictly inside its extent. Each witness
offset is solved from the crossing relation and must stay within `witnessOffsetMeters` (1e-7). Witness sides and
stations are evaluated from the edge or circle formulas, not from rounded points.

Commands from the repository root:

| Command | Exit | Result |
| --- | --- | --- |
| `swift test --filter RoomClearanceConstructiveLimitTests` | 0 | 8 tests, 0 failures (`constructive-tests-final.log`) |
| `swift test --filter RoomClearance` (before the new test file existed) | 0 | 237 tests, 0 failures (`focused-analytic.log`) |
| `swift test` (full Core suite, final tree) | 0 | 921 tests, 0 failures, 172.0 s (`full-swift-test-final.log`) |
| Red control: the same new evaluate-based tests against `git archive 827c4b2` | 1 | 5 tests, 53 failures. Aligned short legs gave 1.2308664 and 1.2300593 green. Near-vertex short legs gave 0.9640439 amber for d from 0 to 1e-6, and the centered route gave 1.3311800 green at d = 1e-9. Shallow wedge gave 1.24 green at h = 1e-6 and 1e-4 (`red-head.log`) |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold.log`) |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 guides, 0 findings (`agent-guides.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`unittest.log`) |
| `git diff --check` | 0 | No whitespace errors |

New tests in `RoomClearanceConstructiveLimitTests.swift`: short aligned legs return 1.2 m amber with sorted owners
`column.left`, `column.right`; the near-vertex counterexample returns 0.83 m red at every offset in
{0, 1e-12, 5e-10, 1e-9, 1.5e-9, 2e-9, 1e-8, 1e-7, 1e-6, 2e-6} for both routes, with a 1e-5 tolerance; exact 0.83 at
d = 0; the valid crosscut of length 0.8300010105 at d = 1e-6 bounds the infimum from above; the centered wedge
returns 0.83 m (rectangle) and 0.91 m (round) red at h in {1e-4, 1e-3, 1e-2, 1e-6}; `approachLeg` accepts the
on-line apex-to-corner connector and rejects one-sided tangent chords, free-space endpoints, and leg-disjoint
projections.

Mutation controls (`mutation-results.json`; each mutation run on the filter `RoomClearanceConstructiveLimitTests|RoomClearanceClosureLimitTests|RoomClearanceRouteSeededDifferentialTests`, 31 tests in the baseline):

| Mutation | Exit | Executed / failures | Outcome |
| --- | --- | --- | --- |
| Baseline (unmutated) | 0 | 31 / 0 | Clean |
| Restore 1e3 offset-ratio cap | 1 | 31 / 31 | Killed |
| Omit rejected-connector seeds | 1 | 31 / 26 | Killed |
| Drop opposite-side witness requirement | 0 | 31 / 0 | Survived |
| Drop free-crosscut check on witness chords | 0 | 31 / 0 | Survived |
| Drop crossing check on witness chords | 0 | 31 / 0 | Survived |

The three survivors are not yet covered by a behavioral control. For linear witnesses, the crossing relation with
positive offsets already implies opposite sides and the crossing, so the explicit checks guard only circular
second-order and rounding cases. No scene in the suite exercises those cases. The free-check survivor means no test has
a witness chord blocked by a third obstruction. Those controls are still needed.

The slope-floor, global-separation, contact-bypass, and fixed-slid-chord controls were not reproduced. This tree has no
slope filter to restore. No executable scene with edge slope below 1e-12 has an independently derived expected value
yet, because a wedge at that slope needs a long hole edge that the scene validator accepts.

Limits, reported rather than hidden:

- Ultra-shallow wedges are still wrong. The wedge at h = 1e-8 returns 1.24 m green (rectangle) and 1.32 m green
  (round). At h = 1e-9 the rectangle returns 1.24 m green and the round column returns 2.6068 m green, where the
  independent infimums are 0.83 m and 0.91 m red. The cause is `touchesInterior` in `RoomClearanceCrosscut`. It
  intersects a chord that starts about 2e-16 off a nearly parallel edge, so the computed crossing parameter is about
  2e-16 divided by the edge slope. That is inside the epsilon window once the slope is below about 1e-7. Fixing it
  needs exact orthogonal predicates or a change to the ordinary free predicate, which this feature did not make. The
  probes are in `probe-analytic.log` and `probe-wedge2.log`.
- The near-vertex sweep reports 0.8300010 m at d = 1e-6 and 0.8300020 m at d = 2e-6, a drift of about 2e-6 m with
  the geometry. Both are red, with no upward jump to amber or green.
- The seeded differential was not extended with short overlaps, shallow edges, or near-alignment offsets. The
  existing 16-scene seed 20261114 differential still passes, with `agreed=15 oracleInconclusive=1 failed=0`.
- The exact-certification findings M1R3-B3 and M1R3-B4 (circle exactness provenance and non-axis hypot chords) are
  owned by other features and were not touched.
- `Scripts/verify_agent_guides.py` was not run, because no guide changed.

## 2026-11-14 — M1 route constructive-approach infimum fix (reconciliation)

Evidence tier: macOS Swift package XCTest (`swift test`) on the working tree at `9d58ba75` plus this feature's
uncommitted changes, in-place mutation controls restored byte for byte, the Python verifiers, and `git diff --check`.
This is local Core evidence. No app, PBX, dependency, HostedService, or professional-boundary file changed, so no
Xcode build or Simulator run was made.

This reconciliation supersedes the red-open, limit, and test-count statements in the partial entry above. That entry
is kept as written.

What changed:

- `maximumOffsetRatio` (1e3) and the nonzero-slope floor (1e-12) are removed. Witness offsets are solved from the
  crossing relation and must stay within `witnessOffsetMeters` (1e-7). Finite normalized offsets, positive target
  ratios, finite points, and a nonzero opposite-side approach are still required.
- A free boundary connector that ordinary crossing rejects is offered to the closure-limit path with its own endpoints.
  Endpoints are never snapped onto a leg or a boundary. Each potentially limiting leg needs positive projected overlap.
- A connector is a limit only when endpoints sliding along their actual incident edges or circles give free chords that
  converge to it, and those chords cross the leg strictly on opposite sides. Linear witnesses stay on their edge.
  Circular witnesses stay on their circle to floating-point rounding.
- Witness anchor sides and slopes come from exact expansions of the edge or circle, not from rounded points. The
  crossing station is tried first near the endpoint side change, then at the midpoint. Every crossing is still verified
  exactly.
- Constructive witness free checks use certified exact-sign orientation (`RoomClearanceExactPredicates`,
  `RoomClearanceConstructiveTopology`). A floating-point filter falls back to expansion arithmetic
  (`RoomClearanceExactArithmetic`). This uses Foundation only and no arbitrary-precision dependency. Rounded
  intersection quotients are no longer used for witness topology.
- An endpoint on an edge or vertex is allowed only on outward departure. Inward departure, interior entry or tangency,
  non-endpoint contact, positive-length open collinear overlap, and later crossings are invalid. Coordinates are not
  nudged, endpoint epsilon is unchanged, and the final free check remains.
- Unchanged: ordinary `crossedLeg` strictness, the route-contact preflight, and the rounded
  `RoomClearanceCrosscut.isFreeCrosscut` on the ordinary path.

Commands from the repository root. Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-constructive-approach-fix/`.

| Command | Exit | Result |
| --- | --- | --- |
| `swift test` (full Core suite, final tree) | 0 | 940 tests, 0 failures, 284.5 s (`full-final2.log`) |
| `swift test --filter RoomClearanceConstructive` | 0 | 26 tests, 0 failures, 15.1 s (`focused-final.log`) |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-final.log`) |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 tracked guides, 0 findings (`agent-guides-final.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`unittest-final.log`) |
| `git diff --check` | 0 | No whitespace errors (`diff-check-final.log`) |

New or changed focused tests:

- `RoomClearanceConstructiveLimitTests` (10): short aligned legs return 1.2 m amber with owners sorted as
  `column.left`, `column.right`. The near-vertex counterexample stays red at 0.83 m for both routes across offsets 0,
  1e-12, 5e-10, 1e-9, 1.5e-9, 2e-9, 1e-8, 1e-7, 1e-6, and 2e-6, and is exactly 0.83 m at offset 0. A valid crosscut at
  offset 1e-6 bounds the infimum from above. The centered route beside a shallow wedge returns 0.83 m (rectangle) and
  0.91 m (round) red for half-heights 1e-2, 1e-3, 1e-4, 1e-6, 1e-8, and 1e-9. The same wedge rotated to angles 0.3,
  π/6, π/4, and 1.0 keep the red infimums for half-heights 1e-2, 1e-6, 1e-8, and 1e-9. A long shallow edge with slope
  about 6.7e-14 returns red 0.83 m.
  `approachLeg` accepts on-line connectors with positive overlap and rejects one-sided connectors, free-space
  connectors, and connectors whose projection misses the leg.
- `RoomClearanceConstructiveTopologyTests` (13): outward and inward departure from a shallow edge and a wedge vertex;
  collinear departure from a vertex; a crossing immediately beyond a non-boundary endpoint is rejected; open-interior
  tangency is rejected; open-segment collinear overlap is rejected; opposite-endpoint-only contact is free; a later
  crossing of another edge is rejected; circle departure is free outward and rejected inward; tangent departure from a
  circle is free at second order; a tangent chord through a circle that touches its interior is rejected; exact
  orientation matches an integer oracle on near-degenerate triples; points along an edge stay exactly on its line.
- `RoomClearanceConstructiveKillingTests` (3): a third obstruction away from the witness endpoints blocks the limit; a
  one-sided small-base connector with rising witnesses is not a limit; a circular witness crossing beyond the leg end is
  not a limit. Each test asserts its analytic witness preconditions first, so the control is not vacuous.
- `RoomClearanceRouteFamilyDifferentialTests` (1): the scheduled families match their analytic widths and owners.

Seeded differential (seed 20261114). The new families are in `RoomClearanceRouteFamilyDifferentialTests`:

| Family | Scenes | Agreed | oracleInconclusive | Failed |
| --- | --- | --- | --- | --- |
| shortOverlap | 6 | 6 | 0 | 0 |
| logarithmicShallowEdge (includes 1e-8 and 1e-9) | 12 | 6 | 6 | 0 |
| tenOffsetNearAlignment | 10 | 4 | 6 | 0 |

The existing 16-scene `RoomClearanceRouteSeededDifferentialTests` gave `agreed=15 oracleInconclusive=1 failed=0
closureLimitWitnesses=6`.

"Agreed" means the engine matched the sparse oracle. "oracleInconclusive" means the oracle could not certify the scene,
because the feature or offset is below its 1e-9 m boundary-distance limit (1e-8 and 1e-9 features, and 5e-10 to 1e-7
offsets). Those scenes are not counted as agreements. Their expected values are the analytic widths and owners checked by
`testScheduledFamiliesMatchTheirAnalyticWidthsAndOwners`. No scene failed.

Runtime. The family differential ran in 89 s of wall time in the final run. The `seconds` field in its summary line adds
up per-scene times across parallel workers, so it is larger than wall time (534 s for the logarithmic family). The full
Core suite took 284.5 s in the final run. The pre-existing CI timeout is not changed here.

Mutation controls (`mutation-results.json`, campaign run 3, filter
`RoomClearanceConstructiveLimitTests|RoomClearanceConstructiveTopologyTests|RoomClearanceConstructiveKillingTests`,
26 tests in the baseline). Each control edits one rule in place, runs the filter, and restores the file. The restored
file matched its backup byte for byte.

| Mutation | Exit | Executed / failures | Outcome |
| --- | --- | --- | --- |
| Baseline (unmutated) | 0 | 26 / 0 | Clean |
| Restore the 1e3 offset-ratio cap | 1 | 26 / 121 | Killed |
| Omit rejected free connectors from the limit path | 1 | 26 / 32 | Killed |
| Drop the third-obstruction check from the witness free check | 1 | 26 / 1 | Killed by `testThirdObstructionAwayFromTheWitnessEndpointsBlocksTheLimit` |
| Drop the opposite-slope filter for small-base pairs | 1 | 26 / 1 | Killed by `testOneSidedSmallBaseConnectorWithRisingWitnessesIsNotALimit` |
| Restore the 1e-12 slope floor | 1 | 26 / 12 | Killed |
| Drop the second-order interior test for circular chords | 1 | 26 / 1 | Killed by `testTangentChordThroughACircleTouchingItsInteriorIsRejected` |
| Drop the in-leg station check for circular crossings | 1 | 26 / 1 | Killed by `testCircularWitnessCrossingBeyondTheLegEndIsNotALimit` |

Not applicable. These are recorded separately and are not counted as survivors. No fake mutation was made for them:

- Global separation bypass: `notApplicable(ruleAbsent)`. No standalone global-separation rule exists in the Core
  sources. Route separation is measured positively.
- Contact bypass: `notApplicable(ruleAbsent)`. `RoomClearanceRouteContact.touchingOwners` runs unconditionally at
  `RoomClearanceValidator.swift` line 76, and no bypass branch exists.
- Fixed-slid reporting: `notApplicable(supersededConstruction)`. Sliding witnesses replaced the fixed projections that
  produced fixed-slid chords. No such reporting path remains.

No executed mutation survived. The earlier campaign runs are superseded by run 3, because the rotated-frame test was
added after run 2. Two doc-comment rewraps and one line comment changed in `RoomClearanceClosureLimits.swift` after run 3.
Diffs against the mutation backups show only comment lines, and the full suite was rerun on the final tree. The
`originalSha256` values in the JSON predate those comment edits.

A finding during the rotated-frame control: at π/4 with half-height 1e-9, the wedge returned a 3.28 m green result. The
crossing station needed an offset of about 1.2e-7, which is beyond the 1e-7 neighborhood. Trying the station nearest the
endpoint side change first fixed this. The neighborhood was not widened.

Ultra-shallow wedges. The partial entry above reported 1.24 m green at half-heights 1e-8 and 1e-9. With this change,
both established routes return the independently derived 0.83 m rectangle and 0.91 m round red infimums for half-heights
1e-2 through 1e-9, in the axis frame and in the rotated frames above.

Limits, reported rather than hidden:

- The ordinary path is not moved to exact topology. `RoomClearanceCrosscut.isFreeCrosscut` still uses rounded
  intersection quotients, and `isLimit` uses it for hit candidates. Moving it is deferred, because the ordinary path is
  out of scope for this feature.
- The witness station band accepts a crossing within the length tolerance outside a leg's ends. This matches ordinary
  `crossedLeg` for the first and last legs. For an interior leg, the witness band is symmetric, while ordinary
  `crossedLeg` is strict at a waypoint start. The waypoint rule in `crossedLeg` still assigns such a chord to the
  incident leg. This is recorded as a non-blocking discovered issue.
- Circular witnesses build their chord with rounded `cos` and `sin`. They lie on the circle to floating-point rounding,
  not exactly.
- Circle-endpoint generalization (M1R3-B3) and non-axis hypot zero uncertainty (M1R3-B4) remain owned by the later
  feature `m1-route-general-enclosure-fix`.

## 2026-11-14 — M1 route general enclosure fix (`m1-route-general-enclosure-fix`, reconciliation)

Evidence tier: macOS Swift package XCTest (`swift test`) on the working tree at `cb1dc2c` plus this feature's changes.
The evidence includes single-rule mutation controls restored byte for byte, a red witness built from `git show HEAD`
sources, the Python verifiers, and `git diff --check`. This is local Core evidence. No app, PBX, dependency,
HostedService, or professional-boundary file changed, so no Xcode build or Simulator run was made.

This entry resolves the M1R3-B3 and M1R3-B4 findings from scrutiny round 3. The constructive-approach reconciliation
above left both to this feature, and that statement is kept as written.

What changed:

- A polygon endpoint keeps exact provenance only when every circle on the candidate axis that it meets has an exact
  `center ± radius` equal to the polygon coordinate, with zero compensated residual. A conflicting circle, in either
  shape order, leaves the candidate at its own coordinates. It marks the candidate inexact, withdraws exact-provenance
  subtraction, and sets `hasConflictingCircle`.
- For such a conflict, the coordinate interval is the hull of the exact polygon point, when there is one, and each
  matching circle's directed `center ± radius` extent. The lower bound therefore cannot exclude a shorter circle
  boundary.
- Exact-equal mixed chords and polygon-only chords keep their exact point enclosures. Their bands are unchanged.
- Only a proven exact axis chord has zero uncertainty. Every other candidate, including every angled chord, carries
  `rootUncertainty` (1e-12 m) or its connector's larger declared bound. The `touchesCircle` rule is removed. A rounded
  `hypot` is no longer an exact length proof.
- Test-only: `RoomClearanceSquaredLengthOracle` compares exact squared lengths on the 2^-59 m grid with
  `UInt64.multipliedFullWidth` and checked addition. Off-grid setup fails the test instead of being read as expected
  uncertainty. Production code adds no big-number arithmetic.

Legacy gates changed (four tests). Each old expectation asserted polygon-first exactness, which is the M1R3-B3
false-green pattern. Each new expectation keeps the polygon endpoint, marks the chord inexact, and requires an enclosure
that contains the exact stored width:

- `RoomClearanceExactIdentityTests.testAmbiguousCirclesNeverOverrideExactPolygonEdgeProvenance`: exact red with a
  point enclosure becomes `uncertainWidth`, with the enclosure containing 0.9143999999999998.
- `RoomClearanceExactIdentityTests.testExactPolygonEndpointIsNotOverriddenByAmbiguousCircles`: `isExact` becomes
  `!isExact`, `!hasExactProvenance`, and `hasConflictingCircle`.
- `RoomClearanceExactIdentityTests.testSingleExactCircleCannotRebindPolygonEdgeOneUlpAway`: `hasExactProvenance`
  becomes the conflict flags.
- `RoomClearanceCircleRouteTests.testNearbyCircleCannotRebindSubThresholdEdgeEndpoint`: exact red becomes
  `uncertainWidth`.

Tests added:

`RoomClearanceMixedBoundaryEnclosureTests` (7):

- `testFlushCircleFortyEightInchCounterexampleFailsClosedNotGreen`: the M1R3-B3 48-inch scene, in forward and reversed
  shape order, returns `uncertainWidth`. The enclosure has lower < 1.2192 ≤ upper and contains the exact stored width.
- `testFlushCircleFortyTwoInchCounterpartCannotBeAmberWarning`: the 42-inch counterpart fails closed. It is a guard,
  not a red control. See the limits below.
- `testDecimalThreeFourFiveDiagonalFailsClosedBelowFortyEightInches` and
  `testDecimalThreeFourFiveDiagonalFailsClosedBelowFortyTwoInches`: M1R3-B4 decimal 3-4-5 diagonals. The exact squared
  sign is −1, the result is `uncertainWidth`, and the enclosure straddles the threshold.
- `testCanonicalMeterRoundedUpAndDownDiagonalControlsFailClosed`: rounded-up and rounded-down canonical corners at 48
  inches, with exact squared signs +1 and −1. Both return `uncertainWidth`.
- `testAxisMixedBoundaryMatrixMatchesExactOracleInBothOrientations`: axis chords at 36, 42, and 48 inches, with offsets
  −2^-20, 0, and +2^-20, in both orientations. The five kinds are polygon-polygon, circle-circle, exact-equal mixed,
  conflicting inward, and conflicting outward. Evaluated cells band as the exact oracle. The six uncertain cells, which
  are the outward conflict at offset 0, enclose the exact width. Reversed shape order gives an identical crosscut.
- `testPolygonDiagonalMatrixMatchesSquaredOracleAtEveryThreshold`: polygon-polygon diagonals at 36, 42, and 48 inches.
  Offsets of ±1e-9 band by the exact squared comparison. Offset 0 is uncertain.

`RoomClearanceSquaredLengthOracleTests` (6): full-width squares, checked carry and overflow, exact squared unit
differences, off-grid rejection, round-up and round-down diagonal controls, and exact bands at each canonical threshold.

Red control on pre-feature sources. The production file and the two modified legacy test files were replaced with
`git show HEAD` copies. The new test files were unchanged. Each was restored byte for byte afterward.

| Command | Exit | Result |
| --- | --- | --- |
| `swift test --filter 'RoomClearanceMixedBoundaryEnclosureTests\|RoomClearanceSquaredLengthOracleTests'` on HEAD sources | 1 | 13 executed, 84 failures. Failing: 48-inch flush, 48- and 42-inch decimal 3-4-5, canonical round-up/down, axis matrix, polygon diagonal matrix. The six oracle tests and the 42-inch flush guard passed (`red-head-control.log`) |

On the same HEAD sources, the 48-inch flush probe returns green 1.2192, which reproduces M1R3-B3. The decimal 48-inch
diagonal returns green 1.2192, which reproduces M1R3-B4 (`probe-head-flush.log`). The axis matrix shows HEAD
enclosures whose lower bound lies above the exact width at 42 and 48 inches for the outward conflict. Two earlier
attempts are not used as witnesses. `red-focused.log` did not compile, and `red-focused-2.log` ran during partial
production edits.

Commands from the repository root. Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-general-enclosure-fix/`.

| Command | Exit | Result |
| --- | --- | --- |
| `swift test` (full Core suite, final tree) | 0 | 953 tests, 0 failures, 296.9 s (`full-swift-test-final.log`); the prior baseline was 940 |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-final.log`) |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 tracked guides, 0 findings (`agent-guides-final.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`unittest-final.log`) |
| `git diff --check` | 0 | No output for the tracked diff (`diff-check-final.log`). The new files were checked with `git show --check` on the feature commit |

Mutation controls (`mutation-summary.txt`, final tree). Each control edits one rule in place, runs the 30-test
baseline filter `RoomClearanceMixedBoundaryEnclosureTests|RoomClearanceExactIdentityTests|RoomClearanceCircleRouteTests`,
and restores the file. The restored file matched its backup byte for byte after each run.

| Mutation (one rule each) | Exit | Executed / failures | Killed by |
| --- | --- | --- | --- |
| Baseline (unmutated) | 0 | 30 / 0 | Clean |
| M1 polygon-first certification: conflict check removed | 1 | 30 / 62 | Six tests: the four rewritten legacy gates, the axis matrix, and the 48-inch flush |
| M2 only `isExact` flipped in the conflict return, provenance kept | 1 | 30 / 60 | The same six tests |
| M3 uncertainty without circle-aware intervals | 1 | 30 / 1 | The axis matrix only |
| M4 hull omits circle extents | 1 | 30 / 46 | The axis matrix and the 48-inch flush |
| M5 zero uncertainty restored for non-axis chords | 1 | 30 / 55 | Six tests: two tilted-root circle-route tests, the decimal 48- and 42-inch diagonals, the canonical controls, and the polygon diagonal matrix |
| M6 non-axis enclosures collapsed to a point | 1 | 30 / 55 | The same six tests as M5 |

All six mutations were applied, and each one failed the baseline filter. None survived. The campaign ran after the
last test edit.

Limits, reported rather than hidden:

- The 42-inch flush counterpart is a guard, not a red control. At `cb1dc2c`, its geometry already returns
  `uncertainWidth`, because the circle connector lands one ulp below the stored face coordinate (HEAD length
  1.0667999999999997 in `probe-head-flush.log`). A HEAD search over 1,351 inch-grid 42-inch flush geometries
  (`probe-head-flush-search.log`) found 210 amber/warning results. All 210 have exact widths at or above 1.0668, so none
  is a mislabel. The scrutiny report of a 42-inch mislabel at `827c4b2` is not reproduced at `cb1dc2c` with these
  geometries. The 42-inch wrong-label evidence is the decimal 3-4-5 diagonal, which returns amber/warning 1.0668 at HEAD
  against an exact amber/minimum width, and the outward-conflict matrix cells.
- Every angled chord is uncertain within 1e-12 m of a threshold. An exact angled width that close to a threshold now
  fails closed. The orchestrator ruled that sub-ulp enclosures touching a threshold may fail closed.
- The diagonal matrices cover polygon-polygon chords only. Circle-circle and circle-polygon matrices are on axis chords.
  No circle diagonal matrix was added.
- VAL-CORE-026: the uncertain results are checked as `notEvaluated` with no color. Obstruction-ID ordering was not newly
  tested here.
- No new whole-route station/angle brute-force differential was added, because this feature did not assign one. The
  seeded route differentials (`RoomClearanceRouteSeededDifferentialTests` and
  `RoomClearanceRouteFamilyDifferentialTests`) run unchanged in the full suite and passed.
- `RoomClearanceCrosscut.isFreeCrosscut` still uses rounded intersection quotients on the ordinary path, unchanged from
  the prior reconciliation.
- The full suite took 296.9 s in this run, against 284.5 s in the prior reconciliation. The CI timeout is unchanged.
- The mission architecture §5 sentence, "Exact polygon provenance takes priority during reconstruction," now needs
  clarification. A conflicting circle withdraws exactness. That file is outside the repository and is orchestrator-owned,
  so it is not edited here.

## 2026-11-15 — ArchViz Milestone 1 route zero-offset crossing fix (`m1-route-zero-offset-crossing-fix`)

Scrutiny round 4 finding M1R4-B1: a free boundary connector whose two stored endpoints lie strictly on one side of a
route leg's line was approached through a fixed-offset witness, `witnessOffsetMeters` 1e-7. No valid crosscut reaches
such a connector, so the witness lowered the reported route width. Each reproduced false value sits below the true
infimum, which lies just above its threshold, so the band was wrong. The false values were 0.91439998 m at 36 inches
(red), 1.06679998 m at 42 inches (minimumCompliant), and 1.21919998 m at 48 inches (warning).

Change (`RoomScanCore/Sources/RoomScanCore/RoomClearanceClosureLimits.swift`, 22 insertions, 5 deletions):

- `approachLeg` skips a leg when `isStrictlySameSide` is true for the connector's two stored endpoints. That check
  multiplies their exact line-side signs from `RoomClearanceExactPredicates.lineSideExpansion`, the predicate that
  orients the witnesses, and asks whether the product is strictly positive. No tolerance is used.
- An endpoint with exact sign zero, on the line, never counts as a side. Such a connector, and a strictly
  opposite-side connector, continues through the unchanged fixed-offset solver.
- Supporting-line enumeration, the solver, and ordinary crosscut and free-space behavior are unchanged.

New tests (`RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceZeroOffsetCrossingTests.swift`, 3 cases, all new):

- `testReproducedOffsetReturnsTheClosedFormInfimumAtEveryThresholdOnBothRoutes`: offset d = 3e-8 at 36, 42, and 48
  inches on the centered and short routes. Each result matches the closed-form infimum within 1e-12 m and lands in
  its own band: amber/minimumCompliant, amber/warning, green/optimal.
- `testPersistenceAndControlOffsetsReturnTheClosedFormInfimumOnBothRoutes`: d = 5e-8, 6e-8 (the false width persists
  inside the 1e-7 neighborhood) and 8e-8 (the previously correct control). Same assertions.
- `testSameSideApexConnectorIsNotApproachedOnEitherRouteLeg`: `approachLeg` returns nil for each threshold and route.

Closed form used by the tests: with `b = xr - 1.5`, `q = b d / (xr - s - d)`, and `L = sqrt((b + q)^2 + q^2)`, where
`s` is the leg's start station and `xr = 1.5 + (threshold - 2e-8)`.

Commands from the repository root. Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-zero-offset-crossing-fix/logs/`.

| Command | Exit | Result |
| --- | --- | --- |
| `swift test --filter 'RoomClearanceZeroOffsetCrossingTests\|RoomClearanceConstructive'` (guard in place) | 0 | 29 executed, 0 failures (`focused-guard-1.log`) |
| Guard mutation: the `where !isStrictlySameSide` clause removed from `approachLeg` | 1 | 29 executed, 38 failures, all in `RoomClearanceZeroOffsetCrossingTests.swift` (`mut-M1-guard-disabled.log`) |
| Restore of the guarded file | n/a | Byte-identical; sha256 `697126b6f14428c2ffef6bd9aca769ec093697ecb29ae462d7f287f6c6d6b83f` before and after |
| `swift test` (full Core suite, final tree) | 0 | 956 executed, 0 failures, 306.7 s. This is the 953 baseline plus the 3 new cases (`full-core-1.log`) |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-1.log`) |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 tracked guides, 0 findings (`agent-guides-1.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`python-unittest-1.log`) |
| `git diff --check` | 0 | No output for the tracked diff. The new test file has no whitespace errors under `git diff --no-index --check` |

The WIP that preceded this correction was reverted to `4b4a4d6` within its touched paths. Its untracked test file was
removed. Earlier readiness and backup copies of the WIP are kept outside the repository.

Limits, reported rather than hidden:

- The supporting-line sub-tolerance issue is a separate finding, tracked by `m1-route-supporting-line-subtolerance-fix`.
  Its WIP tests and generalized sweep experiments are not included, and this connector guard does not fix or hide it.
- M1R4-B2 (radial circle conflict) is outside this correction.
- The ordinary crosscut path still uses rounded intersection quotients in `RoomClearanceCrosscut.isFreeCrosscut`,
  unchanged.
- Only one mutation (the guard clause) was run. The on-line and opposite-side endpoint paths were not mutated.
- Evidence tier: macOS SwiftPM XCTest for RoomScanCore only. No app target, PBX, Simulator, device, or hosted evidence
  is claimed.

## 2026-11-15 — ArchViz Milestone 1 radial circle conflict fix (`m1-route-radial-circle-conflict-fix`)

Scrutiny round 4 finding M1R4-B2. `axisCircleMatches` considered only circles whose center shared the endpoint's
fixed coordinate. A circle that an endpoint met radially, but whose center sat off the candidate axis, was skipped. The
endpoint kept its exact polygon coordinate, so a column whose stored `center - radius` lay on the face line produced
false green. The reproduction is a 16.25 inch round column centered at (100, 88.125) inches, above a lower face whose
top is 32 inches and an upper face whose bottom is 80 inches. Its stored `cz - r - bottom` is -16 units of 2^-59 m,
about -2.8e-17 m. At station offsets 1e-9, 1.4e-9, and 1.8e-9 m, both signs, HEAD returned green/optimal with a point
enclosure. The exact width there is below 1.2192 m, so green was false.

Change (`RoomScanCore/Sources/RoomScanCore/RoomClearanceCrosscut.swift`, 36 insertions, 30 deletions):

- `axisCircleMatches` now matches every circle whose endpoint-to-center distance minus radius has magnitude at most
  `rootUncertainty`, regardless of the center's fixed coordinate. A circle outside that bound does not participate.
- `exactFree` is computed only for an exactly coaxial match, meaning the center's fixed coordinate equals the
  endpoint's exactly. An off-axis match has `exactFree` nil, so it always conflicts, even when its on-axis extremum
  equals the polygon coordinate.
- A conflicted endpoint keeps its original coordinates and loses exact-provenance privileges. Its enclosure is the
  conservative hull of the polygon point and every matching circle's directed extent. No rounded square-root
  coordinate is introduced, and matching does not depend on shape order or IDs.
- Stale on-axis-only doc comments were updated: `Result`, `coordinateInterval`, `AxisResolution`,
  `resolvedAxisChord`, `AxisCircleMatch`, `axisCircleMatches`, and `exactAxisChord`.

Test-only oracle (`RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceSquaredLengthOracle.swift`, 48 insertions) adds
`signOfUnitSquareSum` and `compareCircleChord`. The second returns the sign of
`(cz - sqrt(r² - offset²) - lowTop) - bound` with no square root, using 128-bit unit squares and nil for off-grid or
overflowing setup. Its three self-tests are in `RoomClearanceSquaredLengthOracleTests.swift`.

New tests (`RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceRadialCircleConflictTests.swift`, 5 cases, all new; each
runs in all 8 variants: transposed frame, reversed holes, renamed IDs, mirrored route):

- `testRoundFourStationSweepFailsClosedInEveryVariant`: offsets 0, ±5e-10, ±1e-9, ±1.4e-9, ±1.8e-9, ±2e-9, and ±5e-9.
  Every variant returns uncertainWidth with a non-point enclosure. The lower bound does not exceed `cz - r - lowTop`
  and lies below 1.2192. The upper bound reaches `min(L, F)`, decided exactly by the oracle.
- `testFormerlyGreenStationsAreProvenBelowOptimalAndFailClosed`: offsets ±1e-9, ±1.4e-9, and ±1.8e-9, where the oracle
  proves `L(offset) < 1.2192` exactly. Every variant fails closed.
- `testOffAxisExactEqualCircleConflictsAtItsPolygonEndpoint`: `resolvedAxisChord` reports `hasConflictingCircle`, not
  exact, no exact provenance, and original endpoints, for ±1e-9 and ±5e-9 in every variant. The verdict is either
  uncertainWidth or a green point at exactly 1.2192 m, never amber or red.
- `testCoaxialExactEqualCircleStillBandsGreenInEveryVariant`: the exact center-line chord is exact with no conflict,
  and every variant bands green with a point enclosure, as before.
- `testDistantCircleOutsideRootUncertaintyKeepsExactPolygonBand`: a circle 1e-6 m above the face does not participate,
  so the off-axis polygon chord stays a green point.

Red and mutation controls. The final test files were run against HEAD production sources, and each mutation was applied
to the fixed file and then restored from a byte-verified backup. The fixed file's sha256 is
`2faa636860a269b5bcaa21d607788cdeb13ff97560ac0098dc82bfb4d5452b8e` before and after the mutation runs.

| Control | Exit | Executed / failures | Result |
| --- | --- | --- | --- |
| Final tests on HEAD production (`red-final-head-production.log`) | 1 | 14 / 768 | The sweep, formerly-green, and off-axis control tests fail. The coaxial, distant, and 9 oracle tests pass. |
| Mutation (a): center-axis filter restored in `axisCircleMatches` (`mutation-a-axis-filter.log`) | 1 | 14 / 768 | The same three tests fail. The coaxial, distant, and oracle tests pass. |
| Mutation (b): `exactFree` computed for off-axis matches, so the coaxial condition is removed (`mutation-b-coaxial-exactfree.log`) | 1 | 14 / 192 | Only `testOffAxisExactEqualCircleConflictsAtItsPolygonEndpoint` fails. |

Mutation (b) is detected only at the resolution level. Its failures are `hasConflictingCircle`, `isExact`, and
`hasExactProvenance` for each of the 32 runs, logged twice each. The end-to-end verdict assertions still pass under it,
because the exact width is 1.2192 m and an independent exact witness accepts either permitted verdict. See Limits.

Earlier HEAD red run (`red-focused.log`, an older version of the off-axis test) also failed the sweep and formerly-green
tests. The guard had been red before the fix.

Commands from the repository root. Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-radial-circle-conflict-fix/`.

| Command | Exit | Result |
| --- | --- | --- |
| `swift test --scratch-path <readiness>/build --filter 'RoomClearanceRadialCircleConflictTests\|RoomClearanceSquaredLengthOracleTests'` (final tree) | 0 | 14 executed, 0 failures (`fix-focused-rerun2.log`) |
| `swift test` (full Core suite, final tree) | 0 | 964 executed, 0 failures, 309.4 s. This is the 956 baseline plus 8 new cases (`full-core-after-fix.log`) |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold.log`) |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 tracked guides, 0 findings (`agent-guides.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`unittest-scripts.log`) |
| `git diff --check` | 0 | No output (`diff-check.log`) |

Evidence tier: macOS SwiftPM XCTest for RoomScanCore only. The repository has no native app or PBX change, and this
feature claims no app target, Simulator, device, or hosted evidence.

Limits, reported rather than hidden:

- At +5e-9 m, HEAD returned green, and that green was exact. The arc clears the face there, so the exact width is
  1.2192 m. The fixed engine returns uncertainWidth. `expectedBehavior` requires uncertainWidth for formerly green
  round-4 cases, so this is spec-mandated. It conflicts with the architecture's rule that a provably exact threshold
  result must not be relabeled uncertain. Certifying the arc clearance exactly would resolve that, and it is a follow-up.
- The off-axis exact-equal control's end-to-end verdict is masked. For negative offsets the column's bottom point lies on
  the leg, so an exact crosscut at 1.2192 m exists. For positive offsets the logged witness lies within about 2e-9 m of
  that point. It comes from the limit path, and it is not an ordinary crossing. The exact width is 1.2192 m at every
  station, so green there is correct. The control therefore checks the conflict at
  the resolution level, and it accepts only uncertainWidth or an exact green point. The first version of the control
  expected uncertainWidth everywhere, and that expectation was wrong. It was corrected after exact analysis, and the
  deviation is recorded in the feature handoff.
- The positive-offset witness depends on the closure-limit path. That path belongs to the supporting-line sub-tolerance
  work, tracked by `m1-route-supporting-line-subtolerance-fix`, and this change does not touch it.
- Mutation (a) restores the on-axis filter in the matching guard. It is not a byte copy of HEAD, because HEAD's
  `exactFree` branch also differs. The HEAD red run covers the exact HEAD behavior.
- `RoomClearanceCrosscut.isFreeCrosscut` still uses rounded intersection quotients on the ordinary path, unchanged.
- The full suite took 309.4 s in this run, against 306.7 s in the prior reconciliation.

## 2026-11-15 — ArchViz Milestone 1 independent polygon certificate (`m1-route-independent-polygon-certificate-fix`, reconciliation)

Correction of the historical +5e-9 claim. The radial entry above says that at +5e-9 m HEAD's green was exact, with width
1.2192 m, and its limits say the exact width is 1.2192 m at every station. Both statements are wrong for the round-four
column. That column is centered at (100, 88.125) inches with radius 8.125 inches, and its stored `cz - r` lies 16 units of
2^-59 m below the 80 inch face line. A tilted chord from the lower face top to the column's lower arc is shorter than
1.2192 m by 3.302103e-18 m. The arc endpoint lies 2.02e-9 m from the column's bottom, and the lower endpoint is solved to
cross the leg at its origin. The witness was checked in 38-digit decimal arithmetic on the stored doubles, and the test
is `testTiltedArcWitnessIsValidAndShorterThanTheFaceAtPlusFiveNanometers`. HEAD's +5e-9 green therefore reported a point
at 1.2192 m where the infimum lies 3.3e-18 m lower. The fixed engine returns uncertainWidth at +5e-9 m in all sixteen
variants, with an enclosure that contains the witness. That verdict is correct. The earlier follow-up to certify the arc
clearance exactly is withdrawn. This change adds no arc-family bound and no leg-constrained lower-bound theory.

The 1.2192 m statement still holds for the exact-equal off-axis control. In that scene the column's bottom is exactly
80 inches and its radius is 0.125 m. Every crossing chord joins a point at or below 32 inches to a point at or above 80
inches, so the exact width is 1.2192 m at every station there.

Change (`RoomScanCore/Sources/RoomScanCore/RoomClearanceExactPredicates.swift`, 14 insertions;
`RoomScanCore/Sources/RoomScanCore/RoomClearanceCrosscut.swift`, 44 changed lines):

- `RoomClearanceExactPredicates.squaredDistanceSign(_:center:radius:)` returns the exact sign of `|p - c|² - r²`, using
  fixed-size `RoomClearanceExactArithmetic` expansions. Rounded Double and double-double signs are not clearance proofs,
  and no production big-number dependency is added.
- `hasIndependentPolygonCertificate` recovers a conflicted polygon-polygon axis chord only when both endpoints have exact
  polygon provenance, their fixed coordinates are equal, and the free subtraction is exact by compensated arithmetic.
  Every circle that an endpoint meets radially must either reconstruct that endpoint exactly, or clear it by a strictly
  positive exact squared distance. A strictly inside, boundary, or unproven match withdraws the certificate.
- `enclosure(of:resolution:length:shapes:)` gives a point when the raw resolution is exact or the certificate applies.
  `AxisResolution` is unchanged. Conflicts stay, `isExact` stays false, and endpoints stay where they were.
- `minimum` applies that enclosure to three candidate paths: ordinary crossings, ordinary-rejected connectors that pass
  `isFreeCrosscut` and `approachLeg` (the connector-derived limit path), and supporting-line closure-limit hit pairs.
  Endpoints, `isFreeCrosscut`, candidate ordering, and the lower bound over every uncertain candidate are unchanged.
- Circle matching is not narrowed. Strictly clear circles stay in `axisCircleMatches`, and no exact-green-witness
  shortcut is added.

Tests (all in `RoomScanCore/Tests/RoomScanCoreTests/`):

- `RoomClearanceRadialCircleConflictTests.swift` (9 cases, changed). The round-four sweep now expects uncertainWidth at
  +5e-9 m in all sixteen variants, with an enclosure that contains the tilted witness. Also covered:
  `testTiltedArcWitnessIsValidAndShorterThanTheFaceAtPlusFiveNanometers`, which checks the witness in decimal arithmetic;
  `testCompareCircleChordSignsFollowTheLegMinimum`, which pins the raw signs +1 at +5e-9 and -1 at -5e-9 without treating
  them as a global proof; `testCertifiedChordDoesNotHideUncertainShorterCandidate`, the -5e-9 global-selection control;
  and `testOffAxisExactEqualCircleIsExactGreenAtEveryOffset`, the exact-equal recovery control at ±1e-9 and ±5e-9.
- `RoomClearanceCertificateRecoveryTests.swift` (new, 2 cases):
  `testConnectorDerivedLimitRecoversTheExactFaceChordThroughTheCertificate` and
  `testSupportingLineHitPairRecoversTheExactFaceChordThroughTheCertificate`. Each runs the public route through its own
  candidate path, at offsets ±1e-9 and ±5e-9 in four variants (chord direction by hole order), and asserts exact
  1.2192 m green with a point enclosure.
- `RoomClearanceSquaredDistanceSignTests.swift` (new, 7 cases): positive, zero, and negative exact signs, including
  points where a rounded distance sees a boundary point.
- `RoomClearanceHighPrecisionWitness.swift` (new test helper): decimal construction of the tilted witness on the stored
  doubles. It uses Foundation `Decimal` in test code only.

Test scene change. The exact-equal off-axis control now ends its faces at the station. In the first run the faces
spanned x 80 to 120 inches, and a polygon-only vertical chord at x = 120 inches supplied an exact 1.2192 m without the
certificate. The control then stayed green when the certificate was disabled, so it did not prove recovery. Its
expectations are unchanged. Only the scene that it builds changed.

Red and mutation controls. The mutations were applied one at a time to `RoomClearanceCrosscut.swift` by
`<readiness>/mutate.py`. The file was restored from a byte-verified backup each time, and the driver reported
`restored_byte_identical=True`. Each run executed the unmutated count of 18 tests.

| Control | Exit | Executed / assertion failures | Result |
| --- | --- | --- | --- |
| Unmutated focused suites (`focused-run9.log`) | 0 | 18 / 0 | Passes |
| disable-certificate (`mutation-disable-certificate.log`) | 1 | 18 / 352 | The two connector and hit-pair recovery tests and `testOffAxisExactEqualCircleIsExactGreenAtEveryOffset` fail, as required. +5e-9 stays uncertain and raw conflicts remain. |
| always-true-clearance (`mutation-always-true-clearance.log`) | 1 | 18 / 1400 | `testFormerlyGreenStationsAreProvenBelowOptimalAndFailClosed` and `testRoundFourStationSweepFailsClosedInEveryVariant` fail, so below-optimal stations are falsely approved. |
| discard-uncertain-candidates (`mutation-discard-uncertain-candidates.log`) | 1 | 18 / 1888 | `testCertifiedChordDoesNotHideUncertainShorterCandidate`, `testFormerlyGreenStationsAreProvenBelowOptimalAndFailClosed`, `testRoundFourPlusFiveNanometerStationFailsClosedAroundTheTiltedWitness`, and `testRoundFourStationSweepFailsClosedInEveryVariant` fail. |

Commands from the repository root. Logs are in
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m1-route-independent-polygon-certificate-fix/`.

| Command | Exit | Result |
| --- | --- | --- |
| `swift test --scratch-path <readiness>/build --filter 'RoomClearanceCertificateRecoveryTests\|RoomClearanceRadialCircleConflictTests\|RoomClearanceSquaredDistanceSignTests'` | 0 | 18 executed, 0 failures (`focused-run9.log`) |
| `python3 -B <readiness>/mutate.py` | 0 | Three mutations, each 18 executed and exit 1, all restored byte-identical (`mutation-driver-final.log`) |
| `swift test` (full Core suite, final tree) | 0 | 977 executed, 0 failures, 316.7 s. This is the 964 count of the prior reconciliation plus 13 new cases (`full-run2.log`) |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (`scaffold-final.log`) |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 tracked guides, 0 findings (`agent-guides-final.log`) |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 120 tests, OK (`python-unittest-final.log`) |
| `git diff --check` | 0 | No output (`diff-check-final.log`) |

Evidence tier: macOS SwiftPM XCTest for RoomScanCore only. The change has no app target, PBX, Simulator, device, or
hosted evidence.

Limits, reported rather than hidden:

- Historical entries are not rewritten. The correction above supersedes their +5e-9 exact-green claim and their
  "1.2192 m at every station" limit for the round-four column.
- The `supportingHits` merge can keep a near-duplicate hit one ulp away from a stored corner. For a leg that starts at
  40 inches, the hit is 2.0319999999999996 instead of 2.032, and the case becomes uncertain. The connector-derived test
  uses a 60 inch leg start to avoid it. This is a non-blocking follow-up, and this change does not touch it.
- `RoomClearanceCrosscut.isFreeCrosscut` still uses rounded intersection quotients on the ordinary path, unchanged.

## 2026-11-15 — ArchViz Milestone 1 supporting-line sub-tolerance fix (`m1-route-supporting-line-subtolerance-fix`, partial)

Scope. This repairs the supporting-line hit-pair false result at sub-tolerance heights on the round-four scene. The
d = 9e-10 reproduction is fixed on both routes, in its centered and rotated forms. The d = 5e-10 reproduction, the
opposite-side 48 inch residual, and the 40 inch case are not fixed. They are listed under Residuals.

Cause at HEAD (99ca1fd). `supportingHits` took tolerance-extended `lineHits` on polygon edges, and its collinear-edge
check used the 1e-9 tolerance. At d = 9e-10, the block corner (xr, 2.63 + d) projected to (xr, 2.63), which is not a
boundary point. The triangle edge crossed the route line at x = 1.5 − d. Those two points formed a horizontal candidate
of length W + d, which is 4.4e-10 above the closed-form infimum. At d = 5e-10 the triangle crossing sat at x = 1.5 + d,
and the pair formed W − d, which bands red where the closed form bands amber.

Change.

- `RoomScanCore/Sources/RoomScanCore/RoomClearanceClosureLimits.swift`. `supportingHits` passes only circles to
  `lineHits`. Each polygon edge goes through `edgeSupportingPoints`, which classifies both stored endpoints by exact sign
  through `supportingSide`. A point within `RoomClearanceCrosscut.rootUncertainty` (1e-12 m) of the leg line counts as on
  it. Same-side edges contribute nothing. An on-line endpoint contributes its stored coordinates. Only strictly opposite
  endpoints contribute a computed crossing, from `RoomClearanceCrosscut.intersection`. `isOnSupportingLine` is removed.
  The header documentation describes the new classification. The connector path, the constructive solver, ordinary
  crosscut topology, and rotated shallow limits are unchanged.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceCrosscut.swift`. `intersection` changes from `private` to internal
  (one line). Its logic is unchanged.

Rejected experiments (not kept).

- An exact one-sided prefilter in `lineHits`. At a 2e-8 margin it produced 15 failures. At a 5e-10 margin it produced 12,
  including a false green on the short route at d = 5e-10 (1.134 against 0.914) and +4.5e-10 overestimates at 42 and 48
  inches. The file was reverted byte-identical.
- A tolerance-band collinear gate (1e-9) in `edgeSupportingPoints`. It regressed
  `testRotatedShallowWedgeKeepsRedInfimumsInNonAxisFrames` (angle 1.0, h = 1e-9: green 3.32 against red 0.83), because a
  wedge apex about 1e-16 off the rotated line received an exact nonzero sign. It also re-admitted the 9e-10 defect. The
  rounding-scale gate replaces it.

Tests. `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceSupportingLineSubtoleranceTests.swift` (new, 5 cases):

- `testSubToleranceHeightReturnsTheClosedFormInfimumOnBothRoutes`: d = 9e-10, centered and short routes, 36, 42, and 48
  inches, accuracy 1e-12, public band.
- `testRotatedSubToleranceSceneKeepsTheClosedFormInfimum`: the same scene rotated by 0.3 and −0.7 rad about the apex.
- `testOnLineEndpointsKeepTheirSegmentAsTheLimit`: on-line control. The width W lies below its threshold.
- `testRotatedOnLineEndpointsKeepTheirSegmentAsTheLimit`: rotated on-line control about a pivot 0.2 m above the line.
- `testOppositeSideConnectorAboveToleranceCrossesTheCenteredLegAtItsOrdinaryLength`: d = 5e-9 opposite-side connector at
  36 and 42 inches, with length hypot(W, 2d). The 48 inch case is excluded, because its crossing lies past the leg end.

Red baseline. The committed test file on HEAD 99ca1fd (`red-fix6-head.log`): 5 executed, 9 failures. All nine are the
d = 9e-10 centered and rotated cases at 36, 42, and 48 inches. For example, the 36 inch centered public value is
0.9144000004000001, against a closed-form 0.9144000008394532. The on-line, short-route, and opposite 5e-9 cases pass at
HEAD.

Focused run. `fix9-focused.log`: 17 executed across the subtolerance, constructive-limit, and certificate-recovery
classes, 0 failures.

Mutations (final tree, filter `Subtolerance|CertificateRecovery|ConstructiveLimit`, 17 executed each, every mutation
restored byte-identical, `mutation-summary.txt`):

| Mutation | Executed | Failures | Result |
| --- | --- | --- | --- |
| baseline | 17 | 0 | pass |
| HEAD `RoomClearanceClosureLimits.swift` restored (defective hit-pair classification) | 17 | 9 | killed by the 9e-10 centered and rotated cases |
| raw float endpoint sign in `supportingSide` (no rounding band, no exact predicate) | 17 | 3 | killed by the rotated wedge, so the constructive-limit class is required |
| connector-only disabled (`approachLeg` returns nil) | 17 | 82 | killed |
| supporting-line-only disabled (`candidates` returns no supporting pairs) | 17 | 19 | killed (16 in the 80 inch supporting recovery test, 3 in the wedge) |

Full gates on the final tree. One comment-only edit came after the mutation runs. A diff against the tested backup proved
that only comments changed, and the full suite reran on the final tree.

- `swift test` (full RoomScanCore): `final3-full-core.log`, 982 executed, 0 failures, exit 0, 316.9 s. This is the 977
  of the prior reconciliation plus 5 new cases.
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, `static structure passed` (`scaffold-final2.log`).
- `python3 -B Scripts/verify_agent_guides.py`: exit 0, 9 tracked guides, 0 findings (`agent-guides-final2.log`).
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, 120 tests OK (`python-unittest-final2.log`).
- `git diff --check`: exit 0 (`diff-check-final2.log`).

Residuals (disclosed, not fixed).

1. d = 5e-10 on the same side. The public result comes from the connector path, not the supporting list. On the final
   tree (`residual-probe-final.txt`), the 36 inch public minimum equals W exactly (0.9143999995). The closed form is
   0.9144000002, which bands amber, while W bands red. The 42 and 48 inch minimums sit about 7e-10 and 6.6e-10 below W.
   The cause is `anchoredConnectors`, which admits connector endpoints through the tolerance-based `lineHits`, together
   with the tolerance in `isFreeCrosscut`'s touches-interior test. An exact `lineHits` prefilter was rejected above. The
   test file does not assert d = 5e-10.
2. Opposite-side connector at 48 inches, d = 5e-9. The public minimum is 1.5503864858601446e-10 below W. The crossing lies
   at x = 2.1096, past the centered leg's end at 2.1. This is not diagnosed, and the test excludes the 48 inch case.
3. The 40 inch case. This is a dated correction to the 2026-11-15 reconciliation above, which attributed the one-ulp
   value 2.0319999999999996 to `supportingHits` deduplication. Probe evidence does not support that attribution. At HEAD,
   the candidate list already contains the stored chord (2.54, 0.8128) → (2.54, 2.032). `probe6-report.txt` is
   byte-identical to `probe6-report-head.txt`, so this fix neither changes nor fixes the case. The 2.0319999999999996
   value appears as an endpoint of the enclosure minimum. In the off-axis rows the candidate is `isExact=false
   conflict=true`, which is the circle-conflict enclosure. The minimum's lower bound is 1.2191999999999996, one ulp below
   the exact 1.2192. The exact-equal off=0 row also reports that lower bound. Across the 40 probe cases, 22 return green
   optimal at 1.2192, and 18 return no measurement. A fix belongs in the enclosure path, which this feature excludes. No
   test is written for this case.
4. Connector path isolation test not written. The feature asks for a bounded connector scene that asserts connector
   membership, `crossedLeg` rejection, free-space and `approachLeg` admission, and supporting-family absence. Only
   mutation evidence exists for the connector and supporting paths (rows 4 and 5 of the table above).

Evidence tier: macOS SwiftPM XCTest, RoomScanCore only. No app, PBX, Simulator, device, or hosted evidence. The change adds
no dependency and touches no HostedService or professional-boundary code.

## 2026-11-15 — ArchViz Milestone 1 connector exact topology fix (`m1-route-connector-exact-topology-fix`)

Scope. This closes the d = 5e-10 supporting-line residual and the 48 inch opposite-side residual that the supporting-line
entry above left open. It also writes the strict connector isolation test that residual 4 asked for. The 40 inch
enclosure case (residual 3) is not changed here. It belongs to `m1-route-exact-equal-global-lower-bound-fix`.

Causes, confirmed by the mutation rows below.

- Tolerance-extended anchored hits. `anchoredConnectors` took `lineHits`, which admits polygon edges that pass within
  1e-9 of an anchor's crosscut line.
- Tolerance free-space admission. `touchesInterior` admitted an edge whose intersection lay within 1e-9 of its extent,
  so a chord passing beside an edge endpoint was rejected. This produces the centered d = 5e-10 phantom limits at 42
  and 48 inches.
- Opposite-side clamping. A strictly opposite connector whose crossing lay past the leg end was clamped into the leg.
  At 48 inches and d = 5e-9 that returned 1.2191999993449611 (red) instead of the leg-end-limited 1.219199999655039
  (warning).

Change.

- `RoomScanCore/Sources/RoomScanCore/RoomClearanceCrosscut.swift`.
  - `exactAnchoredLineHits` replaces `lineHits` at both `anchoredConnectors` call sites. Each polygon edge is classified
    by `exactLineSide`, which applies the existing 1e-12 rounding-only band and then the exact expansion sign. A
    strictly same-side edge contributes nothing. An on-line endpoint contributes its stored coordinates bit for bit. Only
    a strictly opposite edge contributes a computed crossing.
  - `circleLineHits` is extracted from `lineHits` and shared. Global `lineHits`, `supportingHits`, and flat families are
    unchanged.
  - `touchesInterior` admits edges through `exactCrossingParameter`, which uses exact orientation signs. Open-chord
    parameter handling, `overlapsCollinearly`, circle rules, and the constructive solver are unchanged.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceClosureLimits.swift`.
  - `supportingSide` delegates to `RoomClearanceCrosscut.exactLineSide`. The former `isWithinRoundingOfLine` is removed.
  - `approachLeg` passes `isConnector: true`. For strictly opposite stored endpoints, `connectorStation` aims the approach
    at the connector's own crossing when that crossing lies inside the leg. A crossing past a leg end is accepted only
    when the chord passes that leg end within `rootUncertainty` (1e-12 m). That is a geometric check, and the sides are
    still exact. Any other out-of-leg crossing is rejected, never clamped. `stationSolutions` solves the offsets for that
    station.
  - Supporting-line pairs and on-line endpoints keep the midpoint and fractional approach. `fractionSolutions` is the
    original relation, extracted unchanged.
  - `isStrictlySameSide` is unchanged.

Rejected in this round. A rounding-band witness start in `witnesses(at:)` (1e-12 instead of the 1e-9 tolerance) was
tried and removed, because no test required it. The final tree keeps the HEAD tolerance there. An earlier M1 run on the
tree that still had that change showed only 3 failures, because the change masked the phantom. Every mutation was then
rerun on the final tree, and only those numbers are reported here.

Tests.

- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceSupportingLineSubtoleranceTests.swift` (modified, 6 cases).
  - `testSubToleranceHeightReturnsTheClosedFormInfimumOnBothRoutes`: d = 5e-10 and 9e-10, centered route at 36, 42, and
    48 inches, short route at 9e-10. Expected values are `t = W d / (reach - d)` and `L = hypot(W + t, t)`, with accuracy
    1e-12 and the public band.
  - `testShortRouteFiveNanometerInfimumIsItsClosedFormValueAndFailsClosed`: short route at d = 5e-10. Its independently
    computed literals are 0.9144000000000547, 1.0668000000000468, and 1.219200000000041. The enclosure must contain the
    threshold, and the public result must be `uncertainWidth` with no band. See Limits, item 1.
  - `testRotatedSubToleranceSceneKeepsTheClosedFormInfimum`: centered route, d = 5e-10 and 9e-10, rotated 0.3 and −0.7
    rad about the apex.
  - `testOnLineEndpointsKeepTheirSegmentAsTheLimit` and `testRotatedOnLineEndpointsKeepTheirSegmentAsTheLimit`: genuine
    on-line controls, plain and rotated.
  - `testOppositeSideConnectorAboveToleranceKeepsItsWidthAtEveryThreshold`: d = 5e-9 at 36, 42, and 48 inches, identity
    and rotations 0.3 and −0.7. The expected value is `hypot(W, 2d)` at 36 and 42 inches. At 48 inches it is the
    leg-end-limited root, 1.219199999655039, in the warning band.
- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceConnectorIsolationTests.swift` (new, 7 cases).
  - `testFiveNanometerConnectorIsStrictlyIsolatedAndSuppliesTheCenteredWidth`: at 36, 42, and 48 inches, the connector is
    a member, ordinary crossing rejects it (`crossedLeg` nil), it is a free crosscut, `approachLeg` returns 0, and the
    supporting-line candidate list is empty. The public width is the closed form, with its band.
  - `testLegDisjointOppositeSideConnectorIsRejectedNotClampedIntoTheLeg`: at 36 and 42 inches `crossedLeg` is 0. At 48
    inches `crossedLeg` and `approachLeg` are both nil.
  - `testAnchoredLineThroughTheApexPassingBelowTheBlockCornerHasNoBlockHit`.
  - `testAnchoredLineFromTheBlockCornerThroughTheLegStartHitsTheApexEdge`.
  - `testAnchoredLineHitsKeepStoredCoordinatesOfOnLineEndpointsExactly`.
  - `testChordPassingFiveNanometersBeyondAnEdgeEndpointIsFree`.
  - `testChordCrossingAnEdgeInsideItsExtentIsNotFree`.

Red baseline on HEAD sources. The sources came from `git archive eca9ca8046f392aed7814b6421a5623dc1a017a7`, with the
new test files copied in. `red-head-both-files.log`: the isolation file does not compile, because the
`exactAnchoredLineHits` symbol does not exist at HEAD (131 compiler errors). `red-head-subtolerance.log`: 6 executed, 39
failures. The failures are the rotated matrix (16), the short route (12), the centered and short matrix at
`testSubToleranceHeight...` (8), and the opposite-side case (3). The on-line controls pass at HEAD, as expected.

Mutation controls (final tree, `mutation-summary.txt`). Each row is a run of `swift test --filter RoomClearance`, and
each mutation was restored byte-identical and checked by md5. `mutation-apply.py` defines each replacement as an
exact-one-match edit. The unmutated run executed 314 tests, with 0 failures.

| Mutation | Executed | Failures | Killed by |
| --- | --- | --- | --- |
| baseline (final tree) | 314 | 0 | none |
| M1: tolerance-extended anchored hits at both call sites | 314 | 47 | rotated sub-tolerance 16, short route 12, centered sub-tolerance 8, isolation 8, opposite-side 3 |
| M2: tolerance alongEdge free-space admission (HEAD test) | 314 | 26 | short route 12, rotated 4, centered 2 (42 and 48 inches at d = 5e-10), isolation 4, free-chord 1, constructive near-vertex 3 |
| M3: opposite crossing clamped into the leg | 314 | 4 | opposite-side 48 inches 3, leg-disjoint isolation 1 |
| M4: raw float side signs, no band and no exact sign | 314 | 9 | rotated shallow wedge 9 |
| M5: `isStrictlySameSide` removed from `approachLeg` | 314 | 117 | M1R4-B1 same-side apex 6, plus the rotated, centered, and short sub-tolerance tests, zero-offset tests, isolation 8, opposite-side 3 |
| M6: connector-derived limits disabled | 314 | 159 | connector certificate recovery 16, isolation 10. The supporting-line hit-pair control still passes. |
| M7: supporting-line candidates disabled | 314 | 25 | supporting-line hit-pair certificate recovery 16, rotated shallow wedge 9. The isolation test and connector recovery still pass. |
| M1 and M2 together | 314 | 50 | the union of M1 and M2 |

The M1 row shows that the tolerance anchored hits feed the d = 5e-10 phantom, and M2 is the free-space half of the same
phantom. M6 and M7 split the same way, as the spec requires.

Final-tree gates.

- `swift test --filter RoomClearance`, unmutated: 314 executed, 0 failures (`mut-baseline.log`).
- `swift test` (full RoomScanCore): 990 executed, 0 failures, exit 0, 329.5 s (`final-full-core.log`). The count
  reconciles with the 982 recorded at eca9ca8: 7 new isolation cases and 1 new short-route case.
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, `static structure passed` (`scaffold-final.log`).
- `python3 -B Scripts/verify_agent_guides.py`: exit 0, 9 tracked guides, 0 findings (`agent-guides-final.log`).
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, 120 tests OK (`python-unittest-final.log`).
- `git diff --check`: see `diff-check-final.log`, run on the staged change.

Limits.

1. The short route at d = 5e-10 has no band. Its closed-form infimum is 5.47e-14 m above the threshold at 36 inches.
   That lies inside the 1e-12 rounding bound of the tilted chord, so the engine cannot certify a side and returns
   `uncertainWidth`. The test asserts the closed-form value and the enclosure, not a band. Certifying that case would
   need an exact certificate, which is outside this feature.
2. The 48 inch leg-end rule uses a 1e-12 m miss check (`rootUncertainty`). It decides whether a connector through a leg
   end is admitted at that end station. Side decisions remain exact. An earlier probe found that a stored 48 inch connector
   crosses about 6.6e-9 m past the leg end, and this rule admits it. That probe is not re-recorded in this entry.
3. Residuals 1, 2, and 4 of the supporting-line entry above are closed by this entry, with the short-route limit in item
   1. Residual 3 (40 inch) is unchanged and remains owned by `m1-route-exact-equal-global-lower-bound-fix`. This is a
   dated reconciliation. The earlier section is not rewritten.
4. Evidence tier: macOS SwiftPM XCTest, RoomScanCore only. No app, PBX, Simulator, device, or hosted evidence. The change
   adds no dependency and touches no HostedService or professional-boundary code.

## 2026-11-15 — ArchViz Milestone 1 short-route exactness fix (`m1-route-short-route-station-exactness-fix`)

Scope. This closes Limit 1 of the connector topology entry above for the d = 5e-10 short route. It also replaces the
perpendicular-miss exception in `connectorStation` with exact closed-leg membership. The 40 inch residual is unchanged. It
belongs to `m1-route-exact-equal-global-lower-bound-fix`. The round-four `+5e-9` case stays `uncertainWidth`, with its
tilted-witness regression, as the orchestrator disposition in `library/round-four-exact-station.md` requires.

Causes.

- Rounding margin on a provably above-threshold chord. The d = 5e-10 short-route infimum is a stored connector whose
  exact length exceeds 0.9144, 1.0668, and 1.2192 m by about 5e-14 m. Every candidate carried a 1e-12 m rounding bound,
  so each band returned `uncertainWidth`.
- Perpendicular miss used as a station proof. `connectorStation` admitted a strictly opposite connector whose crossing
  lay outside the leg when its chord passed within `rootUncertainty` of a leg end. For the representable leg
  `[(0,0),(1,0)]` and `P = (0.5, 5e-13)`, `Q = (2, -5e-13)`, the crossing is at 1.25 and the leg-end miss is about
  1.67e-13 m, so `approachLeg` returned a station at the leg end.

Change.

- `RoomScanCore/Sources/RoomScanCore/RoomClearanceExactPredicates.swift`.
  - `squaredLengthSign(_:_:threshold:)` returns the exact sign of `|a - b|² - t²` through `squaredDistanceSign`. It uses
    no rounded length and no `hypot`.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceCrosscut.swift`.
  - `Leg` stores its exact `end`. `Connector` carries an optional `anchor`, which `connector(through:)` sets when exact dot
    signs show the anchor strictly inside the stored chord. Anchored connectors and the candidate list use the stored end.
  - `minimum(...thresholds:)` applies `certifiedEnclosure` to every admitted candidate that is not exact and has no
    conflicting circle. `certifiedLowerBound` returns `t.nextUp` for the largest threshold `t` whose
    `squaredLengthSign` is positive at `t + margin`, using `nextUp` on that sum. Global selection is unchanged. The
    minimum is still taken over all admitted candidates, so an uncertified shorter candidate keeps its enclosure.
  - Margin. An anchored exact hit (anchor set and `uncertainty == 0`) uses margin 0. Every other candidate uses
    `uncertainty(of:)`, which is 1e-12 when not exact. Anchored margin 0 is a residual assumption; see Limit 1.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceClosureLimits.swift`.
  - `approachLeg(_:_:anchor:...)` passes the anchor to `isApproachable`.
  - `crossesClosedLeg` requires strictly opposite stored endpoints, then requires each leg end to be non-strictly on the
    opposite side of the chord's line (orientation product ≤ 0). An exact endpoint is accepted, and any crossing beyond
    either end is rejected however close the chord passes.
  - `connectorStation`. If the anchor lies exactly on the leg's line, the anchor must lie in the closed leg, and the
    station is the anchor's station. Otherwise `crossesClosedLeg` must hold, and the station is the crossing. Only an
    admitted station is rounded into `[0, length]`. The leg-end miss exception is removed.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceValidator.swift`.
  - `evaluatePublicRoute` passes `publicRouteThresholds` into `minimum`, so the certificate sees the band thresholds.

Tests.

- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceSupportingLineSubtoleranceTests.swift` (modified).
  - `testShortRouteFiveNanometerInfimumIsEvaluatedAtItsClosedFormValue` replaces the uncertainWidth test. At 36, 42, and 48
    inches, d = 5e-10, it expects 0.9144000000000547 (amber, minimumCompliant), 1.0668000000000468 (amber, warning), and
    1.219200000000041 (green, optimal). Each literal is checked against the independent closed form at accuracy 1e-12. Each
    band is recorded separately, so one run reports every band that falls back.
- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceSquaredLengthCertificateTests.swift` (new, 9 cases).
  - Positive, zero, and negative squared-length signs; the rounded-boundary chord, whose rounded length equals 0.9144
    but whose exact sign is negative; certified bound equal to `t.nextUp`; nil for an equal or shorter chord; nil for the
    rounded-boundary chord; the rounding-margin control in both directions.
- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceConnectorMembershipTests.swift` (new, 8 cases).
  - The out-of-leg chord beyond the far end is rejected in both orders. Interior and exact-endpoint crossings are accepted.
    Representable just-inside and just-outside controls at `1 ∓ 2^-52`. The short-leg chord that rounds past its start is
    rejected. The boundary-witness regression: `approachLeg` returns nil in both orders with witnesses at both endpoints.

The full suite count reconciles with 990 at a1a3d1e: 17 new cases (9 + 8). The short-route test is renamed and rewritten,
not added.

Mutation controls (final tree, `swift test --filter` over the three classes above, 23 executed unmutated, 0 failures).
Each mutation was applied by an exact-one-match replacement, run, and restored. The restored file matched its checksum
before the next mutation. The runner rejected any run with fewer executed tests than the unmutated baseline.

| Mutation | Executed | Failures | Killed by |
| --- | --- | --- | --- |
| baseline (final tree) | 23 | 0 | none |
| `cert_off`: exact threshold certificate disabled, nothing else | 23 | 6 | short-route test; 36, 42, and 48 inches each fail (nil measurement, uncertainWidth) |
| `always_positive`: squared-length sign always +1 | 23 | 7 | six squared-length tests, including rounded-boundary, shorter-chord, equal-chord, and margin controls |
| `rounded_hypot`: sign from the rounded `hypot` | 23 | 1 | rounded-boundary control |
| `connector_clamp`: crossing clamped into the leg with no membership test | 23 | 5 | boundary-witness regression (2); opposite-side above-tolerance test (3) |
| `root_miss_exception`: restored `rootUncertainty` leg-end miss | 23 | 2 | boundary-witness regression |
| `margin_everywhere`: 1e-12 margin on anchored exact hits | 23 | 6 | short-route test; 36, 42, and 48 inches each fail |

An earlier variant, which applied the certificate with no margin to every candidate, failed 63 tests across four
classes. It evaluated round-four `+5e-9` green at 1.2192 instead of `uncertainWidth`, and it evaluated the non-anchored
tilted-root and inch-grid chords where the tests require uncertainty. The margin split above fixes those classes. The
short-route test is the only one that needs the anchored margin of 0.

Final-tree gates.

- `swift test --filter 'RoomClearanceSquaredLengthCertificateTests|RoomClearanceConnectorMembershipTests|RoomClearanceSupportingLineSubtoleranceTests'`,
  unmutated: 23 executed, 0 failures, exit 0.
- `swift test` (full RoomScanCore), final state: 1007 executed, 0 failures, exit 0, 333.8 s. This includes round-four
  `+5e-9` (`RoomClearanceRadialCircleConflictTests`) staying `uncertainWidth`, and the centered and rotated d = 5e-10
  matrices passing.
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, `static structure passed`.
- `python3 -B Scripts/verify_agent_guides.py`: exit 0, 9 tracked guides, 0 findings.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, 120 tests OK.
- `git diff --check`: exit 0 on the working tree. It is repeated on the staged change before the commit.

Environment. macOS (Darwin 25.3.0), SwiftPM `swift test`, RoomScanCore only. Logs for these runs are kept outside the
repository and are not committed.

Limits.

1. Anchored exact hits certify on their stored endpoints with no margin. That assumes the anchored family's hit
   coordinates are accurate far below the certificate's excess, which is about 5e-14 m at 36 inches. It is a residual
   assumption, not a proof for every anchored family. Non-anchored and root-based candidates keep the 1e-12 m rounding
   margin, so near-threshold chords stay uncertain.
2. The admitted station is rounded into the leg only after exact admission. That is rounding, not a membership decision.
3. No red run on the HEAD tree was captured for this round. The red evidence is the mutation rows above, run on the final
   tree, plus the earlier margin-free failure count.
4. Residual 3 (40 inch exact-equal global lower bound) is unchanged. It remains owned by
   `m1-route-exact-equal-global-lower-bound-fix`. This entry is a dated reconciliation. The earlier entries are not
   rewritten, and Limit 1 of the connector topology entry is superseded here for the d = 5e-10 short route.
5. Evidence tier: macOS SwiftPM XCTest, RoomScanCore only. No app, PBX, Simulator, device, or hosted evidence. The change
   adds no dependency and touches no HostedService, production big-number, or professional-boundary code.

## 2026-11-15 — ArchViz Milestone 1 anchored endpoint accuracy fix (`m1-route-anchored-endpoint-accuracy-fix`)

Scope. This restricts the zero-margin threshold certificate to anchored exact hits whose two endpoints are both stored polygon corners. It supersedes Limit 1 of the short-route entry above, which said anchored exact hits certify on their stored endpoints with no margin. The change adds no derived rounding bound. The unrotated short-route bands at d = 5e-10 now fail closed. Membership, enclosure, and global selection code are unchanged.

Finding. The rule `anchor != nil && uncertainty == 0` proves anchor projection and leg membership, not endpoint accuracy. A perpendicular, vertex-ray, or interior ThroughAnchor endpoint is a double rounded from its exact crossing, so the exact length of its stored chord can differ from the exact chord. The search did not reproduce a false threshold pass on the pre-change tree. Every search below found no evaluated result for an exactly shorter chord: a closed-form vertex-ray height sweep (translated and rotated), a 1717-cell ulp grid over block corner and leg start, 60000 random ulp perturbations of the vertex-ray scene (41389 exact-negative cases, 0 false candidates), a shallow-edge perpendicular, a parallel strip, and perpendicular band-suppression layouts. In the wedge layout the same vertical chord also appeared as an uncertified nil-anchor duplicate from a non-anchored family, whose 1e-12 m bound fails the route closed. The search programs were temporary and are not in the tree.

Change.

- `RoomScanCore/Sources/RoomScanCore/RoomClearanceCrosscut.swift`.
  - `certificateMargin(of:resolution:shapes:)`, now internal for tests, returns 0 only when the connector is anchored, `uncertainty == 0`, the resolved endpoints equal the connector's endpoints, and both endpoints are stored polygon corners (`isStoredVertex`). Every other candidate returns `uncertainty(of:resolution:)`, which is `rootUncertainty` (1e-12 m) when the candidate is not exact.
  - Behavior change. An anchored chord with a computed endpoint loses its zero margin. The d = 5e-10 short-route infimum is such a chord, so its 36, 42, and 48 inch bands return `uncertainWidth`.
- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceSupportingLineSubtoleranceTests.swift` (modified).
  - `testShortRouteFiveNanometerInfimumIsEvaluatedAtItsClosedFormValue` is replaced by `testShortRouteFiveNanometerInfimumFailsClosedWhileItsEndpointIsComputed`. It keeps the closed-form literal check at 1e-12 m and asserts `uncertainWidth` at each band. The evaluated expectation of the 2026-11-15 entry above is superseded here.

Families. Each family, with its vertices and margin.

- Bit-identical stored vertices: polygon corners, and on-line stored endpoints that `exactAnchoredLineHits` returns bit for bit. An anchored chord whose two endpoints are both corners has margin 0. A non-anchored chord between corners keeps `rootUncertainty`.
- Computed polygon intersections: perpendicular and vertex-ray hits from `exactAnchoredLineHits` and `anchoredEdgePoints`. A strictly crossing edge gives `start + fraction * (end - start)`, with `fraction` from rounded expansion sums. Margin is `rootUncertainty`. `RoomClearanceExactArithmetic.rounded` is a plain sum with no proven error bound, so no narrower margin is used.
- Interior ThroughAnchor roots (`RoomClearanceThroughAnchor.candidates`): roots come from double polynomial roots, and partner points are rebuilt in doubles. Breakpoints at parameter 0 or 1 land on stored corners. Margin is `rootUncertainty` unless both endpoints are stored corners.
- Circle roots (`RoomClearanceCircleAnchor`, `circleLineHits`, `radialPoint`, `circleVertexConnectors`): declared `rootUncertainty`. Margin and enclosure are unchanged.
- Supporting-line and ordinary algebraic families: supporting-line edges are classified by exact endpoint signs (`exactLineSide`), and their crossings are computed. Ordinary `lineHits` uses plain floating arithmetic. Both carry the bound. Rotated paths compute the same families on rotated stored doubles and follow the same rule.
- Global selection: `minimum` still takes the lower bound over every free admitted candidate. A shorter uncertified candidate keeps its enclosure, so the route fails closed. A margin change never removes a candidate from selection.

Tests.

- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceAnchoredEndpointAccuracyTests.swift` (new, 9 cases).
  - Sweeps, which are invariant controls that also pass on the pre-change tree: `testVertexRayComputedHitNeverCertifiesAnExactlyShorterChord`, `testRotatedVertexRayComputedHitNeverCertifiesAnExactlyShorterChord`, and `testPerpendicularComputedHitNeverCertifiesAnExactlyShorterChord`. Each sweeps a computed crossing across its rounding window, uses exact expansion signs as the oracle, and asserts that no evaluated measurement at or above the threshold occurs where the exact chord is shorter.
  - Unit controls on `certificateMargin`: a computed anchored endpoint keeps `rootUncertainty`; an anchored chord between stored corners has margin 0; a non-anchored chord between corners keeps `rootUncertainty`; a declared uncertainty keeps `rootUncertainty`; a replaced endpoint keeps `rootUncertainty`. `certifiedLowerBound` refuses a 5e-14 m excess at the `rootUncertainty` margin and certifies it at zero margin.
- An earlier variant also gave zero margin to non-anchored corner chords. It failed six cases of `RoomClearanceMixedBoundaryEnclosureTests.testPolygonDiagonalMatrixMatchesSquaredOracleAtEveryThreshold`, which encodes the prior fail-closed result for those diagonals at offset zero. Requiring the anchor restores that result. The change only narrows zero margin.

Mutation controls (final tree). Each mutation was one exact-match replacement in `RoomClearanceCrosscut.swift`, run with the focused filter `RoomClearance(AnchoredEndpointAccuracy|SupportingLineSubtolerance|SquaredLengthCertificate|ConnectorMembership|ConnectorIsolation|CertificateRecovery|ThroughAnchor|CircleAnchor)Tests`, then restored. The restored file matched its SHA-256 before the next mutation. A scratch runner held the backups and was deleted afterward.

| Mutation | Executed | Failures | Killed by |
| --- | --- | --- | --- |
| baseline (final tree) | 58 | 0 | none |
| `anchor_zero_margin`: restore anchor-based zero margin (`anchor != nil && uncertainty == 0` returns 0 before the endpoint check) | 58 | 11 in 3 tests | computed-anchored unit control; replaced-endpoint unit control; short-route fail-closed test |
| `no_provenance`: drop the stored-endpoint check, keep anchor and uncertainty | 58 | 11 in 3 tests | the same three tests |
| removal of a newly derived tight intersection bound | not applicable | not applicable | no tight bound was derived, so no bound-removal mutation exists |

Neither mutation turns the sweep controls red. Restoring anchor-based zero margin therefore did not reproduce a false threshold approval in the computed-endpoint sweeps. This is the main gap against the feature's expected evidence.

Final-tree gates.

- Focused: `swift test --filter 'RoomClearanceAnchoredEndpointAccuracyTests|RoomClearanceSupportingLineSubtoleranceTests|RoomClearanceMixedBoundaryEnclosureTests'`: 22 executed, 0 failures, exit 0.
- `swift test` (full RoomScanCore): 1016 executed, 0 failures, exit 0, 339.6 s. The baseline at `5042c15` was 1007 executed, 0 failures, exit 0, so the 9 new cases account for the difference.
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, `static structure passed`.
- `python3 -B Scripts/verify_agent_guides.py`: exit 0, 9 tracked guides, 0 findings.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, 120 tests OK.
- `git diff --check`: exit 0.

Environment. macOS (Darwin 25.3.0), SwiftPM `swift test`, RoomScanCore only. Logs are kept outside the repository and are not committed.

Limits.

1. No red-on-HEAD control was found. The computed-endpoint sweeps pass before and after the change. The unit controls and the short-route test go red under the restored anchor rule, which shows the rule changed. The claim that anchored zero margin reproduces a false threshold approval is not established by any scene found.
2. The computed-endpoint margin is the existing 1e-12 m policy. No per-family coordinate error bound is proven. A smaller margin would need such a bound.
3. The unrotated short-route d = 5e-10 bands at 36, 42, and 48 inches now return `uncertainWidth`, where the 2026-11-15 entry above evaluated them. The centered and rotated d = 5e-10 cases still evaluate. Restoring the evaluated result needs a proven bound below the 5e-14 m excess at those coordinates.
4. Residual 3 (40 inch exact-equal global lower bound) remains owned by `m1-route-exact-equal-global-lower-bound-fix`.
5. Evidence tier: macOS SwiftPM XCTest, RoomScanCore only. No app, PBX, Simulator, device, or hosted evidence. The change adds no dependency and touches no HostedService, production big-number, or professional-boundary code.

## 2026-11-15 — ArchViz Milestone 1 exact rational endpoint provenance (`m1-route-anchored-endpoint-accuracy-fix`, reconciliation)

Scope. This reconciles Limit 3 of the anchored endpoint entry above. That limit said the unrotated short-route bands at d = 5e-10 fail closed as `uncertainWidth` at 36, 42, and 48 inches. This change restores those bands as evaluated measurements. It does so with an exact certificate on the original stored geometry, not with a derived rounding bound. The zero-margin safeguard from 9b3a2cd stays in place: zero margin still requires authoritative endpoints. Membership, enclosure, and global selection rules are unchanged, except that an exact rational endpoint can now certify a threshold.

Finding. The stored double of a computed crossing can differ from its exact point by more than the 5e-14 m excess above these thresholds. Exact signs of those rounded doubles do not certify the exact chord. The short-route witness is the vertex-ray chord from the block corner through the leg start to the exact apex-to-lower-edge crossing. That far endpoint is a computed crossing, not a stored corner. Exact rational points built from stored doubles only can certify it.

Change.

- `RoomScanCore/Sources/RoomScanCore/RoomClearanceRationalChord.swift` (new).
  - `RoomClearanceRationalPoint` holds expansion numerators over one common denominator. A stored vertex has denominator one.
  - `lineEdgeCrossing` returns a strict opposite-side crossing with `s = D x (E0 - X)`, `e = D x (E1 - X)`, and `P = (s*E1 - e*E0)/(s - e)`. It returns nil for same-side or on-line ends.
  - `oppositeRayEndpoint` keeps a crossing only when it lies on the opposite ray from the origin. A stored end on the line keeps stored provenance.
  - `squaredLengthSign` gives the sign of `deltaX^2 + deltaZ^2 - (tD)^2`. `certifiedLowerBound` returns `threshold.nextUp` for the largest certified threshold.
  - `rounded` corrects the reported double once by the exact residual, so an exact point at a double reports that double. `reports` tests exact equality with the reported double.
  - `RoomClearanceEndpointProvenance` (`storedVertex`, `exact`, `computed`) and `RoomClearanceEndpoint` carry provenance by construction. Coordinates never establish provenance.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceCrosscut.swift`.
  - `Connector` carries `firstProvenance` and `secondProvenance`.
  - `certifiedEnclosure` certifies over the exact rational endpoints when the margin is zero, and otherwise over the rounding margin. It applies the bound only when `certified <= length`, so the reported chord is strictly above the threshold and the public band cannot invert the certificate.
  - `exactAxisChord` does not prove an axis chord when an exact endpoint fails to report its double.
  - Perpendiculars use `exactLeftNormal` of the unnormalised stored leg span. Vertex rays use the unnormalised exact `target - origin`.
  - A strict opposite-side edge crossing gets `.exact` provenance, and a stored end on the line gets `.storedVertex`. Circle roots stay `.computed` with `rootUncertainty`.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceThroughAnchor.swift`.
  - Each partner endpoint carries provenance. A stored start on the exact line through the anchor gives an exact opposite-ray partner. A rounded or clamped `v` alone never grants exact provenance. Interior roots stay computed with `rootUncertainty`.

Tests.

- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceSupportingLineSubtoleranceTests.swift` (modified).
  - `testShortRouteFiveNanometerInfimumIsCertifiedByItsExactChord` evaluates the 36, 42, and 48 inch bands at d = 5e-10. Each band must match its closed-form value within 1e-12 m and carry the band's color and label. The closed-form values are 0.9144000000000547, 1.0668000000000468, and 1.219200000000041 m.
  - `testRotatedShortRouteFiveNanometerInfimumIsCertifiedByItsExactChord` evaluates every band under rotations of 0.3 and -0.7 rad with the same checks.
  - Before the provenance change, both short-route tests failed with `uncertainWidth` at each band (`red-subtolerance.log`, readiness directory).
- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceRationalProvenanceTests.swift` (new, 14 cases). These cover exact crossings at doubles and non-doubles, opposite-ray and stored-end cases, through-anchor partners, zero denominators, interior roots, rounding on stored corners, and the conflicting-circle withdrawal. New in this round: the reported-length guard, the `reports` check on axis chords, collinearity of a partner built on a rounding offset, a partner outside the second edge, and the margin of a replaced endpoint.
- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceAnchoredEndpointAccuracyTests.swift`. The sweeps and certificate unit controls from the prior entry are unchanged. An unused helper, `unitShapes()`, was removed.

Regression guards, not reproduced defects. The computed perpendicular, vertex-ray, and rotated vertex-ray sweeps pass on the 9b3a2cd tree and on this tree. They guard against false approval, but they did not reproduce one, so they are not red-on-HEAD evidence.

Mutation controls (final tree). Each run applied one exact-match replacement to a production source, ran the focused filter, parsed the `Executed` line, and restored the file. Every restore matched its SHA-256. The unmutated baseline is 55 executed, 0 failures.

| Mutation | Executed | Failures | Killed by |
| --- | --- | --- | --- |
| baseline, unmutated | 55 | 0 | none |
| `anchor_zero_margin` (zero margin on anchor alone) | 55 | 2 in 2 tests | `testAnchoredChordWithComputedEndpointKeepsItsRoundingMargin`, `testComputedPointOnAStoredCornerKeepsItsRoundingMargin` |
| `no_provenance` (2 replacements) | 55 | 4 in 3 tests | the two tests above, plus `testInteriorRootPartnerBetweenParallelEdgesIsComputed` |
| `partner_provenance_off` | 55 | 4 in 4 tests | `testThroughAnchorPartnerFromAStoredCornerIsExact`, `testThroughAnchorPartnerIsExactlyCollinearWithItsStoredCorner`, and both short-route tests |
| `partner_rounded_direction` (rounded offset as the partner direction) | 55 | 1 | `testThroughAnchorPartnerIsExactlyCollinearWithItsStoredCorner` |
| `denominator_scale` | 55 | 2 | both short-route tests |
| `product_delta_denominator` | 55 | 2 | both short-route tests |
| `no_residual_correction` | 55 | 1 | `testAxisMixedBoundaryMatrixMatchesExactOracleInBothOrientations` |
| `no_reports_check_in_axis_chord` | 55 | 2 | `testAxisChordThroughARoundedCrossingIsNotProvenExact` |
| `no_opposite_ray_check` | 55 | 1 | `testOppositeRayEndpointGrantsExactProvenanceOnlyBehindTheOrigin` |
| `no_conflict_guard` | 55 | 1 | `testConflictingCircleWithdrawsTheRationalCertificate` |
| `no_reported_length_guard` (`certified <= length` removed) | 55 | 1 | `testCertificateAboveTheReportedLengthIsWithheld` |
| remove a tight per-family bound | not applicable | not applicable | no tighter bound was introduced |

The earlier 50-case run on this tree left three mutations alive: `partner_rounded_direction`, `no_reports_check_in_axis_chord`, and `no_reported_length_guard`. The five new controls kill all three. No production rule was weakened to make a mutation fail.

Final-tree gates.

- Focused: `swift test --filter 'RoomClearanceRationalProvenanceTests|RoomClearanceSupportingLineSubtoleranceTests|RoomClearanceAnchoredEndpointAccuracyTests|RoomClearanceMixedBoundaryEnclosureTests|RoomClearanceConnectorIsolationTests|RoomClearanceCertificateRecoveryTests|RoomClearanceSquaredLengthCertificateTests'`: 55 executed, 0 failures, exit 0.
- `swift test` (full RoomScanCore): 1031 executed, 0 failures, exit 0, 372.2 s. The 9b3a2cd baseline was 1016 executed.
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, `static structure passed`.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, 120 tests OK.
- `git diff --check`: exit 0, no output.
- `python3 -B Scripts/verify_agent_guides.py`: not run. No guide file changed.

Environment. macOS (Darwin 25.3.0), SwiftPM `swift test`, RoomScanCore only. Logs are kept in the readiness directory outside the repository and are not committed.

Limits.

1. The optional polygon ThroughAnchor algebra (`M = cross(P, V)`, `N = cross(P, c)`, `v = -N/M`, `Q = (M*C - N*V)/M`) is not implemented. Polygon partners still derive `v` and the second-edge parameter from rounded doubles. They gain exact provenance only through the exact opposite-ray crossing of the exact line through a stored start. Interior roots and clamped `v` stay computed.
2. Circle hits keep their rounding margin (`rootUncertainty`). No circle-family sweep was added. Circle coverage is the computed-provenance margin control and the conflicting-circle withdrawal control.
3. Supporting-line and explicit circle-root families keep their existing uncertainty. No tighter bound was proven, so the remove-tight-bound mutation does not apply.
4. Residual 3 (40 inch exact-equal global lower bound) is unchanged and remains owned by `m1-route-exact-equal-global-lower-bound-fix`.
5. Evidence tier: macOS SwiftPM XCTest, RoomScanCore only. No app, PBX, Simulator, device, hosted, or professional-boundary evidence. The change adds no dependency and touches no HostedService, production big-number, or professional-boundary code.

## 2026-11-16 — ArchViz Milestone 1 exact-equal global lower-bound fix (`m1-route-exact-equal-global-lower-bound-fix`)

Scope. In the disclosed 40 inch exact-equal scene, the column's stored center minus radius equals the 80 inch face line exactly. At HEAD `e3c4158`, 18 of the 20 forty-inch cases (offsets 0, plus or minus 1e-9 and 5e-9, both axis orientations, both shape orders) returned no measurement with an uncertain width. The exact corner-to-corner face is 1.2192 m with a point enclosure. The failure came from global selection. An uncertain circle-root chord whose lower bound rounds to 1.2191999999999996 stayed selected, so the minimum's enclosure dipped below the band threshold. This change adds a global lower-bound proof. It removes an uncertain candidate from global selection only when exact geometry proves the candidate is no shorter than a certified face. It does not narrow endpoint windows, snap hits, canonicalize proximity, or drop any other uncertain candidate. This entry resolves residual 3 of the 2026-11-15 reconciliation for the disclosed scene.

Dated correction, 2026-11-16. Item 3 of the 2026-11-15 supporting-line sub-tolerance entry attributed the one-ulp value 2.0319999999999996 to `supportingHits` deduplication. That attribution is withdrawn. `probe6-report.txt` at HEAD already lists the stored chord `(2.54, 0.8128) -> (2.54, 2.032)` among the candidates at 40 inches for offsets plus or minus 1e-9 and 5e-9, in both orientations. At offset -5e-9, the reported minimum has a witness endpoint at 2.0319999999999996. That endpoint belongs to a different uncertain circle-root or closure-limit chord, which the global scan selected. Supporting-hit deduplication is not the cause. Scratch debugging before this fix (`debug-run*.log` in the readiness directory) traced the shortest failing candidates to closure-limit segments built without endpoint provenance. Threading that provenance through closure-limit candidates is part of this change.

Changes.

- `RoomScanCore/Sources/RoomScanCore/RoomClearanceTangentBound.swift` (new). `face` certifies an axis chord when its endpoints share the fixed coordinate exactly, its length enclosure is a point, neither endpoint is a circle root, and its certified length does not exceed the exact gap of the stored heights. `isNoShorter` proves that a candidate with one circle-root endpoint and one endpoint at exact height `lower` is no shorter than the face. The other endpoint must be a stored vertex, or a point on an edge that is constant along the face axis. The proof also requires the circle's exact lowest point, `center - radius`, to be at or above the face's upper height. All comparisons use exact expansion signs.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceRationalChord.swift`. `RoomClearanceEndpointProvenance` gains `circleRoot(center:radius:)` and `planarEdge(axis:height:)`. Neither case is authoritative, and neither reports a rational point.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceCrosscut.swift`. Each candidate carries an optional certified `face` and an optional `tangentConnector`. `tangentConnector` is set only for free, uncertain candidates that keep their connector's endpoints. `minimum` removes a candidate from selection only when a certified face proves it no shorter. Faces are never removed. Circle-edge connectors tag endpoints with circle and edge provenance. `PlanAxis` is now internal for the proof.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceClosureLimits.swift`. Closure-limit candidates keep their endpoint provenance. Circle roots keep their circle. Stored endpoints on a supporting line are `storedVertex`. Computed polygon crossings take their edge's provenance.

Tests.

- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceExactEqualTangentTests.swift` (new, 2 cases). `testFortyInchExactEqualSceneIsExactGreenAtEveryOffsetAndOrientation` checks all 20 forty-inch cases. Each must return the exact face, 1.2192 m, as its minimum length and as a point enclosure, and must evaluate green and optimal at measured 1.2192 m. `testSixtyInchExactEqualControlsStayExactGreenAtEveryOffsetAndOrientation` checks the 20 sixty-inch controls over the same matrix.
- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceTangentBoundTests.swift` (new, 16 cases). Five cases cover the face certificate: an exact vertical face, an uncertain length, a circle-root endpoint, a slanted chord, and a length above the exact gap. Ten cases cover the tangent proof: tangency at the bottom plane, endpoint order, a circle one ulp below the plane (not excluded), a circle above the plane, the other endpoint one ulp above `lower` (not excluded), no exact height (not excluded), a stored-vertex height, an axis absent from the face, zero radius, and no circle root. One case covers edge provenance.

Red and green evidence.

- Red, before production edits (`red-run.log`): `RoomClearanceExactEqualTangentTests` ran 2 tests with 72 failures, all in the 40-inch regression. The 60-inch control passed.
- Green (`green-run3.log`): the same class ran 2 tests with 0 failures. `unit-run1.log` ran the tangent-bound and exact-equal classes together, 18 tests with 0 failures.

Mutation controls. Filter: `RoomClearanceExactEqualTangentTests|RoomClearanceTangentBoundTests|RoomClearanceRadialCircleConflictTests`. The unmutated baseline ran 27 tests with 0 failures (`mut-baseline.log`). Each mutation changed one rule in place. Each source was restored from a SHA-256-verified backup and checked with `cmp`.

| Mutation | Executed | Failures | Result |
| --- | --- | --- | --- |
| Baseline, unmutated | 27 | 0 | green |
| a: every free candidate stays selected, so the proof is disabled | 27 | 72 assertions in 18 of 20 forty-inch cases | Killed by the 40-inch regression. Round-four and predicate tests still pass, so round-four stays uncertain. |
| b: bottom-plane check removed, so the proof applies to the protruding circle | 27 | 80 assertions in `testRoundFourPlusFiveNanometerStationFailsClosedAroundTheTiltedWitness`, plus `testCircleProtrudingOneUlpBelowTheBottomPlaneIsNotExcluded` | Killed. The round-four +5e-9 witness is falsely approved. |
| c1: planar-edge height rule removed | 27 | 40 assertions in 10 of 20 forty-inch cases, plus three predicate tests | Killed. |
| c2: stored-vertex height rule removed | 27 | 64 assertions in 16 of 20 forty-inch cases, plus `testStoredVertexOtherEndpointUsesItsStoredHeight` | Killed. |
| d: face certificate accepts an interval length | 27 | 1, `testFaceNeedsAPointLengthEnclosure` | Killed by the direct control only. The public regression does not change, because the forty-inch faces are point-certified. The point requirement guards the case where rounded endpoints would make the stored gap an unproven length. |
| e: keep-endpoints guard removed from `tangentConnector` | 27 | 0 | Survived. The guard keeps the proof off candidates whose endpoints `exactAxisChord` rebound, where connector provenance may not describe the endpoints used. No focused test produces a rebound candidate that changes the minimum. The guard is conservative, and no control was added for it. |

Restored source hashes matched the pre-mutation backups: `RoomClearanceCrosscut.swift` 80ad89ba…, `RoomClearanceTangentBound.swift` 55f559a6….

Final-tree gates, run after the restores.

- `swift test` (full RoomScanCore): 1049 executed, 0 failures, exit 0, 398.6 s (`full-swift-test-run1.log`). The 2026-11-15 entry above reported 1031 executed. The difference is the 18 new tests.
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, `static structure passed`.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, 120 tests OK.
- `python3 -B Scripts/verify_agent_guides.py`: exit 0, 0 findings. Run as a precaution; no guide changed.
- `git diff --check`: exit 0, no output.

Limits.

1. Mutation e survives, as recorded above. Its guard is conservative and has no dedicated control.
2. The proof covers one shape only. A circle-root chord whose other endpoint is computed, a chord that is not a face, or a chord with no circle-root endpoint stays uncertain and selected.
3. The round-four +5e-9 tilted witness is unchanged and remains uncertain. It passed in every run, including mutation a.
4. The exact-equal proof is exact under its stated conditions only. It is not a general theorem for every tangent circle.
5. Evidence tier: macOS SwiftPM XCTest, RoomScanCore only. No app, PBX, Simulator, device, or hosted evidence. Core tests are not referenced by the Xcode project, so no PBX change was needed. No dependency, HostedService, production big-number, or professional-boundary code changed.

## 2026-11-16 — ArchViz Milestone 1 stored endpoint classification fix (`m1-route-stored-endpoint-classification-fix`)

Scope. Round-5 scrutiny at `4fc488d` reproduced two defects in the constructive route width. M1R5-B2: a stored polygon endpoint within a rounding band of a supporting or anchored line was classified by that band, not by its exact sign. Supporting-line and anchored witnesses at sub-tolerance offsets therefore returned one band too low. M1R5-B4: the flat-family witnesses used the global tolerance-extended `lineHits`, which could propose a chord with endpoints in free space shorter than the real obstacle separation. This change classifies each stored polygon endpoint solely by the exact sign of its line-side expansion. It routes supporting-line, anchored, and flat-family polygon witnesses through one exact helper. Integrated public vertical selection and M1R5-B1/B3 are owned by `m1-route-exact-closed-leg-membership-fix`.

Changes.

- `RoomScanCore/Sources/RoomScanCore/RoomClearanceExactLineHits.swift` (new). The shared exact polygon-hit helper: `exactDirection(of:)`, `edgeEndpoints`, and `polygonHits`. The edge truth table: same nonzero signs contribute no hit. Both exact zeros contribute both bit-identical stored endpoints with `.storedVertex` provenance. One exact zero contributes that stored endpoint. Strictly opposite signs contribute one exact rational crossing with `.exact` provenance. A fallback computed crossing keeps `.computed` provenance and its rounding bound. Classification and construction use the same `exactDirection`. The rounded direction only orders hits and reports parameters.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceRationalPredicates.swift` (new). Certified predicates over rational points: `dotSign`, `coincides`, `zDifferenceSign`, `isStrictlyBetween`, `isOnClosedSegment`, exact `midpoint`, and `normalized`.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceCrosscut.swift`. `exactLineSide` loses its `rootUncertainty` early return, so a nonzero exact sign always wins. `rootUncertainty` remains elsewhere. Supporting-line and anchored paths use the shared helper. `certifiedEnclosure` adds a certified upper bound, which requires an exact squared length strictly below the threshold and a rounded reported length also below it. Two exact rational endpoints also establish zero endpoint-accuracy margin without an anchor. `isFreeCrosscut` on endpoints with provenance decides a chord with an exact endpoint on exact points. `lineHits` and `crossedLeg` are unchanged.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceRationalChord.swift`. Adds the rational orientation and squared-length sign, `certifiedLowerBound` and `certifiedUpperBound`, and `exactCoordinate(along:)` for exact crossings.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceFlatFamilies.swift`. Polygon flat-family witnesses come from `RoomClearanceExactLineHits.polygonHits`. Circle roots still come from `RoomClearanceCrosscut.lineHits`. The global `lineHits` is no longer used for flat families.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceConstructiveTopology.swift`. Adds exact `isFreeChord` overloads for rational endpoints. `circleAllowsChord` is a homogeneous rewrite on exact expansions.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceClosureLimits.swift`. Approach membership accepts endpoints that carry provenance. `crossesClosedLeg` classifies exact chord points by their exact side. For stored points this is identical to the previous behavior. `crossedLeg` terminal membership is unchanged.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceTangentBound.swift`. An exact crossing has an exact height when its coordinate along the axis is a double.

Tests.

- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceStoredEndpointClassificationTests.swift` (new, 15 cases). Covers the supporting-line matrix at offsets 1e-13 and 5e-13 with shortfalls 1e-14 through 2e-11, reversed and mirrored routes, and near-corner variants. Expected values are 0.9144000000004441, 1.0668000000003957, and 1.2192000000003633 for the 5e-13 offset. The anchored short-route apex at 1e-13 offset returns 0.9144000000000898 above and 0.9143999999997998 below the threshold. Flat-family candidates at 5e-10 and 9e-10 return the independently computed values. Each endpoint is checked as exact and on a closed stored edge. Classifier controls cover +5e-13, 0, and -5e-13 signs. Exact-zero bit identity and stored provenance are checked. A rotated vertex-ray control has rounded signs (+,+) and exact signs (-,+). The 0.83 shallow-wedge expectation stays red.
- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceSquaredLengthCertificateTests.swift` (9 to 16 cases). Adds controls for the reported-length guard, the certified upper bound, the two-exact zero margin, and the one-computed-endpoint rounding band.
- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceExactIdentityTests.swift` (13 cases, content changed). The inch-grid test asserts eight evaluated cases, thirteen uncertain cases, and four rounded-disagreement cases. The comment is corrected: the two-exact margin applies only to non-exact resolutions, so grid faces do not depend on it.

Red and green evidence.

- Red, before the production edits (`red-classification.log`): `RoomClearanceStoredEndpointClassificationTests` ran 11 tests with 69 failures.
- Intermediate, not green (`green-classification-1.log`, `focused-run4.log`): 11 tests with 20 failures, and 43 tests with 41 failures. Both were recorded before the final test additions and fixes, so they are not evidence for the final tree.
- Final focused run on the unmutated tree (`run9/focused-unmutated-2.log`, filter `RoomClearanceSquaredLengthCertificate|RoomClearanceStoredEndpointClassification|RoomClearanceExactIdentity`): 45 tests with 0 failures, exit 0.

Mutation controls. Harness: a scratch script that rewrote one rule in place, ran the filtered `swift test`, parsed the last `Executed N tests, with M failures` line, and restored the file from a byte backup. Each restore was checked by SHA-256. The unmutated baseline for each filter ran in the same chain (`run9/baselines.txt`, exit 0). Each mutated run executed the same count as its baseline. The final tree's production diff hash was `f5c61d7e…` before and after the chain.

| Mutation | Filter | Baseline executed | Executed | Failures | Result |
| --- | --- | --- | --- | --- | --- |
| rounded-direction edge classification | StoredEndpoint or shallow-wedge | 16 | 16 | 2 | Killed by `testRotatedVertexRayEdgeCrossesByExactSignsNotRoundedSigns`. The supporting and anchored matrices stay green under this mutation alone. See limit 2. |
| rounding band restored in edge classification (`\|cross\| <= 1e-12` forced to zero) | StoredEndpoint | 15 | 15 | 44 | Killed across 10 tests, including the supporting and anchored matrices. |
| `rootUncertainty` early return restored in `exactLineSide` | StoredEndpoint | 15 | 15 | 17 | Killed by 3 tests. |
| global `lineHits` in flat families | StoredEndpoint or FlatFamily | 18 | 18 | 18 | Killed by both vertical flat-family candidate tests at 5 and 9 tenths. Survived in an earlier run before the flat-family control was restructured. |
| stored zeros snapped to computed provenance | StoredEndpoint | 15 | 15 | 2 | Killed by `testExactZeroEndpointsKeepTheirStoredBitsAndStoredProvenance`. |
| computed points marked authoritative | AnchoredAccuracy or RationalProvenance | 23 | 23 | 4 | Killed by 3 tests. |
| certified upper bound removed | ExactIdentity or SquaredLengthCertificate | 29 | 29 | 3 | Killed by the inch-grid test and `testCertifiedUpperBoundAppliesWhenTheReportedLengthAgrees`. |
| two-exact zero margin removed | ExactIdentity, AnchoredAccuracy, or SquaredLengthCertificate | 38 | 38 | 2 | Killed by `testTwoExactEndpointsCertifyTheLowerBoundWithoutAnAnchor` and the positive upper-bound control. The inch-grid test stays green. See limit 3. |
| upper reported-length guard removed | ExactIdentity, RouteContact, StoredEndpoint, or SquaredLengthCertificate | 61 | 61 | 1 | Killed by `testRoundedBoundaryChordKeepsItsReportedLengthInsideTheEnclosure`. |
| flat-family candidates removed | FlatFamily or StoredEndpoint | 18 | 18 | 2 | Killed by `testFlatFamilyWitnessAtInteriorStationIsGenerated`. |
| rounded direction for exact free-chord decisions | StoredEndpoint or shallow-wedge | 16 | 16 | 6 | Killed by `testRotatedShallowWedgeKeepsRedInfimumsInNonAxisFrames`. |

Every mutation restored byte-identically (`RESTORED_IDENTICAL=yes`).

Final-tree gates, run after the restores.

- `swift test` (full RoomScanCore): 1071 executed, 0 failures, exit 0, 943.5 s (`run9/full-swift-test.log`). The 2026-11-16 entry above reported 1049 executed. The difference is the 22 new cases: 15 in the new classification class and 7 in the certificate class.
- Final-tree rerun after one comment-only edit in `RoomClearanceStoredEndpointClassificationTests.swift` (a scratch-file reference was reworded): `swift test` gave 1071 executed, 0 failures, exit 0, 939.2 s (`run10/full-swift-test.log`).
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, `static structure passed` (run before the comment edit, and again after it in `run10/scaffold.log`).
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, 120 tests OK.
- `git diff --check`: exit 0, no output.
- `python3 -B Scripts/verify_agent_guides.py`: not run. No guide changed.

Runtime. The full suite took 943.5 s against 392.6 s at `4fc488d`. The largest increases were in the constructive-limit class (24.6 s to 137.8 s), the radial circle-conflict class (23.7 s to 92.9 s), the anchored-accuracy class (13.2 s to 71.7 s), and the crosscut class (6.9 s to 51.1 s). The likely cause is the exact expansion predicates on the rational free-chord path, which have no floating-point filter for non-stored points. A profile has not been taken, so this attribution is inferred from the code. No app code calls the clearance validator. This change does not add a float filter, which would need its own mutation and full-suite gate.

Limits.

1. M1R5-B1 and M1R5-B3 are not resolved here. The integrated public vertical selection of the B4 candidate belongs to `m1-route-exact-closed-leg-membership-fix`. In the vertical scene the flat-family generator produces zero pairs at every threshold. The exact 0.9144000000002737 candidate there is an anchored connector, with the leg origin as anchor and endpoints at the stored vertex and an exact crossing. The vertical flat-family tests check soundness: every free flat-family proposal lies at or above the expected value, minus accuracy, with both endpoints on closed stored edges. They also check that the full proposal set contains a chord within accuracy with authoritative endpoints.
2. The rounded-classification mutation alone fails only the rotated vertex-ray test. The supporting and anchored matrices stay green under it, because rounded signs agree with exact signs for those scenes. The band mutation does fail them (44 failures). The shallow-wedge control is decided by free-chord topology, and only the rounded-free-chord mutation fails it. The spec's combined expectation is met by the two mutations together, not by the rounded-classification mutation alone.
3. The spec said removing the two-exact zero-margin rule would return the four newly evaluated grid cases to uncertain width. That does not happen. The grid faces are exact axis resolutions, so the margin does not affect them. The rule is killed by the two new certificate controls instead, and the inch-grid counts of eight, thirteen, and four are unchanged.
4. The full Core suite runtime more than doubled, as recorded above. Clearance has no current call site outside RoomScanCore. A rigorous floating-point filter for the rational orientation is the next step, and it is not part of this change.
5. Evidence tier: macOS SwiftPM XCTest, RoomScanCore only. No app, PBX, Simulator, device, hosted, or professional-boundary evidence. No dependency, HostedService, production big-number, or crossedLeg code changed.
## 2026-11-16 — ArchViz Milestone 1 exact closed-leg membership fix (`m1-route-exact-closed-leg-membership-fix`)

Scope. Round-5 scrutiny at `4fc488d` reproduced two false widths in the constructive route. M1R5-B1: a mixed-sign connector or supporting-line candidate with one endpoint exactly on the leg line was approached through a clamped fraction. Its crossing could lie beyond the leg, so the apex-to-corner chord set a false width. M1R5-B3: an ordinary first or last leg crossing accepted a station up to one length tolerance beyond its terminal end. This change decides both by exact closed-leg membership, before any station rounding or constructive approach. It also completes integrated public vertical selection (B4) from the preceding exact flat-family candidates, with no further flat-family production change. The precondition is `m1-route-stored-endpoint-classification-fix`. No global `lineHits`, flat-family, certificate, app, PBX, dependency, HostedService, or professional-boundary code changed.

Changes (relative to `cc37b28`, uncommitted until this entry is committed).

- `RoomScanCore/Sources/RoomScanCore/RoomClearanceClosureLimits.swift`. `approachLeg` no longer takes `isConnector`, so the mixed-sign rule applies to connectors and supporting-line candidates alike. A strictly opposite pair keeps `connectorStation` and the station approach. A pair with exactly one zero sign takes `zeroSignStation`, the exact-on-line stored endpoint or anchor, with no clamping. Both require exact `isOnClosedSegment(leg.origin, leg.end)` before station rounding. Genuine (0,0) pairs and same-side pairs keep the fraction solver. `crossesLeg` is now the exact `crossesClosedLeg`, with no rounded station test. `approachStations` tries nearby aims with `approachStepCount = 28`, halving from half the witness neighborhood down to about 1.9e-16 m, the spacing of representable coordinates near 2 m.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceCrosscut.swift`. `minimum` passes the connector anchor to `crossedLeg` when the resolution keeps its endpoints. `crossedLeg` takes an `anchor` parameter. Terminal first and last ends use `anchorMembership(anchor, leg:) ?? crossesTerminalEnd(...)`, which is exact with no `lengthTolerance` extension. Interior ends keep their tolerance margin. The waypoint fallback for interior waypoints now also requires exact closed-leg membership before it returns the incident leg.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceRationalChord.swift`. Adds `RoomClearanceRationalPoint(exact:)` for denominator-one points and `stationSign(origin:direction:)`, the exact sign of a rational point's station.
- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceClosedLegMembershipTests.swift` (new, 32 tests).

Tests. The new class covers:

- Apex on the route line, centered at 3e-8 and 5e-8 offsets, and its reversed, walled, rotated (0.3 and -0.7 rad), and short-route variants.
- Block edge on the line at 3e-8 and 5e-8 offsets.
- The near-corner analog at 1e-11 and 2e-11 shortfall, with `approachLeg` nil and no apex-to-corner closure candidate.
- The integrated vertical scene at d=shortfall=5e-10 (0.9144000000002737, 1.0668000000002342, 1.219200000000205) and at 9e-10 (0.9144000004004925, 1.0668000004004219, 1.2192000004003691), with the apex-to-corner chord not approached.
- Short-first vertical variants: short then down, short then diagonal, reversed, rotated, and mirrored.
- Mixed-sign zero-sign controls: apex 1.8.nextDown rejected; 1.8 and 1.8.nextUp accepted; apex 2.1 - 1e-12 accepted with overlap below the length tolerance.
- Apexes 1 to 12 representable steps inside the far end at 2.1, all admitted.
- Terminal first and last crossings: one tolerance band beyond the end rejected, exact endpoints accepted, representable neighbors decided exactly.
- Scaled-denominator rational chords (denominators 1, 3, -3, -7, 0.5) classify like their stored values.

Red and green evidence.

- Red (`red-run.log`): 23 tests executed, 87 failures, before the production edits.
- Focused, final tree (`focused-final.log`): `RoomClearanceClosedLegMembershipTests`, 32 tests, 0 failures, exit 0.
- Control: the far-end ulp test under `approachStepCount = 24` (`control-steps24.log`) failed with exit 1 at its assertion. The source was then restored and compared byte-identical (`control-restore.txt`).

Mutation controls. Harness `mutate.py` in the readiness directory, outside the repository. Each mutation rewrote one rule in place, ran the filtered `swift test`, parsed the last `Executed N tests` line, and restored the file from a byte backup checked with `cmp`. The filter baseline was 116 executed, 0 failures (`mutate-run-2.log`). Every mutated run executed 116 tests.

| Mutation | Rule restored | Failures | Result |
| --- | --- | --- | --- |
| M1 | mixed-sign fraction admission | 65 | caught |
| M2 | tolerance overlap guard in `projectsOntoLegExactly` | 1 | caught by the far-end overlap control |
| M3 | zero-sign origin over-rejection | 1 | caught |
| M4 | strict terminal endpoint exclusion | 30 | caught |
| M5 | ordinary terminal tolerance, anchor bypassed | 38 | caught |
| M6 | approach chord may cross within tolerance outside the closed leg | 0 | not caught (see below) |
| M7 | anchor terminal membership bypassed | 86 | caught |
| M8 | nearby station aims removed | 52 | caught |
| M9 | waypoint fallback without exact membership | 96 | caught |

All nine restored byte-identically. Run 2 used `approachStepCount = 24` and 116 tests. The final tree uses 28 and 117 tests. I did not rerun the full harness on the final tree, which takes about 50 minutes. The 28-step change and the far-end ulp test were checked separately, as recorded above.

M6 analysis. I applied the M6 text to the final-tree `RoomClearanceClosureLimits.swift` and ran a scratch probe, then deleted the probe file. The probe covered:

- apexes at 2.1 and 1.8 offset by ±1e-8 to ±1e-9 and by ±1 to ±12 representable steps, with corners at 2.5 and 2.2 (86 results);
- far-end apexes from 2.1 - 1e-12 to 2.1 + 9e-10 with corner heights 3e-8, 1e-6, 1e-5, and 1e-4 (32 results).

On the final tree, exact and M6 gave identical results at every point. With 24 steps, M6 admitted 2.1.nextDown and 2.1 - 3e-15 where exact rejected them. Those apexes lie inside the leg, so that was an exact false rejection, which the 28-step change fixed. No probed point makes M6 admit a candidate that exact membership rejects. M6 therefore survives: this suite has no discriminating control for the approach tolerance rule. I did not weaken production code to make it fail.

Final-tree gates, run after the last source and test edit:

- `swift test` (full RoomScanCore): 1103 executed, 0 failures, exit 0, 1065.9 s (`full-gate-swift.log`).
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0 (`full-gate-scaffold.log`).
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: 120 tests OK, exit 0 (`full-gate-python.log`).
- `git diff --check`: exit 0 (`full-gate-diffcheck.log`).

Provenance of `cc37b28` (the stored and computed `approachLeg` and `crossesClosedLeg` path). The prior prefix `f5c61d7e` does not reproduce. Measured this session:

- `git show --format= cc37b28 -- RoomScanCore/Sources | shasum -a 256` = `6a2aaf953f6f8454324190db08d3b07234f4799acc7f8b9529cb4e51eabce32b`.
- `git diff 4fc488d cc37b28 -- RoomScanCore/Sources | shasum -a 256` = the same hash.
- `git show --format= cc37b28 | shasum -a 256` (full commit: 12 files, 1379 insertions, 199 deletions) = `660dd08ce45312bdd2413530fb519d8b9e3a3062ec6d81a9b92afac98ed07093`.
- `git diff e3c4158 cc37b28 -- RoomScanCore/Sources | shasum -a 256` = `e52d19aa3cb749384f378bcabc76383235b3a131175112bf2678c879b9a01249`.

Historical outcomes above are unchanged.

Limits.

1. The feature text lists no short-route values at d=3e-8. The test file uses the oracle value 0.9143999900032814 for V1 at shortfall 1e-8 and records the gap. I did not force the feature text onto it.
2. Mirrored and rotated expectations kept from earlier work were not re-derived. The oracle's mirrored vertical digits equal the unmirrored digits.
3. The far-end apex exactly on the leg end (2.1) is rejected, while the origin-end analog (1.8) is accepted. Every approach probed for 2.1 crosses beyond the far end. I did not check this against an independent oracle and did not encode it as an expectation. It is an open question.
4. M6 survives, as described above.
5. The aim count rose from 24 to 28, adding about 16% more aim solves per station approach. I did not isolate its timing cost. The full suite took 1065.9 s; earlier full runs on this machine ranged from about 940 to 1150 s.
6. Evidence tier: macOS SwiftPM XCTest, RoomScanCore only. No app, PBX, Simulator, device, hosted, or professional-boundary evidence. `crossedLeg` gained an `anchor` parameter and loses only its terminal tolerance. No dependency or HostedService change.

## 2026-11-16 — ArchViz Milestone 1 closed-leg membership reconciliation (`m1-route-exact-closed-leg-membership-fix`, M6 and steps-24 controls)

Scope. This reconciliation completes the feature after the partial commit `9b56cc9`, whose entry above recorded M6 as surviving and the apex-at-2.1 case as an open question. The commit adds the independent M6 discriminator in both endpoint orders, encodes the apex-at-2.1 case as nil, adds the exact-isometry controls for the rational chord path, and records the final-tree gates. No production source changed in this commit. `RoomClearanceClosureLimits.swift` and `RoomClearanceCrosscut.swift` are byte-identical to `9b56cc9` (SHA-256 `4fa313bf1932874cc2f0bb4c1f133b682f8d09bff357cf56180035bf89096165` and `b9865a8689716d4a982a00089c06fba4a4258a9e81abf9d541797add8a79f0e7`). Those hashes were checked before the targeted mutation harness, after it, and at the full-suite run.

Test changes (`RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceClosedLegMembershipTests.swift`, 36 tests, up from 32):

- `testApproachStationBeyondTheFarEndByAToleranceStepIsRejectedInBothOrders` (new). Direct `approachLeg` on leg `(0,0)->(1,0)`, triangle `[(1,0),(1.3,-0.4),(0.5,0)]`, block `[(0.9,0.5),(0.9,0.8),(0.5,0.8),(0.5,0.5)]`, candidate `(1,0)->(0.9,0.5)` in both orders. Expects nil. The projected overlap is `[0.9,1]`, and every valid approach crosses beyond the far end.
- `testZeroSignApexExactlyAtTheFarEndHasNoPositiveOverlapAndIsRejected` (new). The apex exactly at 2.1 has no positive projected overlap, so it expects nil in both orders.
- `testZeroSignApexJustBeyondTheFarEndIsRejected` (new). The apex at `2.1.nextUp` expects nil in both orders.
- `testExactIsometriesKeepRationalChordMembership` (new). Identity, quarter and half turns, and two reflections with exact stored coordinates, each with the leg in both orientations, both endpoint orders, and non-unit or negative denominators (`1`, `-3`, `0.5`). Every expectation is unchanged.
- Reversed endpoint-order variants added to the existing zero-sign origin, far-end, and representable-step tests. The near-corner test now covers shortfalls `1e-11` and `2e-11`, in both orders, and checks that no closure candidate joins the apex to the block corner.
- `membershipCases` moved to a property shared by the existing scaled-denominator test and the new isometry test. Its cases are unchanged.

Independent oracle for the M6 discriminator. `oracle/m6_discriminator.py` (readiness directory, outside the repository) computes the chord from the triangle-edge witness at offset `s = 1666667/938666920000000` and the block-edge witness at offset `e = 1e-7`, with 80-digit `Decimal` arithmetic over the stored doubles. The crossing station is `1.00000000078125...`, which is `7.8125e-10` beyond the far end, strictly beyond `1` and inside the `1e-9` length tolerance. The script asserts both bounds and passes.

Final-tree gates, run after the last test edit:

- `swift test --filter RoomClearanceClosedLegMembershipTests`: 36 executed, 0 failures, exit 0 (`final/focused-m6-added.log`).
- `swift test` (full RoomScanCore): 1107 executed, 0 failures, exit 0, 1080.1 s (`final/full-gate-swift.log`). The partial commit reported 1103 executed. The difference is the 4 new cases.
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, `static structure passed` (`final/scaffold.log`).
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, 120 tests OK (`final/python.log`).
- `python3 -B Scripts/verify_agent_guides.py`: exit 0, 9 tracked guides, 0 findings (`final/guides.log`).
- `git diff --check`: run before the commit of this entry.

Targeted mutation controls on the final tree. Harness `mutate.py` in the readiness directory. Each mutation rewrote one rule in place, ran the filtered `swift test`, parsed the last `Executed N tests` line, and restored the source from a byte backup. The restore was checked with SHA-256 and `cmp`. Results are in `final/mutate-targeted-run.txt` and `mutation-results-final.json`.

| Control | Rule restored | Executed | Failures | Killed by | Restored byte-identically |
| --- | --- | --- | --- | --- | --- |
| baseline | none | 121 | 0 | | n/a |
| M6 | approach chord may cross within the length tolerance outside the closed leg (rounded station test restored in `crossesLeg`) | 121 | 2 | `testApproachStationBeyondTheFarEndByAToleranceStepIsRejectedInBothOrders` (both orders) | yes |
| M10 | nearby station aims halve 24 times instead of 28 | 121 | 24 | `testZeroSignApexRepresentableStepsInsideTheFarEndAreAdmitted` (12 steps, both orders) | yes |

Every mutated run executed the same count as the baseline, so none is a filter or compile failure.

Nine-mutation harness. M1 through M5 and M7 through M9 were not rerun on the final tree, as the feature contract permits. Their recorded results are from the earlier 24-step tree, in the entry above. Production code is unchanged since that run except the step count, which the targeted M10 control covers.

Provenance of `cc37b28`. The prior prefix `f5c61d7e` does not reproduce. `git rev-parse --verify f5c61d7e` fails, so no object has that prefix. Measured in this repository:

- Full hash: `cc37b2871a97a6f7e621cd1986d9573d61460c8a`.
- `git show --format= cc37b28 -- RoomScanCore/Sources | shasum -a 256` = `6a2aaf953f6f8454324190db08d3b07234f4799acc7f8b9529cb4e51eabce32b`. This equals `git diff 4fc488d cc37b28 -- RoomScanCore/Sources | shasum -a 256`.
- `git show --format= cc37b28 | shasum -a 256` (12 files, 1379 insertions, 199 deletions) = `660dd08ce45312bdd2413530fb519d8b9e3a3062ec6d81a9b92afac98ed07093`.
- `git diff e3c4158 cc37b28 -- RoomScanCore/Sources | shasum -a 256` = `e52d19aa3cb749384f378bcabc76383235b3a131175112bf2678c879b9a01249`.
- `git diff cc37b28 -- RoomScanCore/Sources | shasum -a 256` (the production change in `9b56cc9`, which this commit does not alter) = `864b7055a4b8d9d8c5404c9c26924ebea456c54aa204b81f987cd89f18f35c32`.

The historical outcomes above are unchanged. The prior `f5c61d7e` statements are not rewritten; they are superseded by these measurements.

Limits.

1. The vertical integrated controls at `d=5e-10` and `d=9e-10` are killed by ordinary terminal tolerance restoration (M5 in the earlier nine-mutation run: 38 failure lines, 32 of them in the three vertical tests `testVerticalSceneAtFiveTenthsReturnsExactInfimumsInEveryBand`, `testVerticalSceneAtNinthTenthsReturnsExactInfimumsInEveryBand`, and `testVerticalSceneReversedReturnsTheLegOriginInfimum`). In that earlier run, restoring mixed-sign fraction admission (M1) failed no vertical test. Tolerance membership (M6) failed no vertical test in the final targeted run, where its two failures are the new M6 discriminator. In these scenes the false apex chord crosses at the terminal origin, so the terminal rule decides it, not the mixed-sign rule or the approach tolerance. The feature wording "including both integrated public vertical controls" is met for the terminal rule only.
2. The M6 discriminator shows that the witness chord crosses beyond the far end, and that production returns nil. The claim that every valid approach crosses beyond the far end rests on the prior probes and on the exact production enumeration. No independent complete enumeration of approaches was built for this scene.
3. The full suite took 1080.1 s with 1107 tests. The partial commit took 1065.9 s with 1103 tests. Earlier runs of the 1071-test tree took 939.2 s and 943.5 s (`run10`, `run9`). No isolated timing run was made, and the feature contract sets no runtime cap.
4. The production-source hash check passed at three points: before the targeted harness, after it, and at the full-suite notice. A file-watch notice reported a modification to `RoomClearanceClosureLimits.swift` during the full run. Its timestamp matches the harness's byte restore, which finished before the suite started. The content and hash match `9b56cc9`.
5. Evidence tier: macOS SwiftPM XCTest, RoomScanCore only. No app, PBX, Simulator, device, hosted, or professional-boundary evidence. No dependency, HostedService, global `lineHits`, flat-family, certificate, or crossedLeg code changed.

## 2026-11-16 — ArchViz Milestone 1 anchor chord membership fix (`m1-route-anchor-chord-membership-fix`)

Scope. Round-6 scrutiny at `2886c26` found blocker M1R6-B1. A ThroughAnchor connector whose computed partner endpoint is rounded can store a chord that misses its own anchor. In the disclosed scene (`apexOffset = cornerOffset = 1e-13`, `shortfall = 1e-14`), the vertical route admitted a horizontal chord 9.992e-14 above the leg's top end. That chord set a false width of 0.9143999999999899 m, and the public result was red. The fix trusts a terminal, waypoint-fallback, or closure-limit anchor only when it lies on the applicable closed chord. An anchor the chord misses is ignored, so the chord's own endpoints decide the crossing. The precondition is `9b56cc9`. No app, PBX, dependency, HostedService, production big-number, or professional-boundary code changed.

Changes (relative to `2886c26`; uncommitted until this entry is committed).

- `RoomScanCore/Sources/RoomScanCore/RoomClearanceCrosscut.swift`, SHA-256 `f70efb43113698f6f2896de1afa3101ab43443974df72d79cbe0ab1143c079df`. `crossedLeg` calls `anchorMembership(anchor, first, second, leg:)` for terminal ends and for the waypoint fallback. That helper returns nil unless the anchor lies on the stored chord within rounding and exactly on the leg's line. An on-chord anchor outside the closed leg still returns false and does not fall through.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceClosureLimits.swift`, SHA-256 `d234ab61f6dd6fee92b2255d096227fb2beea1a3542a4640a104c285c1fe16fc`. `isApproachable` sanitizes the anchor once, after it builds the exact rational `firstChord` and `secondChord`. Only an anchor on that closed chord reaches `connectorStation` and `zeroSignStation`. The test uses exact rational endpoints, not rounded reported points.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceRationalPredicates.swift`, SHA-256 `cdad103eb901dc5aca07061e53903316e8736602336f7c52ef5ece31104b18d7`. Adds `RoomClearanceRationalPoint.isOnClosedSegmentWithinRounding`. It tries the exact closed-segment test first. Otherwise a stored point passes when its perpendicular distance from the rounded chord, and its overshoot past either end, is at most `16 * Double.ulpOfOne * scale`, where `scale` is the largest absolute coordinate, at least 1.
- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceAnchorChordMembershipTests.swift` (new), SHA-256 `f3825d4a30d66a6d3fdf1026542a18c5c6f9ea2ed08ed1f1a40598fc916f8693`, 11 tests.

Deviation from the feature wording. The feature asks for exact on-chord membership over stored doubles. An exact-only version was built and run. `full-swift-test.log` recorded 1117 executed and 91 failures, across `RoomClearanceCircleRouteTests`, `RoomClearanceRadialCircleConflictTests`, `RoomClearanceRouteSeededDifferentialTests`, and `RoomClearanceTerminalStationTests`. The cause is legitimate anchors on rounded connector or terminal chords. For example, leg `(3.0476698,1.524)->(3.048,1.524)` with anchor `(3.048,1.524)` misses its exact chord by about 1e-17 to 1e-16 m. Every such tie measured below 1e-15 m. The disclosed miss is 9.992e-14 m, about ten times the 16-ulp bound at that scale. The exact test still decides first, so an exactly on-chord anchor behaves as before.

Tests (`RoomClearanceAnchorChordMembershipTests`, 11 tests):

- `testDisclosedApexCornerSceneReturnsExactInfimumsInEveryVariantAndBand`: vertical, reversed vertical, z-mirrored at `5.3 - z`, and reversed z-mirrored, at each public threshold. Each returns the exact infimum within 2e-15 in its band. The reported enclosure brackets the exact value, and the old apex-to-corner witness is not selected in either order.
- `testOffChordTerminalAnchorDoesNotDecideTheCrossingInAnyOrder`.
- `testOffChordAnchorHasNonzeroExactOrientationWithItsChord`.
- `testOnChordTerminalAnchorDecidesTheCrossingInBothChordAndLegOrders`.
- `testOnChordAnchorOutsideTheClosedLegIsNotACrossing`.
- `testChordThatMissesTheLegEndByRoundingStillDecidesTheTerminal`: the tie case above.
- `testOffChordWaypointAnchorDoesNotAdmitTheChordInAnyOrder`.
- `testOnChordWaypointAnchorReturnsTheIncidentLeg`.
- `testDisclosedOffChordConnectorIsNotApproachedThroughTheLegOrigin`, in both endpoint orders.
- `testOffChordAnchorDoesNotApproachAnOnLineEndpointBeyondTheLegOrigin`: the closure-path control, in both endpoint orders.
- `testExactRationalConnectorThroughTheLegOriginIsApproachedWhenItsRoundedChordMissesTheAnchor`: exact orientation zero, admitted even though the rounded chord misses the anchor.

Red and green evidence.

- Red, before production edits (`red-anchor-tests.log`): 9 tests executed, 62 failures.
- Rounding-aware fix, anchor class plus the four suites named above (`rounding-5suites.log`): 47 executed, 0 failures, exit 0.
- Focused anchor class (`focused-11.log`): 11 executed, 0 failures, exit 0.
- Full RoomScanCore suite on the final tree: 1118 executed, 0 failures, exit 0, 1069.2 s (`full-swift-test-final.log`).

Mutation controls. Each control restored one rule in place on the 10-test tree, ran the filtered test, and restored the file byte-for-byte. Logs are in the readiness directory, outside the repository.

| Control | Rule restored | Executed | Failures | Killed by | Restored byte-identically |
| --- | --- | --- | --- | --- | --- |
| Baseline (`green-fixed-10.log`) | none | 10 | 0 | n/a | n/a |
| C1 (`mut2-crossedleg-prefix.log`) | HEAD `crossedLeg`, anchor used unconditionally | 10 | 62 | matrix test 56, terminal test 4, waypoint test 2 | yes |
| C2 (`mut2-closure-raw.log`) | raw anchor in `ClosureLimits`, ordinary guard kept | 10 | 2 | `testOffChordAnchorDoesNotApproachAnOnLineEndpointBeyondTheLegOrigin`, both orders | yes |

C1 and C2 ran before the tie-control test was added, so the baseline is 10 tests. The final tree has 11, and the full run covers all of them.

Public matrix finding. The feature expected the raw closure-path anchor to fail the public matrix with the ordinary guard kept. It does not. In the disclosed scene the connector's stored chord is horizontal, so the `alongFirst != alongSecond` guard in `isApproachable` returns false before it reads the anchor. The public matrix stays green under C2. Only the direct on-line endpoint control catches that mutation.

Final-tree gates (after the last source and test edit; logs are in `room-scanner-archviz-readiness/m1-route-anchor-chord-membership-fix/logs/`, outside the repository):

- `swift test`: 1118 executed, 0 failures, exit 0, 1069.2 s (`full-swift-test-final.log`).
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, `static structure passed` (`final-scaffold.log`).
- `python3 -B Scripts/verify_agent_guides.py`: PASS, 9 tracked guides, 0 findings, exit 0 (`final-guides.log`).
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: 120 tests OK, exit 0 (`final-python.log`).
- `git diff --check`: exit 0 (`final-diff-check.log`).

Limits.

1. The chord test uses a rounding bound, not the exact-only wording of the feature. At coordinates near 2.6 the bound is about 9.3e-15 m, so a genuine off-chord offset below that would still count as on the chord. The disclosed 9.992e-14 m miss is well outside it. No control tests the bound's edge.
2. The public matrix does not catch the closure-path mutation. Only the direct control does (see above).
3. C1 and C2 ran on the 10-test tree, before the tie-control test was added.
4. Evidence tier: macOS SwiftPM XCTest, RoomScanCore only. No app, PBX, Simulator, device, hosted, or professional-boundary evidence. No dependency, HostedService, `connector(through:)`, ThroughAnchor filter, length certification, global `lineHits`, or flat-family change.
5. Full-suite runtime: 1069.2 s for 1118 tests. The feature sets no runtime cap.

## 2026-11-17 — ArchViz Milestone 1 anchor chord membership fix, round 2 (`m1-route-anchor-chord-membership-fix`)

Scope. Round-6 scrutiny at `2886c26` found blocker M1R6-B1. Commit `4a49d21` answered it with a 16-ulp fallback in anchor membership. Independent review shows that fallback admits a false terminal crossing. With chord `(0,0)->(1,0)`, anchor `(0.5, 8 ulp)`, and leg `(0.5, 8 ulp)->(0.5, 1)`, a trusted anchor returns a crossing. Exact unanchored terminal membership returns nil. This round removes every distance, projection, and ulp allowance. Legitimate construction ties are kept by proof, not by tolerance. The precondition is `4a49d21`, which stays unaccepted. No app, PBX, dependency, HostedService, Milestone 6, production big-number, or professional-boundary code changed.

Design. An anchor now carries a proof of its chord (`RoomClearanceAnchorProof`):

- `.reported`: the anchor is an exact stored-double point on the stored chord (`isOnClosedSegment`).
- `.rational(first:second:)`: the anchor lies on the exact original rational closed chord. Non-unit and negative denominators are covered.
- `.constructedLine`: the anchor was built on the exact construction direction, and an exact original-parameter closed-interval certificate places it on the original endpoint chord. A bare line or an `isConstructed` flag is not enough.

Proofs are issued conservatively. A polygon/polygon ThroughAnchor with an authoritative endpoint may recover its opposite-ray partner exactly and then use `.rational`. Otherwise it uses `.reported`. A mixed storedVertex+computed ThroughAnchor never receives `.constructedLine`. Interior stationary, perpendicular, vertex-ray, and algebraic circle constructions may use `.constructedLine`. Rounded circle roots never produce rational provenance. Proof reaches `crossedLeg` and `ClosureLimits` only when endpoint resolution keeps the endpoints. Raw-point wrappers always use `.reported`. `certificateMargin` gains no authority.

Changes (uncommitted until this entry is committed; SHA-256 prefixes shown).

- `RoomScanCore/Sources/RoomScanCore/RoomClearanceAnchorProof.swift` (new), `33753e46…`. The proof enum, exact construction direction, line certificate, certified chord and anchor, and exact line-side helpers.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceCrosscut.swift`, `2b11ebaf…`. Certified anchor issuance, `crossedLeg(certifiedAnchor:)`, the raw-point wrapper, `throughAnchorLine`, and `circleEdgeLine`. Membership is checked against the stored chord.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceClosureLimits.swift`, `da8c149d…`. `sanitizedChordAnchor` checks the anchor once against the exact rational closed chord, before `connectorStation` and `zeroSignStation`.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceRationalPredicates.swift`, `955104f3…`. `isOnClosedSegmentWithinRounding` is removed, along with every ulp or distance allowance.
- `RoomScanCore/Sources/RoomScanCore/RoomClearanceThroughAnchor.swift`, `ad505568…`, and `RoomClearanceCircleAnchor.swift`, `86b1dd29…`. Candidates carry endpoint records and edge parameters. Candidate values and the approximate ThroughAnchor filter are unchanged.
- `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceAnchorChordMembershipTests.swift`, `3841982b…`, now 15 tests. `RoomScanCore/Tests/RoomScanCoreTests/RoomClearanceConstructedLineProofTests.swift` (new), `c3b28d86…`, 5 tests. `RoomClearanceAnchoredEndpointAccuracyTests.swift` and `RoomClearanceRationalProvenanceTests.swift` were updated for the candidate type and `.reported`. They gained no assertions.

Tests added or changed.

`RoomClearanceAnchorChordMembershipTests` (15 tests). The 11 tests from `4a49d21` remain. Their assertions are unchanged, except the tie case below.

- `testChordThatMissesTheLegEndByRoundingStillDecidesTheTerminalWithItsExactProof`: renamed from `...StillDecidesTheTerminal`. It now supplies valid exact endpoint records, so the proof is explicit rather than assumed.
- `testAdversarialChordAnchoredEightUlpsOffIsNotACrossingInAnyOrder`: the 8-ulp adversarial control, in both chord orders and both leg orders. Exact orientation is nonzero, `crossedLeg` returns nil, and the unanchored terminal control stays nil.
- `testAdversarialChordAnchorIsNotRetainedByTheClosureLimitPath`: the closure path does not keep the false anchor. The sanitizer returns nil, and a just-on-chord anchor is kept.
- `testTiltedAdversarialChordAnchorIsNotRetainedByTheClosureLimitPath`: chord `(0,0)->(1,1)`, anchor `(0.5, 0.5 + 8 ulp)`. It was added because a horizontal chord is rejected by `alongFirst != alongSecond` before the anchor is read, so the horizontal case alone cannot test the sanitizer.
- `testJustOnChordAnchorAtTheLegOriginIsACrossingInBothChordOrders`: positive control for an anchor just on the chord at the leg origin.

`RoomClearanceConstructedLineProofTests` (5 tests, new).

- `testCircleEdgeConstructedLineDecidesTheStationCrossingInEveryOrder`: positive control for a circle/edge constructed line, in both orders.
- `testThroughAnchorConstructedLineDecidesTheTerminalCrossingInEveryOrder`: positive control for a ThroughAnchor constructed line, in endpoint and leg orders.
- `testMixedStoredAndComputedThroughAnchorNeverReceivesAConstructedLine`: a mixed stored and computed ThroughAnchor receives no line proof. Its exact partner lies on the opposite ray and in the closed edge.
- `testSameLineProofOutsideTheOriginalChordIsRejected`: an anchor on the same line but outside the original closed interval gets no proof.
- `testReboundEndpointWithdrawsTheConstructedLineProof`: the proof is withdrawn when an endpoint is replaced.

The disclosed scene test, `testDisclosedApexCornerSceneReturnsExactInfimumsInEveryVariantAndBand`, asserts minimumCompliant 0.9144000000000898, warning 1.06680000000009, and optimal 1.21920000000009. It checks each value at 2e-15 in the four variants, across three bands (twelve cases).

Red and development evidence.

- Red control against `4a49d21` (`red-adversarial-4a49d21.log`): the adversarial controls ran 13 tests with 4 failures. The 16-ulp fallback admits the false crossing.
- Two earlier development runs had failures, `green-chord-1.log` (2 failures) and `green-constructed-2.log` (2 failures). They were fixed before the final tree.

Mutation controls. `run_mutations.py` in the readiness directory applied each control in place to a byte-verified snapshot of the final tree. It ran the filtered tests, restored the file, and checked the restored bytes. Baselines: the anchor, constructed-line, endpoint-accuracy, provenance, and closure-limit classes (`mut-r3-baseline-FA.log`), 58 executed, 0 failures. The same classes plus circle-route, radial-conflict, terminal-station, and seeded-differential classes (`mut-r3-baseline-FB.log`), 95 executed, 0 failures. The failure count is the XCTest total of failure reports, so one test with several failed assertions counts more than once.

| Control | Rule changed | Executed | Failures | Failing tests | Restored byte-identically |
| --- | --- | --- | --- | --- | --- |
| M1 | `crossedLeg` uses the anchor without proof | 58 | 16 | adversarial 8-ulp, rounded-miss terminal, off-chord terminal, off-chord waypoint, circle-edge proof, same-line proof | yes |
| M2 | `ClosureLimits` uses the raw anchor | 58 | 2 | `testOffChordAnchorDoesNotApproachAnOnLineEndpointBeyondTheLegOrigin` (both orders) | yes |
| M3a | 16-ulp allowance in `crossedLeg` | 58 | 10 | adversarial 8-ulp, rounded-miss terminal, circle-edge, same-line | yes |
| M3b | allowance in the `ClosureLimits` sanitizer | 58 | 3 | adversarial closure path, tilted closure path | yes |
| M4 | every proof downgraded to `.reported` | 95 | 97 | 11 tests: disclosed matrix, exact-rational through-anchor, two circle-route, circle-edge, through-anchor, rebound, same-line, radial conflict, seeded differential, terminal station | yes |
| M4b | no constructed-line proof issued | 58 | 4 | circle-edge, through-anchor, rebound, same-line | yes |
| M5 | constructed line granted to a mixed ThroughAnchor (interior guard relaxed) | 58 | 1 | `testMixedStoredAndComputedThroughAnchorNeverReceivesAConstructedLine` | yes |
| M5b | constructed line granted to every ThroughAnchor candidate (guard reduced to finiteness), including the mixed candidate | 58 | 1 | `testMixedStoredAndComputedThroughAnchorNeverReceivesAConstructedLine` only; the public disclosed matrix stays green | yes |
| M6 | proof not withdrawn after endpoint replacement (chord-binding check removed) | 58 | 1 | `testReboundEndpointWithdrawsTheConstructedLineProof` | yes |
| M7 | closed-interval certificate omitted | 58 | 4 | `testSameLineProofOutsideTheOriginalChordIsRejected` | yes |

Every mutated run executed the same count as its baseline, so none is a filter or compile failure. Each mutated run exited 1 with failures, as expected. The restored file matched its snapshot byte for byte in every case.

Earlier driver runs. The first run (`mutation-results.json`) used a 56-test baseline, before the tilted and mixed controls existed. There M3b and M5 recorded 0 failures, so they survived. The controls above were added, and the driver then ran on the final tree. A second run (`mutation-results-r2.json`) stopped at its baseline, because the mixed-control geometry produced no candidate, so no mutation ran. That geometry was corrected, and the third run (`mutation-results-r3.json`) is the valid one. Its results are in the table.

Added control run. A fourth driver run (`mutation-results-r4.json`, logs `mut-r4-*`) reran both baselines on the final tree and applied M5b. Baselines: FA 58 executed, 0 failures; FB 95 executed, 0 failures. M5b: 58 executed, 1 failure, restored byte-identically. The contract's expectation that M5b fails the public disclosed matrix is not met. See limit 7.

Final-tree gates (after the last source and test edit; logs are in the readiness `logs/` directory, outside the repository):

- `swift test` (full RoomScanCore, no pipe): 1127 executed, 0 failures, exit 0, 1097.3 s (`full-swift-test-r3.log`, XCTest summary at lines 2580 to 2582). The disclosed-scene test and the seeded differential test pass.
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, `static structure passed` (`final-r3-scaffold.log`).
- `python3 -B Scripts/verify_agent_guides.py`: PASS, 9 tracked guides, 0 findings, exit 0 (`final-r3-guides.log`).
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: 120 tests OK, exit 0 (`final-r3-python.log`).
- `git diff --check`: exit 0 (`final-r3-diff-check.log`).
- Rerun after this entry was appended (the only later change is the log text): scaffold exit 0 (`post-log-scaffold.log`), Python 120 tests OK exit 0 (`post-log-python.log`), `git diff --check` exit 0 (`post-log-diff-check.log`).

Limits.

1. The public matrix does not catch M2. The disclosed horizontal chord is rejected by `alongFirst != alongSecond` before the anchor is read. Only the direct on-line endpoint control catches M2. The tilted closure control covers the sanitizer for a non-horizontal chord.
2. M3b and M5 survived the first driver run. Their controls were strengthened and the full driver run was repeated on the final tree. The earlier survivors are recorded here rather than removed.
3. Per-scene provenance was not traced for seeded scenes 4, 8, 10, and 15. The aggregated seeded differential test passes against its independent oracle, and M4 shows the test depends on proof.
4. The exact-only experiment from the `4a49d21` round (91 failures) is not repeated here. The approach it tested is not the final fix.
5. Evidence tier: macOS SwiftPM XCTest, RoomScanCore only. No app, PBX, Simulator, device, hosted, or professional-boundary evidence. No dependency, HostedService, Milestone 6, `connector(through:)`, approximate ThroughAnchor filter, length certification, global `lineHits`, or flat-family code changed.
6. Full-suite runtime: 1097.3 s for 1127 tests. The feature sets no runtime cap.
7. Public matrix and the mixed grant. The contract expects that granting `.constructedLine` to the disclosed mixed stored/computed ThroughAnchor fails the public disclosed matrix. M5b shows that is not the case. The matrix stays green (`testDisclosedApexCornerSceneReturnsExactInfimumsInEveryVariantAndBand` is not in the failure list), so the disclosed answers do not depend on that proof. Only the mixed unit control catches the grant. I did not add a control that forces the matrix red, because the matrix asserts the exact infimums and they still hold under the grant.

## 2026-11-17, Milestone 1 user-testing Core checkpoint

Scope: production tree `1483779`, followed by three test-only files, with no production,
dependency, PBX, fixture, hosted, or professional-boundary changes. This is not
Milestone 1 acceptance. Six serial flow validators assessed all 30 `VAL-CORE-*`
assertions through their designated real Core/store XCTest surfaces.

Environment: macOS 26.3.1 (a), build 25D771280a; Xcode 26.3 (17C529);
Apple Swift 6.2.4; iOS/Simulator SDK 26.2 and installed iOS runtime 26.3.1.
Only one native validator ran at a time. All generated output is under
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/user-testing-m1-r1-53efc3b5/`.
The original four untracked specification/guide inputs were preserved.

Existing checks and fresh results:

- Initial complete `swift test --scratch-path <round-root>/core-build`: 1,127 tests,
  zero failures/skips; 1,098.525 XCTest seconds, 1,134.811 wall seconds, 32.70-second
  fresh build (`swift-test.log`). Existing suites also ran in focused flow groups.
- Final complete `/usr/bin/time -p swift test --scratch-path <round-root>/core-build`
  after all new tests: 1,138 tests, zero failures/skips, exit 0; 1,105.613 XCTest
  seconds and 1,107.86 wall seconds (`swift-test-final.log`).
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, `static structure passed`,
  248.99 wall seconds (`scaffold.log`). A prior ancillary 60-second flow attempt
  timed out without a result; it is not passing evidence.
- `python3 -B Scripts/verify_agent_guides.py`: exit 0; 9 guides, 57 recognized
  commands, 3 links, 45 references, zero findings (`guides.log`).
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0; 120 tests
  in 38.404 seconds, OK (`python-tests.log`). Simulator selector self-test passed.
- Fresh Xcode package resolution passed in 8.61 seconds. The unsigned generic iOS
  build passed in 35.84 seconds and the current Slice 6 compiled-app inspector
  passed, including its forbidden-marker control. One shared Simulator
  `build-for-testing` passed in 38.32 seconds (`resolve-packages.log`,
  `unsigned-build.log`, `compiled-app-inspection.json`, `build-for-testing.log`).
- The app/test build retains existing Swift 6-mode migration, unused-result and
  AppIntents metadata warnings. No warning was hidden by changing compiler options.
  There is no configured native lint command.

New validation-only tests, all passing on their first execution:

- `RoomClearanceContractCoverageTests.swift`: six methods and 24 final runtime
  snapshots cover angled fixture route IDs, all three turning-location matrices,
  a non-axis verification bench at exact 42/48-inch minima and positive/negative
  neighbors, and clear/colliding single/double refrigerator sweeps. Final focused
  run: six passed, 7.293 XCTest seconds / 11.588 wall seconds.
- `RoomArchitecturalTransientContractTests.swift`: four methods exercise actual
  unit, layer-visibility, camera/navigation and discard APIs against reloaded
  head/history/scene/package bytes, with 36 unchanged-state rows and two explicit
  Save controls. Final focused filter, including three existing callback/camera
  methods: seven passed in 0.507 XCTest seconds / 3.90 wall seconds.
- `RoomArchitecturalTracedOpeningContractTests.swift`: one method checks calibrated
  wall/opening coordinates, one expected-head child, immutable parent bytes,
  discard, invalid placement and stale rejection. One passed in 0.072 XCTest
  seconds / 5.98 wall seconds. The derived width is `0.9144000000000001 m`,
  checked against the independent `0.9144 m` oracle at `1e-12 m`, not claimed
  bit-exact. Opaque UTF-8 underlay carriers are not app-decoded media.

Contract outcome at this checkpoint: 26 pass, one fail, three blocked.

- `VAL-CORE-012` fails its explicit content-addressing clause: the existing store
  has immutable caller-ID-addressed revision directories and expected-head
  compare-and-swap, not digest-addressed revision content. Its CAS, manifest-last
  and reader-consistency controls pass; those do not waive the separate clause.
- `VAL-CORE-007` and `VAL-CORE-009` remain blocked on the unavailable app
  PDF/PNG/JPEG underlay decoder/import and explicit non-LiDAR authoring
  capability/guidance boundary. The available Core calibration/traced-opening
  operations pass and are not substituted for the missing app adapter.
- `VAL-CORE-015` remains blocked on unavailable architectural ghost, session laser,
  Studio selection/overlay and in-progress gesture/session cancellation controls.
  Actual existing Core transient APIs pass; legacy viewer layers are not relabeled
  as the missing Studio functionality.

The seeded route oracles retain six logarithmic-shallow, five near-alignment and
one seeded inconclusive cases. These are explicit evidence limits, not XCTest
failures/skips or independently established passes for those cases. No historical
mutation was rerun or relabeled fresh. Full iPhone/iPad scheme and attachment
results are recorded in a subsequent dated checkpoint, not inferred here from
the successful builds. Physical-device, LiDAR, provider, performance and
third-party-consumer approval remain outside this evidence tier.

## 2026-11-17, Milestone 1 user-testing device and handoff checkpoint

Continuation of the Core checkpoint above, using the same external round root
and shared test build. This round is **not accepted**: 26 contract assertions pass,
`VAL-CORE-012` fails, and `VAL-CORE-007`, `VAL-CORE-009` and `VAL-CORE-015`
remain blocked. No contract or production behavior was changed to obtain a pass.

The full, unfiltered iPhone 17 Pro scheme on dynamically selected iOS Simulator
26.3.1 (23D8133) passed, exit 0. Exact flags below use `$iphone_destination` for
the selector's discovered destination and `$round_root` for the external evidence
root already recorded above:

```sh
/usr/bin/time -p xcodebuild -project RoomScanStudio.xcodeproj \
  -scheme RoomScanStudio -destination "$iphone_destination" \
  -derivedDataPath "$round_root/xcode-derived" \
  -resultBundlePath "$round_root/iphone.xcresult" \
  -parallel-testing-enabled NO -collect-test-diagnostics never \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO test-without-building
```

- A 9,000-second command budget was used, without test filters. Wall time was
  4,435.63 seconds. App XCTest: 354 passed in 328.584 seconds. XCUITest:
  58 total, 57 passed, one skipped, zero failed, in 4,051.968 seconds.
- Overall result: 412 total, 411 passed, zero failed, one accepted conditional
  `testTrashIncreaseContrastKeepsListOrderAndDetailLegible` skip because Increase
  Contrast was off. This is not fresh Increase Contrast visual evidence.
- `testEditorSaveCreatesOneEditAndCancelLeavesHeadUnchanged` passed through the
  actual legacy editor UI. Guest launch/composition and local scan/save/view/edit/
  export/import boundary tests also passed. These do not prove the missing
  architectural transient controllers or media-import adapter.
- Raw evidence: `iphone-test.log`, `iphone.xcresult`, `iphone-summary.json` and
  `iphone-tests.json`. Attachment export retained 285 attachments across 78 test
  entries in `iphone-attachments/manifest.json`.
- The first attachment export exited 64 when parallel `xcresulttool` operations
  raced to materialize `database.sqlite3`. A serial export retry exited 0.
  Both logs are retained. This was export-tool setup friction, not a failed test.
  Future summary/tree/export operations against one result bundle must be serial.
- Actual visual review covered ten original PNG attachments, plus three original
  accessibility order/frame text attachments. Exact manifest bindings and
  observations are in `iphone-attachment-review.json`. Reviewed states include
  default/accessibility semantic view, quality coaching/review, XXXL Trash and
  backup controls, dark Trash detail, and numbered end-to-end steps 07 and 18.
  Recorded filter/backup targets exceed 44 by 44 points; the Trash detail order is
  banner, Restore, Delete. Frames come from separately scrolled states, not a
  claim that all content is visible at once.
- Visual limitations remain explicit: accessibility-size semantic strips show
  partial off-viewport labels, and very large coaching text extends under the
  navigation area. Existing reachability tests do not establish unobstructed
  all-content layout, numeric contrast conformance, or a manual VoiceOver pass.
  These are existing legacy surfaces, not future architectural Studio UI.

The iPad lane and its attachment review were **not started** after the host's
low-disk stop-writers warning (93% full, approximately 15.7 GB free). No alternate
host is available to this worker. The complete two-family milestone gate remains
incomplete and must resume on a suitable host; historical iPad results are not
substituted. No unrelated artifacts, caches, user files or Simulators were
deleted. Both mission-owned Simulators were confirmed Shutdown at handoff.

The existing `python3 -B Scripts/verify_slice4_static_controls.py` additionally
passed both guest-network and structured-secret scanner positive controls,
exit 0. Its unsafe URLSession input is injected in memory; no production file
was mutated. No service, account, port or browser session was needed.
The mission synthesis and validation state retain all four non-passing contract
outcomes. Physical-device, real-provider, sharing-consumer, hardware-rendering,
performance and release approval remain unverified.

## 2026-11-18, Milestone 1 corrected Core/store user-testing checkpoint

This is a dated reconciliation, not a rewrite of the raw November 17 outcome.
The orchestrator's independent source-document reviews removed agent-added
app/UI and digest-naming clauses from `VAL-CORE-007`, `VAL-CORE-009`,
`VAL-CORE-012`, and `VAL-CORE-015`. App media decoding/import/guidance and
Studio ghost, laser, overlay, selection and gesture behavior retain their later
Milestone 3/4 assertions. Revision/staging identifiers remain opaque. No
production storage rewrite or acceptance waiver was implemented.

At implementation/test HEAD `402aa7f`, one serial flow freshly executed 44
existing Core/store XCTest methods, all passed, zero failures/skips. It wrote
no repository source, tests, fixtures, PBX, or dependencies. The commands below
ran from the worktree with a fresh external `--scratch-path` at
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/user-testing-m1-r2-a932d4db/core-build`.
Evidence is under that same round root's `corrected-core/`:

- Calibration/authoring filter
  `RoomArchitecturalUnderlayTests|LocalRoomProjectStoreBlueprintTests|RoomArchitecturalTracedOpeningContractTests`:
  24 passed, exit 0, 0.607 XCTest seconds / 41.00 wall seconds, including a
  36.44-second fresh build (`01-calibration-authoring.log`).
- Focused expected-head CAS, staged-reader/fault, declared evidence-digest,
  same-process transaction and registration controls: 13 passed, exit 0,
  1.264 XCTest seconds / 2.09 wall seconds (`02-cas-integrity.log`).
- `RoomArchitecturalTransientContractTests` and existing duplicate/concurrent
  completion plus explicit-camera-save controls: seven passed, exit 0,
  0.531 XCTest seconds / 1.17 wall seconds (`03-transient-granularity.log`).

All four corrected assertions now pass through real Core/store APIs. PDF,
PNG and JPEG calibration residuals were respectively `(0,0)`,
`(0,4.440892098500626e-16)` and `(0,0)` meters, within the existing `1e-12 m`
mapping oracle; the PNG mapping is not claimed bit-exact. All source kinds
round-trip through the Core scene codec; actual staged store resources use
opaque PNG/JPEG-named synthetic carriers, not decodable media. Freehand and
calibrated tracing independently create capture-free scenes, and the traced
opening test checks canonical geometry, immutable parent bytes, discard,
invalid-host and stale-head outcomes.

The real store tests confirm complete-child staged promotion, manifest-last
ordering, unchanged parents/evidence, stale rejection, and consistent locked
readers. This is same-process store-lock evidence, not distributed or
cross-process safety. Actual Core unit/navigation/visibility/discard operations
preserve head/history/scene/package bytes. An explicit named-camera Save creates
one child; sequential and four-way concurrent callbacks create no duplicate.
Legacy viewer visibility is not relabeled as Studio ghost state or laser tape.
The existing deprecated-delete and unused-result compiler warnings remain.

The detailed method/input/negative-control report is the mission artifact
`validation/milestone-1/user-testing/flows/corrected-core-r2-a932d4db.json`;
runtime observations and exact commands are retained in the external evidence
directory. No new tests or source mutations were written/run this round.
The prior 26 unaffected assertion passes, complete 1,138-test Core gate,
non-device native gate and full iPhone 412-total/411-pass/one-accepted-skip lane
remain explicitly reused, not newly executed. The raw 26/1/3 round-1 report
remains unchanged as `synthesis-round-1.json`, with all six original flow reports.

The full fresh iPad lane and attachment review remain mandatory and are not
claimed by this Core checkpoint. Disk is restored (36 GiB free at startup),
but fresh discovery unexpectedly found no installed Simulator runtime or
devices. The preserved shared test build is valid and unfiltered; runtime
restoration and the actual device-lane outcome are recorded separately.

## 2026-11-18, Milestone 1 resumed iPad gate infrastructure blocker

The fresh full iPad scheme was **not invoked** and no iPad result or attachment
review is claimed. This is an infrastructure blocker, not a failing product
test. The corrected Core/store checkpoint above remains valid: all 30 Core
assertions pass, four freshly reevaluated and 26 reused. Milestone 1 user
testing still cannot be accepted because its required two-family gate is
incomplete.

- Fresh `python3 -B Scripts/select_simulators.py --github-output <round-root>/simulators.txt`
  exited 2: no available iOS runtime contains both an iPhone and an iPad.
  `xcrun simctl list devices --json` returned `{"devices":{}}`;
  `xcrun simctl list runtimes --json` returned `{"runtimes":[]}`; and
  `xcrun simctl runtime list --json` returned `{}` (all three commands exit 0).
  Xcode remains 26.3 (17C529), with iOS/Simulator 26.2 SDKs. Those SDKs do not
  supply the missing bootable runtime. No usable local runtime image remained
  in the inspected CoreSimulator image/profile/volume locations.
- The preserved round-1 shared build passed a new bounded plist/Mach-O/source
  compatibility check (`shared-build-check.json`, exit 0). Both complete scheme
  test targets remain unskipped, there are no filters, all host/test arm64
  executables exist, and relevant source/test/PBX/configuration/package inputs
  are unchanged. This does not prove a test executed.
- The coordinator attempted the official
  `xcodebuild -downloadPlatform iOS -buildVersion 26.3.1 -architectureVariant arm64`.
  It found the correct 23D8133 image (8.39 GB). At
  `2026-11-18T00:23:26.438Z`, the host issued a new stop-writers directive at
  85% capacity, 33.6 GB free. The owned download process tree was stopped with
  SIGTERM; the automatic terminal event confirms that signal. Last retained
  progress was 20.8%, 1.75 GB. `runtime-restore.log` is diagnostic-only, not an
  installed runtime or a native test result.
- No new native lane or agent was started after that directive. No unrelated
  output, cache, user file or Simulator was deleted. No Simulator was created
  or booted, and no browser, account, service or listening port was used.
  Final process observation found no owned native writer. All six existing
  protected-input hashes still matched.

The mission report `flows/ipad-gate-r2-a932d4db.json` retains command outcomes
and source tool-log bindings; `synthesis.json` reports an incomplete native
gate without changing the preserved raw round-1 26/1/3 report or its iPhone
attachments. The next coordinator needs an explicitly suitable host, a
bootable runtime and dynamically selected iPad, then the complete unfiltered
scheme with at least 6,000 seconds (planned 9,000), serial testing and serial
`xcresulttool` operations, followed by actual attachment review. Neither the
planned command nor historical iPad results count as execution. No app-media,
Studio-controller, physical-device, performance or release approval is added.

## 2026-11-18, Milestone 1 full iPad Simulator user-testing gate

The missing runtime blocker recorded above is resolved for this run. The
fresh, unfiltered `RoomScanStudio` scheme on the dynamically selected iPad
(A16) passed: **412 total, 411 passed, zero failed, one accepted conditional
skip** (`testTrashIncreaseContrastKeepsListOrderAndDetailLegible`, system
Increase Contrast off). `RoomScanStudioTests` passed all 354 tests; the
58-case `RoomScanStudioUITests` target had 57 passes and the one skip. The
command exited 0 in 4,299.81 seconds with a 6,900-second lane limit. All
412 case identifiers and outcomes match the retained full iPhone run.

- Host: macOS 26.3.1 (a), Xcode 26.3 (17C529), iOS Simulator SDK 26.2,
  bootable arm64 runtime iOS 26.3.1 (23D8133). The selector found both
  mission-owned families; both began and ended Shutdown. The only device
  used this round was the selected iPad.
- The existing round-1 shared Simulator build was reused, not rebuilt.
  Preflight checked for app, test, package and configuration input drift.
  The retained unfiltered `.xctestrun` and all four arm64 app/test host and
  bundle executable SHA-256 values matched before and after the run.
- The user-approved capacity floors were 40 GB for macOS important use
  (`NSURLVolumeAvailableCapacityForImportantUsageKey`) and 10 GiB of raw
  `df` availability. Immediately before invocation both readings were
  60.212 GB and 17.740 GiB. Minima during the monitored lane and teardown
  were 53.625 GB and 10.802 GiB respectively (145 samples); all serial
  result extraction readings also stayed above both floors.

For the commands below, `EVIDENCE_ROOT` is the external directory
`/Users/philipnora/room-scanner/room-scanner-archviz-readiness/user-testing-m1-r3-8baefba0`.
`SHARED_DERIVED` is the retained round-1 `xcode-derived` under the same
readiness parent in `user-testing-m1-r1-53efc3b5`. `ipad_destination` is the
selector value from `simulators.txt`, not a hardcoded destination.

```sh
python3 -B Scripts/select_simulators.py --github-output "$EVIDENCE_ROOT/simulators.txt"
xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "$ipad_destination" -derivedDataPath "$SHARED_DERIVED" \
  -resultBundlePath "$EVIDENCE_ROOT/ipad.xcresult" \
  -parallel-testing-enabled NO -collect-test-diagnostics never \
  -disableAutomaticPackageResolution -skipPackageUpdates \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO test-without-building
xcrun xcresulttool get test-results summary --path "$EVIDENCE_ROOT/ipad.xcresult"
xcrun xcresulttool get test-results tests --path "$EVIDENCE_ROOT/ipad.xcresult"
xcrun xcresulttool export attachments --path "$EVIDENCE_ROOT/ipad.xcresult" \
  --output-path "$EVIDENCE_ROOT/ipad-attachments"
```

All three `xcresulttool` operations completed serially, exit 0. Retained
evidence includes `ipad-test.log`, `ipad-summary.json`, `ipad-tests.json`,
`ipad-execution.json`, `ipad-capacity.ndjson` and the raw result bundle and
attachment manifest (285 exports from 78 test entries). The review in
`ipad-attachment-review.json` binds ten actual PNGs and three actual hierarchy
and frame texts to named XCTest attachments. At accessibility XXXL the Trash
banner, Restore and Delete now appear in that order on iPad; the recorded
Trash and fake-backup action and filter targets exceed 44 × 44 pt. The
horizontal semantic picker is partly off-viewport, large coaching text
extends under navigation, and the fake backup pending-deletion button is
partly clipped at the bottom of the captured sheet. Hittability passes do not
establish full simultaneous visibility, manual VoiceOver or measured
contrast. No enabled Increase Contrast screenshot was produced.

The Milestone 1 user-testing gate is complete. All 30 mapped Core assertions
remain passed using existing evidence (26 unaffected round-1 passes and four
corrected Core/store passes from round 2). The complete Core, non-device
checks and the full iPhone run and attachment review were not rerun.
`synthesis-round-1.json` (raw 26/1/3) and `synthesis-round-2.json` (iPad
blocked) are preserved. This closes only the local Milestone 1 user-testing
gate, not later Studio, regulatory, physical-device, live CloudKit, consumer
sharing, performance or release gates. No app or test source changed.

## 2026-11-18, ArchViz Milestone 2 CC0 resource library (`m2-cc0-resource-integration`)

Scope: 55 bundled CC0 files under `RoomScanStudio/Resources/ArchViz/` (16 texture sets: 21 albedo, 16 normal, 16 roughness; and 5 daylight HDRIs). The manifest `ArchVizResourceManifest.json` lists 58 records (53 unique files plus 5 HDRI alias records), 20 named finishes, and the five HDRI presets. The app loads these through `ArchVizResourceCatalog`, which checks byte count and SHA-256 before decoding. RoomScanCore is unchanged.

Commands and results (run from the worktree root; simulator chosen by `Scripts/select_simulators.py`, no UDID hardcoded):

- `python3 -B Scripts/verify_archviz_resources.py`: exit 0, "ArchViz resource library passed".
- `python3 -B -m unittest Scripts.test_verify_archviz_resources -v`: 29 tests, OK. Positive and negative controls cover missing or altered license, renamed epoxy/quartz proxy, exact-match claim, missing proxy label, UV mismatch, digest drift, missing, truncated, altered, or unreferenced files, missing PBX membership for resources, app source, or test source, unbundled Core reference, HDRI case drift, duplicate HDRI digest, network token in app catalog sources, dependency omission, and compiled-app inventory.
- Decode matrix (`decode-matrix.json`, kept in the readiness directory): 58 of 58 records decoded, 0 failures, no unreferenced or missing files. Total record bytes 52,756,263; the alias records count the same files twice, so unique bytes are 49,629,295.
- `swift test`: exit 0. Executed 1351 tests, 0 failures.
- `xcodebuild ... -scheme RoomScanStudio -destination 'platform=iOS Simulator,id=<iPhone selected by Scripts/select_simulators.py, runtime iOS 26.3>' -only-testing:RoomScanStudioTests/ArchVizResourceLibraryTests ... test`: first run exit 65, 9 of 9 failed with `manifestUnreadable`. The Swift `physicalScale` model required meter fields that HDRI environment records do not carry. The model now makes scale fields optional, and the tests check meters for surfaces and `kind == "environment"` for HDRIs. Rerun: exit 0, 9 of 9 passed. The cases cover manifest CC0 and byte checks, the 20-finish inventory and UV scale, Core-referenced IDs, decode of all 48 texture files at declared dimensions and channels, five distinct HDRIs matched against an independent Python RGBE oracle, and typed failures for an unknown ID, a missing file, a truncated file, and a same-size altered file.
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, static structure passed.
- Unsigned generic iOS build (`-sdk iphoneos -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build`, external derived data): exit 0, BUILD SUCCEEDED, 0 `error:` lines.
- Compiled bundle (`verify_archviz_resources.py --compiled-app <RoomScanStudio.app> --report compiled-inventory.json`): exit 0. 55 compiled files; every digest matches its reviewed file. Unique bytes 49,629,295 (47.33 MiB) against the approximate 97 MiB budget target. The target is not a threshold.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: 149 tests, OK.
- `git diff --check`: exit 0.

Evidence tier: local source checks, decode, Simulator XCTest, unsigned build, and compiled-bundle inspection. No physical device, Quick Look, or on-device rendering was checked. Visual review used 256 px contact sheets only, not color-calibrated review.

Limits:

- All 20 finishes are proxies or procedural proxies. None is an exact product match. Clinical epoxy, quartz, and warm walnut LVP are labeled as proxies with match notes that say so.
- Physical scales are curator-declared. ambientCG public metadata gave zero dimensions. The basis is recorded for each asset.
- ambientCG CC0 status is a recorded claim. The public pages fetched did not show quotable license text, and the ambientCG API has no license field. Human confirmation is needed before a release claim. Poly Haven CC0 was confirmed from its license text, and its downloads were MD5-checked.
- Albedo JPEGs carry no embedded ICC profile. The sRGB interpretation is declared by convention. Apple's sRGB profile was not embedded because its license terms were unclear.
- Only the focused ArchViz XCTest class ran on Simulator. Full iPhone and iPad schemes were not run for this feature.
- Core still imports CoreGraphics, ImageIO, and UniformTypeIdentifiers in the Slice 6 publication contract (`RoomPublishedSnapshotContracts.swift`, with a matching test import). `Scripts/verify_xcode_scaffold.py` allowlists those imports, but VAL-MESH-021 says Core must introduce none of them. This feature did not add those imports and did not change them.

## 2026-11-18, ArchViz Milestone 2 CC0 library re-verification and license reconciliation (`m2-cc0-resource-integration`)

Scope: reconciles the entry above, which records commit `8202006`. This pass adds a declared color-interpretation check, replaces the ambientCG "could not quote" limitation with a primary-source statement, corrects the maple-veneer derivation note, and reruns the gates. No bundled resource bytes changed.

Changes:

- `Scripts/verify_archviz_resources.py` requires each role to declare its `colorInterpretation`: albedo `sRGB`; normal and roughness `linear non-color`; HDRI `linear HDR radiance`. Three negative controls were added to `Scripts/test_verify_archviz_resources.py`. They failed before the verifier change (3 failures, no error reported) and pass after it.
- `RoomScanStudio/RoomScanStudioTests/ArchVizResourceLibraryTests.swift` adds `testEveryRecordDeclaresItsRoleColorInterpretation`.
- `Docs/dependencies.md`: the ambientCG CC0 statement now cites the official license page. The maple-veneer albedo is re-encoded from the 2K diffuse download, not byte-identical. Its normal and roughness maps are resized. The Poly Haven citation now quotes its license page.

Primary-source license statements (fetched 2026-11-18):

- https://docs.ambientcg.com/license/: "All ambientCG assets are provided under the Creative Commons CC0 1.0 Universal License." The page says this covers the downloadable asset files.
- https://polyhaven.com/license: "Our assets are all licensed as CC0."

Commands and results (worktree root, this session):

- `python3 -B Scripts/verify_archviz_resources.py`: exit 0, "ArchViz resource library passed".
- `python3 -B -m unittest Scripts.test_verify_archviz_resources`: 32 tests, OK.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: 152 tests, OK.
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, "static structure passed".
- `python3 -B Scripts/verify_agent_guides.py`: exit 0, 0 findings.
- `python3 -B Scripts/select_simulators.py --self-test`: exit 0. Discovery selected an iPhone and an iPad on the iOS 26.3 runtime. Identifiers stay outside the repository.
- `swift test`: exit 0, 1351 tests, 0 failures. Run before the Swift test edit. RoomScanCore sources are unchanged.
- Unsigned generic iOS build (`xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build`, external derived data): exit 0, BUILD SUCCEEDED. The derived data is the one from the earlier 2026-11-18 build in the same readiness directory, so this build was incremental.
- Compiled-app inspection (`verify_archviz_resources.py --compiled-app <RoomScanStudio.app> --report`): exit 0. 55 compiled files. 49,629,295 unique bytes, 47.33 MiB, against the approximate 97 MiB target. The target is not a threshold.
- Focused XCTest (`-only-testing:RoomScanStudioTests/ArchVizResourceLibraryTests`, iPhone Simulator, iOS 26.3): TEST SUCCEEDED, 10 of 10 passed.
- Independent PIL decode of the 53 bundled texture files: 0 dimension or format mismatches, no ICC profiles. A Python Radiance RGBE decode of the five HDRIs gives the same maximum and mean-luminance values as the Swift oracle.
- Visual review of the 19 finish albedo files and the five HDRIs, on contact sheets. Each albedo matches its finish's proxy label, and the five HDRIs are distinct.
- `git diff --check`: exit 0.

Evidence tier: static source checks, Python decoding, macOS-hosted Simulator XCTest, unsigned iOS build, compiled-bundle inspection, and contact-sheet review. This is not color-calibrated review and not physical-device, Quick Look, or on-device rendering evidence. The full iPhone and iPad schemes were not run for this feature.

Limits (unchanged from the entry above, except the license item):

- All 20 finishes are proxies or procedural proxies. None is an exact product match.
- Physical scales are curator-declared from nominal product or repeat sizes. ambientCG public metadata reports zero dimensions.
- Albedo JPEGs carry no embedded ICC profile, so sRGB is declared by convention.
- The design spec names ASTC, KTX2, or PNG compression. This library ships 8-bit JPEG for ImageIO decoding, as recorded in the manifest's `formatDecisions`. ASTC and KTX2 conversion is deferred to the rendering milestone.
- VAL-MESH-021 exempts the pre-existing Slice 6 publication-V1 raster implementation, which imports CoreGraphics, ImageIO, and UniformTypeIdentifiers. This feature adds no Core import or public type.


## 2026-11-19, ArchViz Milestone 2 PNG surface-texture format correction (`m2-texture-png-format-correction`)

Scope: replaces the 48 interim JPEG surface textures under `RoomScanStudio/Resources/ArchViz/` (21 albedo, 16 normal, 16 roughness) with lossless 8-bit PNG files. Each PNG is encoded directly from the reviewed original CC0 source (ambientCG 2K JPG zips and Poly Haven 2K downloads), not transcoded from the interim JPEGs. The five Radiance HDRIs are unchanged. The manifest keeps its 58 records, 20 finishes, declared dimensions, channel roles, color interpretation, physical scales, and provenance. PNG was chosen from the approved ASTC, KTX2, or PNG set because the existing ImageIO path decodes it without a new toolchain. ASTC and KTX2 are not used.

Changes:

- 48 `builtin-*.jpg` surface files are removed and 48 `builtin-*.png` files are added. Albedo PNGs carry an sRGB chunk and no ICC profile. Normal and roughness PNGs carry gAMA 100000 (linear). Albedo is 2048 x 2048, or 2048 x 1024 stretched to square. Normal and roughness are 1024 x 1024. Pillow LANCZOS resampling, compression level 9, and fresh pixel buffers drop all decoder metadata before encoding.
- Xcode's Copy Bundle Resources phase ran `copypng -compress -strip-PNG-text` on loose PNGs and changed their bytes. Both app configurations now set `COMPRESS_PNG_FILES = NO` and `STRIP_PNG_TEXT = NO`. The first focused run ended with exit 65 and 63 failures across 13 test cases, including `byteCountMismatch` on the PNG textures, before the settings were added.
- `Scripts/verify_archviz_resources.py` checks PNG structure (chunk CRCs, IHDR, IDAT inflate size, sRGB or gAMA intent before IDAT, no extra metadata chunks). It rejects JPEG content in surface slots, JPEG files in the resource directory, and JPEG references in the manifest, PBX, and dependencies doc. It also requires the two app PNG build settings.
- `Scripts/test_verify_archviz_resources.py` has 46 tests, with negative controls for JPEG content, metadata chunks, missing sRGB or gAMA, JPEG references, and app PNG build settings.
- `ArchVizResourceCatalog.swift` decodes surfaces only as PNG. A JPEG payload fails with a typed error and no placeholder. A payload without the PNG signature also fails with a typed error.
- `ArchVizResourceLibraryTests.swift` adds tests for JPEG substitution, a non-PNG payload, and a JPEG container declaration.
- `Docs/dependencies.md` ArchViz section now describes the PNG facts. Earlier 2026-11-18 entries are unchanged.

Commands and results (worktree root; Simulator selected by `Scripts/select_simulators.py`, no UDID in the repository):

- Source-to-PNG check against sips decodes of each original (`independent_source_check_v2.py`, `independent-source-check.json`): all 48 PNGs decode through the independent PNG oracle. The five HDRIs match their recorded SHA-256, MD5, byte count, and Radiance resolution, and they are byte-equal to the downloads. Native-size albedo differs from its decode by at most 6 levels (mean at most 0.52). This reference resamples with `sips -z`, a different kernel, so resampled files differ more: normal up to 43 levels (mean at most 3.49), roughness up to 23 (mean at most 2.84), and albedo up to 20 (mean at most 0.85).
- Kernel-matched check (`independent-lanczos-check.json`): each sips decode of an original is resampled with Pillow LANCZOS and compared with the repository PNG. All 48 match. Native files differ by at most 6 levels, resampled files by at most 4, and mean differences are at most 0.52. Each encoded file is therefore a direct LANCZOS encode of its original source, within decoder noise.
- `python3 -B Scripts/verify_archviz_resources.py`: "ArchViz resource library passed".
- `python3 -B -m unittest Scripts.test_verify_archviz_resources`: 46 tests, OK.
- Focused XCTest (`-only-testing:RoomScanStudioTests/ArchVizResourceLibraryTests`, iPhone Simulator, iOS 26.3): TEST SUCCEEDED, 13 of 13 passed. The cases cover decode of all 48 textures at declared dimensions and channels; five HDRIs decode and match Core cases with distinct digests; JPEG substitution and a JPEG container declaration fail with typed errors and no placeholder; a non-PNG payload fails with a typed error; missing, truncated, same-size altered, and unknown resources fail with typed errors; manifest CC0 and byte checks; the finish inventory and physical scales; Core-referenced IDs resolve; each record declares its color interpretation.
- `swift test`: exit 0, 1351 tests, 0 failures. It ran after the last Swift source edit. RoomScanCore is unchanged.
- Unsigned iOS build (`-sdk iphoneos -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build`, Debug configuration, derived data outside the repository): exit 0, BUILD SUCCEEDED, 0 `error:` lines. One AppIntents metadata warning appeared. It is unrelated to this change.
- Compiled bundle (`verify_archviz_resources.py --compiled-app <Debug-iphoneos RoomScanStudio.app> --report compiled-inventory.json`): exit 0, 55 files. Each compiled PNG, HDRI, manifest, and license file matches its repository file byte for byte (SHA-256).
- Compiled bytes: 132,538,307 unique bytes (126.4 MiB). Breakdown: 48 PNGs at 103,894,576 bytes (99.08 MiB), 5 HDRIs at 28,533,299 bytes (27.21 MiB), and the manifest and license text. The interim JPEG set was 49,629,295 bytes (47.33 MiB). The total is about 29 MiB above the approximate 97 MiB design target. That target is not a threshold. No texture was downsampled, no channel was dropped, and no quality was reduced to fit it.
- Slice 6 compiled-app inspector (`inspect_slice6_ios_artifact.py --app <Debug-iphoneos RoomScanStudio.app>`): PASS. Required markers present, forbidden markers absent, forbidden-marker positive control PASS, Slice 5 markers retained.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: 166 tests, OK.
- `python3 -B Scripts/verify_xcode_scaffold.py`: static structure passed.
- `python3 -B Scripts/select_simulators.py --self-test`: passed.
- `git diff --check`: exit 0.

Visual review: 256 px contact sheets for albedo, normal, roughness, and HDRIs. Albedo tiles match their finish labels, normal maps show the expected surface detail, roughness is single-channel gray, and the five HDRIs are distinct. The sheets are not color-calibrated.

Evidence tier: local source checks, Python decoding, Simulator XCTest, unsigned iOS build, and compiled-bundle inspection. This is not physical-device, Quick Look, or on-device rendering evidence.

Limits:

- Compiled resources total 126.4 MiB, about 29 MiB over the approximate 97 MiB target. Closing that gap would need ASTC or KTX2 conversion and a toolchain this change does not add. That work is deferred.
- The compiled measurement uses the Debug configuration. The Release configuration was not built in this run. The PNG build settings apply to both configurations.
- The full iPhone and iPad schemes were not run for this feature.
- All 20 finishes remain proxies or procedural proxies. Physical scales are curator-declared. License and provenance statements are unchanged from the 2026-11-18 re-verification entry.
- Normal and roughness maps are resampled from 2K sources to 1024 x 1024. The maple veneer albedo is re-encoded from the 2K diffuse download, so it is not byte-identical to its interim JPEG.
- The sips reference uses a different resampling kernel from the encoder. The kernel-matched check is the stronger evidence for resampled maps.
- Albedo PNGs carry no ICC profile, so the sRGB interpretation is declared by convention, as before.

## 2026-11-19, ArchViz Milestone 2 M2-B02 wall join and void fix (`m2-wall-join-and-void-fix`)

Scope: dated reconciliation for two defects in the M2-B02 wall volumes (`RoomArchitecturalWallVolumes`, `RoomScanCore`). A new independent face-intersection oracle found both. The existing controls did not. Earlier entries are unchanged.

1. Neighbor void cut. An opening void that overlapped a neighboring wall by a positive area of 2^-35 m² (about 2.9e-11 m²) left that neighbor solid. The overlap test compared the area with `sideTolerance` (1e-10), so it discarded the overlap. It now compares with `RoomArchitecturalPlanGeometry.areaTolerance` (1e-12 m², about one square micrometre). Tangent and zero-area contact still create no cut.
2. Miter planes from centerlines. The shared miter plane bisected the centerline directions. With unequal thicknesses, the wall faces did not meet at the joint and left exposed shoulders. The plane now passes through the inner corner where the two wall faces meet, computed from each leg's half thickness. Equal thicknesses give the same plane as before. Butt joins keep square ends. The Milestone 1 centerline clearance model is unchanged.

Changes:

- `RoomArchitecturalWallCells.swift`: `RoomWallPlanCells.overlaps` uses the area tolerance.
- `RoomArchitecturalWallVolumes.swift`: `sharedMiterCuts` derives the miter normal from the inner corner (`MiterLeg`, `miterNormal`, `innerCorner`). It falls back to the centerline difference only when the inner corner is degenerate (parallel legs or zero thickness).
- `RoomWallVolumeOracle.swift` (new test helper): an independent face-intersection oracle and shared assertions.
- `RoomArchitecturalWallJoinRegressionTests.swift` (new, 8 tests): the 2^-35 m² witness and its acute variant, through the probes and the public generator; offsets h-d, h, and h+d through the public generator; unequal-thickness obtuse and acute joins against matching face intersections; equal-thickness right, acute, and obtuse controls; and an obtuse unequal butt join that keeps square ends.
- `RoomArchitecturalWallVolumeTests.swift`: private oracle copies replaced by the shared oracle. All 23 existing controls remain.
- `RoomWallVolumeProbes.swift` (test probe): jamb sampling adds midpoints between predicted boundaries. The earlier 320-point grid missed narrow slivers, including a right-angle witness about 7.6e-6 m wide. A temporary scratch probe confirmed the mesh was correct, and it was deleted before the commit.

Commands and results (repository root, macOS host, Swift package tests; evidence files are in `room-scanner-archviz-readiness/m2-wall-join-and-void-fix/`, outside the repository):

- Red, before the source fix (new tests only): `swift test --filter 'RoomArchitecturalWall(JoinRegression|Volume)Tests'`. `RoomArchitecturalWallJoinRegressionTests` ran 8 tests, and 6 failed with 42 assertion failures (`red-join-regressions-1.log`). The failures were the 2^-35 m² witness, its public-generator path, the acute overlap, the near-miss offsets, and both unequal-thickness joins. The equal-thickness controls and the unequal butt control passed.
- Intermediate, after the source fix but before the probe sampling change: 31 tests, 6 failures, all in the 2^-35 jamb sampling (`focused-after-fix-1.log`). The mesh was correct. The probe grid missed the sliver.
- Green, after the probe sampling change: `RoomArchitecturalWallJoinRegressionTests` 8 of 8 and `RoomArchitecturalWallVolumeTests` 23 of 23 passed, 31 tests, 0 failures (`focused-after-probe-fix-2.log`).
- Mutation controls. Each fixed source was saved, mutated, tested, and restored. Each restore was checked byte for byte against its saved copy before the final doc-comment reflow of `RoomArchitecturalWallVolumes.swift`.
  - Positive-overlap discard restored to `sideTolerance`: 4 positive-overlap tests failed, with 6 assertion failures (near-miss, 2^-35 witness, its public-generator path, acute). The tangent, butt, and equal-thickness controls passed (`mutation-discard.log`).
  - Centerline-only miter: the 2 unequal-thickness tests failed, with 30 assertion failures. All other tests passed (`mutation-bisector.log`).
  - Restored: 31 of 31 passed (`mutation-restored.log`).
- Full Core suite, after the last Swift edit: `swift test` executed 1367 tests, 0 failures, exit 0, 1151 s (`full-core-2.log`, `full-core-2.exit`). The compile log shows `RoomArchitecturalWallVolumes.swift` compiled after its last edit. The 1351-test count in the 2026-11-19 PNG entry is a different run, so it is not a baseline here.
- `python3 -B Scripts/verify_xcode_scaffold.py`: static structure passed.
- `python3 -B Scripts/verify_agent_guides.py`: PASS, 9 tracked guides, 0 findings.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: Ran 166 tests, OK.
- `git diff --check`: exit 0.
- Unsigned iOS build (`xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build`, derived data outside the repository): BUILD SUCCEEDED, 0 `error:` lines (`unsigned-ios-build-1.log`).

Evidence tier: macOS host Swift package tests (geometry occupancy and face-intersection checks), Python static verifiers, and an unsigned iOS device-SDK compile. This is not Simulator, physical-device, or visual 3D evidence.

Limits:

- No Simulator run and no visual review of the joined walls for this feature.
- The 1e-12 m² overlap threshold is a numerical choice in Core. It sits far below any architectural overlap and above the floating-point residue of zero-area contact. It is not derived from a measured building tolerance. The inner-corner length check uses the same 1e-12 m scale.
- The new witnesses cover the disclosed 2^-35 m² overlap, its acute variant, and the listed unequal and equal joins. Other overlap sizes were not swept.
- No new test targets nodes with three or more walls. Those keep the square cut by code path only.
- The Milestone 1 centerline clearance model was not changed. It is covered only by the full Core suite run.

## 2026-11-19, ArchViz Milestone 2 positive-area cut closure (`m2-wall-positive-area-cut-closure-fix`, partial)

Scope: dated reconciliation for the neighbor-void cut in the M2-B02 wall volumes (`RoomWallPlanCells.overlaps`, `RoomScanCore`). The 2026-11-19 M2-B02 entry above kept a 1e-12 m² area tolerance in that test. Its witness was 2^-35 m², and its acute variant was above the tolerance, so that run did not cover any overlap below 1e-12 m². This entry removes the area cutoff from the neighbor-void test. Earlier entries are unchanged. Its limit that the 1e-12 m² threshold is a numerical choice in Core no longer describes this test. The wall lattice still has snapping thresholds that drop very thin cuts, which this entry does not change (see Limits).

Changes:

- `RoomArchitecturalWallCells.swift`: `RoomWallPlanCells.overlaps` decides positive area exactly, with no area tolerance. Two convex polygons overlap with positive area when no edge line of either polygon leaves the other polygon on its closed outer side. Each test is the exact sign of an orientation from `RoomClearanceExactPredicates`. A shared edge or corner has zero area and does not count. A 2^-41 m² sliver counts.
- `RoomArchitecturalWallJoinRegressionTests.swift`: four new tests, and the acute setup moved into `acuteScene(shortfall:)`. No existing expectation changed.
  - `testSubToleranceOverlapThroughPublicGeneratorCutsNeighborExactly`: right-angle portal at offset h - d with d = 2^-20 m. The overlap is 2^-41 m², below the former cutoff. The neighbor stays closed, and the analytic point (h - d/2, 1, h - d/4) is empty.
  - `testAcuteOverlapThroughPublicGeneratorLeavesNeighborClosedAndEmpty`: acute 60 degree joint with d = 2^-17 m. The overlap is d² / (2√3) = 2^-35 / √3 m², about 2^-35.8 m². It runs through `RoomNeutralSceneGenerator.generate`, and the neighbor is closed and empty at the witness.
  - `testSubToleranceAcuteOverlapThroughPublicGeneratorLeavesNeighborClosedAndEmpty`: acute joint with d = 2^-20 m. The overlap is 2^-41 / √3 m², below the former cutoff. The neighbor is closed and empty at the witness.
  - `testOverlapClassificationIsExactForSubToleranceSliversAndZeroAreaContact`: direct classifier test. A 2^-41 m² sliver counts in both argument orders. Containment counts. A shared edge, a shared corner, and a 2^-41 m² gap do not.
- Retained controls, unchanged and green: exact tangent h and separated h + d through the public generator (`testNearMissOffsetsCutOnlyThePositiveOverlapThroughPublicGenerator`), unequal and equal thickness joins, the butt join, and the 2^-35 m² right-angle and acute witnesses.

Analytic note: the acute overlap is clipped by the miter plane, so its area is d² / (2√3), not √3 d² / 2. The spec's "2^-35 m²" label is approximate. The existing acute witness has exact area 2^-35 / √3 m².

Commands and results (repository root; evidence files are in `room-scanner-archviz-readiness/m2-wall-positive-area-cut-closure-fix/`, outside the repository):

- Red, before the source change, with the new tests in place: `swift test --filter 'RoomArchitecturalWall(JoinRegression|Volume)Tests'`: 12 join tests, 8 failures (`red-join.log`). The failures were the three sub-tolerance tests, the classifier test, and the acute 2^-35 area expectation. That expectation still used √3 d² / 2 at that point, and the observed ratio was 1/3. I corrected it before the green runs.
- Intermediate run after the source change (`green-join.log`): 12 join tests, 1 failure. The sub-tolerance acute area ratio was 0.9999940 against a tolerance of 1e-6. See the deviation under Limits. The assertion was then changed and the focused run repeated.
- Focused green: `swift test --filter 'RoomArchitecturalWall(JoinRegression|Volume)Tests|RoomNeutralSceneGenerator'`: 55 tests, 0 failures (`green-focused.log`).
- Mutation: the `areaTolerance` comparison restored from `git show HEAD:` for `RoomArchitecturalWallCells.swift`. Selection `RoomArchitectural(WallJoinRegression|WallVolume)Tests`: 35 tests, 6 assertion failures in 3 tests. The failing tests were the classifier test, the sub-tolerance right-angle public-generator test, and the sub-tolerance acute public-generator test. The tangent, butt, miter, and 2^-35 acute controls passed (`mutation-areatolerance.log`).
- Restored: the fixed file is byte-identical to the saved copy (`cmp`). Same selection: 35 tests, 0 failures (`restored-green.log`).
- Full Core suite, no filter: `swift test`: 1371 tests, 0 failures, exit 0, 1148 s (`full-core.log`, `full-core.exit`). The previous entry reported 1367. The difference is the four new tests.
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, "static structure passed".
- `python3 -B Scripts/verify_agent_guides.py`: exit 0, PASS, 9 tracked guides, 0 findings.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: 166 tests, OK.
- `git diff --check`: exit 0.

Evidence tier: macOS host Swift package tests (geometry and occupancy probes), and Python static verifiers. This is not Simulator, physical-device, or visual evidence.

Limits (partial):

- The wall lattice still drops thin cuts. `RoomWallPlanCells.arrange` treats a vertex within `sideTolerance` (1e-10 m) of a cut line as on the line, and `PointKey` quantizes points to 1 nm. A temporary probe run with the new classifier (`scratch-probe.log`; the probe file was deleted before commit) found:
  - d = 2^-20 and d = 2^-30: the neighbor is closed and the witness is empty. Correct.
  - d = 2^-34, 2^-35, 2^-36, and 2^-40: the neighbor is closed, but the analytic witness is still solid. The overlap is classified as positive, but the lattice does not cut it.
  - This is not fixed here. Removing these thresholds changes every wall volume, and it risks noise slivers on tangent controls. It needs its own change with full-suite evidence.
- d = 2^-33: the generator throws `RoomWallVolumeError.solidVerificationFailed(wall: "wall.pa")` on the host wall. This is a typed, fail-closed error. It was not checked against HEAD.
- Deviation: the sub-tolerance acute area assertion tolerance was widened from 1e-6 to 1e-4 after the intermediate failure. The probe's floating-point clipping gives about 6e-6 relative error at this scale, while the analytic area is exact. The occupancy and closedness assertions do not depend on this tolerance. A 1e-4 bound still rejects a factor-of-3 formula error, such as √3 against 1/√3.
- The unsigned iOS build was not run. This change is Core-internal and touches private helpers only. The Core suite compiles it.

## 2026-11-19, ArchViz Milestone 2 positive-area cut closure reconciliation (`m2-wall-positive-area-cut-closure-fix`)

Scope: dated reconciliation that completes M2-B02 for every positive-area neighbor cut, and supersedes the partial status of the entry above for the wall solids. The partial entry is kept as a record of its own run. Its limit about thin cuts at d = 2^-34, 2^-35, 2^-36, 2^-40, and d = 2^-33 throwing `solidVerificationFailed` no longer holds. The requirement is unchanged: every positive-area cut counts, and only exact zero-area contact is excluded. There is no minimum cut size and no narrowing of the supported domain.

Changes:

- `RoomWallExactArrangement.swift` (new): exact homogeneous wall-plan points built from stored doubles with the `RoomClearanceExactArithmetic` expansions. A line splits a cell only where the cell has vertices strictly on both sides. Each crossing is one interned exact vertex shared by both children. Containment, orientation, boundary, and face-slot decisions are exact predicates. `overlaps` decides positive area exactly. Zero-area contact, shared edges and corners, and separated gaps give false. Positive slivers and containment give true.
- `RoomArchitecturalWallLattice.swift`: builds one wall solid from the exact arrangement. Each arrangement vertex is rounded once to world XZ. Vertices with identical rounded positions share one realized vertex, so the mesh emits each position once. When rounding flattens a cell, a corner within 1 nm of its predecessor merges into it. A cell that still cannot keep positive world area is removed, which enlarges the void and never refills it. Each triangulation must keep positive area in world XZ. The closure, orientation, and volume checks are unchanged, with the volume tolerance `1e-9 * max(1, |volume|)`.
- `RoomArchitecturalWallVolumes.swift`: the neighbor cut plan is mapped host to world to neighbor in exact expansion arithmetic, then filtered by exact `overlaps`. The `RoomArchitecturalWallPlacement.plan` helper, which was rounded, is removed in favor of `exactPlan`.
- `RoomNeutralMesh.swift`: `WeldKey` is exact Double bit identity, with negative zero folded into zero. The nanometer quantization is removed. Exact duplicates still weld, and a one-ulp displacement does not.
- `RoomArchitecturalWallCells.swift`: deleted. Its role is in the lattice and arrangement files.
- Tests (test-owned oracles):
  - `RoomArchitecturalWallJoinRegressionTests.swift` (14 tests). Right and acute matrices at d = 2^-20, 2^-30, 2^-33, 2^-34, 2^-35, 2^-36, and 2^-40. Both walls, wall.pa and wall.pb, must generate as closed solids through `RoomNeutralSceneGenerator.generate`, which throws on any failed solid, so nothing is suppressed. The right-angle removed area is checked as exactly d^2 / 2 in expansion arithmetic. The acute stored area is clipped from the stored doubles. The interim `1e-4` acute tolerance is removed.
  - `RoomWallStoredOverlap.swift` (new test helper): a 38-digit decimal clip of the stored doubles, plus an exact expansion clip that gives the homogeneous corners.
  - `RoomWallExactArrangementTests.swift` (new, 2 tests). Containment uses the exact vertices, not a rounded centroid, on a cell whose third vertex is inside the cut by exactly 2^-53. A triple concurrence shares one vertex for all six cut orders, and repeated cuts change nothing.
  - `RoomNeutralMeshTests.swift`: `testWeldIdentityIsExactBitIdentityWithNegativeZeroFolded` (1 new test). A `-0` copy still welds, and a `nextUp` copy does not.
  - `RoomWallVolumeProbes.swift` (test probe): Double-filtered side tests with an exact fallback. Occupancy is nil unless the directions agree.

Commands and results (repository root, macOS host, Swift package tests, debug):

- Red control, before the lattice rewrite: the red d = 2^-20 right and acute public-generator witnesses from the partial entry were kept. Their failures are in that entry.
- Volume suite after the sliver merge: `swift test --filter RoomArchitecturalWallVolumeTests` exit 0, 23 tests, 0 failures (`vol6.log`, not retained). The obtuse neighbor test that failed at 6 assertions before the merge passed.
- Focused: `swift test --filter 'RoomArchitecturalWall(JoinRegression|Volume)Tests|RoomNeutralMeshTests|RoomNeutralSceneGenerator|RoomWallExactArrangementTests'` exit 0, 66 tests, 0 failures (`focus-final.log`). Per suite: JoinRegression 14, Volume 23, NeutralMesh 7, NeutralSceneGeneratorFailure 10, NeutralSceneGenerator 10, WallExactArrangement 2.
- Full Core suite, no filter: `swift test` exit 0, 1376 tests, 0 failures, 1227.8 s (`full-core.log`, `full-core.exit`). The previous entry's full run reported 1371. The difference is 5 new tests: 2 matrix tests, 1 weld test, and 2 arrangement tests.
- Killing mutations, final inventory of 66 tests (`mutation-campaign-final/`, driver `mutate3.py`, one mutation applied at a time, each restored and checked by SHA-256 against pristine copies). The control ran 66 tests with 0 failures and restored byte-identical.

| Mutation | Failures in the 66-test inventory |
| --- | --- |
| Side classification with a 1e-9 m tolerance | 49 |
| Side classification with the HEAD `sideTolerance` of 1e-10 m (`mutation-side-tolerance-1e-10.log`) | 34 (2 unexpected) |
| Nanometer `PositionKey` for representative merging | 15 |
| Nanometer `WeldKey` in the neutral mesh | 9 (includes `testWeldIdentityIsExactBitIdentityWithNegativeZeroFolded`) |
| Rounded crossing-only provenance | 6 |
| Rounded centroid in `contains` | 1 (`testContainmentUsesExactVerticesNotTheRoundedCentroid`) |
| Tolerant corner orientation, 1e-12 | 8 |
| Rounded host-world-neighbor mapping | 1 |
| Removed conservative realization (sliver merge and world-area check) | 3 |
| Area tolerance in the overlap classifier, 1e-12 m^2 | 11 |
| Wrong acute factor (no sqrt 3) in the test oracle | 9 |

  - Earlier campaign (`mutation-campaign-initial/`): the rounded-centroid mutation did not compile, because the compiler could not type-check the expression. Its rewritten form compiled and passed all tests, so it survived until `RoomWallExactArrangementTests` was added. Both results are kept.
- Structural checks, all run after the final source edits:
  - `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, "static structure passed" (`scaffold-reconciliation.log`).
  - `python3 -B Scripts/verify_agent_guides.py`: exit 0, PASS, 9 tracked guides, 0 findings (`agent-guides-reconciliation.log`).
  - `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: Ran 166 tests, OK (`python-unittest-reconciliation.log`).
  - `git diff --check`: exit 0 for tracked changes. The three new untracked Swift files were checked with `git diff --no-index --check -- /dev/null <file>`, and printed no whitespace errors.
- Restored sources: the five production and test files that the campaign mutated match their pristine SHA-256 values (`pristine-sha256.txt`), compared as sorted sets.

Evidence tier: macOS host Swift package tests (XCTest, debug, geometry and occupancy probes), and Python static verifiers. Not Simulator, not physical device, and no unsigned iOS build was run for this round, since the change is Core-internal.

Evidence file note: `full-core.log` and `full-core.exit` in the readiness directory held the earlier partial run's full-suite evidence. This run overwrote them. The earlier entry's counts (1371 tests, 0 failures) stand as written, but the raw files for that run are no longer retained.

Limits:

- Acute area check: the stored area is clipped exactly in 38-digit decimal from the stored doubles. Its comparison with the ideal 60 degree formula uses the bound `16 * 2^-52 / d`. That bound is an analytic estimate of how input rounding moves the overlap, with a factor of 16 margin. It is not a machine-checked interval. The wrong `sqrt 3` factor gives a ratio of 0.577, far outside the bound, and the mutation is killed.
- Mesh identity: tangent h and separated h + d meshes are asserted equal to the no-opening baseline. Butt and miter controls are checked by geometry assertions (end caps and face intersections), not by byte comparison with HEAD meshes.
- Vertex identity: arrangement vertices merge only by exact identity. Realized vertices merge only when their rounded Double positions are identical, which the mesh welding requires. The sliver merge is limited to 1 nm.
- Per-island and local-volume work is not part of this change and remains separate.
- Timing: the volume suite runs in about 55 s and the join suite in about 16 s in debug.
- Not run: Simulator, physical device, the unsigned iOS build, and any visual review of the joined walls.

## 2026-11-19, M2-B02 mesh identity against HEAD (`m2-wall-positive-area-cut-closure-fix`, addendum)

Scope: checks the mesh-identity claim in the reconciliation above against the pre-change commit `118a76b`, not only against in-tree controls. The reconciliation's identity limit stands as written. It describes the right-angle scene that the in-tree test uses. This addendum records the acute and neighbor-wall results. It does not change earlier counts.

Method: `git archive 118a76b` was extracted to a scratch tree. A temporary XCTest, `RoomMeshIdentityDumpTests`, ran there and in the working tree with `swift test --filter RoomMeshIdentityDumpTests` (exit 0 in both, 1 test, 0 failures). For 12 scenes it wrote each scene digest, every node, and every mesh's positions, normals, tangents, UVs, indices, and submeshes as exact Double bit patterns. The test was not committed and was removed from both trees. The dump, the diff scripts, and their outputs are in the readiness folder at `m2-wall-positive-area-cut-closure-fix/identity-vs-head/`.

| Scenes | Result against HEAD |
| --- | --- |
| right-plain, acute-plain, obtuse-plain, unequal-acute-plain, equal-6in-right, tangent-right, separated-right, overlap-right-d17 | Scene digest and every mesh identical |
| unequal-obtuse-plain | Digest differs. Two vertices at x = -2 m, z = 2.25 m: HEAD has -1.9999999999999998, the new code gives exactly -2. A strict neighbor cut exists here (0.50 m wall against 0.25 m wall). |
| butt-unequal-obtuse | Digest differs. Two vertices, each within 2.2e-16 m of its HEAD counterpart. A strict neighbor cut exists here too. |
| tangent-acute | Digest differs. The new code splits the opening jamb at the exact crossing. The vertex count goes from 102 to 112, and the smallest triangle area is 3.47e-18 m^2 (HEAD minimum 0.054 m^2). Neither tree has zero-area triangles. |
| separated-acute | Digest differs. Vertex and triangle counts match HEAD (wall.pa: 88 vertices, 44 triangles). Host-wall jamb positions move by up to 2.2e-16 m. HEAD's jamb is about 3 ulp off and has two values for the same jamb on its two faces (1.2165139803406406 and 1.2165139803406411). The new code uses one value, the stored input offset. |

Neighbor wall check: for tangent-right, separated-right, tangent-acute, and separated-acute, the wall.pb block (header, indices, and every vertex attribute) equals its no-opening scene bit for bit, in HEAD and in the new code. That is 8 of 8 comparisons (`compare_pb.py`).

Exact crossing check: 80-digit decimal arithmetic on the stored doubles (`exact_tangent.py`) puts the crossing of the wall.pb inner face with the wall.pa face at x = 0.21650635094610965871 m. The stored tangent offset is 0.216506350946109649147 m, which is 9.6e-18 m short of that crossing. The stored input is therefore not an exact tangent in binary doubles, and exact classification splits it. The separated offset clears the crossing by 7.6e-6 m, and its topology matches HEAD.

Conclusion:

- Bit-identical to HEAD: 8 of 12 scenes.
- The neighbor wall (wall.pb) is bit-identical to its no-opening baseline in all four tangent and separated controls, in both trees.
- Not bit-identical to HEAD: unequal-obtuse-plain and butt-unequal-obtuse (a strict neighbor cut is present), tangent-acute (a strict 9.6e-18 m split), and separated-acute (host-wall jamb rounding only).
- The requirement that exact tangent and separated host meshes stay identical holds for right angles. For the acute host wall it does not hold. The host-wall differences are rounding-level. Restoring HEAD's jamb values would reintroduce the drift this change removes, so this is a deliberate deviation, not hidden.

Limits:

- √3 is irrational, so an acute tangent cannot be exact in binary doubles. The tangent-acute sliver is inherent to the stored input. Treating a 9.6e-18 m miss as contact would break the strict-side rule, so that was not done.
- Evidence tier: macOS host Swift package tests (debug), comparing neutral mesh output bit for bit. Not Simulator, not physical device, and no visual review.

## 2026-11-19, M2-B02 unsigned iOS build (`m2-wall-positive-area-cut-closure-fix`, addendum)

The reconciliation above says no unsigned iOS build was run for this round. One was run afterward, on the source at `2cd9c96`:

- `xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build`: exit 0, `** BUILD SUCCEEDED **`. The log is kept in the readiness folder at `m2-wall-positive-area-cut-closure-fix/identity-vs-head/unsigned-ios-build.log`.
- The log has 0 errors and 1 warning. The warning is an AppIntents metadata-extraction notice from the app target, not from RoomScanCore sources.
- Evidence tier: unsigned generic iOS device build (compile and link only). Not Simulator, not device run, and no code signing. The iPhone and iPad Simulator schemes were not run.

## 2026-11-19, ArchViz Milestone 2 positive-area cut closure, exact oracle and rounding merge (`m2-wall-positive-area-cut-closure-fix`, round 2 reconciliation)

Scope: second dated reconciliation for M2-B02. It follows the positive-area cut closure reconciliation above, and earlier entries are unchanged. This round supersedes three statements in that reconciliation:

- The acute oracle. It no longer uses a 38-digit decimal clip checked against the ideal 60 degree formula with a `16 * 2^-52 / d` bound. The stored clip and the closed form are both exact expansion arithmetic. No bound or ratio tolerance remains.
- The realization merge limit. It is 1 pm (`roundingLimit = 1e-12` m), not 1 nm. It runs only for a cell whose realized triangulation fails.
- The mutation row "wrong acute factor (no sqrt 3)". It is replaced. The mutation now halves the start-cut slope term in the exact closed form.

Changes:

- `RoomWallStoredOverlap.swift` (test oracle, rewritten on the production `RoomWallPlacement` and its stored miter cuts):
  - `exactOverlapCorners` clips the void rectangle, mapped exactly into the neighbor frame, with exact Sutherland-Hodgman clipping over expansions.
  - `closedFormOverlap` enumerates the vertices of eight exact homogeneous half-planes: four void sides, and four neighbor boundaries (two faces, the start cut, and the end cut). It keeps each crossing that satisfies every line, then takes the convex hull with exact predicates.
  - `sameRegion` decides whether two convex regions are equal by orientation predicates: each corner of either region lies inside the other. `compareArea` compares areas exactly. The earlier cross-product `sameArea` is removed.
  - Finding: the expansion shoelace of the stored clip reaches magnitudes near 1e-300 with deep tails. The earlier Swift cross-product comparison of those tails gave false mismatches for polygons that were in fact equal. A temporary exact-fraction check in Python gave equal exact twice-areas for the stored clip and the closed form. That script was removed after use. The region gate uses orientation predicates, so it does not depend on those products.
- `RoomWallExactArrangement.swift`: `convexHull` orders points by the exact quotients `x / w`, then `z / w` (`quotientOrder`). It previously compared raw numerators. Current callers all use `w = 1`, so their results do not change. A new test covers homogeneous ordering.
- `RoomArchitecturalWallLattice.swift`:
  - `roundingMerge` replaces `sliverMerge`. For a cell whose triangulation fails, it merges the shortest distinct corner step under 1 pm into its predecessor, for every cell at once. Then it recomputes all triangulations.
  - A cell is removed only if its triangulation is still nil after all merges (`collapsed` is `triangulations == nil`). A cell marked forced earlier is kept if a later merge makes it triangulable.
  - The obtuse-corner volume regression, `testOpeningOnObtuseNeighborSubtractsTrueVoidAtCorner`, passes with these changes. All 23 volume tests pass.
  - Limit: at d = 2^-40 (about 9.1e-13 m), a genuine sliver step can be under 1 pm, so a rounding-flattened corner can move by up to 1 pm. The 2^-40 witness is still empty and both walls close. This entry does not show conservative realization below 1 pm.
- Tests:
  - `RoomArchitecturalWallJoinRegressionTests.swift`: 18 tests, up from 14 in the earlier reconciliation. Added: `testBinaryExactAcuteTangentLeavesNeighborBitIdenticalToNoOpening`, `testBinaryExactAcuteSeparatedOffsetLeavesNeighborBitIdenticalToNoOpening`, `testBinaryExactAcutePositiveOverlapMatrixGeneratesClosedWallsEmptyInTheVoid`, and `testRegionGateRejectsOneCornerMovedBySubPicometerAmount`.
  - `RoomWallExactArrangementTests.swift`: 3 tests. Added `testConvexHullOrdersHomogeneousPointsByTheirPlaneCoordinates`.
  - `RoomNeutralMeshTests.swift`: unchanged, 7 tests.
- Binary-exact acute control: node.b = (3, 4), half-thickness 0.125, direction (0.6, 0.8), miter slope 2, inner jamb (0.25, 0.125), opening offset 0.25. The exact tangent leaves wall.pb bit-identical to its no-opening mesh, and it stays closed. Offset 0.25 + 2^-17 is separated and also bit-identical. The matrix at d = 2^-20, 2^-30, 2^-33, 2^-34, 2^-35, 2^-36, and 2^-40 generates both walls closed, with the stored witness empty. The expected acute overlap is the exact clip of the stored Doubles, not the ideal triangle. The sqrt-3 acute witnesses from earlier entries are kept.

Commands and results (repository root, macOS host; logs are in `room-scanner-archviz-readiness/m2-wall-positive-area-cut-closure-fix/`, outside the repository):

- Focused: `swift test --filter 'RoomArchitecturalWall(JoinRegression|Volume)Tests|RoomNeutralMeshTests|RoomNeutralSceneGenerator|RoomWallExactArrangementTests'`: exit 0, 71 tests, 0 failures (`focused-5.log`). Per suite: JoinRegression 18, Volume 23, NeutralMesh 7, NeutralSceneGeneratorFailure 10, NeutralSceneGenerator 10, WallExactArrangement 3.
- Focused rerun after two comment and whitespace edits in `RoomArchitecturalWallLattice.swift` (a doc-comment rewrap and one blank line): exit 0, 71 tests, 0 failures (`focused-6.log`). `git diff --check`: exit 0.
- Full Core suite, no filter: `swift test`: exit 0, 1381 tests, 0 failures, 1222.8 s (`full-core-final.log`, `full-core-final.exit`). The earlier entry reported 1376. The five new tests are four join regression tests and one exact arrangement test. This run started before the two comment and whitespace edits above. The full suite was not repeated after them, and the focused rerun covers the edited file.
- Mutation campaign: `mutate3.py` on the 71-test focused inventory, one mutation at a time, with the control first. Each mutated file was restored and compared with its pre-mutation SHA-256 value, and every restore matched (`mutation-campaign-3/summary.txt`). The control ran 71 tests with 0 failures. The HEAD side tolerance was run as its own single mutation with `mutate-side-1e10.py` (`mutation-campaign-side-1e-10/summary.txt`), with a byte-identical restore.

| Mutation | Failures (failing tests) |
| --- | --- |
| Restored HEAD `sideTolerance`, 1e-10 m | 35 (8) |
| Side classification with a 1e-9 m tolerance | 55 (8) |
| Nanometer `PointKey` | 20 (3) |
| Nanometer `WeldKey` | 10 (9) |
| Rounded crossing-only provenance | 7 (7) |
| Rounded centroid in `contains` | 1 (1) |
| Tolerant corner orientation, 1e-12 | 16 (8) |
| Rounded host-world-neighbor mapping | 1 (1) |
| Removed conservative realization (rounding merge and world-area check) | 3 (3) |
| Area tolerance in the positive-area test, 2e-12 on twice the area | 18 (12) |
| Wrong acute factor (start-cut slope halved in the exact closed form) | 18 (6) |

- The two single-failure kills are `testContainmentUsesExactVerticesNotTheRoundedCentroid` (rounded centroid) and `testAcutePositiveOverlapMatrixGeneratesClosedWallsEmptyInTheVoid` (rounded host-world-neighbor).
- The earlier campaign's rounded-centroid mutation did not compile. The rewritten mutation in this round compiles and fails one test. Both results are kept (`mutation-campaign-initial/`, `mutation-campaign-3/`).

- Structural checks, run after this entry was appended: `python3 -B Scripts/verify_xcode_scaffold.py` exit 0, "static structure passed" (`scaffold-final3.log`). `python3 -B Scripts/verify_agent_guides.py` exit 0, PASS, 9 tracked guides, 0 findings (`agent-guides-final3.log`). `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` exit 0, Ran 166 tests, OK (`python-unittest-final3.log`). The unittest output also printed `Node 24.15.0 version probe could not start`, and the run still reported OK. `git diff --check` exit 0 (`diff-check-final3.log`).

Limits:

- The production frame and miter slope are still Double computations. `RoomArchitecturalWallVolumes.sharedMiterCuts` uses `squareRoot`, direction normalization, the guards `1e-12` and `1e-9`, and `abs(determinant) > 1e-9` in `innerCorner`. `RoomWallEndCut.slope` is a Double. The exact oracle is exact for these stored values, not for ideal rational geometry. For the binary control, the stored direction and slope are the nearest Doubles to (0.6, 0.8) and 2.
- Volume validation in `RoomArchitecturalWallVolumes` still uses `1e-9 * max(1, |volume|)`. This round did not change it.
- Test-side bounds: the `compareArea` thresholds of 1e-12 and 1e-9 in the two sub-tolerance acute tests check only the expected sliver magnitude. They do not decide overlap. Existing controls keep their 1e-9 and 1e-12 accuracy assertions.
- The 1 pm rounding merge is described above. No witness covers realized geometry below 1 pm.
- The identity-vs-HEAD addendum above describes the 2cd9c96 tree. I did not rerun that 12-scene dump for this round, so meshes changed by the rounding merge may differ from its table. The in-tree tangent, separated, butt, and miter controls pass.
- Not run in this round: unsigned iOS build, Simulator, and device. The last unsigned build is recorded above for 2cd9c96.

Evidence tier: macOS host Swift package tests (XCTest, debug), the mutation campaign on the same host, and Python static verifiers. Not Simulator, not physical device, and no visual review.

## 2026-11-19 M2-B03 closed-solid island correction

Feature `m2-closed-solid-local-and-island-fix` corrects M2-B03 on top of `63bf0a1`.

- `RoomNeutralMeshValidator.closedSolidReport` groups non-degenerate triangles into welded connected islands, using union-find over the welded vertex ids. Each island's signed volume is evaluated about its own first vertex, so a far translation does not cancel. `isOutwardOriented` requires every island to enclose positive volume, and the report adds `islandVolumes`. No acceptance epsilon changed. Output assembly reads the same flag.
- Translated portal wall at 32,768 m: at HEAD the world-origin sum disagreed with the local cell volume, so `RoomArchitecturalWallVolumes` threw `solidVerificationFailed` for `wall.a`. The regression runs its declared-geometry probes on the wall moved back by its offset. The world-frame probes returned ambiguous answers at that magnitude, and the same probes in the wall-local frame returned none. Its declared checks allow two units of the 32,768 m spacing (1.46e-11 m). The origin control runs the same probes at the existing 1e-12 tolerance.
- Tests added: five in `RoomNeutralMeshTests` (disjoint +8/+1 islands, reversed smaller island, zero-volume island beside a positive one, inexact far box, reversed island far from the origin), three in `RoomNeutralSceneGeneratorFailureTests`, and one in `RoomArchitecturalWallVolumeTests`. The first far-box control used exact integer offsets and passed at HEAD, so it was replaced with fractional offsets.

Commands and results (repository root; logs are in `room-scanner-archviz-readiness/m2-closed-solid-local-and-island-fix/logs/`, outside the repository):

- `swift build --build-tests --scratch-path <readiness>/m2-closed-solid-local-and-island-fix/swiftpm`: exit 0.
- Focused `swift test --filter 'RoomNeutralMeshTests|RoomNeutralSceneGeneratorFailureTests|RoomArchitecturalWallVolumeTests'`: exit 0, 49 tests, 0 failures (`restored-focused-fix3.log`).
- Mutation A, world-origin triple product (`reference = SIMD3(0, 0, 0)`): same 49-test inventory, 2 failures, `testPortalWallTranslatedFarFromOriginMatchesOriginCaseInWallLocalFrame` (thrown wall verification error) and `testBoxWithInexactCornersFarFromTheOriginKeepsItsVolume`. The source was restored byte-identically, SHA-256 `af640c17c5abbe1492f94fab2712d61dad69977b1f629a05d284626d3dbb257f` (`mutA2-origin-triple-focused.log`).
- Mutation B, aggregate-only orientation (`consistent && islandVolumes.reduce(0, +) > 0`): same inventory, 5 failures: `testReversedSmallerIslandCannotHideBehindLargerOutwardIsland`, `testReversedIslandFarFromTheOriginStillFails`, `testZeroVolumeIslandFailsEvenBesideAPositiveIsland`, `testOutputRejectsReversedSmallerIslandInsideOneClosedPart`, and `testOutputRejectsZeroVolumeIslandBesideAPositiveIsland`. The source was restored byte-identically (`mutB-aggregate-orientation-focused.log`).
- Full Core `swift test`, no filter: exit 0, 1390 tests, 0 failures, 1225.4 s (`full-core-fix.log`). The prior entry reported 1381, and the difference is the nine tests added here.
- `git diff --check`: exit 0.

Not run: the scaffold, agent-guide, and Python verifiers (no PBX, resource, source-structure, guide, or verifier changes), the unsigned iOS build, Simulator, and device lanes. Evidence tier: macOS host Swift package tests (XCTest, debug) and the mutation controls on the same host.

## 2026-11-19 M2-B06 derived-work budget correction

Feature `m2-wall-derived-work-budget-fix` corrects M2-B06 on top of `9c6830e`. The wall lattice now bounds its derived work before any array grows.

- `RoomWallLatticeBudget` estimates plan cells as `1 + L + L(L - 1) / 2` for `L` cut edges, and height bands as `2c + 1` for `c` cuts. Every product and sum is checked, and overflow throws `derivedWorkOverflow`. `indicesFit` requires every vertex index to fit in a UInt32.
- `RoomGeometryResources` holds per-wall ceilings for plan cells, height bands, cell bands, edges, vertices, and indices, plus an allocator hook. `RoomArchitecturalWallLattice.build` checks the plan-cell and height-band estimates before the arrangement is split. Each later growth phase asks the allocator first. A refusal throws `reservationFailed`, and a count over its ceiling throws `resourceBudgetExceeded`. The hook gates growth. It does not pre-size Swift arrays.
- Standard ceilings are plan cells 2^20, height bands 2^14, cell bands 2^24, edges 2^22, vertices 2^21, and indices 2^23 per wall. The plan-cell estimate is quadratic in cut edges, so the standard ceiling refuses a wall with more than about 361 four-corner cuts, counting openings and neighbor cuts. The 4,096-opening wall is refused at preflight with an estimate of 134,225,921 plan cells. It is never split or allocated, and it is not required to succeed.
- `RoomNeutralSceneGenerator.generate` and `collectParts` accept `resources:` with a default of `.standard`. Their wall errors arrive as `RoomNeutralSceneError.wallVolumes`.
- `testFailedRegenerationPreservesPriorOutputAndDigest` now holds an output that is replaced only on success. Four failing attempts leave the held output and digest unchanged. A later success replaces it. A fault-free retry of the prior input reproduces the prior output and digest exactly.

Tests added: `RoomWallGeometryBudgetTests.swift` (10 tests). Its oracle is a one-opening 120-inch wall. The counts are derived by hand: 11 plan-cell bound, 3 height bands, 9 cell bands, 12 edge uses, 128 vertices, and 192 indices.

Commands and results (repository root; logs are in `room-scanner-archviz-readiness/m2-wall-derived-work-budget-fix/logs/`, outside the repository):

- Red phase, before the real implementation: `swift build --build-tests` exit 0 (`01-build-tests-red.log`). Focused run exit 1, 10 tests with 46 failures (`02-focused-red.log`). The red run used a stub budget that enforced nothing. Running the 4,096 case without preflight hung for about 8 minutes and was killed, so mutation runs skip that case.
- `swift build --build-tests` after the implementation: exit 0 (`03-build-tests-real.log`).
- Focused: `swift test --filter 'RoomWallGeometryBudgetTests|testFailedRegenerationPreservesPriorOutputAndDigest'`: exit 0, 11 tests, 0 failures (`04-focused-green.log`).
- Mutation A, preflight removed (the two `require` calls before the arrangement), with the 4,096 case skipped: exit 1, 7 failing assertions in `testEachResourceBoundaryPassesAtTheBoundAndRefusesOneBelow`, `testGeneratorRefusesAnOverBudgetWallWithTypedErrorAndKeepsTheExactBoundary`, and `testPreflightRefusesBeforeAnyPlanCellOrBandIsReserved` (`05-mutA-preflight-removed.log`). The source was restored byte-identically (SHA-256 `a0125f8c…`).
- Mutation B, refusal ignored (`RoomGeometryResources.reserve` discards the allocator result): exit 1, 19 failing assertions across `testInjectedRefusalAtEachBufferBoundaryReturnsItsTypedReservationError`, `testGeneratorRefusesAnOverBudgetWallWithTypedErrorAndKeepsTheExactBoundary`, and `testFailedRegenerationPreservesPriorOutputAndDigest` (`06-mutB-refusal-ignored.log`). The source was restored byte-identically (SHA-256 `12ef4fe3…`).
- Full Core, unfiltered `swift test`: exit 0, 1413 tests, 0 failures, 1218.4 s (`07-full-core.log`).
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, Ran 166 tests, OK (`08-python-unittest.log`).
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, "static structure passed" (`09-scaffold.log`).
- `git diff --check`: exit 0, including the new files.
- Not run: the unsigned iOS build. No app-target file changed, and a search found no use of the changed APIs outside RoomScanCore.

Limits:

- The plan-cell estimate is a worst-case bound. Realistic walls create far fewer cells, but the bound alone decides refusal. Tightening it would need exact intersection counts before the split.
- The ceilings limit work per wall. They are not opening caps. Their effect on very large walls is a decision for the orchestrator.

Evidence tier: macOS host Swift package tests (XCTest, debug), mutation controls on the same host, and the Python and scaffold static verifiers. Not Simulator or device.

## 2026-11-20, ArchViz Milestone 2 ACT tile and tee clipping reconciliation (`m2-act-grid-contour-and-interface-fix`)

This entry reconciles commit `99e1e48` (`fix: clip ACT tiles and tees to the ceiling footprint`), which sits on `970de5e`. The commit had no dated entry in this log. Earlier entries are unchanged.

Feature `m2-act-grid-contour-and-interface-fix` corrects M2-B07, the ACT tile and tee geometry.

- Each positive-area ACT cell is emitted as its closed footprint intersection, so sub-module and margin cells keep their area. Whole modules keep the exact nominal pitch.
- Tee flanges and webs are clipped to the footprint and its holes. Unshared main ends extend, and each cross is trimmed where it meets a main.
- Tee flanges sit on the tile tops with webs above them. Tees meet tiles and each other without positive-volume overlap or duplicate room-facing faces.
- The module lattice is capped on every axis. A side narrower than one module counts as one module.
- The commit changes 6 files (1145 insertions, 278 deletions): `RoomArchitecturalACTGrid.swift`, the new `RoomArchitecturalACTPlanClip.swift` and `RoomArchitecturalACTTeeLayout.swift`, `RoomArchitecturalACTCeilingTests.swift`, `RoomArchitecturalShellMeshTests.swift`, and `RoomNeutralSceneGeneratorTests.swift`.

Module-cap correction: a focused run before the module-cap rule was corrected failed one ACT ceiling test (`focused-5-red.log`, 19 tests, 1 failure). After the correction, the same 19 tests passed (`focused-6.log`).

Tests: `RoomArchitecturalACTCeilingTests` has 19 focused tests. They cover coverage of a slanted contour by clipped cells, hole removal from every touched cell, tee and tile fit without positive-volume overlap, tee placement above the tile layer without room-facing duplicates, and the pitch, containment, and module-cap oracles.

Commands and results (readiness logs are under `room-scanner-archviz-readiness/m2-act-grid-contour-and-interface-fix/`, outside the repository):

- `swift build --build-tests`: exit 0, "Build complete! (3.33s)" (`build-3.log`).
- Focused `swift test --filter RoomArchitecturalACTCeilingTests` after the module-cap correction: "Executed 19 tests, with 0 failures (0 unexpected) in 6.712 seconds" (`focused-6.log`).
- Full Core `swift test`, unfiltered: exit 0, "Executed 1424 tests, with 0 failures (0 unexpected) in 1222.778 seconds" (`full-swift-test-2.log`, `full-swift-test-2.exit` = 0).
- `python3 -B Scripts/verify_xcode_scaffold.py`: "static structure passed" (`scaffold-1.log`).

Mutation controls (`mutation/`). Each fault was injected into the ACT sources, observed, and reverted. `git status` and `git diff HEAD` show no changes under `RoomScanCore/` at this entry, so the restored sources match `99e1e48`.

- M1, full cells only: Executed 17 tests, 10 failures (`M1-full-cell-only.log`).
- M1, full module only: the test process aborted with `Fatal error: Index out of range` after assertion failures in the ACT ceiling tests (`M1-full-module-only.log`). This is an observed crash, not a clean failure count.
- M2, unclipped tee: Executed 17 tests, 225 failures (`M2-unclipped-tee.log`).
- M3, coplanar flange: Executed 17 tests, 82 failures (`M3-coplanar-flange.log`), and Executed 18 tests, 88 failures (`M3-coplanar-flange-2.log`).
- M4, unfitted cross: Executed 17 tests, 41 failures (`M4-unfitted-cross.log`), and Executed 18 tests, 47 failures (`M4-unfitted-cross-2.log`).

The mutation runs executed 17 or 18 tests. Those counts match the earlier `focused-3` and `focused-4` inventories, so the runs predate the final 19-test inventory and the module-cap correction. The final inventory was not run under mutation.

Limits:

- The `99e1e48` commit message ends with stray text: a `>MSG` fragment and the shell line `git log --oneline -2; git status --short`. The history was not rewritten.
- The readiness directory records no unsigned iOS build, Simulator, or device result for this commit.
- The mutation evidence predates the module-cap correction, as noted above.

Evidence tier: macOS host Swift package XCTest (debug), mutation controls on the same host, and the scaffold static verifier. Not Simulator and not physical device.

## 2026-11-20, ArchViz Milestone 2 M2-B08 wall trim and aperture clearance fix (`m2-wall-trim-aperture-clearance-fix`)

This entry records the M2-B08 correction. The ACT reconciliation for `99e1e48` above is unchanged, and earlier entries are unchanged.

Defect (scrutiny synthesis M2-B08, blocking). The cove followed each wall's raw centerline. It ignored the resolved miter faces and the neighboring opening voids, which left inside overlap, outside gaps, and residual solid in declared openings. Separately, 3.5 in casing at a shared jamb occupied interior points of an adjacent valid portal. The reported case is a 96 in wall with a 12–48 in casing portal and a 48–84 in zero-casing portal, both at floor level with an 84 in head. The point u=49 in, v=0, h=40 in was solid.

Change:

- `RoomArchitecturalTrimGeometry.swift` (new): convex plan prisms, subtraction and intersection of trim pieces against plan prisms, and closed-solid meshes.
- `RoomArchitecturalWallFrames.swift` (new): the resolved placement of every wall, including its miter cuts, and the void of every declared opening.
- `RoomArchitecturalCoveMeshes.swift`: the cove is built per scene. Each face strip runs between the resolved miter faces. It is cut by the other walls' bodies, by cove kept on earlier walls, by the wall's own openings across the full cove band, and by the clear volumes of neighboring openings. The declared 0.1016 m height is kept away from cuts. Material and vinyl/wood selection are unchanged.
- `RoomArchitecturalShellMeshes.swift`: calls the scene-level cove builder.
- `RoomArchitecturalCasingClearance.swift` (new): casing is clipped to the resolved host face strip and to every declared void's clear volume. Touching a clear volume is allowed. Casing with no overlap keeps its whole box.
- `RoomArchitecturalOpeningAssemblies.swift`: casing members use the clearance path. Other members are unchanged.
- `RoomArchitecturalCoveBaseTests.swift`: `testPharmacyBayCoveSkipsThePortalOpeningOnItsWall` changed on purpose. Its expectations were raw-centerline values. They now use the derived miter faces (leading runs end at −3.5 in outside and +3 in on the room side) and the partition face and node (trailing runs).

Tests:

- `RoomArchitecturalCoveJoinClearanceTests.swift` (new, 11 tests): right-angle, acute, obtuse, and butt joins; the outer exterior return; a portal near the join; a portal reaching the corner; a high-sill portal at the joint; an acute join beside an adjacent portal; exact 4 in height; and no cove when undeclared. The oracle derives coverage from the wall planes and declared openings, and samples both faces.
- `RoomArchitecturalCasingClearanceTests.swift` (new, 4 tests): the shared jamb (12–48 in casing beside a 48–84 in zero-casing portal) yields 4 casing pieces, none inside the adjacent clear volume; a touching boundary keeps the full box; a high-sill neighbor clips only where its clear volume is occupied; casing at a corner stops at the resolved miter face.

Commands and results (readiness logs are under `room-scanner-archviz-readiness/m2-wall-trim-aperture-clearance-fix/`, outside the repository):

- `swift build --build-tests --scratch-path <readiness>/swiftpm`: exit 0, "Build complete!" (`build-impl-6.log`).
- Focused `swift test --skip-build --filter 'RoomArchitecturalCoveJoinClearanceTests|RoomArchitecturalCasingClearanceTests|RoomArchitecturalCoveBaseTests|RoomArchitecturalOpeningAssemblyTests'`: exit 0, "Executed 40 tests, with 0 failures" (`focused-impl-6.log`).
- Broader filter `RoomArchitectural|RoomNeutralScene|RoomWall|RoomOpening|RoomClearanceSwing|RoomPropertySpatial|RoomNeutralPolygon`: exit 0, "Executed 404 tests, with 0 failures" (`broader-impl-6.log`).
- Full Core `swift test`, unfiltered: exit 0, "Executed 1439 tests, with 0 failures (0 unexpected) in 1235.491 seconds" (`full-impl-6.log`, `full-impl-6.exit` = 0).
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, "static structure passed" (`scaffold-6.log`).
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, "Ran 166 tests" and "OK" (`python-unittest-6.log`).
- `git diff --check`: exit 0. The new untracked files were also checked for trailing whitespace and have none.

Mutation controls (`mutation/`). Each fault was installed in the sources, built, tested, and reverted from `mutation/originals/`. The restored files were checked against their recorded SHA-256 values.

- M1, raw-centerline cove: the HEAD version of `RoomArchitecturalCoveMeshes.swift` with the per-wall call site. Final run over the same 21 tests: "Executed 21 tests, with 18 failures". Fifteen failures are in `RoomArchitecturalCoveJoinClearanceTests` (9 of its 11 methods, including the new corner-portal and high-sill controls). Three are in `testPharmacyBayCoveSkipsThePortalOpeningOnItsWall`. The 4 casing tests passed, as expected for a cove-only fault (`m1-final-tests.log`). An earlier M1 run without the two new controls gave 15 failures and is superseded by this run. Restore: `restored-after-m1-final.txt` lists all three hashes, and each matches `sha256-before.txt`.
- M2, host-only casing: the `if member.kind == .casing, let frames` branch disabled, so casing keeps only its host box. Run over 23 tests: "Executed 23 tests, with 29 failures". The failing methods are `testCasingAtACornerStopsAtTheResolvedMiterFace`, `testCasingAtASharedJambStaysOutOfTheAdjacentPortal`, and `testHighSillNeighborClipsCasingOnlyWhereItsClearVolumeIsOccupied`. The touching-boundary control and the 19 assembly tests passed (`m2-tests.log`, `m2-diff.txt`). Restore: `cmp` shows the file is byte-identical to the original, SHA-256 `fc68c1a5…` (`restored-after-m2.txt`).

Limits:

- Evidence tier: macOS host Swift package XCTest (debug). This is not Simulator or physical-device evidence. No app code changed, so no unsigned iOS build was run.
- Clearance is shown with sampled occupancy probes checked against an independent oracle. Per-solid manifold success is not used as clearance evidence.
- A casing member that overhangs a nominal wall end still fails with `memberDoesNotFit`, as the existing failure tests require. Corner reach is handled by the resolved miter face.
- Other findings from the M2 reviews (ACT tile and tee material bindings, storefront mullion overlap, opening metadata in the integrated result, and finish selection) are outside this feature.

## 2026-11-20, ArchViz Milestone 2 M2-B09 standalone swing validation fix (`m2-opening-standalone-parameter-validation-fix`)

This entry records the M2-B09 correction. Earlier entries are unchanged.

Defect (scrutiny synthesis M2-B09). The standalone opening builder `RoomOpeningFamilyBuilder.door` never checked `arcDegrees`. A 45 degree swing built an assembly and kept 45.0 degrees in its swing metadata, so the standalone path accepted an arc that v1 does not support. The scene path rejected arcs other than 90, but it had no finite check. NaN and infinite arcs were reported as invalid swings instead of non-finite values.

Change:

- `RoomWallOpening.swift`: adds `RoomDoorSwing.supportedArcDegrees` (90), the one arc v1 supports. Both validation paths compare against it.
- `RoomArchitecturalOpeningMembers.swift`: `door()` checks the swing arc after the side check and before any member is built. A non-finite arc throws `nonFinite("swing.arcDegrees")`. Any other arc throws `invalid("swing.arcDegrees")`. No assembly or partial components are returned. Single and double-leaf doors share this path.
- `RoomArchitecturalSceneValidation.swift`: `validateDoor` checks finiteness first (`.nonFiniteValue` at `...kind.swing.arcDegrees`), then applies the exact 90 degree rule (`.doorSwingInvalid`).
- `RoomNeutralSceneOutput` is unchanged. Valid standalone metadata is unchanged, and the integrated path adds no duplicate swing or Rx metadata.

Tests:

- `RoomArchitecturalOpeningAssemblyTests.swift`: malformed-parameter rows for standalone door arcs 45, NaN, and +infinity, and for double-leaf arcs 45 and NaN. `testStandaloneAndSceneSwingValidationAcceptTheSameArcs` checks arcs 45, 89.5, 90.000001, 0, -90, 180, NaN, and both infinities on both paths. Only 90 is accepted. `testExactNinetyDegreeSwingsKeepMetadataMembersAndDigest` checks left-hand, right-hand, and double-leaf 90 degree doors for swing metadata, member kinds, and a deterministic digest.
- `RoomArchitecturalSceneOpeningTests.swift`: NaN and infinite arcs expect `.nonFiniteValue` at `...kind.swing.arcDegrees`.

Commands and results (logs are under `room-scanner-archviz-readiness/m2-swing-fix/`, outside the repository):

- Red, before the production fix: `swift test --filter 'RoomArchitecturalOpeningAssemblyTests|RoomArchitecturalSceneOpeningTests'`: "Executed 34 tests, with 16 failures" (`red-focused.log`). Build with `swift build --build-tests`: exit 0 (`red-build.log`).
- Green, after the fix, same filter: "Executed 34 tests, with 0 failures" (`final-focused.log`).
- Mutation M1, standalone arc guard removed: "Executed 34 tests, with 8 failures" (`mut-arc-guard.log`). Failing methods: `testMalformedParametersFailWithTypedErrors` and `testStandaloneAndSceneSwingValidationAcceptTheSameArcs`.
- Mutation M2, standalone finite guard removed: "Executed 34 tests, with 3 failures" (`mut-finite-guard.log`). All three are in `testMalformedParametersFailWithTypedErrors`: standalone door NaN, standalone door infinity, and double-leaf NaN. Each returned the invalid-parameter error where the test expected the non-finite error.
- Mutation M3, scene finite check removed: "Executed 34 tests, with 2 failures" (`mut-scene-finite.log`). Failing method: `testDoorsSitOnTheFloorAndUseExactNinetyDegreeSwings`, on the NaN and infinite arcs.
- After each mutation, the production file was restored and compared with its saved fixed copy using `cmp` (exit 0). SHA-256 of the restored files: `RoomArchitecturalOpeningMembers.swift` `cd16535494ee...`, `RoomArchitecturalSceneValidation.swift` `638a1ac457cd...`, `RoomWallOpening.swift` `0665b575f2d2...`.
- Full Core `swift test`, unfiltered, on the restored tree: exit 0 (`FULL_EXIT=0`), "Executed 1450 tests, with 0 failures (0 unexpected) in 1230.419 seconds" (`full-core.log`). The prior baseline was 1448 tests. The two additions are the equivalence and exact-90 tests.
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, "static structure passed" (`scaffold-swing-fix.log`).
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, "Ran 166 tests" and "OK" (`python-unittest-swing-fix.log`).
- `git diff --check`: exit 0.

Limits:

- Evidence tier: macOS host Swift package XCTest (debug) and the static scaffold verifier. No app target changed, so no unsigned iOS build and no Simulator run were made.
- The arc rule still lives in two validators, standalone and scene. Both now read one constant, but they remain separate checks.
- The previous entry's tail ends with a stray shell fragment (`ENTRYEND` and an `echo "APPEND_EXIT=..."` line) from an earlier faulty append. It is committed history, so it was not rewritten. This entry sits after it.

## 2026-11-20, ArchViz Milestone 2 material resolution and v1 compatibility fix (`m2-material-resolution-and-v1-compatibility-fix`)

This entry records the M2-B07 and M2-B10 correction and the cleanup of the stray M2-B08 shell fragment. Earlier entries are unchanged.

Defects. ACT main and cross tees drew no declared material (a nil binding), so they never drew a brushed-aluminum grid record. Opening finishes were bound by slot alone: frosted and security panes drew clear glass, wood door jambs and headers drew the metal frame record, and hollow-metal leaves drew the wood door record. A scene-bearing V1 palette without the opening records was rejected at generation, so prior and custom palettes could not generate.

Change:

- `RoomCeilingGridMaterials.swift` (new): `RoomCeilingGridMaterialBinding` names the canonical record `mat.ceiling.grid`, brushed aluminum on `builtin.metal.frame`. A nil or undeclared identifier throws `RoomCeilingGridMaterialError`.
- `RoomArchitecturalACTGrid.swift`: tiles keep the ceiling's material. Every main and cross tee draws the grid record.
- `RoomNeutralSceneGenerator.swift`: the grid identifier is resolved before any shell component is built, so a bad grid fails as `RoomNeutralSceneError.ceilingGrid` with no output. The nil-submesh exemption for tees is removed. Any submesh without a declared material is rejected.
- `RoomArchitecturalOpeningAssemblies.swift`, `RoomArchitecturalOpeningMembers.swift`, `RoomArchitecturalOpeningMaterials.swift`: four new slots (`woodFrame`, `metalLeaf`, `frostedGlazing`, `securityGlazing`) and records `mat.opening.frame.wood`, `mat.opening.leaf.metal`, `mat.opening.glass.frosted`, and `mat.opening.glass.security`. Door jambs and headers follow the frame (hollow metal, wood, or glass). Leaves follow the leaf (hollow metal, wood, or glass). Panes follow their glazing finish. A glass-frame door leaf, and its jambs and header, draw clear glazing. Security laminate reuses the clear glass resource with a laminate tint and 0.9 transmission, because no security resource is bundled.
- `RoomArchitecturalMaterialCompatibility.swift` (new): `effectiveMaterials(for:)` returns the scene's records plus each canonical record whose identifier the scene does not declare. Generation resolves against that set. A declared record under a canonical identifier wins. The stored scene value and its encoded bytes are not changed, so committed revisions stay byte-identical. A scene-free document still produces empty output.
- `RoomArchitecturalRoomFactory.swift`: the factory palette declares the opening and grid records.

Tests:

- New `RoomNeutralSceneGridMaterialTests.swift` (5 methods) covers grid record identity, tees bound to the grid while tiles keep the tile record, typed nil, undeclared, and malformed grid failures with no output, material-only grid rebinding, and a predating palette that resolves tees to the default.
- New `RoomArchitecturalMaterialCompatibilityTests.swift` (5 methods) covers committed bytes and digest kept through generation, generation equal to the declared-palette output with no undeclared identifier, scene-free empty output, authored records winning over defaults, and a malformed explicit opening mapping still failing typed.
- Updated `RoomNeutralSceneOpeningMaterialTests.swift`: canonical table, per-slot finishes, typed missing, nil, and unknown bindings for each slot, the O04 custom V1 palette as a positive regression, and material-only rebinding.
- Updated `RoomArchitecturalOpeningAssemblyTests.swift` (slot expectations and `testEachGlazingFinishDrawsItsOwnPaneSlot`), `RoomNeutralSceneGeneratorFailureTests.swift` (a nil tee is now rejected), `RoomArchitecturalSceneTests.swift` (pharmacy palette count 17), and `RoomArchitecturalSceneFixtures.swift` (a `withMaterials` helper, and the pharmacy palette declares the factory's canonical records).
- Updated `RoomScanStudio/RoomScanStudioTests/ArchVizResourceLibraryTests.swift` to add `builtin.glass.frosted`.

Docs cleanup. Line 7952 of this file ended with a stray `ENTRYEND` token, and line 7953 was a stray shell fragment (`echo "APPEND_EXIT=$?"; grep ...; git ... diff --check; echo "DIFF_CHECK_EXIT=$?"`) left by an earlier faulty append to the M2-B08 section. This change removes the token and deletes the fragment line. The sentence before them is unchanged. No other line changed. The M2-B09 entry's note about that fragment is historical and remains.

Commands and results (logs are under `room-scanner-archviz-readiness/m2-material-resolution-fix/`, outside the repository):

- Red, before production edits: `swift test --filter 'RoomNeutralSceneGridMaterialTests|RoomArchitecturalMaterialCompatibilityTests|RoomNeutralSceneOpeningMaterialTests|RoomArchitecturalOpeningAssemblyTests|RoomNeutralSceneGeneratorFailureTests'`: "Executed 58 tests, with 68 failures (17 unexpected)" (`red-focused.log`).
- Green, same filter: "Executed 58 tests, with 0 failures (0 unexpected)" (`green-focused-2.log`).
- Focused, ten classes after the fixture correction (adds `RoomArchitecturalSceneTests`, `RoomNeutralSceneGeneratorTests`, `RoomWallGeometryBudgetTests`, `RoomArchitecturalWallJoinRegressionTests`, and `RoomArchitecturalWallVolumeTests`): "Executed 141 tests, with 0 failures (0 unexpected)", exit 0 (`focused-after-fixture-fix.log`).
- First unfiltered `swift test`: "Executed 1462 tests, with 82 failures (1 unexpected)" in three test cases. `RoomArchitecturalSceneTests.testPharmacyBayRoundTripsEveryElementFamilyAndReencodesIdentically` expected a 12-record palette and got 16. `RoomNeutralSceneGeneratorTests.testMaterialReferencesResolveToSceneMaterials` and `testShuffledPartOrderCannotChangeOutputOrDigest` failed because the pharmacy fixture omitted the grid record. The fixture now declares the factory's canonical records, and the predating-palette test builds its predating scene explicitly (`swift-test-unfiltered.log`).
- Unfiltered `swift test` after the fix: "Executed 1462 tests, with 0 failures (0 unexpected) in 1230.125 seconds", exit 0 (`swift-test-unfiltered-final.log`).
- Mutation controls, run against the final tree. Each mutation is one line in a production file. Each one runs a filtered `swift test`, then restores the file from a saved copy and compares it with `cmp`.
  - Slot: frosted and security panes map to `.glazing` in `RoomArchitecturalOpeningMembers.swift`. Exit 1, "Executed 58 tests, with 13 failures". Matching controls include `testEachGlazingFinishDrawsItsOwnPaneSlot`, `testEachSlotFailsWithTypedMissingNilAndUnknownBindings`, `testOpeningFinishesFollowEachAssembliesAuthoredSemantics`, and `testRxPassThroughHasGlazingSillHeaderAndLedge`.
  - Nil tee: tee records bound to `nil` in `RoomArchitecturalACTGrid.swift`. Exit 1, "Executed 58 tests, with 11 failures". Matching controls include `testACTTeesDrawTheDeclaredGridRecordDistinctFromTheTile`, `testMaterialOnlyGridRebindingChangesOnlyTheTeeBindings`, and `testPaletteWithoutGridRecordResolvesTeesToTheDeclaredDefault`.
  - Palette rejection: any palette that needs a default throws, in `RoomArchitecturalMaterialCompatibility.swift`. Exit 1, "Executed 58 tests, with 18 failures (5 unexpected)". Matching controls include `testCustomV1PaletteWithoutOpeningRecordsResolvesToDeclaredDefaults`, `testPredatingDocumentKeepsItsCommittedBytesAcrossGeneration`, and `testPaletteWithoutGridRecordResolvesTeesToTheDeclaredDefault`.
  - Restore: `cmp` matched for all three files. SHA-256 before and after matched for `RoomArchitecturalOpeningMembers.swift` (`b56f58c2...`), `RoomArchitecturalACTGrid.swift` (`d5114e90...`), and `RoomArchitecturalMaterialCompatibility.swift` (`9e5c4b1a...`) (`fixed-sha256.txt`, `restored-sha256.txt`).
  - An earlier mutation run, made before the fixture correction, gave the same slot and nil-tee counts and 56 failures for the palette mutation (`run1-before-fixture-fix/`).
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, "static structure passed".
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, "Ran 166 tests", "OK".
- `python3 -B Scripts/verify_agent_guides.py`: exit 0, "0 findings".
- `git diff --check`: exit 0.
- Unsigned iOS build: `xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath <external> CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build`: "BUILD SUCCEEDED" (`unsigned-build.log`).
- App test on the discovered iPhone Simulator (iOS 26.3): `xcodebuild ... -only-testing:RoomScanStudioTests/ArchVizResourceLibraryTests ... test`: "Executed 13 tests, with 0 failures (0 unexpected)" and "TEST SUCCEEDED" (`archviz-resource-iphone-test.log`).

Limits:

- Evidence tier: macOS host Swift package XCTest (debug), a generic iOS unsigned build, and one iPhone Simulator run of `ArchVizResourceLibraryTests`. The full RoomScanStudio scheme on iPhone and iPad Simulators, the Slice 6 artifact inspector, and any UI check were not run.
- Compatibility defaults are derived, not stored. Generation resolves against the stored records plus the canonical defaults for absent identifiers. Code that reads material IDs from `scene.materials` alone will not find the grid or opening defaults for a predating document. No such consumer exists in the current Core or app code. A later authoring path that persists the defaults needs its own revision and tests.
- Storefront and window frame members still draw the hollow-metal frame record. No separate aluminum frame record is bundled.
- Security laminate uses the clear glass resource with a tint, not a dedicated resource.
- Texture repeats and UV scales are unchanged. They belong to `m2-resource-scale-calibration-fix`.

## 2026-11-20, ArchViz Milestone 2 storefront frame material closure (`m2-storefront-frame-material-closure-fix`)

This entry closes the storefront part of M2-B10. The 2026-11-20 material resolution entry above left aluminum storefront and window frame members on the hollow-metal record, `mat.opening.frame`. That limit is superseded here. Earlier entries are unchanged.

Change:

- `RoomArchitecturalOpeningAssemblies.swift`: new `RoomOpeningMaterialSlot.storefrontFrame` (raw value 9). The `frame` slot is documented as hollow metal only.
- `RoomArchitecturalOpeningMaterials.swift`: the canonical table binds `storefrontFrame` to `mat.opening.frame.storefront`. The record is opaque and reuses `builtin.metal.frame`. No texture bytes or resource were added.
- `RoomArchitecturalOpeningMembers.swift`: aluminum storefront jambs, sills, headers, transoms, and mullions draw `storefrontFrame`. Pass-through and drive-thru window jambs, sills, and headers draw it too, because those windows keep the shared storefront profile. Hollow-metal door frames still draw `frame`, wood frames draw `woodFrame`, and glass-frame doors draw `glazing`. Leaves, panes, ledges, and casings keep their slots.
- Compatibility: `RoomArchitecturalMaterialCompatibility.swift` needed no code change. A predating palette receives the record as a derived default, and its stored bytes are not rewritten. The factory palette declares the record. The pharmacy fixture palette count in `RoomArchitecturalSceneTests.swift` moves from 17 to 18.

Tests:

- `RoomNeutralSceneOpeningMaterialTests.swift`: `testMixedSceneFramesResolveFromAuthoredSemantics` (hollow metal, wood, glass, and aluminum storefront on one wall, 27 members); `testStorefrontFrameMembersDrawTheStorefrontRecordNeverTheHollowMetalRecord` (19 members, 11 of them frame members); `testStorefrontFrameRecordIsDeclaredOnTheSharedMetalAlbedo`; `testStorefrontRebindingChangesOnlyTheStorefrontMembers`. The canonical table and the storefront finish expectations now include `storefrontFrame`. The missing, nil, and unknown binding control iterates every slot, so it covers `storefrontFrame` without a special case.
- `RoomArchitecturalMaterialCompatibilityTests.swift`: `testPredatingPaletteSuppliesTheStorefrontRecordWithoutStoringIt`. The predating-document default check asserts the storefront record.
- `RoomArchitecturalOpeningAssemblyTests.swift`: the Rx pass-through slots expect `storefrontFrame`, and the storefront test pins every frame member to `storefrontFrame`.

Commands and results (repository root; logs are in `room-scanner-archviz-readiness/m2-storefront-frame-material-closure-fix/`, outside the repository):

- Red, before source edits: `swift build --build-tests` exit 0. `swift test --filter 'RoomArchitecturalMaterialCompatibilityTests|RoomArchitecturalOpeningAssemblyTests|RoomArchitecturalSceneTests|RoomArchitecturalWallJoinRegressionTests|RoomArchitecturalWallVolumeTests|RoomNeutralSceneGeneratorFailureTests|RoomNeutralSceneGeneratorTests|RoomNeutralSceneGridMaterialTests|RoomNeutralSceneOpeningMaterialTests|RoomWallGeometryBudgetTests'`: exit 1, "Executed 145 tests, with 51 failures (0 unexpected)". All 51 failures are in `RoomNeutralSceneOpeningMaterialTests` (49) and `RoomArchitecturalMaterialCompatibilityTests` (2). The hollow-metal, wood, and glass controls passed (`red-focused.log`).
- Green, same filter: exit 0, "Executed 146 tests, with 0 failures (0 unexpected)" (`green-same-filter-as-red.log`). The one test beyond the red count is the storefront rebinding control, which was added after the red run.
- Unfiltered `swift test`: exit 0, "Executed 1467 tests, with 0 failures (0 unexpected) in 1234.494 seconds" (`full-core.log`). That is the 1,462-test baseline from `1c05680` plus five new controls.
- Mutation: all 11 `.storefrontFrame` uses in `RoomArchitecturalOpeningMembers.swift` were changed to `.frame`, including the unreachable door branch. `swift test --skip-build` with the eight-class filter (`RoomNeutralSceneOpeningMaterialTests|RoomArchitecturalMaterialCompatibilityTests|RoomArchitecturalOpeningAssemblyTests|RoomArchitecturalSceneTests|RoomArchitecturalSceneOpeningTests|RoomArchitecturalOpeningJointTests|RoomArchitecturalOpeningEditingTests|RoomNeutralSceneGridMaterialTests`): exit 1, "Executed 94 tests, with 56 failures (0 unexpected)" (`mutant-focused.log`). Failing controls include `testMixedSceneFramesResolveFromAuthoredSemantics`, `testStorefrontFrameMembersDrawTheStorefrontRecordNeverTheHollowMetalRecord`, the missing, nil, and unknown `storefrontFrame` cases of `testEachSlotFailsWithTypedMissingNilAndUnknownBindings`, `testStorefrontRebindingChangesOnlyTheStorefrontMembers`, `testOpeningFinishesFollowEachAssembliesAuthoredSemantics`, `testStorefrontCountsMullionsAndPanesFromSpacingAndTransom`, `testRxPassThroughHasGlazingSillHeaderAndLedge`, and `testPredatingDocumentGeneratesTheDeclaredDefaultsAndNoOtherIdentifier`.
- Restore: the green file was copied before the mutation. After the copy back, `cmp` exited 0, and SHA-256 matched the pre-mutation hash `0f1d19334fc8fd0dd2f61b433199aea6e09b40f04354bb1c2503ba6ed20f9e59` (`members-green.sha256`). The restored run with the same filter gave exit 0, "Executed 94 tests, with 0 failures (0 unexpected)" (`restored-focused.log`).
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, "static structure passed".
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, "Ran 166 tests", "OK".
- `python3 -B Scripts/verify_agent_guides.py`: exit 0, "0 findings".
- `python3 -B Scripts/verify_archviz_resources.py` (source tree): exit 0 (`archviz-resources-source.log`).
- Unsigned generic iOS build: `xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath <readiness>/derived-data CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build`: exit 0 (`unsigned-ios-build.log`).
- `python3 -B Scripts/verify_archviz_resources.py --compiled-app <built RoomScanStudio.app> --report <readiness>/compiled-inventory.json`: exit 0 (`archviz-resources-compiled.log`).
- `xcodebuild ... -destination 'platform=iOS Simulator,id=<discovered iPhone, iOS 26.3>' -only-testing:RoomScanStudioTests/ArchVizResourceLibraryTests test`: exit 0, "Executed 13 tests, with 0 failures (0 unexpected)", "TEST SUCCEEDED" (`archviz-resource-iphone-test.log`).
- `git diff --check`: exit 0.
- Disk gate: important-usage capacity read 52.69 GB before the Core suite and 52.66 GB after the structural checks, and raw free space stayed at 11 GiB at each reading. No stop condition was reached.

Limits:

- Evidence tier: macOS SwiftPM XCTest (debug), a generic iOS unsigned build, the compiled-app resource inventory, and one iPhone Simulator run of the resource library tests. The full RoomScanStudio scheme on iPhone and iPad Simulators was not run, and no UI check was run.
- Storefront and window frames share the `builtin.metal.frame` albedo with hollow metal. The distinct record is a declaration and binding, not new texture bytes.
- Security glazing still shares clear glass bytes with its tint record. No new texture assets were added.
- A predating palette receives the storefront record as a derived default, not a stored one. Code that reads `scene.materials` alone will not see it, as the 2026-11-20 material resolution entry records.
- The aluminum-storefront branch of `doorFrameSlot` is unreachable, because a storefront never has a door profile.
## 2026-11-20, ArchViz Milestone 2 Rx retrieval, consultation, and will-call geometry (`m2-rx-accessible-retrieval-geometry-fix`)

Scope: M2-B11 accessible Rx counter and M2-B12 consultation and will-call geometry, corrected from the scrutiny finding on `m2-procedural-fixture-assemblies` (VAL-MESH-010, VAL-MESH-015, VAL-CORE-019). Validation rules and the accepted domain are unchanged: 42-inch transaction level, accessible height at most 34 inches, accessible width at least 36 inches, knee height from 27 inches up to the section height.

Changes:

- Rx counter: the L main run reaches the far end, and the return leg stands behind it, matching the clearance body. Storage and the privacy divider sit on the first run, with insets clamped so that 0.5-inch storage and a 1-inch remainder never invert a box. The accessible top is a cap over the knee volume at least one inch thick (34/33 case). When the knee height equals the section height (27/27), no cap fits, so the top stands behind the knee void and the void stays open to the top.
- Consultation: the half-enclosed front has an 18-inch half-width entrance (36 inches clear) with a 12-inch clear throat. Privacy glazing sits beside the jambs and never crosses the entrance. The full-height front has an 80-inch door with one leaf clear of the jambs, head, and floor, and privacy glazing from the 80-inch head up. The desk sits behind the seats with a 6-inch knee gap.
- Will-call: bay centers are empty. Boundary shelves form the floor under each row and the crown over the top row, with column dividers and backs. One merged 3-by-5 pixel numeral per bay stands on its floor and reads 1 through N in row and column order from the top left. Hanging rails are full width, flush with the carcass front, and carried by both side frames. The pickup ledge is full width and carried by both side frames.

Tests:

- Added `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRetrievalOracles.swift` (test-owned triangle, containment, and occupancy oracles).
- Added `RoomPharmacyRxCounterRetrievalGeometryTests.swift` (8 tests) and `RoomPharmacyWaitingRetrievalGeometryTests.swift` (9 tests).
- Updated `RoomPharmacyRxCounterAssemblyTests` (return-leg Z now at the back line) and `RoomPharmacyFixtureClinicalAssemblyTests` (consultation panel and glazing counts, full-height glazing from 80 inches, will-call shelf and numeral counts).

Commands and results, all on the final code (evidence root `<readiness>` = `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m2-rx-accessible-retrieval-geometry-fix/`):

- Red, before the production fix: `swift test --filter 'RoomPharmacyRxCounterRetrievalGeometryTests|RoomPharmacyWaitingRetrievalGeometryTests'`: exit 1, "Executed 16 tests, with 122 failures (3 unexpected)" (`red-focused-1.log`). The 16 tests were 7 Rx and 9 Waiting; the knee-height Rx test was added later. The failures were behavioral: inverted storage box, return leg at the customer line, sealed and single-glass fronts, filled bays, detached rails, and missing numerals.
- Focused green: the same filter, before the knee-height test was added: exit 0, "Executed 16 tests, with 0 failures (0 unexpected)" (`green-focused-2.log`).
- Rx and clinical set: `swift test --filter 'RoomPharmacyRxCounter|RoomPharmacyFixtureClinical|RoomPharmacyFixtureVariant|RoomPharmacyFixtureAssembly|RoomPharmacyFixtureScene|RoomPharmacyWaiting'`: exit 0, "Executed 92 tests, with 0 failures" (`rx-clinical-5.log`).
- Full Core suite: `swift test` with no filter: exit 0, "Executed 1484 tests, with 0 failures (0 unexpected)", "Test Suite 'All tests' passed" (`full-core-6.log`).
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, "static structure passed" (`scaffold-6.log`).
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, "Ran 166 tests", "OK".
- `git diff --check`: exit 0.
- Unsigned generic iOS build: `xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath <readiness>/derived-data CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build`: exit 0, "** BUILD SUCCEEDED **" (`unsigned-ios-build-6.log`).
- Disk gate: important-usage capacity read 53.06 GB, and raw free space read 13 GiB, before the Core suite. Both are above the 40 GB and 10 GiB thresholds.

Mutation and restoration evidence: each suite pairs a control with a mutant in one test. The control passes on the shipped geometry, and the mutant produces failures. Mutants covered: uniform 42-inch accessible top, metadata-only section, set-back 34/33 cap, closed 27/27 knee void, return leg at the customer line, sealed half-enclosed front, sealed full-height front, single-glass full-height front, filled bay, detached rails, and floating ledge.

Limits:

- Evidence tier: macOS SwiftPM XCTest (debug), a generic iOS unsigned build, and the static scaffold check. No UI, Simulator, or device check was run for this change.
- For a knee height equal to the section height, the clearance body still reserves the whole counter rectangle, including the open knee void. The mesh leaves that void open to the top. The footprint oracle allows that difference only inside the void.
- The consultation and will-call dimensions are design choices within the catalog ranges. The validation contract does not prescribe them.
- Numerals are 3-by-5 pixel glyphs and read at most two digits, which covers the 72-bay maximum.
- Scrutiny items out of scope for this feature and still open: cold storage swing, signage mirroring, retail bag well and backer, kiosk and seating floating parts, fixture name collision, and emissive slots.

## 2026-11-20, ArchViz Milestone 2 retail and waiting functional geometry (`m2-retail-waiting-functional-geometry-fix`)

Scope: M2-B13 POS bag wells and terminal clearance, tandem center arms and seat apertures, the wall-kiosk plate and cuff arms, the pegboard and slatwall double-gondola backer, and the endcap backer and product-proxy options. Stable fixture IDs are unchanged. No interactive snapping or finish sculpting was added.

Changes:

- POS: each bag well is an open five-part bin, with an 8-by-10-inch floor on the counter top, 0.75-inch walls, and 6-inch rims. The wells stay on the side opposite the terminal. No well shares volume with the payment-terminal mount for widths 36 to 96 inches, including 36.5, 47.25, and 95.75, one or two wells, and left or right terminals.
- Double gondola: slatwall has a 0.5-by-0.25-inch groove on each face at every 4-inch module, 17 per face at 72 inches. Pegboard stays a flat 0.25-inch board. The two backers have different meshes and volumes.
- Endcap: the catalog gains `backer` and `productProxies` components and the matching material slots. The backer closes the back face (0.25 inch pegboard, 0.75 inch slatwall with 18 grooves per face). Shelves stop at the backer. Product proxies are 5 inches tall, rest on each shelf, and stand against the backer. The `productProxies` default changes from false to true. Connector depth and height still match the run.
- Tandem seating: the interior arms are 3 inches wide, bridge the seat gap, and bear on both backrests. Every seat aperture stays clear.
- Wall-mount kiosk: the plate spans the last inch of depth and meets the housing back. The touch screen now stops at the cuff column and sits on the housing front, so it no longer overlaps the housing or the second cuff arm.

Tests:

- Added `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRetailWaitingFunctionalGeometryTests.swift` (12 tests). Its oracles measure generated mesh triangles: empty bin cavities, rim and floor occupancy, terminal and well overlap, seat apertures, arm and plate contact, backer groove and volume measurements, and endcap backer and proxy geometry. Each mutation test runs a control and a mutant.
- Updated `RoomPharmacyFixtureAssemblyTests` bag-well counts from 1 to 5 (default) and from 2 to 10 (two wells).
- One test case was invalid under the catalog rule of 24 inches of width per tandem seat. Four seats at 48 inches was replaced with 3 seats at 96 inches and 4 seats at 96 inches. The oracle itself is unchanged.

Commands and results. The evidence root `<readiness>` is `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m2-retail-waiting-functional-geometry-fix/`.

- Red, before production edits: `swift test --filter RoomPharmacyRetailWaitingFunctionalGeometryTests`: exit 1, 12 tests with 297 failures (`red2-test.log`). The failures showed solid wells, overlapping terminal geometry, floating arms and plates, a flat slatwall board, and missing endcap backer and proxies.
- Build after edits: `swift build --build-tests`: exit 0 (`final-build.log`).
- Focused green on final code: `swift test --filter RoomPharmacyRetailWaitingFunctionalGeometryTests`: exit 0, "Executed 12 tests, with 0 failures (0 unexpected)" (`final-focused.log`).
- Pharmacy and clearance family: `swift test --filter "RoomPharmacy|RoomClearanceSwing"`: exit 0, "Executed 152 tests, with 0 failures" (`final-family.log`).
- Full Core suite: `swift test`: exit 0, "Executed 1496 tests, with 0 failures (0 unexpected)" (`full-swift-test.log`). This run used the code before one comment-only edit. The comment was then rebuilt and rerun through the focused and family filters above.
- Python verifier tests: `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, "Ran 166 tests", "OK" (`final-python.log`).
- Scaffold: `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, "static structure passed" (`final-scaffold.log`).
- `git diff --check`: exit 0.
- Unsigned generic iOS build: `xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath <readiness>/derived-data CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build`: exit 0, "** BUILD SUCCEEDED **" (`final-ios-build.log`).
- Disk: `df` on `/System/Volumes/Data` read 18 GiB raw free before the iOS build. The important-usage figure was not re-measured in this run.

Mutation and restoration: seven source-level mutants were applied one at a time to restored copies of the production files. Each mutant was built and run through the focused filter. Each restore matched the pre-mutation `git diff` hash (`b28bd9e3e2b766bcaeb4f5a7c0de3f4914d10c391e94827b8455340570af8a50`). Logs are in `<readiness>/mut-*`.

- Solid bag well (floor widened to the rim height): fails the empty-cavity test and its solid-well control.
- Wells moved onto the terminal side: fails the terminal-clearance test, the overlap mutant, the empty-cavity test, and the solid-well control.
- Original 1.5-inch interior arms: fails the tandem contact test and the floating-arm mutant.
- Original 0.25-inch wall-plate gap: fails the kiosk connection test and the floating-plate mutant.
- Endcap backer option ignored (always pegboard): fails the endcap backer and proxy test and the ignored-endcap mutant.
- Endcap proxy option ignored (always on): fails the same two tests.
- Double-gondola backer option ignored (always flat): fails the pegboard-versus-slatwall test and the ignored-backer mutant.

Limits:

- Evidence tier: macOS SwiftPM XCTest in debug, the static scaffold check, and an unsigned generic iOS build. No Simulator, UI, device, or rendered-image check was run.
- The oracles measure mesh geometry only. They do not check visual appearance or real-world fit.
- Dimensions for the endcap backer, product proxies, POS bins, seat arms, and the screen position are design choices within the catalog ranges. The validation contract does not fix them.
- The endcap product-proxy default is now on, so default endcaps include stocked proxies.
- Milestone 4 interactive snapping and optional finish sculpting were not added.
- Still open from scrutiny and outside this feature: fixture name collision, emissive slots, cold storage swing, and signage mirroring.

## 2026-11-20, ArchViz Milestone 2 clinical sweep and emissive binding (`m2-clinical-sweep-emissive-binding-fix`)

Scope: M2-B14. Refrigerator, freezer, and safe door leaves, pivots, pulls, hardware, and clearance sweeps now come from one neutral layout, `RoomPharmacyDoorLayout`. The refrigerator LED and the compounding hood task strip bind their own emissive slots, `ledGlow` and `taskLight`. Fixture IDs are unchanged, and no under-counter refrigerator ID was added.

Changes:

- `RoomPharmacyDoorLayout` (Foundation only) gives each leaf its width, pivot edge, free edge, and closed direction. A single leaf turns on the side its declared swing names. A double door turns on both outer edges, and each leaf is half the inner width.
- Refrigerator leaves sit 1.5 inches inside each cabinet wall. On the 30-inch default that is a 27-inch single leaf or two 13.5-inch leaves. Freezer, safe, and cooler leaves span the full width.
- Pulls, the safe lever and latch bolt, the combination dial, and the safe knuckles are placed from each leaf's free or pivot edge. Earlier code placed them by leaf index, so they ignored handing.
- The clearance planner builds each hinge and radius from the same layout. The radius is now the measured leaf width. It was the cabinet width before, which caused the disclosed refrigerator false collision.
- The refrigerator LED moves to component `interiorLEDGlow` with slot `ledGlow`. The hood task strip moves from the powder-hood enclosure to a new `taskLightStrip` component with slot `taskLight`. The enclosure stays on `hood`.
- Cooler handles stand 2.25 to 3 inches inboard of each leaf's free edge, so they follow handing. Earlier code put every handle on the right edge.
- Legacy documents: a refrigerator saved without `ledGlow` takes its `interior` material, and a compounding station saved without `taskLight` takes its `hood` material. Only a missing slot is filled. Families without a predecessor still reject a missing slot, and out-of-order assignments still throw. Current-format bytes are unchanged.

Tests:

- New `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyDoorSweepOracleTests.swift` (10 tests). The oracles rebuild each hinge and radius from the generated leaf vertices and the declared handing, then build analytic quarter-disc sectors. Cases: single leaves for both handings and rotated placements, double leaves at measured widths, hardware on the free edge in every rotation, the refrigerator false collision (now clear), an independently built obstacle inside the true sweep (still red), the boundary following the quarter-disc radius, and rotated right-hand and double-leaf sweeps. Three mutation-control tests cover the cabinet-width sweep, the wrong-side hinge, and the wrong-side pull.
- New `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyEmissiveBindingTests.swift` (9 tests). These compose the pharmacy bay with a declared palette and check submesh material IDs and PBR values. The refrigerator LED resolves to its emissive material apart from the shelves and temperature display. Refrigerator glazing keeps its declared transmission. The task strip resolves apart from the hood enclosure. A shared-slot mutant and an opaque-rebound mutant both fail. Legacy refrigerator and compounding documents decode with migrated slots, the decode order check still rejects out-of-order input, and a family without a predecessor still rejects a missing slot.
- Updated `RoomClearanceContractCoverageTests` (refrigerator single and double counterparts use the measured 33-inch and 16.5-inch leaves at the 36-inch width) and `RoomPharmacyFixtureClinicalAssemblyTests` (the LED assertion uses `ledGlow`; door fixtures use a per-family inset).

Commands run from the repository root on macOS. Logs are under `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m2-clinical-sweep-emissive-binding-fix/`:

| Command | Exit | Observation |
| --- | --- | --- |
| `swift build --build-tests` before production edits | 0 | `baseline-build.log`, build complete. |
| `swift test --filter RoomPharmacyDoorSweepOracleTests` before production edits | red | `baseline-oracle-red.log`: 7 oracle tests, 44 failures on the original geometry. |
| `swift build --build-tests` on final code | 0 | `build-3.log`, build complete. |
| `swift test --filter 'RoomPharmacyEmissiveBindingTests\|RoomPharmacyDoorSweepOracleTests'` | 0 | 19 tests, 0 failures (`emissive-oracle-2.log`). |
| `swift test --filter 'RoomPharmacy\|RoomClearance\|RoomNeutralScene'` on final code | 0 | 655 tests, 0 failures, 0 unexpected, 1250 s (`focused-2.log`). An earlier focused run, before the emissive tests and the three mutation-control tests existed, ran 643 tests with 0 failures (`focused-1.log`). |
| `swift test` (full unfiltered Core suite) | 0 | 1515 tests, 0 failures, 0 unexpected, 1445 s. That is the 1496 recorded by the retail entry plus the 19 new tests. The 20 deprecation warnings are in unchanged store, recovery, and wall-budget tests (`full-swift-test.log`). |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | `Ran 166 tests`, `OK` (`python-tests.log`). |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed`, 305 s (`scaffold-verify.log`). |
| `git diff --check` | 0 | No whitespace errors. |
| Unsigned generic iOS build with a feature-specific external `-derivedDataPath` | 0 | `** BUILD SUCCEEDED **`, `CODE_SIGNING_ALLOWED=NO` (`ios-build.log`). |

Mutation and restoration. Each production mutant was applied to the working file, then built with `swift build --build-tests` and run with the focused filter. Each file was then restored from a saved copy under `<readiness>/mutants/`. The restored files match the saved originals byte for byte (`cmp` exit 0, identical SHA-256). A restored build and filtered run followed each restore.

| Control | Change | Result |
| --- | --- | --- |
| Cabinet-width sweep | `radius: leaf.width` replaced by the cabinet width in `RoomClearanceSwings.swift` | 31 failures: 3 in clearance contract coverage, 26 in the door-sweep oracle, 2 in clinical assembly. Restored: 29 tests, 0 failures. |
| Wrong-side hinge and pull | Handing swapped in `RoomPharmacyDoorLayout.swift` | 83 failures, all in the door-sweep oracle. Restored: 29 tests, 0 failures. |
| Shared-slot LED | `ledGlow` changed to `interior` in `RoomPharmacyColdStorageAssemblies.swift` | 5 failures: 4 in emissive binding, 1 in clinical assembly. Restored: 29 tests, 0 failures. |
| Opaque-rebound LED | Test palette binds the LED to the opaque shelf material | Test-side mutant. The emissive test asserts that the oracle reports the rebound, and that test passes. |

Evidence tier: macOS SwiftPM XCTest in debug, mutation controls on the working tree with byte-identical restores, the static scaffold check, and the unsigned generic iOS build named above. No Simulator, device, UI, or rendered-image check was run. The app does not reference the changed types.

Limits:

- The emissive tests declare their own palette. The default pharmacy bay palette declares no emissive material, so emissive values in a composed scene come from the caller.
- Dimensions are design choices within the catalog ranges: the 1.5-inch refrigerator inset, the 3-inch pull and lever offsets, the 9-inch dial offset, and the 2.25 to 3-inch cooler handle reach. The validation contract does not fix them.
- The legacy fill is a migration policy. It keeps a saved look. Documents saved after this change carry both slots explicitly.
- Still open from scrutiny and outside this feature: fixture name collision and extruded sign mirroring.

## 2026-11-20, ArchViz Milestone 2 resource scale calibration (`m2-resource-scale-calibration-fix`)

Scope: M2-B16. The bundled porcelain and fissured ACT albedo sheets hold 8 by 8 and 6 by 6 motifs. Their repeats had been declared at one motif, so each repeat showed several motifs. This entry keeps the pixels and declares whole-motif repeats. Core, the manifest, the verifier, and the docs now agree. The bundled PNG, HDRI, and budget bytes did not change, no persisted scene was rewritten, and UV0 and tangents are unchanged. B17 (Evening Interior HDRI) and B18 (finish tint and roughness) are outside this entry.

Measurement, independent of the implementation, from the bundled 2048 px albedo files (`motif-measurement.json` in the evidence directory):

| Sheet | Axis | Dominant cycles per image | Motif pitch | Declared repeat | Motifs per repeat |
| --- | --- | --- | --- | --- | --- |
| Porcelain `builtin-floor-porcelain-gray-24.png` | both | 8 | 0.6096 m (256 px) | 4.8768 m | 8 x 8 |
| Fissured ACT `builtin-ceiling-fissured-2x4.png` | columns | 6 | 0.6096 m (341.33 px) | 3.6576 m | 6 |
| Fissured ACT `builtin-ceiling-fissured-2x4.png` | rows | 6 | 1.2192 m (341.33 px) | 7.3152 m | 6 |

Autocorrelation peaks fall on whole pixels: 256 px for porcelain (exact) and 341 px for ACT (0.6090 m and 1.2180 m at one-pixel resolution). The FFT pitch is the reported value.

Changes:

- Core: `RoomArchitecturalResourceRepeat` (Foundation only) holds the repeat table. Porcelain is 4.8768 x 4.8768 m, ACT is 3.6576 x 7.3152 m, the other applicable 4 ft fields are 1.2192 x 1.2192 m, and vinyl cove is 3 ft (0.9144 x 0.9144 m). `uvScale(forAlbedo:)` throws for an unlisted resource. The factory palette, opening materials, and ceiling grid materials read this table instead of literals.
- Core references nine bundled albedos: paint.white, metal.satin, metal.frame, wood.door, wood.trim, laminate.counter, glass.clear, glass.frosted, and vinyl.cove. Frosted glazing is a Core-declared 4 ft field, so it stays in the table. The scrutiny count of eight omitted it.
- Manifest: the porcelain and ACT albedo, normal, and roughness records carry the calibrated repeats. Each calibrated record has a `motifGrid` (8 x 8 at 0.6096 m; 6 x 6 at 0.6096 x 1.2192 m). Finishes `finish.floor.matte-gray-24-porcelain` and `finish.ceiling.fissured-2x4-act-tile` carry matching uvScale values. Each basis separates the curated override from provider metadata. The format decision log and `reviewedOn` (2026-11-20) are updated. PNG bytes, budgets, and digests are unchanged.
- Provider dimensions, retained ambientCG metadata and not used as physical scales: Tiles040 reports 0 x 0. OfficeCeiling001 reports 385 x 385 with no unit. The unit is unverified, so neither value sets a repeat.
- App catalog: `ArchVizPhysicalScale.motifGrid` is an optional decoded field.
- Verifier (`Scripts/verify_archviz_resources.py`): checks that each motif grid multiplies to the declared repeat and the measured pitch, that every channel and finish matches its albedo scale and basis, that the Core repeat table matches the manifest, that Core declarations reference the table with no numeric uvScale literal, and that restored 0.6096 values are rejected.
- Docs: `Docs/dependencies.md` finish rows, provider-dimension notes, the calibrated-sheet note, and the Core repeat rule.

Tests:

- New `RoomScanCore/Tests/RoomScanCoreTests/RoomArchitecturalResourceRepeatTests.swift` (4 tests): every live record declares its table repeat; the table covers the Core resources and both sheets; calibrated repeats are whole multiples of the measured pitch; a restored 0.6096 default is reported as a mismatch.
- `RoomNeutralSceneGeneratorTests.testLiveRecordRebindAtDifferentRepeatKeepsPositionsIndicesUV0AndTangents`: rebinding a live record at the porcelain repeat keeps positions, indices, UV0, and tangents.
- `ArchVizResourceLibraryTests` (app): `testCoreRecordsMatchCatalogScaleByAlbedoResource` compares `RoomArchitecturalRoomFactory.Palette.materials()` and `RoomOpeningMaterialBindings.canonicalMaterials()` with catalog scales by albedo ID. `testCoreRepeatTableMatchesEveryListedBundledRecord` and `testEveryChannelSharesItsAlbedoPhysicalScaleAndBasis` cover the table and the channels.
- `Scripts/test_verify_archviz_resources.py`: negative controls on temporary copies for restored 0.6096 porcelain and ACT values, missing `motifGrid`, channel and finish scale drift, a numeric uvScale literal in Core, a declaration without a table reference, table drift against the manifest, and a Core resource missing from the table. A live-pass case is included.

Commands and results (evidence directory `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m2-resource-scale-calibration-fix/`):

| Command | Exit | Observation |
| --- | --- | --- |
| App focused, before the calibration changes: `xcodebuild ... -only-testing:RoomScanStudioTests/ArchVizResourceLibraryTests test` | failed | `app-red-test.log`: 16 tests, 60 failures. `testCoreRecordsMatchCatalogScaleByAlbedoResource` (48), `testCoreRepeatTableMatchesEveryListedBundledRecord` (6), and `testEveryChannelSharesItsAlbedoPhysicalScaleAndBasis` (6) failed. The other 13 tests passed. |
| Core and Python red observations during implementation | failed | Core: `testEveryLiveRecordDeclaresItsBundledResourceRepeat` failed while every record still declared 0.6096. Python: 8 errors and 2 failures before the verifier changes. These logs were not kept. |
| `swift test --filter 'RoomArchitecturalResourceRepeatTests\|RoomNeutralSceneGeneratorTests'` | 0 | 18 tests, 0 failures (`core-focused-green.log`). |
| `swift test` (unfiltered Core) | 0 | 1526 tests, 0 failures, 0 unexpected, 1410.8 s (`core-unfiltered.log`). Core sources were last edited before this run began. |
| App focused on the final tree, iPhone Simulator (iOS 26.3), `-only-testing:RoomScanStudioTests/ArchVizResourceLibraryTests test` | 0 | 16 tests, 0 failures, `** TEST SUCCEEDED **` (`app-final-test.log`). |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | `Ran 176 tests`, `OK` (`final-python-tests.log`). |
| `python3 -B Scripts/verify_archviz_resources.py` | 0 | `ArchViz resource library passed`. |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | `PASS: 9 tracked guides`, 0 findings. |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed`. |
| `git diff --check` | 0 | No whitespace errors. |
| Unsigned generic iOS build, `CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO`, derived data in the evidence directory | 0 | `** BUILD SUCCEEDED **` (`final-unsigned-build.log`). |
| `python3 -B Scripts/verify_archviz_resources.py --compiled-app <built app> --report inventory.json` | 0 | 55 compiled files, 132,540,999 unique bytes (126.4 MiB). The approximate 97 MiB target is not a threshold. The total matches the earlier figure except for the manifest JSON, which grew by about 2.7 KB (`final-compiled-inventory.log`). |
| Search of app Swift for `0.6096`, `0.9144`, `1.2192`, `2.4384`, `4.8768`, `3.6576`, `7.3152` | no hits | No calibration literal remains in app Swift. |

Mutation and restoration: no byte-level mutation was applied to the live tree in this entry. The negative controls run on temporary copies inside the Python suite. The red runs above came before the fix.

Evidence tier: macOS SwiftPM XCTest in debug, a focused iOS Simulator XCTest run, the unsigned generic iOS build, static checks, and numeric measurement of the bundled PNG files. No rendered image, device, or UI check was run. Pixels did not change, so no contact-sheet review was needed. The full iPhone and iPad scheme runs are not part of this entry. The integration-export-worker procedure places them at milestone close.

Limits:

- The autocorrelation peak falls on whole pixels (341 px for ACT). The FFT pitch is the reported value.
- The OfficeCeiling001 provider unit is unverified. It is documented as metadata only.
- The 4 ft and 3 ft repeats are curator-declared, not measured.
- Finish tint and roughness (B18) and the Evening Interior HDRI (B17) are unchanged.
- `finish.floor.seamless-clinical-epoxy` keeps its 8 ft (2.4384 m) scale. Core does not reference that resource.

## 2026-11-20, ArchViz Milestone 2 evening exterior HDRI correction (`m2-evening-exterior-hdri-fix`)

Scope: M2-B17. The Evening Interior Showcase HDRI was Poly Haven `warm_restaurant_night`, an indoor restaurant interior lit by artificial night light. This entry replaces only that bundled source with the CC0 exterior natural-light dusk environment Poly Haven `qwantani_dusk_2`. The preset is unchanged: `RoomHDRI.eveningInteriorShowcase`, raw value `evening-interior-showcase`, resource ID `builtin.hdri.evening-interior-showcase`, and filename `builtin-hdri-evening-interior-showcase.hdr` with its existing PBX membership. The other four HDRIs, the five-case Core enum, the surface textures, and the calibration are unchanged. B18 (finish tint and roughness) is outside this entry.

Source and license:

- Poly Haven, https://polyhaven.com/a/qwantani_dusk_2, CC0-1.0. Authors: Greg Zaal (Photography) and Jarod Guest (Processing).
- Download: https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/2k/qwantani_dusk_2_2k.hdr, the 2K Radiance RGBE file, copied byte for byte. Provider MD5 `6d1822dac44042b5b9c2a5f9a0ee9f5d` matched the provider info API and the downloaded bytes.
- 6456886 bytes, SHA-256 `7094cf5245937b55c1a64a97438625eaa13a2879950e2e451c5e01a51e0b9f48`, 2048 x 1024, 360 x 180 degrees.
- Provider categories retained from the provider info API: "Mountains & Hills/Hilltops & Viewpoints/Lakeside Hilltops". Tags: outdoor, natural light, nature, skies, clear, low contrast, sunrise-sunset, partly cloudy. Attributes: time_of_day dusk, light_type natural, environment outdoor, sky_view open.

Candidates not chosen, all 2K Radiance from Poly Haven: `qwantani_dusk_1` (max 4.265625), `evening_road_01` (max 28.8125; the file carries Photoshop comment lines), and `twilight_sunset` (urban brick and house scene; max 1724.0).

Changes:

- The bundled file keeps its name and changes from 5710994 to 6456886 bytes.
- Manifest: byte count, SHA-256, and source identity (asset ID, page and download URLs, source MD5). New `environmentReview` record: category `exterior-natural-light-evening`, setting outdoor, light source natural, time of day dusk, provider category and tags, provider attributes, the retired source, reviewedOn 2026-11-20, and the review basis.
- Verifier (`Scripts/verify_archviz_resources.py`): checks the evening category, outdoor and natural-light tags, and attributes; rejects the retired `warm_restaurant_night` source in the manifest and the dependency inventory; and checks that each byte-identical HDRI matches its recorded source MD5.
- Python controls (`Scripts/test_verify_archviz_resources.py`): 8 new tests, listed below.
- Swift catalog: optional `ArchVizResourceRecord.environmentReview` field.
- App XCTest: evening oracle values updated; new `testEveningShowcaseHDRIIsReviewedAsExteriorNaturalLightEvening`.
- `Docs/dependencies.md`: Poly Haven asset list, Daylight HDRI row, and a note on the exterior category.

Independent oracle: `oracle_rgbe.py` (NumPy and Pillow, outside the repository, kept in the readiness folder). It decodes Radiance RLE without the app decoder and reports the maximum channel and Rec. 709 mean luminance over the bundled files.

| Case | Maximum channel | Mean luminance |
| --- | --- | --- |
| `morning` | 164352.0 | 0.7032729660708108 |
| `midday-clear` | 114432.0 | 0.7177460201812691 |
| `overcast-soft` | 6.703125 | 0.8600150270765647 |
| `golden-hour` | 51.625 | 0.6381627445083685 |
| `evening-interior-showcase` (new) | 82.75 | 0.5980906549501058 |

The replaced indoor file measured 18112.0 and 0.5186490573869843. The four unchanged cases match their recorded values. The new evening file has upper-hemisphere mean luminance 1.0969 and lower 0.0993. Its brightest pixel sits 4.83 degrees below the horizon at azimuth -15.03 degrees, luminance 77.0. That is a dusk glow in the environment, not a light fixture.

Visual review: the contact sheet (`review-final/hdri-contact-sheet.png`) shows the evening tile as an open dusk landscape with a lake on the horizon and no interior or artificial lights.

Commands and results (evidence in the readiness folder `m2-evening-exterior-hdri/`):

| Command | Exit | Observation |
| --- | --- | --- |
| `python3 -B oracle_rgbe.py review-final <five bundled HDRIs>` | 0 | Values above; `oracle-stats.json` and contact sheet written. |
| `python3 -B Scripts/verify_archviz_resources.py` | 0 | `ArchViz resource library passed`. |
| `python3 -B -m unittest -v Scripts.test_verify_archviz_resources` | 0 | 64 tests, OK, including the 8 new evening controls. |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 184 tests, OK. |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 tracked guides, 0 findings. |
| `python3 -B Scripts/select_simulators.py --self-test` | 0 | Self-test passed; selected runtime `com.apple.CoreSimulator.SimRuntime.iOS-26-3`. |
| Focused app XCTest, `-only-testing:RoomScanStudioTests/ArchVizResourceLibraryTests`, dynamically selected iPhone Simulator, iOS 26.3 | 0 | 17 tests, 0 failures, `** TEST SUCCEEDED **` (`focused-test.log`). |
| Decode-mismatch control: evening oracle set to the replaced file's values, same focused test | 65 | `XCTAssertEqualWithAccuracy failed: ("82.75") is not equal to ("18112.0")`, and mean luminance `0.598...` against `0.5186...`. The test file was restored; its SHA-256 was identical before and after. |
| Focused app XCTest on the restored tree | 0 | 17 tests, 0 failures (`focused-restored-test.log`). |
| `swift test` (unfiltered Core) | 0 | 1526 tests, 0 failures, 0 unexpected, 1429.4 s (`core-swift-test.log`). |
| Unsigned generic iOS build, `CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO`, external derived data | 0 | `** BUILD SUCCEEDED **` (`unsigned-build.log`). |
| `python3 -B Scripts/verify_archviz_resources.py --compiled-app <built app> --report archviz-compiled-report.json` | 0 | 55 compiled files, 133288066 unique bytes (127.11 MiB; not a threshold). |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` (rerun after this entry's docs edit). |
| `git diff --check` | 0 | No whitespace errors. |

Digest inventory: the manifest, source tree, and compiled app agree for all five HDRIs. The compiled evening file's SHA-256 equals the source file's, `7094cf52...`. The five compiled SHA-256 values are morning `18dad5ed...`, midday-clear `46798c54...`, overcast-soft `312b1b04...`, golden-hour `b065f104...`, and evening-interior-showcase `7094cf52...`. All five are distinct.

Negative controls (Python, new): stale indoor category, artificial-light tag, missing category record, stale `warm_restaurant_night` provenance, the retired source in the dependency inventory, a duplicate digest, and a one-byte alteration with recomputed manifest digests. The alteration fails on the source-MD5 check. The positive control `test_live_evening_exterior_review_passes` passes. The app decode-mismatch control is listed above.

Evidence tier: Simulator XCTest on an iPhone (iOS 26.3), SwiftPM XCTest on macOS, unsigned generic iOS build, compiled-app inventory, independent Python decode and statistics, and visual review of the contact sheet. No physical device, Quick Look, or UI evidence was produced.

Limits:

- Networking was not disabled at host level. That would change the host network, which was not authorized. The decode path is local only. `catalog_source_errors` rejects URLSession, URLRequest, and http tokens in the ArchViz catalog sources, and the catalog reads bundle files only. The validation contract's "app XCTest with networking disabled" is therefore not fully evidenced by a host-level run.
- The full iPhone and iPad schemes were not run for this feature. The integration-export-worker procedure defers them to milestone close.
- The HDRI is environment geometry only and has no physical meter scale.
- The CC0 statement is Poly Haven's license page, fetched 2026-11-18 and recorded in `Docs/dependencies.md`. The asset's category and attributes were read from the provider info API on 2026-11-20.
- The user-facing preset label "Evening Interior Showcase" is kept. Older spec text still describes the earlier indoor restaurant source.
- B18 (finish tint and roughness) remains open.

## 2026-11-24, ArchViz Milestone 2 evening HDRI host-offline reconciliation (`m2-evening-exterior-hdri-fix`)

This entry reconciles the 2026-11-20 evening exterior HDRI entry above, which stays unchanged. It adds the bounded host-offline canary evidence that entry lacked, a fresh independent decode, and fresh gates on the current tree. It changes no HDRI bytes. The bundled file is still the commit `a81c95a` source: Poly Haven `qwantani_dusk_2`, 6456886 bytes, SHA-256 `7094cf5245937b55c1a64a97438625eaa13a2879950e2e451c5e01a51e0b9f48`.

Changes:

- `RoomScanStudio/RoomScanStudioTests/ArchVizResourceLibraryTests.swift` (SHA-256 `16ba19649aedad53fe84fc8a4f50002f7b7458e94b1956b4680eeb9f24747264`, 54 insertions and 1 deletion against HEAD) adds `testHostNetworkCanaryMatchesExpectedReachability`. The test is validation-only. It skips unless `ARCHVIZ_CANARY_URL` is set. Otherwise it makes one ephemeral, proxy-free request with a five-second bound. It expects HTTP 200 with body `archviz-canary-ok` when `ARCHVIZ_CANARY_EXPECT_ONLINE=1`, and a denied request otherwise. It never reads resource bytes.
- The canary server, route and restore scripts, transcripts, and independent decode output stay outside the repository in `room-scanner-archviz-readiness/m2-evening-exterior-hdri-fix/`.

Commands and results (`logs/` paths are in that folder):

| Command | Exit | Observation |
| --- | --- | --- |
| Restored-tree build for testing, iPhone Simulator `B6BA41DF-228F-4FF6-B7C4-98176EAB7B1E` (`logs/restored-build.log`) | 0 | Build succeeded on the restored test file. |
| Decode-mismatch control: evening oracle set to the replaced indoor values, focused test (`logs/mutation-control.log`) | 65 | Two `XCTAssertEqualWithAccuracy` failures (82.75 against 18112.0, and mean 0.598 against 0.5186). The test file was restored and its SHA-256 matched the pre-mutation value. |
| Online phase: host probe, then `test-without-building` of the complete `ArchVizResourceLibraryTests` class, canary expecting online (`logs/online/online-class.log`) | 0 | 18 tests, 0 failures. Canary passed (0.214 seconds). The server logged the Simulator request. |
| Offline phase: route preflight (only en0 active), pre-offline probe, Wi-Fi off, then the complete class with canary expecting denial (`logs/offline-run2-transcript.log`) | 0 | After disable: no active interface and no en0 IPv4. Host probe `curl` rc=7, HTTP 000. Class: 18 tests, 0 failures. Canary passed (0.056 seconds) through the denial branch. Canary requests inside the offline window: 0. |
| Exit-trap restore (same transcript) | 0 | Wi-Fi on, en0 `192.168.1.162`, post-restore host probe HTTP 200, script exit 0. |
| Post-restore phase: host probe, then the complete class, canary expecting online (`logs/post-restore-run2-transcript.log`) | 0 | Host probe HTTP 200. 18 tests, 0 failures. Canary passed (0.276 seconds). The server logged the Simulator request at 18:06:46. No listener on port 18765 afterwards. |
| `swift test` (unfiltered Core, `core-build/`, `logs/core-swift-test.log`) | 0 | Executed 1526 tests, 0 failures (0 unexpected), 1446.1 seconds. |
| `xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath unsigned-derived CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build` (`logs/unsigned-build.log`) | 0 | `** BUILD SUCCEEDED **`, zero `error:` lines. |
| `python3 -B Scripts/verify_archviz_resources.py` (`logs/verify-archviz-source.log`) | 0 | `ArchViz resource library passed`. |
| `python3 -B Scripts/verify_archviz_resources.py --compiled-app <built app> --report archviz-compiled-report.json` (`logs/verify-archviz-compiled.log`) | 0 | 55 compiled files, 133288066 unique bytes (127.11 MiB; approximate, not a threshold). |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (`logs/python-unittest.log`) | 0 | 184 tests, OK. |
| `python3 -B Scripts/verify_agent_guides.py` (`logs/verify-agent-guides.log`) | 0 | 9 tracked guides, 57 recognized commands, 0 findings. |
| `python3 -B Scripts/verify_xcode_scaffold.py` (`logs/verify-xcode-scaffold.log`) | 0 | `static structure passed`. |
| `git diff --check` (`logs/git-diff-check.log`) | 0 | No output. |

Independent decode: `independent_rgbe.py` reads the bundled bytes directly, separate from the app decoder. It was rerun on the five bundled files (`independent-stats-rerun.json`). All five SHA-256 values are distinct. The evening file is 2048 by 1024 (`-Y 1024 +X 2048`), 6456886 bytes, MD5 `6d1822dac44042b5b9c2a5f9a0ee9f5d`, with no trailing bytes. With the half-step convention, its maximum channel is 82.75 and its mean luminance is 0.598090654950687. The no-half-step variant gives 82.5 and 0.5954472430661996. The app oracle (82.75 and 0.5980906549501058) agrees to about 1e-12. Upper-hemisphere mean is 1.0969 and lower is 0.0993. The brightest pixel is 82.75 at elevation -4.83 degrees, a sun glow near the horizon, not a fixture.

Digest inventory: the compiled evening file's SHA-256 equals the source file's `7094cf52...`. The five compiled values are distinct, and the compiled-app verifier passed.

Evidence tier: Simulator XCTest on an iOS 26.3 runtime, SwiftPM XCTest on macOS, unsigned generic iOS build, compiled-app inventory, and independent Python decode. The offline window used a real Wi-Fi interface change on this Mac, authorized for this bounded run and restored afterwards. Denial was observed host-side (curl to `192.168.1.162:18765` failed, rc=7) and from the Simulator test process (the canary's denial branch). This is not physical-device evidence.

Run history: the first offline run (`logs/offline-run1/`) passed 18 of 18 and restored Wi-Fi. But its restore phase overwrote the server log, so that run cannot show the offline-window request count. The first post-restore run (`logs/post-restore-run1/`) also passed. The run recorded above used per-window request counting and saved transcripts. Both runs used the same prebuilt xctestrun.

Limits:

- `XCTAttachment` defaults to deleting attachments on success, so the canary's outcome string (for example the URL error code) is not exported. Denial evidence is the test's pass branch, which only passes when the request fails in denial mode, the host probe transcript, and the zero-request server count.
- Route preflight ran before each change. Only en0 was active, with no other IPv4 interface. Router, DNS, proxy, firewall, and account settings were not touched.
- The canary lives in test code under `RoomScanStudioTests`. The guest-network scanner in `Scripts/verify_xcode_scaffold.py` reads only Core, App, Features, Infrastructure, and Professional sources, so it does not scan the canary. The production source change set is unchanged by this entry.
- The "networking was not disabled at host level" limit in the 2026-11-20 entry is superseded for the canary by the bounded run above.
- The full iPhone and iPad schemes were not run here. The integration-export-worker procedure defers them to milestone close. That gate is still open.
- No physical device, Quick Look, AirDrop, or third-party import evidence.
- B18 (finish tint and roughness) remains open.

## 2026-11-24, ArchViz Milestone 2 finish procedural resolution (`m2-finish-procedural-resolution-fix`)

Scope: M2-B18 (VAL-MESH-016). The catalog decoded only the albedo, normal, roughness, match, and UV fields of each finish. The manifest's `category`, `baseColorTint`, `roughnessFactor`, `metallicFactor`, and `transmission` values never reached the app. This entry adds typed decoding for those values and an app-local resolver that validates them. It changes no resource bytes, manifest values, or Core code.

Changes:

- `RoomScanStudio/Infrastructure/ArchViz/ArchVizResourceCatalog.swift`: `ArchVizFinishRecord` decodes every procedural key. An absent key fails decoding. `null` is accepted only for `normalResourceID`, `roughnessResourceID`, and `transmission` on non-glass categories. `ArchVizTint` decodes exactly three channels. `ArchVizTransmission` requires indexOfRefraction, amount, and roughness. `ArchVizFinishCategory` is a closed set, and only `glass` is transmissive.
- `RoomScanStudio/Infrastructure/ArchViz/ArchVizFinishResolver.swift` (new): `ArchVizFinishResolver` checks finish identity (non-blank and unique), transmission presence by category, and finite parameter domains. Factors and tint channels must lie in 0 to 1. The index of refraction must lie in Core's `RoomPBRMaterialLimits.indexOfRefractionRange`. Transmission amount and roughness must lie in 0 to 1, and UV scale must be positive and finite. It also checks each map's existence, role, and verified bytes (size and SHA-256 through `verifiedData`), and that the UV scale equals the albedo's declared meters. It returns `ArchVizResolvedFinish` values and typed `ArchVizFinishResolutionError` cases, and it never substitutes a default. It does not decode PNG pixels. Pixel decode coverage stays in `ArchVizResourceLibraryTests`.
- `RoomScanStudio/RoomScanStudioTests/ArchVizFinishResolverTests.swift` (new, 14 tests): a literal oracle for all 20 finishes; gondola, glass, walk-off, and cove pairs; distinct procedural signatures; omitted keys; tint length; transmission by category; parameter domains including NaN, infinities, and inclusive boundaries; UV scale; unknown and wrong-role maps; missing and altered map bytes; identity; and exact restoration. Fixtures link the bundled files, and each mutation changes one manifest field or one named file.
- `RoomScanStudio.xcodeproj/project.pbxproj`: explicit file references, group children, and Sources-phase membership for both new files.
- `Scripts/verify_archviz_resources.py`: lists the new app and test sources. `EXPECTED_PROCEDURAL` mirrors the design oracle (category, tint, roughness, metallic, transmission). `procedural_finish_errors` checks each finish's keys, domains, and oracle values.
- `Scripts/test_verify_archviz_resources.py`: 12 new controls for the live pass, omitted roughness and transmission keys, a two-channel tint, glass without transmission, an opaque finish with transmission, frosted transmission roughness drift, a gondola tint swap, stainless metallic drift, roughness out of range, and missing PBX membership for both new files.

The frosted tint row (0.96, 0.97, 0.98) follows the manifest. The design spec gives no frosted tint, so the manifest is the inventory the feature names as the design source.

Mutation check: three faults were applied together. The missing-transmission rejection was skipped, `roughnessFactor` defaulted to 1 when absent, and the UV mismatch rejection was skipped. The focused run exited 65 with four failing test cases (five assertions): `testExactRestorationResolvesEveryFinishAgain`, `testOmittedRequiredFieldsFailDecodingWithoutDefaults`, `testTransmissionFollowsTheDeclaredCategory`, and `testUVScaleMustBePositiveFiniteAndMatchTheAlbedoSize`. Both Swift files were then restored from backups, and `cmp` reported them identical. The focused run repeated on the restored code passed.

Commands and results (iPhone destination chosen by `select_simulators.py`, iOS 26.3 runtime; logs are in the readiness folder `m2-finish-resolver-1795563496898/`):

| Command | Exit | Observation |
| --- | --- | --- |
| `xcodebuild ... -only-testing:RoomScanStudioTests/ArchVizFinishResolverTests -only-testing:RoomScanStudioTests/ArchVizResourceLibraryTests ... test` | 0 | ArchVizFinishResolverTests: 14 executed, 0 failures. ArchVizResourceLibraryTests: 18 executed, 1 skipped (`testHostNetworkCanaryMatchesExpectedReachability`, no canary URL supplied), 0 failures. `** TEST SUCCEEDED **` |
| Same focused command, restored tree | 0 | 14 and 18 as above |
| Mutation run (three faults, described above) | 65 | Four failing test cases, five assertions, all in the expected tests |
| `swift test` (unfiltered Core) | 0 | 1526 executed, 0 failures, 1416.7 s |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | 196 tests, OK |
| `python3 -B -m unittest discover -s Scripts -p 'test_verify_archviz_resources.py' -v` | 0 | 76 tests, OK, including the 12 new controls |
| `python3 -B Scripts/verify_archviz_resources.py` | 0 | `ArchViz resource library passed` |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` |
| `python3 -B Scripts/select_simulators.py --self-test` | 0 | `simulator selector self-test passed` |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | 9 tracked guides, 0 findings |
| `xcodebuild ... -sdk iphoneos -destination 'generic/platform=iOS' ... CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build` | 0 | `** BUILD SUCCEEDED **` |
| `python3 -B Scripts/verify_archviz_resources.py --compiled-app <built app> --report archviz-compiled-report.json` | 0 | 55 compiled files, 133288066 unique bytes (127.11 MiB) |
| `python3 -B Scripts/inspect_slice6_ios_artifact.py --app <built app> --output ios-artifact-inspection.json` | 0 | Forbidden-marker positive control PASS; Slice 5 required markers retained PASS |
| `git diff --check` | 0 | No whitespace errors |

Evidence tier: Simulator XCTest on an iPhone (iOS 26.3), SwiftPM XCTest on macOS, unsigned generic iOS compilation, and static and compiled-app inventories. No iPad or full-scheme run, no physical device, and no rendered output.

Limits:

- The full iPhone and iPad schemes were not run. The integration-export-worker procedure defers them to milestone-close validators.
- Procedural values are now decoded and validated, but no renderer or USDZ exporter consumes them yet. This entry shows no PBR output.
- The resolver checks map bytes but does not decode PNG pixels.
- The compiled app is 127.11 MiB against the approximate 97 MiB target. The manifest marks that target as not a hard threshold, and this feature adds no resources.
- The resolver imports Core's `RoomPBRMaterialLimits` for the index-of-refraction range only. It adds no codec, renderer, or texture dependency.
- `testHostNetworkCanaryMatchesExpectedReachability` skipped in both focused runs, as it does without a canary URL.

- B18 (finish tint and roughness) is addressed by this entry. Scrutiny and user-testing validators must re-review it at milestone close.

## 2026-11-25, ArchViz Milestone 2 round-7 M2-B01 cap-area cancellation closure (`m2-r7-b01-cap-area-cancellation-closure`)

Scope: round-7 M2-B01. Two valid shallow triangles were rejected as `triangulationFailed(path: "footprint")` by float cap-coverage checks, depending on the cyclic order that ear clipping emitted. The witnesses are the h8192 triangle (corners (0,0), (8192, 8192 - 3*2^-40), (16384, 16384), height 1 m, exact doubled area 3*2^-26 m^2) and the far-field triangle (corners (0,0), (24000, 24000), (48000, 48000 + 2^-36), height 0.25 m). Valid rings now pass. Genuinely invalid rings still fail with typed errors. This entry also closes the matched mutation and restoration inventory gap for the same change.

Changes:

- `RoomScanCore/Sources/RoomScanCore/RoomNeutralPolygonTriangulator.swift`: `isComplete` checks the triangle count, then calls the new `coversRegionExactly`. That check requires every triangle to turn counterclockwise (exact `turnSign`), and requires the exact sum of triangle doubled areas to equal the exact doubled region area. Helpers: `exactDoubledArea` (triangle and ring) and `exactDoubledRegionArea` (outer ring plus signed holes).
- `RoomScanCore/Sources/RoomScanCore/RoomNeutralPolygonExtrusion.swift`: the footprint coverage check calls `coversRegionExactly`. The expected volume is the exact region area times the exact stored height (top minus bottom), rounded once. Ring winding uses the exact sign.
- `RoomScanCore/Sources/RoomScanCore/RoomNeutralMesh.swift`: `closedSolidReport` sums each island's six-times volume exactly, rounds once per island, and certifies outward orientation per island by exact sign. The total signed volume is rounded from the exact total.
- `RoomScanCore/Tests/RoomScanCoreTests/RoomNeutralPolygonExactOracle.swift` (new): `DyadicOracle`, a fixed-point exact arithmetic (multiples of 2^-256, 40 limbs). It shares no code with `RoomClearanceExactArithmetic`.
- `RoomScanCore/Tests/RoomScanCoreTests/RoomNeutralPolygonShallowCapTests.swift` (new, 6 tests): the oracle reproduces both witness areas; extrusion, slab through the shell path, scene generation, and footprint triangulation each produce exact results in all six cyclic orders of each witness; a bow-tie ring still fails with `selfIntersection`.
- `RoomNeutralPolygonPreservationTests.swift`, `RoomNeutralPolygonTestSupport.swift`, and `RoomNeutralPolygonBridges.swift` are unchanged from HEAD.

Digests (SHA-256). HEAD baseline before editing: Triangulator `0ac12a184f90e883b021336f506c01d9736be4d05dffcbdc2f15661d2c4f2f53`, Extrusion `c06e51db9dcba9b93ed292b8bf05573c47eccfdd91376197ca44a3e1c8bf556d`, Mesh `1839d41dff01c0be490a0ef45d3e60007bc8921cb679724f4fb9fffe53459d93`, PreservationTests `9685dc7dabe70ef8e94372e353ccf7ad4758dd1505d21ba13be4c7e023f852b2`, TestSupport `14447cef86542b7781f1c0ced0cec2e3c45c27d580e53224d9aaeb89ea06d0ce`. Fixed sources, recorded before mutation and checked again after every restoration: Triangulator `46fd00c8025836493984dfd2c38349a680093c9214c7d779ee6e92f5747701b2`, Extrusion `74e9861848f4209546452be2d5d0085315b7737761f33572c777eabb918a5688`, Mesh `be2d29eb32c625c920919b455d3387489e4fdd2a233a0259dac67788a7473d94`, Bridges (unchanged) `a8650858d9c337b4db2bee5e319b6f48f4d84149fe59625d9fd8af58e8652fa8`. Every restore reported `byteIdentical: true`.

Commands and results (macOS SwiftPM, arm64, macOS 14 target; logs are in `room-scanner-archviz-readiness/m2-r7-b01-cap-area-closure/`):

| Command | Exit | Observation |
| --- | --- | --- |
| `swift build --build-tests` (`green-build.log`) | 0 | Build complete, zero `warning:` lines. |
| `swift test --filter RoomNeutralPolygonShallowCapTests` on HEAD production sources with the new tests (`red-witness.log`) | 1 | 6 executed, 4 failures: the extrusion, scene, slab-through-shell, and footprint-region tests, each in the cyclic-order loop. The oracle and bow-tie control passed. |
| Same filter after the fix (`green-witness.log`) | 0 | 6 executed, 0 failures. |
| `swift test --filter RoomNeutral` after the fix (`green-roomneutral.log`) | 0 | 146 executed, 0 failures, 40.9 s. |
| Mutation campaign (table below) | see table | Each restoration produced an empty inventory diff. |
| `swift test` unfiltered (`full-swift-test.log`) | 0 | 1532 executed, 0 failures (0 unexpected), 1410.9 s. No `warning:` lines in the log. |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (`python-unittest.log`) | 0 | Ran 196 tests in 85.0 s, OK. |
| `python3 -B Scripts/verify_xcode_scaffold.py` (`verify-xcode-scaffold.log`) | 0 | `static structure passed`. |
| `git diff --check` (`git-diff-check.log`) | 0 | No output. |

Mutation campaign. Each row applies one mutant to the fixed sources, runs the named inventory, restores the fixed sources byte for byte, reruns the same inventory, and compares the two. Restored runs passed every time. The inventory compare reported `inventoryMatches: true` with empty `extraInMutant` and `missingFromMutant` for all eight rows.

| Mutant (`mutate.py` id) | Inventory | Mutant result | Restored result | Outcome |
| --- | --- | --- | --- | --- |
| `m1-absolute-corner`: straight-corner test uses an absolute float area | seven-case | 2 of 7 tests failed (both notch cases; 7 assertion failures) | 7 of 7 passed | Killed both notch cases |
| `m2-always-collinear`: incident-edge collinearity always true | seven-case | 2 of 7 failed (both beveled-hole cases) | 7 of 7 passed | Killed both beveled-hole cases |
| `m2-bridge-collinearity`: incident-edge collinearity with absolute float tolerance | seven-case | 0 failed | 7 of 7 passed | Not killed |
| `m2-no-collinear-rejection`: incident-edge rejection removed | seven-case | 0 failed | 7 of 7 passed | Not killed |
| `m3-relative-flat-cap`: relative sine threshold 1e-12 in the turn predicate and mesh sliver check | seven-case | 0 failed | 7 of 7 passed | Not killed |
| `m3-relative-flat-1e-9`: relative sine threshold 1e-9 in the same two places | seven-case | 4 of 7 failed (beveled-hole x2, shallow x2) | 7 of 7 passed | Killed beveled-hole x2 and shallow x2 |
| `m4-float-coverage`: cap coverage reverted to a float sum with a 1e-9 tolerance | six shallow | 4 of 6 failed | 6 of 6 passed | Killed |
| `m5-float-volume-terms`: per-face volume terms reverted to float products | six shallow | 3 of 6 failed | 6 of 6 passed | Killed |

Timing. The dense hole test `testDenseLayoutSampleFromSecondSeedTriangulatesAndExtrudes` took 19.8 s in the unfiltered run and 19.7 s in the focused RoomNeutral run. Earlier focused runs in this session recorded about 15.9 to 16.1 s before the exact arithmetic change. No HEAD stash baseline was re-measured for this entry. `testFormerlyRejectedDenseLayoutsTriangulateAndExtrudeAsClosedPrisms` took 6.9 s. These are observations, not gates.

Evidence tier: macOS SwiftPM XCTest of RoomScanCore, with independent exact stored-double oracle. This is Core-only. No Simulator, iOS build, device, or rendered output was used for this entry.

Limits:

- The seven-case inventory is the round-7 review's matched set. The preservation class has eight tests. The eighth, `testFootprintRegionTriangulatesEveryPreservedWitness`, passed in the unfiltered run and is outside that selection.
- The round-7 M2 killing set (beveled-hole x2) reproduces only with the broad always-collinear variant. The narrower absolute-tolerance and no-rejection variants kill nothing. The M2 reproduction is therefore partial, and the narrower variants are reported as not killing.
- The full iPhone and iPad schemes and the unsigned iOS build were not run for this entry. The change touches Core only.
- Scrutiny and user-testing validators must re-review round-7 M2-B01 at milestone close.

## 2026-11-25, ArchViz Milestone 2 round-7 M2-B02 wall transform and authored void closure (`m2-r7-b02-wall-transform-void-closure`)

Scope: round-7 M2-B02. A neighboring wall could refill part of an authored aperture. The defect came from wall world-to-plan mapping and realization, and it reproduced after far-field translations. This entry records the fix, a current public-generator red, a legal 32,768 m translated matrix, a binary-exact acute contact control, and a matched mutation and restoration inventory. Accepted bounded conservative enlargement is unchanged: a removed cell enlarges the void and never refills it. The accepted Rx full-rectangle footprint is unchanged.

Changes:

- `RoomArchitecturalWallPlacement.swift`: `local(_:)` returns along and across as exact Cramer quotients of the stored frame, which is the correctly rounded inverse of the frame matrix. Height is `world.y - origin.y`.
- `RoomArchitecturalWallVolumes.swift`: `RoomWallVoid.localPoint` is the exact Cramer inverse, with the determinant carried as the homogeneous `w`.
- `RoomArchitecturalWallLattice.swift`: arrangement vertices map to exact homogeneous world points. Realization keeps the nearest grid point unless that point lies on the wrong side of a void edge. If no point in the two-step square keeps the exterior, each bounding void edge supplies candidates on its own exact line: the height above a nearby grid abscissa, and the abscissa beside a nearby grid height. Each candidate must pass the exact orientation test, and the nearest passing candidate is used. If none passes, the wall fails closed with `solidVerificationFailed`. Void bottoms round down, void tops round up, and other heights round to nearest, kept monotone.
- `RoomWallExactArrangement.swift`: the crossing is the homogeneous line cross product, so corners with a determinant `w` work. `homogeneousLine` is internal for the lattice.
- Tests: `RoomWallStoredOverlap.swift` closed-form oracle uses the exact inverse. New `RoomWallAuthoredVoidOracle.swift` is a test-owned exact world-space containment oracle that does not reuse production placement or transpose. New `RoomWallCornerScenes.swift` holds shared scene builders. New `RoomArchitecturalWallVoidClosureTests.swift` (7 tests). `RoomArchitecturalWallJoinRegressionTests.swift` delegates its scene builders to `RoomWallCornerScenes`. Its 18 tests match HEAD by name except one rename: `testBinaryExactAcuteTangentLeavesNeighborBitIdenticalToNoOpening` is now `testBinaryExactAcuteNearContactLeavesNeighborBitIdenticalToNoOpening`. Its corners are clear of the face, so it is a near contact, not the exact-contact control.

New tests in `RoomArchitecturalWallVoidClosureTests.swift`:

- `testSiblingWallStaysEmptyInsideAuthoredApertureThroughPublicGenerator`: the neighbor wall stays empty inside the authored aperture.
- `testLegalTranslatedRightAngleVoidStaysEmptyThroughPublicGeneratorAcrossShortfallMatrix`: a right-angle void at origin 32,768 m, across shortfalls 2^-20, 2^-30, 2^-33, 2^-34, 2^-35, 2^-36, and 2^-40.
- `testBinaryExactAcuteContactLeavesNeighborBitIdenticalToNoOpening`: a nonempty, zero-area, binary-exact acute contact. The neighbor is bit-identical to its no-opening mesh and closed.
- `testBinaryExactAcuteOverlapOneStepPastContactCutsNeighbor`: one step past contact (2^-17 m) has positive area and cuts the neighbor.
- `testBinaryExactAcuteSeparatedOneStepPastContactLeavesNeighborBitIdenticalToNoOpening`: a separated control stays bit-identical.
- `testStoredFrameMapsWorldToPlanAsCorrectlyRoundedInverse`: the stored frame maps world to plan as the correctly rounded inverse.
- `testRealizedVoidSillAndHeadStayOutsideTheAuthoredAperture`: realized sill and head stay outside the authored aperture (base 0.1, sill 0.2, head 0.4).

Red evidence. The first focused run, made before the fix (`red-1-focused.log`, with `build-tests-red-1.log` showing no `error:` lines), executed 23 tests with 100 assertion failures. The failures include the sibling-wall, legal translated matrix, exact-contact, and acute positive-overlap matrix tests. This is behavioral red, not a compile error.

Digests (SHA-256). HEAD baseline: Placement `9064e972fa66e58211a091bd19c9e1b06ca033ab0393424a9116c813c5bb9812`, Volumes `357c4aac6835efa2be3e35ad273e8a3239a7d35aae042d15059f93bd4555ecac`, Lattice `c35b33ac3f1279979f9788137cb2f4c1a06009eba93ce27019a51a42e5130c90`, ExactArrangement `951736b06b14558a02c27b3d0b693e1a7a25b8e2d32d2dd0fa03ae8f71b4275a`. Fixed sources, recorded before mutation and checked after restoration: Placement `20c19bbf33b5dcb36714ef017e910ca5e9cfb629a7718d5b63a9b0bbe00dc495`, Volumes `0df16915d00b02f799496fca505c39a749b4f6f982bca726a16549e680bd5dbd`, Lattice `64f58cadb3e52830b3b7b7112ab9dbadab6f4527561d2769f9b71a3519f493e8`, ExactArrangement `8ea7ee0e59b16707c5ec5412603c681bcb0025172c799e07c92eafc97f317d14`. The driver reported `final_digests_match_pre=True`, and a later `shasum` gave the same four values.

Commands and results (macOS SwiftPM, arm64; logs are in `room-scanner-archviz-readiness/m2-r7-b02-wall-transform-void-closure/logs/`):

| Command | Exit | Observation |
| --- | --- | --- |
| `swift build --build-tests` (`build-tests-green-5.log`) | 0 | Build complete. Its 10 `warning:` lines all come from `RoomWallGeometryBudgetTests.swift`, which this feature does not change. |
| `swift test --filter "RoomArchitecturalWall(VoidClosure\|JoinRegression\|Volume)Tests"` (`focused-green-5.log`) | 0 | 49 executed, 0 failures, 89.8 s. Includes `testOpeningOnObtuseNeighborSubtractsTrueVoidAtCorner`, which passes after the fallback fix. |
| Named mutation driver (`driver-stdout.log`, `mutation-driver.log`, `mutation-inventory.json`) | 0 | Pre-mutation digests verified. Six mutants run. Restored stage 25 of 25 passing, and final digests equal the pre-mutation digests. |
| `swift test` unfiltered (`full-core-run2.log`) | 0 | 1539 executed, 0 failures (0 unexpected), 1425.9 s. No `warning:` lines in the log. |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (`python-unittest-b02.log`) | 0 | Ran 196 tests in 87.3 s, OK. |
| `python3 -B Scripts/verify_xcode_scaffold.py` (`verify-xcode-scaffold-b02.log`) | 0 | `static structure passed`. |
| `git diff --check` (`git-diff-check-b02.log`) | 0 | No output. |

Disk gate before the unfiltered run: 45.2 GB important-usage capacity (gate at least 40 GB) and 28.7 GiB raw (gate at least 10 GiB).

Unfiltered run history. The first unfiltered run (`full-core-run1-regression.log`, exit 1, 1539 executed, 1 failure) failed in `RoomArchitecturalWallVolumeTests.testOpeningOnObtuseNeighborSubtractsTrueVoidAtCorner` with `solidVerificationFailed(wall: "wall.a")`. The corner sits on two void edges, and the nearest grid point was not on the exterior side of both. The fallback candidate search fixed it. The reported run is `full-core-run2.log`, the rerun after that fix.

Mutation campaign. Each row patches the fixed sources with one mutant, runs the named 25-case inventory (7 void-closure and 18 join-regression tests), restores the fixed sources byte for byte, and reruns the inventory. The inventory diff against the restored run is empty for all six. Each restored stage passed 25 of 25.

| Mutant (driver id) | Mutant result | Outcome |
| --- | --- | --- |
| M1 `head-production-all`: all four production files reverted to HEAD | 4 failing: sibling wall, legal translated matrix, sill and head, stored frame | Killed |
| M2 `placement-local-transpose`: placement `local` reverted to transpose | 1 failing: stored frame | Killed |
| M3 `volume-local-point-transpose`: `localPoint` reverted to transpose | 5 failing: 4 acute overlap join tests and sibling wall | Killed |
| M4 `crossing-unit-homogeneous-w`: crossing reverted to HEAD | 6 failing: 5 acute overlap join tests and sibling wall | Killed |
| M5 `realization-nearest-grid`: realization replaced by plain nearest rounding | 1 failing: legal translated matrix | Killed |
| M6 `heights-nearest-rounding`: void bottoms and tops round to nearest | 1 failing: sill and head | Killed |

Evidence tier: macOS SwiftPM XCTest of RoomScanCore, with an independent test-owned exact oracle. This is Core-only. No Simulator, iOS build, device, or rendered output was used.

Limits:

- The full iPhone and iPad schemes and the unsigned iOS build were not run for this entry. The change touches Core only.
- The unfiltered run time (1425.9 s) is an observation, not a performance gate. No HEAD stash baseline was measured.
- The mutation set covers six mutants of this change. Other mutants were not run.
- The untracked user inputs `Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md`, `Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md`, `Scripts/test_verify_agent_guides.py`, and `Scripts/verify_agent_guides.py` are not part of this entry or its commit.
- Scrutiny and user-testing validators must re-review round-7 M2-B02 at milestone close.

## 2026-11-25, ArchViz Milestone 2 round-7 M2-B03 edge-connected shell closure (`m2-r7-b03-edge-connected-shell-closure`)

Scope: round-7 M2-B03. `RoomNeutralMeshValidator.closedSolidReport` joined triangles that shared any welded vertex into one island. An inward shell touching an outward shell at one point was therefore certified by their combined positive volume. The round-7 scrutiny witness was a 2x2x2 outward box at [0,0,0] to [2,2,2] plus a reversed unit box at [2,2,2] to [3,3,3], with island volumes +8 and -1. This entry records the fix, current red tests at the validator and closed-part assembly layers, a reachability probe over the public scene catalog, and matched mutation and restoration inventories.

Changes:

- `RoomNeutralMesh.swift`: triangles join an island only through a shared welded edge. `closedSolidReport` records the first face seen on each welded edge and unions every later face on that edge with it. Vertex-only contact no longer joins islands. The union-find runs over face indices (`WeldedIslands(elementCount:)`). Each edge-connected island still has its exact signed volume certified separately, and `isOutwardOriented` still requires every island to be positive. Welding, boundary and non-manifold counting, and the exact volume arithmetic are unchanged. Doc comments now say edge-connected island.
- Callers are unchanged. Wall volumes, opening solids, profile prisms, polygon extrusions, and the `RoomNeutralSceneGenerator` closed-part checks all read the same report.
- `RoomNeutralMeshTests.swift`: three tests added. `testReversedShellTouchingOutwardShellAtOneVertexFailsOrientation` expects two islands with +8 and -1 and not outward. `testReversedShellTouchingOutwardShellAtOneVertexFailsFarFromTheOrigin` checks the same pair translated to 32,768 m. `testOutwardShellsTouchingAtOneVertexEachPass` is the control: two outward boxes touching at one vertex still pass with total volume +9.
- `RoomNeutralSceneGeneratorFailureTests.swift`: two tests added on the closed-part assembly path (`RoomNeutralSceneGenerator.assemble`). `testOutputRejectsReversedShellTouchingOutwardShellAtOneVertex` expects `invalidOutput` with the "inverted or zero-volume solid" reason. `testOutputAcceptsOutwardShellsTouchingAtOneVertex` is the matching control.
- Existing disjoint-island controls (`testDisjointOutwardIslandsEachPassAndSumTheirVolumes`, `testOutputAcceptsDisjointOutwardIslandsInOneClosedPart`) pass unchanged.

Red evidence. The test-target build with the red tests in place exited 0 with no `error:` lines (`logs/build-tests-red.log`). The focused red run before the fix (`logs/red-focused.log`, exit 1) executed 41 tests, including a temporary reachability probe that was removed afterwards, with 6 assertion failures. All six are in the three new tests. The mesh failures show one island where two were expected, and volumes of 7.0 where 8.0 and -1.0 were expected. The far-from-origin test fails its `XCTAssertFalse`, and the assembly test does not throw. This is behavioral red, not a compile error.

Digests (SHA-256). Fixed production sources, recorded before mutation and checked after restoration: `RoomNeutralMesh.swift` `03e7a72d1ea370523cb0c40a166847bcc0be0e987f9a488ff37b18198e380660`; `RoomNeutralSceneGenerator.swift` `ac6ccb6294391f4dd8c6d3ae7961371e04c6b4a5ddefd74440d6a15516cff053` (not changed by this feature). The driver reported `final_digests_match_pre=True`, and a later `shasum -a 256` gave the same two values. Final test file digests: `RoomNeutralMeshTests.swift` `df68d2d105f737525a53de5d1de221aa5f1e4975c36f23ae699f83e39f6c10e0`; `RoomNeutralSceneGeneratorFailureTests.swift` `f70aa2c53b234a1d84fa31881e9d572c3765d6e6a8b0488a235e71d53258c276`.

Reachability probe (`probe/reachability.txt` in the readiness directory, outside the repository). The probe built 31 scene cases from the public catalog: the pharmacy bay and 18 catalog fixtures at their default variants (19 scenes), plus 12 wall-opening scenes. 28 scenes generated output. Three wall-opening cases were rejected by existing validators before any output (two with `wallConsumedByOpenings`, one with `memberDoesNotFit`). The probe checked 3,258 closed meshes and found `pinches=0`. A control with a deliberate single-vertex contact read `vertexIslands=1 edgeIslands=2`, so the probe does detect contact. Conclusion: the vertex-only point contact was not reached by the probed legal public scenes. Catalog fixtures were probed at default variants only. The variant space is validation-defined and was not enumerated, so this is not proof that no legal variant reaches it. No public-scene regression was added, and no scene restriction was invented.

Commands and results (macOS SwiftPM, arm64; logs are in `room-scanner-archviz-readiness/m2-r7-b03-edge-connected-shell-closure/logs/`):

| Command | Exit | Observation |
| --- | --- | --- |
| Test-target build, red tests in place (`build-tests-red.log`) | 0 | No `error:` lines |
| Focused `swift test`, before fix (`red-focused.log`) | 1 | 41 executed, 6 failures, all in the three new tests |
| Focused `swift test`, after fix (`green-focused-1.log`) | 0 | `RoomNeutralMeshTests` 22 executed, 0 failures; `RoomNeutralSceneGeneratorFailureTests` 18 executed, 0 failures; 41-test run including the probe, 0 failures |
| Named mutation driver (`mutation-driver.log`, `mutation-inventory.json`) | 0 | 4 mutants, 85 named cases each; restored run 85 executed, 0 failures; final digests equal pre-mutation digests; inventory diff against restored is 0 for all four stages |
| Unfiltered `swift test` (`full-core-run1.log`) | 0 | 1544 executed, 0 failures (0 unexpected), 1427.5 s; no `warning:` lines |
| `python3 -B Scripts/verify_xcode_scaffold.py` (`structural-scaffold.log`) | 0 | `static structure passed` |
| `python3 -B Scripts/verify_agent_guides.py` (`structural-agent-guides.log`) | 0 | 9 tracked guides, 57 recognized commands, 0 findings |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (`structural-python-unittest.log`) | 0 | Ran 196 tests, OK, 112.1 s. The run printed a `Node 24.15.0 version probe could not start` notice; all tests passed |
| Unsigned generic iOS build, `services.yaml` build command (`unsigned-ios-build.log`) | 0 | `** BUILD SUCCEEDED **`; one `warning:` line, an AppIntents metadata notice |
| `git diff --check` (`structural-diff-check.log`) | 0 | No output |

Disk gate: before the full run, 44.9 GB important-usage capacity (gate at least 40 GB) and 28.2 GiB raw (gate at least 10 GiB). Before the build, 45.01 GB important-usage and 30.28 GB raw available.

Mutation campaign. Each row patches the fixed production sources with one mutant, runs the 85-case inventory (filter `RoomNeutralMeshTests|RoomNeutralSceneGeneratorFailureTests|RoomNeutralSceneGeneratorTests|RoomArchitecturalWallVolumeTests|RoomArchitecturalWallVoidClosureTests`), restores the sources byte for byte, and reruns the inventory. Every restored stage passed, and the inventory diff is empty.

| Mutant | Failing cases | Outcome |
| --- | --- | --- |
| M1 `M1-vertex-only-islands`: islands join through shared vertices (the pre-fix rule) | 3: the three new red tests | Killed |
| M2 `M2-aggregate-orientation`: total volume sign replaces the per-island check | 8: five mesh tests and three generator tests, including the three new red tests | Killed |
| M3 `M3-no-edge-join`: edge-based joining removed | 59 of 85 | Killed, but over-broad: it fails many unrelated wall-volume and generator tests. It shows the edge join is load-bearing; it does not isolate the vertex rule |
| M4 `M4-assembly-total-volume-only`: generator checks only total `signedVolume > 0` | 3: `testOutputRejectsReversedShellTouchingOutwardShellAtOneVertex`, `testOutputRejectsReversedSmallerIslandInsideOneClosedPart`, `testOutputRejectsZeroVolumeIslandBesideAPositiveIsland` | Killed |

Evidence tier: macOS SwiftPM XCTest of RoomScanCore, plus the unsigned generic iOS build. The expected values in the new tests come from hand-computed box volumes (+8, -1, +9), not from production code. No Simulator, device, or rendered output was used.

Limits:

- Reachability is not proven for every catalog variant. The probe covered default variants only, so the 31 scene cases are a sample of the public surface. The assembly-level tests hold the rejection rule directly.
- M3 is over-broad. M1 is the targeted mutant for the vertex-only rule.
- The full iPhone and iPad schemes were not run. The change touches Core only, and the unsigned iOS build succeeded.
- Scrutiny and user-testing validators must re-review round-7 M2-B03 at milestone close, together with M2-B02.
- The untracked user inputs (`Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md`, `Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md`, `Scripts/test_verify_agent_guides.py`, and `Scripts/verify_agent_guides.py`) are not part of this entry or its commit.

## 2026-11-25, ArchViz Milestone 2 round-7 M2-B07 ACT seating and clipping closure (`m2-r7-b07-act-seating-clipping-closure`)

Scope: round-7 M2-B07. Covers the ACT ceiling grid: `RoomArchitecturalACTGrid.swift`, `RoomArchitecturalACTPlanClip.swift`, `RoomArchitecturalACTTeeLayout.swift`, and their test file `RoomArchitecturalACTCeilingTests.swift`. The committed round-7 defects were: flanges buried above the tile tops, parallel mains overlapping by volume in narrow and shallow margins, a shaft tangent to a grid line throwing `invalidMesh`, and a positive sliver cell from an angled edge that was dropped.

Changes:

- Seating: flanges hang at the ceiling plane (bottom at the elevation, height 1/8 in). Tiles sit on the flange tops (bottom at elevation plus 1/8 in, thickness 5/8 in). Webs rise from the tile top to the same tee top as before (elevation plus tile thickness plus tee height).
- Tee layout: each main and cross occupies its strip once. Parallel members on lines closer than twice the half-width split the gap at its midpoint where their runs overlap. A cross gives up the breadth span of each main it meets.
- Clipping: a triangle clipped to a cell keeps any polygon with exact positive doubled area. No absolute sliver cutoff is applied. Edge-connected polygons form one solid. A boundary that pinches at a vertex, such as a hole touching the outline, splits at that vertex height into hole-free halves. Fan triangles are checked with exact arithmetic.
- Solids: the ACT path builds prisms directly, not through `RoomNeutralPolygonExtrusion`, whose validator rejects sub-tolerance rings and holes that touch the outline. Each prism must be a closed, manifold, outward solid whose signed volume matches the exact fan area times height. Shared validator thresholds are unchanged.
- Tests: the focused file gained `testFirstHitFromBelowFindsExposedFlangesAndSeatedTiles`, `testFirstHitSweepShowsFlangesOnSeamsAndSeatedTilesElsewhere`, `testFlangesHangAtTheCeilingPlaneWhileWebsRiseFromTheTiles`, `testParallelMainsOfNarrowAndShallowMarginsOccupyEachStripOnce`, `testShaftTangentToAGridLineLeavesACompleteCeilingWithAnEmptyShaft`, `testPositiveAreaCellFromAnAngledEdgeKeepsItsClosedIntersection`, `testOuterEdgeFlangesAreClippedToTheRoomEdge`, and `testModuleCapAdmitsExactlyTheMaximumLatticeAndRejectsOneMore`. The first-hit oracle is independent of the generator: it intersects each vertical ray with the triangle planes directly. The test file has no unguarded `tiles[0]` access; `XCTUnwrap` guards the optional lookups.

Red evidence: `red-focused.log` executed 23 tests with 120 failures and 1 unexpected error (the tangent-shaft throw), before the production change.

Digests (SHA-256) of the final sources, checked after the mutation restoration and again before the full run: `RoomArchitecturalACTGrid.swift` `221f44d62423782859a39dfa695c0d643b544ffae3a4de5fd0447b042e1a1408`; `RoomArchitecturalACTPlanClip.swift` `99bdeb16aaf6d6a13a9aba9d61b2b525e5558dceed5e4bb6ff62598010c2a8a2`; `RoomArchitecturalACTTeeLayout.swift` `cad5fcd06de7ce33d21efe7755354a2ee14a488edc6c3733d62eafbfa34ab2d5`; `RoomArchitecturalACTCeilingTests.swift` `dc35be014067ca4e9a4bb437827e8afb51cb957ff96ce13666d57b9f54b1f07a`.

Full-module mutation. The three production ACT files were replaced with their committed versions from `669fbc3`. This mutant reproduces the round-7 defect. The named inventory was `RoomArchitecturalACTCeilingTests|RoomArchitecturalShellMeshTests|RoomNeutralSceneGridMaterialTests|RoomNeutralSceneGeneratorTests|RoomArchitecturalMaterialCompatibilityTests|RoomNeutralSceneGeneratorFailureTests`, which is 80 tests in six suites.

| Stage | Result |
| --- | --- |
| Mutant build (`build-mutant.log`) | exit 0 |
| Mutant tests (`test-mutant.log`) | exit 1 from test failures only. 80 executed, 123 failures (1 unexpected), 7 failing cases, 0 crash or trap lines |
| Failing cases | first-hit from below, first-hit sweep, flange seating at the ceiling plane, full-module pitch and seating, parallel mains of narrow and shallow margins, angled sliver, tangent shaft |
| Restoration | the three files were copied back from a backup taken before the mutation. `cmp` matched the backup, and the digests equal the values above |
| Restored rebuild and rerun (`test-restored.log`) | exit 0. 80 executed, 0 failures. Executed test names match the mutant run exactly |

Commands and results (macOS SwiftPM, scratch path `room-scanner-archviz-readiness/m2-r7-b07/swift-build`):

| Command | Exit | Observation |
| --- | --- | --- |
| `swift build --build-tests` | 0 | No `error:` lines |
| Focused `swift test --filter RoomArchitecturalACTCeilingTests` (`focused-4.log`) | 0 | 24 executed, 0 failures |
| Related suites (`related-1.log`): shell mesh, grid material, scene generator, material compatibility, generator failure | 0 | 56 executed, 0 failures |
| Unfiltered `swift test` (`full-core.log`) | 0 | 1549 executed, 0 failures (0 unexpected), 1425.5 s, no `warning:` lines |
| `python3 -B Scripts/verify_xcode_scaffold.py` (`structural-scaffold.log`) | 0 | `static structure passed` |
| `python3 -B Scripts/verify_agent_guides.py` (`structural-agent-guides.log`) | 0 | 9 tracked guides, 57 recognized commands, 0 findings |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (`structural-python-unittest.log`) | 0 | Ran 196 tests, OK |
| `git diff --check` (`structural-diff-check.log`) | 0 | No output |

Not run: the unsigned iOS build, the iPhone and iPad schemes, and simulator selection. The change is Core-only, the feature did not require them, and the container had 29 GB free at the time of the check, below the 40 GB figure in the native procedure.

Limits:

- The sliver's area is 1.25e-13 m², and its doubled area is 2.5e-13 m². The round-7 witness's "2.5e-13" is the doubled figure. The test asserts the area with a 1e-15 tolerance, which is the precision the shoelace sum can reach at coordinates near 0.6 m, and checks the point coverage.
- The overlap check compares plan overlap of upward faces, for members whose bounding boxes overlap in height. It is a plan-based check, not a boolean volume.
- Tee runs follow the unsplit boundary rings, so a pinch split adds no tee.
- The 4096-module cap test takes about 8 s of the focused run.
- Scrutiny and user-testing validators must re-review round-7 M2-B07 at milestone close.
- The untracked user inputs (`Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md`, `Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md`, `Scripts/test_verify_agent_guides.py`, and `Scripts/verify_agent_guides.py`) are not part of this entry or its commit.

## 2026-11-25, ArchViz Milestone 2 round-7 M2-B08 trim positive-cut closure (`m2-r7-b08-trim-positive-cut-closure`)

Scope: round-7 M2-B08 from the scrutiny review `validation/milestone-2/scrutiny/reviews/m2-wall-trim-aperture-clearance-fix.json` (round 7, fail, HEAD `24aa6e8`). Covers the cove base, casing clearance, and the trim arithmetic they share. Witness id: B08-near-touching-casing-intrusion. Blocking findings: B08.1 (cove rings that self-intersect at short-wall miter ends) and B08.2 (neighbor-void tests that did not reach the cove band).

Changes:

- `RoomArchitecturalTrimExact.swift` (new): exact convex trim pieces (`RoomTrimExactPiece`) and exact strip, box, transform, subtract, and intersect operations over `RoomWallArrangement`. Trim is cut only where an exact sign shows positive-area overlap. Zero-area contact keeps the piece whole.
- `RoomWallExactArrangement.swift`: `split` uses a private `halves` helper, and `partition` returns the left and right parts of a cell.
- `RoomArchitecturalTrimGeometry.swift` (rewritten): each exact corner is rounded once. Corners within the 1e-9 m plan tolerance merge, and `isMeshable` gates each solid on corner count, height, and doubled area above `areaTolerance`. The blind 4-corner rings that self-intersected at crossing miter ends are removed.
- `RoomArchitecturalCoveMeshes.swift` (rewritten): each wall's cove face strip is cut by the bodies of the other walls, by its own openings across the cove band (half thickness plus twice the 0.0127 m projection), by neighbor clear volumes inside the cove band, and by cove kept on earlier walls.
- `RoomArchitecturalCasingClearance.swift` (rewritten): the casing box is intersected exactly with the wall faces, then each clear volume is subtracted. A casing that nothing cuts keeps its original solid.

Tests added (3 new files, 8 methods):

- `RoomArchitecturalCoveShortWallTests.swift` (4): right-angle and acute short-wall witnesses give simple closed cove rings, and longer controls keep theirs.
- `RoomArchitecturalCasingIntrusionTests.swift` (2): a sibling starting 2^-38 m inside the first portal's casing removes the casing sliver, and exact zero-area touching keeps the full box.
- `RoomArchitecturalCoveNeighborVoidTests.swift` (2): a neighbor clear volume clears the cove only where it reaches the band (paired occupied and clear probes, plus a control outside the footprint), and the band beyond the portal's start edge keeps its cove.

Red evidence (`logs/red-focused.log`, before the production change): exit 1, 8 executed, 5 failure lines (2 unexpected). The sub-micrometer casing test failed, and both short-wall witnesses threw `selfIntersection(path: "footprint.polygonCorners")`. The longer controls, the exact-touching control, and both neighbor-void tests passed on the pre-fix code, so the neighbor-void tests are regression guards, not red witnesses.

Mutation campaign (`mutation/campaign-driver.py`, summary in `mutation/campaign-summary.json`). The 21- and 23-name inventories are the method sets of the historical M1 and M2 runs in `m2-wall-trim-aperture-clearance-fix` (21: CasingClearance 4, CoveBase 6, CoveJoinClearance 11; 23: CasingClearance 4, OpeningAssembly 19). The driver checks that every run executes exactly those names.

| Run | Executed | Failures |
| --- | --- | --- |
| Baseline 21 | 21 | 0 |
| Baseline 23 | 23 | 0 |
| Baseline B08 suites | 8 | 0 |
| M1 mutant: neighbor clear volumes clipped to the wall throat (`intersect` with the strip) | 21 | 0 (not caught by the 21 names) |
| M1 mutant, B08 suites | 8 | 1: `testNeighborPortalClearsTheCoveOnlyWhereItsVolumeReachesTheBand` |
| M2 mutant: `let frames, false` in the casing branch | 23 | 29 lines across `testCasingAtACornerStopsAtTheResolvedMiterFace`, `testCasingAtASharedJambStaysOutOfTheAdjacentPortal`, `testHighSillNeighborClipsCasingOnlyWhereItsClearVolumeIsOccupied` |
| Pre-fix control: HEAD CoveMeshes, TrimGeometry, CasingClearance against the B08 suites | 8 | 5 lines across `testSubMicrometerSiblingIntrusionRemovesTheCasingSliver`, `testAcuteShortWallCoveRingIsSimpleAndClosed`, `testRightAngleShortWallCoveRingIsSimpleAndClosed` |
| Restored runs (21, 23, B08) | 21, 23, 8 | 0 each |

Every mutant and restored run had the same name set as its baseline, so the inventory diffs are empty. Each mutated file was restored from a backup and checked against its pre-mutation SHA-256. `digests-before.txt` and `digests-restored.txt` are identical, and `digests_identical` is true for all seven production files the driver tracks. The M1 mutant is not the historical raw-centerline mutant, which reported 18 failures. That mutant targets the retired API, so it was not reused.

Unfiltered and focused runs, on the final sources:

- `swift test` (`logs/full-core.log`): exit 0, 1557 executed, 0 failures, 0 unexpected, 1442.4 s. The log has no `error:` or `warning:` lines.
- Focused `swift test --filter 'RoomArchitecturalCoveShortWallTests|RoomArchitecturalCasingIntrusionTests|RoomArchitecturalCoveNeighborVoidTests|RoomArchitecturalCoveJoinClearanceTests|RoomArchitecturalCasingClearanceTests|RoomArchitecturalCoveBaseTests|RoomArchitecturalOpeningAssemblyTests|RoomArchitecturalWallVolumeTests'` (`logs/green-focused-3.log`): exit 0, 75 executed, 0 failures.

Structural checks:

- `python3 -B Scripts/verify_xcode_scaffold.py` (`structural-scaffold.log`): exit 0, `static structure passed`.
- `python3 -B Scripts/verify_agent_guides.py` (`structural-agent-guides.log`): exit 0, 9 tracked guides, 57 recognized commands, 0 findings.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (`structural-python-unittest.log`): exit 0, Ran 196 tests, OK.
- `git diff --check`: exit 0, no output.

Digests (SHA-256) of the final sources:

- `RoomArchitecturalCasingClearance.swift` `8531656bd36acad5e8d325244e070893a74fd3876f43bf525097182e9803f765`
- `RoomArchitecturalCoveMeshes.swift` `e085fecbd9ee0be121f3a4e05c1182013d2ad77531e8375756afe5e843d438a5`
- `RoomArchitecturalTrimGeometry.swift` `323d791208b9e16e1a1a9ab523dfab00aad89ce4b509ca3fad130274ef20b14a`
- `RoomArchitecturalTrimExact.swift` `29f5514fab4d27bfa08e416c294ad8beddad54a3502f229d4dd187d44718b57c`
- `RoomWallExactArrangement.swift` `6ebdf8b8f643c5572831b1046964596d3bda035e330b63af35266e05496b15e7`

Limits:

- The neighbor-void test passes on the pre-fix code. It discriminates the throat-only mutant (M1), which the 21-name inventory does not catch. The B08.2 evidence therefore rests on the new test and the M1 run, not on a pre-fix failure.
- A solid narrower than the 1e-9 m plan tolerance is not emitted. `RoomTrimGeometry.prism` merges corners within that tolerance, because the scene validator would otherwise reject the ring. The sub-micrometer casing witness is decided exactly, not by that tolerance.
- Not run: the unsigned iOS build and the iPhone and iPad schemes. The change is Core-only, as with B07. The disk gate passed before the full run at 40.71 GiB important-usage and 26.45 GiB raw.
- Scrutiny and user-testing validators must re-review round-7 M2-B08 at milestone close.
- The untracked user inputs (`Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md`, `Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md`, `Scripts/test_verify_agent_guides.py`, and `Scripts/verify_agent_guides.py`) are not part of this entry or its commit.

## 2026-11-25, ArchViz Milestone 2 round-7 M2-B09 standalone V1 validation closure (`m2-r7-b09-standalone-v1-validation-closure`)

Scope: round-7 M2-B09. The existing V1 family rules now apply at the standalone opening-assembly entry points. A door, double-door, or storefront sill must be exactly zero. A storefront pitch must lie in (0, width + tolerance]. Witnesses: a 12 in door sill, a 1e-12 m door sill, a 12 in double-door sill, a 12 in storefront sill, and a 121 in storefront pitch on a 120 in storefront.

Changes:

- `RoomArchitecturalOpeningMembers.swift`: the door and double-door builder and the storefront builder reject a nonzero sill with `RoomOpeningAssemblyError.invalidParameter(opening:path:)` at path `sillHeightMeters`. The storefront builder also rejects a pitch above `width + RoomArchitecturalPlanGeometry.lengthTolerance` at path `mullionSpacingMeters`. `RoomOpeningExtent` now carries the authored `widthMeters` for that comparison.
- `RoomArchitecturalOpeningAssemblies.swift`: the doc comment on `assembly(for:in:)` states that it applies the same per-family rules as scene validation.
- Audit: the public standalone entry points are `RoomOpeningAssemblies.assemblies(for:)` and `RoomOpeningAssemblies.assembly(for:in:)`. Scene validation (`RoomArchitecturalSceneValidation`) already enforced the sill and pitch rules, and `RoomArchitecturalScene` runs that validation in its initializer, so `assemblies(for:)` already rejected these openings. The gap was the single-opening entry point, which built unvalidated openings. The fix reuses the existing builders, adds no second schema, and uses the scene's tolerance.

Tests added (`RoomScanCore/Tests/RoomScanCoreTests/RoomArchitecturalOpeningAssemblyTests.swift`, 2 methods):

- `testStandaloneDoorsAndStorefrontRejectNonzeroSillLikeSceneValidation`: door sills of 12 in and 1e-12 m, a double-door sill of 12 in, and a storefront sill of 12 in each throw `.invalidParameter(opening:path:)` at `sillHeightMeters` and produce no assembly. Scene construction rejects each one too. A window (RX pass-through) with a 12 in sill still builds.
- `testStandaloneStorefrontPitchMatchesTheV1IntervalAtEveryBoundary`: pitches of 121 in, width plus two tolerances, and 0 throw at `mullionSpacingMeters`. Pitches of width plus tolerance, width, and 60 in are accepted. Scene parity is checked for each.

Red and green (macOS SwiftPM XCTest, debug):

| Run | Log | Result |
| --- | --- | --- |
| Red, before the production change | focused filter on `RoomArchitecturalOpeningAssemblyTests` (`logs/red-focused.log`) | build exit 0, test exit 1, 24 executed, 6 failures: door.sill12, door.sillTiny, pair.sill12, store.sill12, 121 in pitch, width plus two tolerances |
| Green, after the fix | focused filter on four suites: `RoomArchitecturalOpeningAssemblyTests`, `RoomArchitecturalOpeningJointTests`, `RoomArchitecturalSceneOpeningTests`, `RoomNeutralSceneOpeningMaterialTests` (`logs/green-focused.log`) | build exit 0, 60 executed, 0 failures |

Mutation campaign (`mutation/campaign-driver.py`, summary in `mutation/campaign-summary.json`). Each mutant was built and run with the four-suite filter. Each mutated file was then restored from a SHA-256-checked backup and rerun. Every run had the same 60-name inventory as the baseline.

| Run | Executed | Failures |
| --- | --- | --- |
| Baseline | 60 | 0 |
| Pre-fix control: HEAD production sources with the new tests | 60 | 6, the same six as the red run |
| m1-door-sill-removed | 60 | 3: door.sill12, door.sillTiny, pair.sill12 |
| m2-storefront-sill-removed | 60 | 1: store.sill12 |
| m3-door-sill-tolerance-band (`x.sill <= tolerance`) | 60 | 1: door.sillTiny |
| m4-pitch-upper-bound-removed | 60 | 2: 121 in, width plus two tolerances |
| m5-pitch-strict-upper-bound (`<` in place of `<=`) | 60 | 1: width plus tolerance rejected |
| m6-pitch-bound-without-tolerance (`<= width`) | 60 | 1: width plus tolerance rejected |
| Restored runs after m1 through m6, and after the pre-fix control | 60 each | 0 each |

The disk gate passed before the campaign at 43.73 GB important-usage and 26.27 GiB raw (thresholds 40 GB and 10 GiB). `digests-before.txt` and `digests-restored.txt` are identical for the three touched files. SHA-256 of the final sources:

- `RoomArchitecturalOpeningAssemblies.swift` `e7c8015efe54eddbca6e5829b62499dee37c48cbbcebdbaad52e53459311c8c4`
- `RoomArchitecturalOpeningMembers.swift` `f9d822187e5b7e7eaf77819a5e3dc4a08b945edc45081c8bc957fef13bee91b7`
- `RoomArchitecturalOpeningAssemblyTests.swift` `5dfb8e658d1e651c41b0421420011436c7b07dcc323ae41c21431cc1ba503d19`

Unfiltered and structural checks on the final sources:

- `swift test` (`logs/full-core.log`): exit 0, 1559 executed, 0 failures, 0 unexpected, 1446.0 s. The log has no `error:` lines.
- `python3 -B Scripts/verify_xcode_scaffold.py` (`logs/structural-scaffold.log`): exit 0, `static structure passed`.
- `python3 -B Scripts/verify_agent_guides.py` (`logs/structural-agent-guides.log`): exit 0, 9 tracked guides, 57 recognized commands, 0 findings.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (`logs/structural-python-unittest.log`): exit 0, Ran 196 tests, OK.
- `git diff --check` (`logs/git-diff-check.log`): exit 0, no output.

Limits:

- Evidence tier: macOS SwiftPM XCTest in debug, Core only. Not run: the unsigned iOS build and the iPhone and iPad schemes. The change is Core-only, as with B07 and B08.
- Door and storefront sills are compared exactly to zero, as scene validation does, so 1e-12 m is rejected. Storefront pitch uses the 1e-9 m plan tolerance, as scene validation does.
- Scrutiny and user-testing validators must re-review round-7 M2-B09 at milestone close.
- The untracked user inputs (`Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md`, `Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md`, `Scripts/test_verify_agent_guides.py`, and `Scripts/verify_agent_guides.py`) are not part of this entry or its commit.

## 2026-11-26, ArchViz Milestone 2 round-7 M2-B11 Rx boundary storage closure (`m2-r7-b11-rx-boundary-storage-closure`)

Scope: round-7 M2-B11. Covers the accepted Rx counter boundaries in `RoomPharmacyRxCounter.swift` and `RoomPharmacyRxCounterAssembly.swift`, with their oracles and tests. Against the HEAD production sources (`88dab88`) and the new tests, four of the 17 selected tests fail (pre-fix control below). The depth-equal knee witness with tolerated storage built a zero-depth body. One-inch remainders and sub-1.5-inch storage were buried inside end or rear panels with no retrieval opening. Adjacent panels shared volume.

The user approved typed rejection of exactly one infeasible combination: knee height equal to the section height and knee depth equal to the counter depth. That combination is now rejected as typed validation before mesh generation. Every other accepted boundary stays accepted. The exact accessible counter dimensions, the conservative full-rectangle footprint, and the open equal-height knee void are unchanged.

Changes:

- `RoomPharmacyRxCounter.swift`: validation rejects the knee-full-height, full-depth combination with `RoomArchitecturalSceneError.invalid(path:reason:)`, reason `accessibleSectionInvalid`, at the knee depth path. No other domain narrowing.
- `RoomPharmacyRxCounterAssembly.swift`:
  - End panels take at most a quarter of a run's width. Front and rear panels fill only the interior between the end panels, so no two panels share volume.
  - The storage run carries the under-counter bin and its privacy divider. On an L counter the storage moves from the first run to the return leg, because the first run backs onto the return leg and would enclose the bin. The return leg's far end faces the pharmacy side.
  - The storage run's rear panel is a header only. The bin's rear face is an open retrieval opening, and the bin stays above the open base.
  - The accessible section omits a body behind a full-depth knee. Its cap joins the adjacent transaction run by side contact.
- Oracles and tests:
  - `RoomPharmacyRetrievalOracles.swift`: adds box, panel-overlap, and storage-exposure oracles.
  - `RoomPharmacyRxCounterRetrievalGeometryTests.swift`: adds overlap, exposure, and step-contact assertions. Renames `testInfeasibleStorageIsRejectedAsTypedValidationBeforeAnyPartIsBuilt` to `testInfeasibleBoundariesAreRejectedAsTypedValidationBeforeAnyPartIsBuilt`.
  - `RoomPharmacyRxCounterTests.swift`: adds `testKneeAsHighAsTheSectionMustLeaveDepthBehindTheTop`.

Accepted-domain sweep (temporary probe, deleted, not committed): 2,500 seeded random counter configurations. 757 were accepted (336 L, 421 straight) and 1,743 were rejected. The validator matched an independent predicate on every configuration, with zero mismatches. Each accepted layout passed the closed-solid, stepped-contact, footprint, panel-overlap, storage-exposure, and single-storage-part checks. An earlier 600-configuration run also passed (189 accepted). Log: `probe-sweep-2500.log` in the external evidence folder `room-scanner-archviz-readiness/m2-r7-b11-rx-boundary-storage-closure/`.

Mutation campaign (`worker-ba271b12/driver.py`, summary `worker-ba271b12/campaign-summary.json`). Each mutant edited one production file, was built, and ran the 17-case selection `RoomPharmacyRxCounterRetrievalGeometryTests|RoomPharmacyWaitingRetrievalGeometryTests`. The mutated file was then restored from backup. The restored SHA-256 matched the pre-mutation digest, and the selection was rerun. Pre-mutation SHA-256 of the five touched files:

- `RoomPharmacyRxCounterAssembly.swift` `41e31ea2560241fc9e095d1dbae66f8b65fdbb3fc8e65f5ae3e843cda54009d7`
- `RoomPharmacyRxCounter.swift` `c8c0f8716cc8bc8af10dd0c638cce2dbf12d0b0b17f1d35c7c0acba7c5601440`
- `RoomPharmacyRetrievalOracles.swift` `556e8108ba16982542e9f9dfb8da9edec3899f4c5fdc686d135ee10254f6e441`
- `RoomPharmacyRxCounterRetrievalGeometryTests.swift` `27dbfc5fee72eae4405a0799ebc6be4c97515f3c441b4f222d08ec0a68b37d00`
- `RoomPharmacyRxCounterTests.swift` `39aaf58c8b80b500658faf78943f2dbe8ead96ef280f5c614cd4fa70ee91bda9`

| Run | Executed | Failing tests (failed assertions) | Restored digests match | Green after restore |
| --- | --- | --- | --- | --- |
| Baseline | 17 | 0 | n/a | 17 executed, 0 failures |
| m1-rear-panel-buries-storage | 17 | 2 (20) | yes | 17 executed, 0 failures |
| m2-full-width-front-panel | 17 | 2 (23) | yes | 17 executed, 0 failures |
| m3-zero-depth-knee-body | 17 | 2 (2) | yes | 17 executed, 0 failures |
| m4-l-storage-on-first-run | 17 | 1 (9) | yes | 17 executed, 0 failures |
| m5-validator-guard-removed | 17 | 1 (1) | yes | 17 executed, 0 failures |
| m6-end-panel-half-width | 17 | 3 (3) | yes | 17 executed, 0 failures |
| c0-pre-fix-head-production (HEAD sources with the new tests) | 17 | 4 (37, 2 unexpected) | yes | 17 executed, 0 failures |

Failing tests by red run, in the selection (all names begin `RoomScanCoreTests.`):

- m1 and m2: `RoomPharmacyRxCounterRetrievalGeometryTests.testEveryDeclaredVariantComposesClosedPartsWithTheSteppedAndFootprintContracts`, `RoomPharmacyRxCounterRetrievalGeometryTests.testShallowStorageAndOneInchRemaindersGenerateThroughThePublicNeutralGenerator`
- m3: `testEveryDeclaredVariantComposesClosedPartsWithTheSteppedAndFootprintContracts`, `testMeshFootprintAndClearanceBodiesAgreeForEveryVariant`
- m4: `testEveryDeclaredVariantComposesClosedPartsWithTheSteppedAndFootprintContracts`
- m5: `testInfeasibleBoundariesAreRejectedAsTypedValidationBeforeAnyPartIsBuilt`
- m6: `testEveryDeclaredVariantComposesClosedPartsWithTheSteppedAndFootprintContracts`, `testMeshFootprintAndClearanceBodiesAgreeForEveryVariant`, `testShallowStorageAndOneInchRemaindersGenerateThroughThePublicNeutralGenerator`
- c0: `testEveryDeclaredVariantComposesClosedPartsWithTheSteppedAndFootprintContracts`, `testInfeasibleBoundariesAreRejectedAsTypedValidationBeforeAnyPartIsBuilt`, `testMeshFootprintAndClearanceBodiesAgreeForEveryVariant`, `testShallowStorageAndOneInchRemaindersGenerateThroughThePublicNeutralGenerator`

Every red run had zero compile-error lines. The 17-name inventory of each green run matched the baseline exactly.

Focused and full Core checks (macOS SwiftPM XCTest, debug):

- `swift test --filter 'RoomPharmacy|RoomClearance'` (`logs/focused-pharmacy-clearance.log`): exit 0, 614 executed, 0 failures, 0 unexpected, 1238.9 s, no `error:` lines.
- `swift test` (`logs/full-core.log`): exit 0, 1560 executed, 0 failures, 0 unexpected, 1461.3 s, `Test Suite 'All tests' passed`, no `error:` lines.

Structural checks on the final sources:

- `python3 -B Scripts/verify_xcode_scaffold.py` (`logs/structural-scaffold.log`): exit 0, `static structure passed`.
- `python3 -B Scripts/verify_agent_guides.py` (`logs/structural-agent-guides.log`): exit 0, 9 tracked guides, 57 recognized commands, 0 findings.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (`logs/structural-python-unittest.log`): exit 0, Ran 196 tests, OK.
- `git diff --check` (`logs/git-diff-check.log`): exit 0, no output.

The disk gate passed during the run. The last reading was 42.94 GB important-usage (NSURL, the same query the earlier gate used) and 24.7 GiB raw (`df -k`). Thresholds are 40 GB and 10 GiB.

Limits:

- Evidence tier: macOS SwiftPM XCTest in debug, Core only. Not run: the unsigned iOS build, the iPhone and iPad schemes, Simulator, and device checks. The change is Core-only, as with B09.
- The B11 changes were carried over from an earlier uncommitted worker session, which did not append this entry. The runs above were made on the working tree recorded here, and its production digests match the recorded pre-mutation digests.
- The rejection is exact. Only knee height equal to section height and knee depth equal to counter depth, each within the validator's tolerance, is rejected. Every other accepted boundary is kept.
- The sweep samples the accepted domain. It is evidence for the sampled configurations, not a proof for every real value.
- Scrutiny and user-testing validators must re-review round-7 M2-B11 at milestone close.
- The untracked user inputs (`Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md`, `Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md`, `Scripts/test_verify_agent_guides.py`, and `Scripts/verify_agent_guides.py`) are not part of this entry or its commit.


## 2026-11-26, ArchViz Milestone 2 round-7 M2-B12 consultation route and Will-Call closure (`m2-r7-b12-consultation-willcall-closure`)

Scope: round-7 M2-B12. Covers the consultation booth and the Will-Call numerals in `RoomPharmacyWaitingAssemblies.swift`, the consultation depth rule in `RoomPharmacyFixtureRules.swift`, and their tests. Against the HEAD production sources (`902f319`) and the new tests, the route, full-height door, sealed-front, and numeral tests fail (control c0 below).

Interpretation: `seatCount` counts seating pairs, each 24 inches long. "Seating for two" in the minimum 60-by-48-inch booth is one pair, so the minimum booth is built with `seatCount` 1. Two pairs need 55 inches of depth. This depth rule is a new validation rule.

Changes:

- `RoomPharmacyWaitingAssemblies.swift`, consultation:
  - The entrance is a 36-inch opening between jamb faces. It stays centered unless the seating run needs the room. In the 60-inch booth it spans X from -24.5 in to 11.5 in.
  - Each seating pair runs along the depth against the +X partition, centered in depth. A 1-inch clearance separates the run from the route, and a 2-inch gap separates pairs.
  - The desk spans the route at the back wall and stops at the route edge.
  - Full-height: one leaf inside the 36-inch aperture, and privacy glazing above 80 inches.
  - `minimumConsultationDepthInches(pairs:)` returns 29 inches for one pair and 55 inches for two.
- `RoomPharmacyFixtureRules.swift`: `rxConsultation` rejects a `seatCount` whose pairs do not fit the depth, with `unsupportedCombination`. Compatibility: a two-pair booth at depth 48 to 54 inches, previously accepted, is now rejected.
- Will-Call numerals: read from the exposed -Z face, with screen-right at -X and screen-up at +Y. Bay 1 is the top bay at the largest X, and numbers run left to right, then top to bottom. Each digit is a 3-by-5 pixel raster with 0.35-inch pixels, 0.15-inch gaps, and a 1.65-inch advance toward -X. At HEAD the numerals read mirrored.

Tests:

- `RoomPharmacyWaitingRetrievalGeometryTests.swift` (9 methods):
  - Route: sweeps widths 60, 96, and 120; depths 48, 55, 72, and 96; heights 36, 72, and 96; and one or two pairs where the depth fits.
  - Route oracle controls: a sealed front and a 35.75-inch narrowed station fail.
  - Full-height: the aperture is 36 inches with one leaf, glazing above 80 inches, and an open route. Sealed and single-glass fronts fail.
  - Will-Call: bay centers stay empty while floors, dividers, and backs remain. A filled bay fails.
  - Numerals are decoded from the exposed face in row and column order.
  - Rails and the ledge are carried by the carcass. Detached rails and an unsupported ledge fail.
- `RoomPharmacyFixtureVariantTests.swift`: `testConsultationSeatingPairsNeedTheirLengthOfInteriorDepth` (new). One pair at 48 inches is accepted, two pairs at 55 inches are accepted, and two pairs at 54 inches are rejected.

Route station table (temporary probe, deleted before commit; output `logs/station-probe-2.log` in the external evidence folder):

- Method: stations every 0.25 inch from the entrance face to the desk face. At each station, the clear width is the span inside the 36-inch route band (the entrance jamb faces) between the nearest obstruction faces on each side of the band center.

| Booth | Stations | Minimum route clear width | Station | Stations below 36 in |
| --- | --- | --- | --- | --- |
| 60 by 48 by 72, half-enclosed, one pair (minimum) | 104 | 36.000 in (0.914400 m) | z -23.95 in, entrance face | 0 |
| Same booth, narrowed control (0.25-inch panel at the right jamb, z = 0) | 104 | 35.750 in (0.908050 m) | z -0.45 in | 4 |
| 60 by 48 by 84, full-height, one pair | 98 | 36.000 in (0.914400 m) | z -22.45 in, behind the leaf | 0 |
| 96 by 72 by 72, half-enclosed, two pairs (default) | 200 | 36.000 in (0.914400 m) | z -35.95 in, entrance face | 0 |

The entrance measured between jamb faces is 36.000000 in on each booth.

Mutation campaign (`worker-5869d217/driver.py`, summary `worker-5869d217/campaign-summary.json`). Each case edited production sources, built, ran the 42-test selection `RoomPharmacyWaitingRetrievalGeometryTests|RoomPharmacyFixtureVariantTests|RoomPharmacyFixtureClinicalAssemblyTests`, restored each file from a SHA-256-checked backup, and reran the selection. Every run had the same 42-name inventory as the baseline, and the inventory diff was empty in all runs.

| Run | Executed | Failing tests | Restored digests match | Green after restore |
| --- | --- | --- | --- | --- |
| Baseline | 42 | 0 | n/a | 42 executed, 0 failures |
| m1-seat-run-blocks-route (route edge moved into the seat run) | 42 | 3 | yes | 42 executed, 0 failures |
| m2-entrance-not-shifted (entrance fixed at center) | 42 | 3 | yes | 42 executed, 0 failures |
| m3-entrance-aperture-narrowed (34 in aperture) | 42 | 4 | yes | 42 executed, 0 failures |
| m4-numeral-glyphs-mirrored | 42 | 1 | yes | 42 executed, 0 failures |
| m5-numeral-column-order-reversed | 42 | 1 | yes | 42 executed, 0 failures |
| m6-depth-rule-removed | 42 | 1 | yes | 42 executed, 0 failures |
| c0-pre-fix-head-production (HEAD sources with the new tests) | 42 | 6, 0 compile errors | yes | 42 executed, 0 failures |

Failing tests by red run: m1 and m2 fail the full-height route, half-enclosed route, and route-oracle control tests. m3 adds the sealed and single-glass front test. m4 and m5 fail the numeral test. m6 fails the seating-pair depth variant test. c0 fails those six tests, including the numeral test.

Pre-mutation SHA-256, which equals the final SHA-256 after restoration:

- `RoomPharmacyWaitingAssemblies.swift` `c3278bb6c30d599fb4cef2eb654b8c8a80caa26acb850c4ce987d7d278174664`
- `RoomPharmacyFixtureRules.swift` `ed82f96228a5f2f6e4f9879cfc39d957a4ec514e1a7d951f1bc31dbb90d59340`
- `RoomPharmacyWaitingRetrievalGeometryTests.swift` `fdee8e54394bab4e464f9d8a4d44253349e575c4eb6d66264c1d4685fb33a786`
- `RoomPharmacyFixtureVariantTests.swift` `d858efb833ed21d829d79e5931a197a7f68d72e331e09d8a9821f58b5535c5ea`
- `RoomPharmacyFixtureClinicalAssemblyTests.swift` `fa130c6892ed002e76d8025fbaaba73d78483ae92d67159e3d0f1ef4017820c6`

Checks on the final sources:

- `swift build --build-tests --scratch-path <external>/core-build` (`logs/build-green-1.log`): exit 0, `Build complete!`.
- Focused `swift test --skip-build --filter 'RoomPharmacyWaitingRetrievalGeometryTests|RoomPharmacyFixtureVariantTests|RoomPharmacyFixtureClinicalAssemblyTests|RoomClearanceContractCoverageTests|RoomClearanceWorkflowLaneTests|RoomClearanceTurningSpaceTests'` (`logs/focused-green-1.log`): exit 0, 79 executed, 0 failures.
- Unfiltered `swift test` (`logs/full-core.log`): exit 0, 1561 executed, 0 failures, 0 unexpected, 1436.5 s, no `error:` lines, `Test Suite 'All tests' passed`.
- `git diff --check` (`logs/git-diff-check.log`): exit 0, no output.
- `python3 -B Scripts/verify_xcode_scaffold.py` was not run. No file was added to or removed from the package, so source membership did not change.

Disk gate: before the build, 43.32 GB important-usage and 26.75 GB raw. Before the unfiltered run, 43.11 GB and 24.72 GiB. Thresholds are 40 GB and 10 GiB.

Limits:

- Evidence tier: macOS SwiftPM XCTest in debug, Core only. Not run: the unsigned iOS build, the iPhone and iPad schemes, Simulator, and device checks. The change is Core-only.
- The station table samples a 0.25-inch grid. The permanent route oracle checks the whole route box for occupancy, not samples.
- The full-height route starts behind the closed leaf, which stands inside the 36-inch aperture.
- The seating-pair dimensions and the 55-inch two-pair depth are design choices of this change, not values from a standard.
- The clinical test expectations are unchanged and pass: five half-enclosed partitions, two glazing panes, glazing from 36 in, desk top at 30 in, 12 seating meshes at two pairs, and 6 at one pair in the full-height preset.
- Scrutiny and user-testing validators must re-review round-7 M2-B12 at milestone close.
- The untracked user inputs (`Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md`, `Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md`, `Scripts/test_verify_agent_guides.py`, and `Scripts/verify_agent_guides.py`) are not part of this entry or its commit.

## 2026-11-26, ArchViz Milestone 2 round-7 M2-B13 waiting support and old endcap closure (`m2-r7-b13-waiting-support-endcap-closure`)

Scope: round-7 M2-B13. Covers tandem waiting support, literal five-slot pre-endcap-slot scene loading through `LocalRoomProjectStore`, transient endcap material compatibility, and their tests. Against the HEAD production sources (`48cf4a8`) and the new tests, six of the 16 selected tests fail (pre-fix `logs/red-16.log`). A later focused control also proved that accepting only one of the two historical omissions was too permissive (`logs/single-slot-red.log`).

Changes:

- `RoomPharmacyWaitingAssemblies.swift`: each backrest now starts at 16 inches, so its lower two inches share a vertical face with the seat shell. Arms bear on backrests, backrests bear on seat shells, and shells connect to grounded legs. The former rear/top edge-only contact is not treated as support.
- `RoomPlacedFixture.swift` and `RoomPharmacyFixtureRules.swift`: decoding alone may accept the exact historical endcap omission pair, `backer` and `productProxy`. A complete current table also passes. Public construction remains strict. Duplicate, foreign, partially omitted, and otherwise incomplete tables fail.
- `RoomPharmacyFixtureAssembly.swift`: explicit material assignments win. A historical missing backer resolves transiently from `frame`; a missing product proxy resolves transiently from `shelf`. Generation does not append assignments or rewrite the decoded scene.
- Existing endcap backer/product-proxy option geometry and the original 12 retail/waiting test methods remain unchanged.

Tests:

- `RoomPharmacyRetailWaitingFunctionalGeometryTests.swift`: the seating oracle starts from floor-grounded parts and computes a closure over positive shared-face contacts. Every arm and backrest must join that grounded component. Edge-only contact does not advance the closure. Floating-arm and edge-only-backrest mutants fail; restored assemblies pass.
- `RoomPharmacyEndcapCompatibilityTests.swift` (3 methods): literal five-slot bytes decode and canonically re-encode identically; generated geometry matches current option geometry; missing materials resolve only for output; malformed explicit tables and incomplete new fixtures fail.
- `LocalRoomProjectStoreArchitecturalSceneTests.swift`: `testLiteralFiveSlotEndcapPackageLoadsWithoutRewriteAndGenerates` writes literal five-slot bytes into a real committed package, snapshots the complete package, loads through the real store, checks byte-identical re-encoding and no package rewrite, and generates the scene. Its era-default `productProxies: false` case remains unstocked.
- The historical byte fixture is made from a canonical current scene by deleting exactly the two complete assignment objects. This avoids changing canonical floating-point spelling through a JSONSerialization round trip. No independently checked-in historical package exists in this repository; the test does not claim archaeological provenance for the synthesized five-slot bytes.

Mutation campaign (`m2-r7-b13-waiting-support-endcap-closure/driver.py`, summary `campaign-summary.json` in the external evidence root). Every red and restored run executed the same 16-name selection: the original 12 retail/waiting tests, three compatibility tests, and the real-store test. Every red/restored inventory diff was empty. Each production file was restored from a SHA-256-checked backup, and the restored selection passed.

| Run | Executed | Failing tests | Inventory diff | Restored digests match | Green after restore |
| --- | --- | --- | --- | --- | --- |
| Baseline | 16 | 0 | n/a | n/a | 16 executed, 0 failures |
| m1-backrest-edge-only | 16 | 2 support tests | empty | yes | 16 executed, 0 failures |
| m2-historical-endcap-slots-required | 16 | 3 old-byte/store tests | empty | yes | 16 executed, 0 failures |
| m3-backer-generation-fallback-disabled | 16 | 2 generation/store tests | empty | yes | 16 executed, 0 failures |
| m4-partial-historical-omissions-allowed | 16 | 1 malformed-table test | empty | yes | 16 executed, 0 failures |

Pre-mutation SHA-256, equal to the final SHA-256 after restoration:

- `RoomPharmacyWaitingAssemblies.swift` `360f3a512e3f892bbfba639325d01d30d603eb440d0fc611bb1694fff5a9d3d8`
- `RoomPlacedFixture.swift` `27360f38ead756fb3b3a37e0f38489ca94d7bfe7f9626c147462800a6019b847`
- `RoomPharmacyFixtureAssembly.swift` `c3ab549b3761f7df0006a2a8905f331080fde56268ea2e49940c825e20ef3475`
- `RoomPharmacyFixtureRules.swift` `bf65ea6d3f0c3274617b40fa210e69ed6559be725926629d83d3d43f2131e18b`

Checks on the final sources, with logs under the external `m2-r7-b13-waiting-support-endcap-closure` evidence root:

- `swift build --build-tests --scratch-path <external>/core-build` (`logs/build-green-final.log`): exit 0, `Build complete!`.
- Focused `swift test --skip-build --scratch-path <external>/core-build --filter 'RoomPharmacyRetailWaitingFunctionalGeometryTests|RoomPharmacyEndcapCompatibilityTests|LocalRoomProjectStoreArchitecturalSceneTests/testLiteralFiveSlotEndcapPackageLoadsWithoutRewriteAndGenerates'` (`logs/green-16-final-2.log`): exit 0, 16 executed, 0 failures.
- Surrounding fixture/material/store selection (`logs/focused-surrounding.log`): exit 0, 100 executed, 0 failures.
- Unfiltered `swift test --skip-build --scratch-path <external>/core-build` (`logs/full-core-final.log`): exit 0, 1565 executed, 0 failures, 0 unexpected, 1439.330 seconds, `Test Suite 'All tests' passed`.
- `python3 -B Scripts/verify_xcode_scaffold.py` (`logs/scaffold-final.log`): exit 0, `static structure passed`. This is static structural evidence, not an app build or Simulator result.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (`logs/python-verifiers-pre-doc.log`, repeated after this entry in `logs/python-verifiers-final.log`): exit 0, 196 tests, `OK`. Its controlled-child and missing-executable lines are expected negative-control output.
- `git diff --check`: exit 0, no output.

Disk gate before the final unfiltered run: 42,705,231,936 bytes important-usage availability and 25,857,908,736 bytes raw availability (about 24.08 GiB). Thresholds are 40 GB and 10 GiB.

Limits:

- Evidence tier: macOS SwiftPM XCTest in debug, Core only, plus static scaffold and Python verifier checks. Not run: the unsigned iOS build, iPhone/iPad schemes, Simulator, and physical-device checks. This is a Core-only leaf change; the milestone validators own the complete device gates.
- No migration is added for intermediate branch-only flat-material scene encodings. The accepted historical input here is the current-schema five-slot endcap package.
- The untracked user inputs (`Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md`, `Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md`, `Scripts/test_verify_agent_guides.py`, and `Scripts/verify_agent_guides.py`) are not part of this entry or its commit.

## 2026-11-26, ArchViz Milestone 2 round-7 M2-B14 clinical legacy emissive closure (`m2-r7-b14-clinical-legacy-emissive-closure`)

Scope: round-7 M2-B14. Covers literal pre-emissive-slot refrigerator and compounding packages, byte-preserving store loads, transient compatibility materials, malformed-binding controls, and the required opaque-only composed-scene mutation pair. Against the HEAD production sources (`f4935ca`), the 12-name pre-fix selection failed four behavioral cases: both real-store loads threw `invalidArchitecturalScene(.noncanonicalEncoding)`, and both legacy decode cases failed assignment and canonical-byte assertions (`logs/red-12-clean.log`). All 12 names passed after the correction.

Changes:

- `RoomPlacedFixture.swift`: decoding no longer appends `ledGlow` or `taskLight`. The historical assignments remain in their stored order and canonically re-encode to the original bytes.
- `RoomPharmacyFixtureRules.swift`: decoding accepts only the exact historical singleton omission for each clinical family, alongside the existing all-or-none endcap pair. Public construction still requires every current slot. Duplicate, foreign, partially omitted, and otherwise malformed tables remain typed failures.
- `RoomPharmacyFixtureAssembly.swift`: generation resolves an absent refrigerator LED through `interior` and an absent compounding task light through `hood`. Explicit assignments win. Compatibility IDs are derived only in neutral output and are never persisted.

Tests:

- `RoomPharmacyEmissiveBindingTests.swift`: the two legacy cases require unchanged assignments and byte-identical scene encoding before and after generation. Distinct declared material records make the predecessor checks reject a fallback to any other slot.
- `RoomPharmacyClinicalCompatibilityTests.swift` (one method): duplicate, foreign, missing-predecessor, unknown explicit emissive-material, and incomplete-new-fixture controls cover both clinical families.
- `LocalRoomProjectStoreArchitecturalSceneTests.swift` (two methods): each literal old-slot package loads through the real store, keeps every package byte unchanged, re-encodes identically, and generates with the expected predecessor material.
- Historical inputs are synthesized from canonical current-schema scenes by deleting exactly the later assignment object, without a `JSONSerialization` round trip. They are literal old-slot-layout bytes, not checked-in archaeological golden packages; later valid scene defaults, such as material UV scales, are retained.
- The existing hardware, sweep, independent emissive, and glazing assertions are unchanged.

Opaque-only mutation pair (`opaque-only/pair-summary.json`, `mutation.diff`, and the retained original/mutated sources): only the LED and task-light emission intensities changed, from 1200/800 to zero. Material IDs, slots, transmission, and all other source bytes stayed fixed. The three named composed-scene cases all failed (`opaque-only/red-3.log`), then passed after byte-identical restoration (`opaque-only/restored-green-3.log`). The normalized inventory difference was empty. The refrigerator glazing case failed because its whole-fixture oracle also requires an emissive LED; its glass-specific assertions remained valid. `RoomPharmacyEmissiveBindingTests.swift` SHA-256 before mutation and after restoration was `e46585395b5e4893a83b2be6e0ef5b90e8c22228a377e3f1b56ad4f5ed547bec`.

The three original matched mutation/restoration pairs remain available under `m2-clinical-sweep-emissive-binding-fix`. Their current source digests match the round-7 review exactly:

- `RoomClearanceSwings.swift` `91f1bb7e6937215373a9552a3e0323ae45fa30507230309a3e81c132b08ba9f6`
- `RoomPharmacyDoorLayout.swift` `f351ea0be027531b87165c179ec4dba28cf5ed6f67ae325dee317105749b8a09`
- `RoomPharmacyColdStorageAssemblies.swift` `26f4783c6a79ef4011e0a7676b781ee769bd2a0365c3ea835565de3f565cfa5f`

Checks on the final sources, under the external `m2-r7-b14-clinical-legacy-emissive-closure` evidence root:

- `swift build --build-tests --scratch-path <external>/core-build` (`logs/build-distinct-materials.log`): exit 0, `Build complete!`.
- Compatibility selection (`logs/green-12-distinct-materials.log`): exit 0, 12 executed, 0 failures. Its normalized names exactly match the pre-fix inventory in `inventory-summary.json`.
- Retained clinical selection (`logs/clinical-29-distinct-materials.log`): exit 0, exactly 29 unique named cases, 0 failures/skips/duplicates.
- Surrounding pharmacy/swing/store selection (`logs/focused-surrounding-distinct-materials.log`): exit 0, 210 executed, 0 failures.
- Unfiltered `swift test --skip-build --scratch-path <external>/core-build` (`logs/full-core-distinct-materials.log`): exit 0, 1568 executed, 0 failures, 0 unexpected, 1444.153 seconds, `Test Suite 'All tests' passed`.
- `python3 -B Scripts/verify_xcode_scaffold.py` (`logs/scaffold-final.log`): exit 0, `static structure passed`. This is static structural evidence, not an app build or Simulator result.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (`logs/python-verifiers-pre-doc.log`, repeated after this entry in `logs/python-verifiers-final.log`): exit 0, 196 tests, `OK`.
- `git diff --check`: exit 0, no output.

Disk gate before the final unfiltered run: 42,356,310,080 bytes important-usage availability and 25,315,495,936 bytes raw availability (about 23.58 GiB). Thresholds are 40 GB and 10 GiB.

Limits:

- Evidence tier: macOS SwiftPM XCTest in debug, Core only, plus static scaffold and Python verifier checks. Not run: the unsigned iOS build, iPhone/iPad schemes, Simulator, rendered-image, and physical-device checks. This is a Core-only leaf change; milestone validators own the complete device gates.
- Material oracles inspect neutral-scene bindings and declared PBR values, not rendered appearance. No hardware-emission or visual claim is made.
- The untracked user inputs (`Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md`, `Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md`, `Scripts/test_verify_agent_guides.py`, and `Scripts/verify_agent_guides.py`) are not part of this entry or its commit.

## 2026-11-26, ArchViz Milestone 2 round-7 evidence-only closure (`m2-r7-evidence-closure`)

Scope: consolidated closure of M2-B04, M2-B05, M2-B06, M2-B10, M2-B15, M2-B16, M2-B17, and M2-B18 against HEAD `d6d4f88`. This was an evidence-only feature. No valid current red exposed a product defect, so no production source or resource change was accepted. The eight original evidence-only records are consolidated here without dropping their checks.

Test-only oracle corrections:

- `RoomNeutralSceneGeneratorFailureTests.swift`: the partitioned failure fixture now declares one material binding per generated range. This removes the unrelated submesh/material-count failure and lets the B04 range mutation reach the partition assertions.
- `RoomNeutralSceneGeneratorTests.swift`: the safe fixture/dotted-wall test now requires the exact `wall/fixture.a.steelBody.steel.0` and `fixture/fixture.a/steelBody.steel.0` nodes and verifies both linked mesh names. The raw-name mutation therefore cannot pass through a count-only assertion.

Evidence root: `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m2-r7-evidence-closure`. `run_evidence.py` applied one scoped mutation at a time, captured SHA-256 before mutation and after restoration, ran the exact normalized XCTest selection, restored the original bytes, and rejected incomplete discoveries, compile/harness failures, nonbehavioral reds, skips, inventory supersets, and digest mismatches. Every case has `red.log` or a retained red, `restored.log`, `result.json`, and `inventory-diff.json`; every red/restored set difference is empty. `audit.json` independently checks all 16 case records, expected counts, behavioral red evidence, zero-failure restored runs, empty diffs, and current-tree source/resource digests. Its final result is `AUDIT PASS: 16 cases across 8 groups`.

Group reconciliation:

- **B04:** fresh isolated current mutations for range coverage (exactly 3 tests), tangent orthogonality (1), and all-family nil material binding (1). Each red was a genuine assertion failure and its identical restored selection passed. The range red reached duplicate/overlap/gap assertions, not the removed material-count distraction.
- **B05:** fresh safe/wall-only raw-name mutation and the identical 2-name restored selection. Both red cases reached `duplicate node name` for `fixture.a.steelBody.steel.0`; the opening path was unchanged and could not mask the safe fixture/wall collision. Both names passed after restoration.
- **B06:** retained reds remain in `retained/05-mutA-preflight-removed.log` and `retained/06-mutB-refusal-ignored.log`. Fresh matched pairs reran exactly 10 names with preflight disabled and exactly 11 names with reservation ignored, then reran those same names green after each restoration. The 4,096-opening case appears only in the reservation-ignored/refusal selection and remains rejection-only; it was not run with preflight disabled.
- **B10:** slot-collapse, nil-tee, and palette-rejection mutations each ran the explicit same 58 names red and restored green. Each source returned to its pre-mutation digest before the identical green selection.
- **B15:** the historical 6-name red is retained as `retained/mutant-focused.log`. A fresh current-representation mirrored-basis mutation and byte-restored run each selected exactly those six names; no 156-name superset is used as closure.
- **B16:** live Core default repeats, only the porcelain albedo manifest channel `physicalScale`, and only the porcelain finish `uvScaleMeters` were mutated independently. Each control ran exactly the same 16 `ArchVizResourceLibraryTests` red and restored green. No image pixels changed.
- **B17:** the retained valid one-name decode red is `retained/mutation-control.log`. Current restored source passed exactly `ArchVizResourceLibraryTests/testFiveDaylightHDRIsMatchCoreCasesWithDistinctDigestsAndDecode`, with no additional test. The HDRI SHA-256 is `7094cf5245937b55c1a64a97438625eaa13a2879950e2e451c5e01a51e0b9f48`; the test-source SHA-256 is `16ba19649aedad53fe84fc8a4f50002f7b7458e94b1956b4680eeb9f24747264`. No networking, canary, Wi-Fi change, or new offline authorization was performed.
- **B18:** the fresh silent-default pair is explicitly labeled **reconstructed current-representation silent-default finish loss; not the missing historical initial run**. It selected exactly 14 `ArchVizFinishResolverTests` red and restored green. The independent three-fault mutation also ran exactly those 14 names red and restored green; the historical red remains `retained/mutation.log`.

Focused app controls used the dynamically selected iPhone Simulator destination `platform=iOS Simulator,id=B6BA41DF-228F-4FF6-B7C4-98176EAB7B1E` on iOS 26.3. Core controls were macOS SwiftPM XCTest runs with external scratch storage. App reds exited 65 after behavioral XCTest failures; Core reds exited 1. All restored selections exited 0 with zero failures and zero skips.

Final checks on restored sources, with raw output under `final/`:

- `swift test --scratch-path <evidence>/core-scratch` (`core-full.log`): exit 0, 1,568 tests, 0 failures (0 unexpected), `Test Suite 'All tests' passed`.
- Focused B04/B05/B06/B10/B15 Core and B16/B17/B18 app selections: all exact restored inventories passed as detailed above; their commands and normalized results are in each `result.json`.
- `python3 -B Scripts/verify_xcode_scaffold.py` (`scaffold-pre-doc.log`): exit 0, `static structure passed`.
- `python3 -B Scripts/select_simulators.py --self-test` (`simulator-selector.log`): exit 0.
- `python3 -B Scripts/verify_agent_guides.py` (`agent-guides-pre-doc.log`): exit 0, 9 tracked guides, 0 findings.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (`python-verifiers-pre-doc.log`): exit 0, 196 tests, `OK`.
- `python3 -B Scripts/verify_archviz_resources.py` (`resources.log`): exit 0, `ArchViz resource library passed`.
- `xcodebuild -resolvePackageDependencies -project RoomScanStudio.xcodeproj` (`resolve-packages.log`): exit 0.
- Unsigned generic iOS build using fresh `final/build-derived` (`unsigned-build.log`): exit 0, `** BUILD SUCCEEDED **`.
- `python3 -B Scripts/inspect_slice6_ios_artifact.py --app <compiled-app> --output final/ios-artifact-inspection.json`: exit 0, `PASS`, no missing symbols/markers or forbidden markers.
- `python3 -B Scripts/verify_archviz_resources.py --compiled-app <compiled-app> --report final/compiled-archviz-resources.json`: exit 0, 55 compiled files, 133,288,066 unique bytes (127.11 MiB), all reviewed bytes/digests matched. The 97 MiB figure is an approximate target, not a hard threshold.
- Environment (`environment.log`): macOS 26.3.1, Xcode 26.3 (17C529), iOS 26.2 SDK, iOS 26.3 Simulator runtime.
- Final documentation-sensitive scaffold/guide/Python checks and `git diff --check` are recorded in `final/*-final.log` and `final/git-diff-check.log`.

Limits: this entry provides macOS Core XCTest, focused iPhone Simulator XCTest, static Python/scaffold, unsigned generic iOS compilation, and compiled-artifact evidence. Complete iPhone/iPad schemes, rendered-image review, physical LiDAR/Face ID/share hardware, signing, live providers, and fresh host-offline authorization were not part of this evidence-only feature and are not claimed. No production behavior, resource bytes, networking, or offline policy changed. The untracked user plan/specification and guide-verifier inputs listed in the prior entry remain outside this feature's commit.

## 2026-11-26, ArchViz Milestone 2 round-8 B01 and B08 current evidence closure (`m2-r8-b01-b08-current-evidence-closure`)

Scope: evidence-only closure of the round-8 B01 relative-band current-representation gap and the B08 two-return double-mitered public-generator gap, against HEAD `7f1a8ab`. No production source changed. The committed change is one new regression test in `RoomArchitecturalCoveShortWallTests.swift` and this entry. The campaign drivers (`b01/b01_campaign.py`, `b08/campaign-b08.py`), raw logs, and digests stay outside the repository under `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m2-r8-b01-b08-current-evidence-closure/`.

B01, bridges-only relative-band current representation:

- Mutation: only `RoomNeutralPolygonBridges.isOnLine` changed. Its turn test became the relative-band predicate from `1c44b7a^`, `abs(doubled) <= 1e-9 * |u| * |v|`, with the existing `start == end` guard kept. `turnSign`, other sources, and unconditional-true substitutes were not used. The mutant diff is one hunk in `isOnLine`.
- Selection: the same explicit seven-name `RoomNeutralPolygonPreservationTests` filter for the baseline, red, and restored runs. The eighth test, `testFootprintRegionTriangulatesEveryPreservedWitness`, is not selected. The round-7 four-file `mutate.py` was not run at this HEAD, because its mesh backup predates M2-B03.
- Results: baseline 7 executed, 0 failures. The mutant built with exit 0, so the red is behavioral, not a compile failure. Red: 7 executed, 2 failures, `testBeveledFootprintWithHoleExtrudesClosedPrismWithHoleIntact` and `testBeveledFootprintWithHoleSlabKeepsHoleThroughShellPath`. The first threw `triangulationFailed(path: "footprint")`, and the second threw the same reason wrapped in `invalidMesh` for `slab.bevel`. Restored: build exit 0, 7 executed, 0 failures.
- Restore: the bridges SHA-256 after restore, `a8650858d9c337b4db2bee5e319b6f48f4d84149fe59625d9fd8af58e8652fa8`, equals the original. `git diff` for the file is empty. The red and restored name inventories each equal the seven names, and their diff is empty.

B08, two-return double-mitered public generator:

- Added `testDoubleMiteredShortWallCoveRingIsSimpleAndClosed`. Host A is 0.1377 m long, 0.125 m thick, and 2.4 m high, with miter joins at both ends and a 4 in cove on its faces only. Return walls C and D run 1 m in +z from the origin and from A's far node, with miter joins at the shared nodes and square free ends.
- The test requires each cove solid to be closed with a simple convex bottom ring, and each corner to lie inside an analytic joint oracle. A sampled grid compares the public generator's occupancy with that oracle away from the boundaries. The oracle does not use the production strip: a point is covered when it lies in a cove band, at or beyond z at the origin miter, and at or below x + z = L at the far miter. The inside witness (0.06885, 0.0508, 0.065675) must be occupied, and the outside witness (0.06885, 0.0508, 0.072025) must not.
- Nine-name inventory: 2 in `RoomArchitecturalCasingIntrusionTests`, 2 in `RoomArchitecturalCoveNeighborVoidTests`, and 5 in `RoomArchitecturalCoveShortWallTests`.
- Campaign: the prefix swap replaced `RoomArchitecturalCoveMeshes.swift`, `RoomArchitecturalTrimGeometry.swift`, and `RoomArchitecturalCasingClearance.swift` with their `71a47e1^` (`d34a5cc`) bytes, the same three-file swap as the round-7 campaign. The other production files stayed at HEAD.
- Results: current HEAD baseline 9 executed, 0 failures, so the new test is green before the mutation. Prefix: build exit 0, test exit 1, 9 executed with 6 assertion failures in 4 tests. The failing tests are `testSubMicrometerSiblingIntrusionRemovesTheCasingSliver` (XCTAssertEqual), `testAcuteShortWallCoveRingIsSimpleAndClosed` (`selfIntersection`), `testDoubleMiteredShortWallCoveRingIsSimpleAndClosed` (`degenerateArea`, thrown by `RoomNeutralPolygonExtrusion`), and `testRightAngleShortWallCoveRingIsSimpleAndClosed` (`selfIntersection`). Restored: build exit 0, 9 executed, 0 failures. The inventory diff is empty. The digests of all seven production files matched before and after the campaign, and the three test files were unchanged.

Final checks on the committed tree, with raw output under `final/`:

- `swift test` at the repository root: exit 0, `Executed 1569 tests, with 0 failures (0 unexpected) in 1446.832 (1446.968) seconds`, and `Test Suite 'All tests' passed`. The round-7 entry recorded 1,568 tests. The difference is the new B08 regression.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: exit 0, `Ran 196 tests`, `OK`.
- `python3 -B Scripts/verify_xcode_scaffold.py`: exit 0, `static structure passed`.
- `git diff --check`: exit 0.
- The unittest and scaffold checks were run again after this entry was added, with the same exit codes.

Evidence tier: macOS SwiftPM XCTest for RoomScanCore, plus static Python and scaffold checks. Not run: unsigned iOS build, iPhone and iPad schemes, Simulator, and device checks. This feature changed only Core test code and this ledger. App and resource bytes did not change.

Limitations: the B08 prefix is the round-7 three-file swap, not a full pre-fix tree. It shows the new regression fails under that swap, not against every intermediate file. The B01 mutation checks the current `isOnLine` against the relative band predicate. It does not replay other historical states.

## 2026-11-26, ArchViz Milestone 2 round-8 B02 shared head and sill level closure (`m2-r8-b02-shared-head-sill-closure`)

Scope: fixes the round-8 B02 wall realization when one non-representable exact level is both an aperture head and another aperture's sill, against HEAD `dc431ba`. Committed changes: `RoomArchitecturalWallLattice.swift` (per-role boundaries and role-aware void coverage), `RoomWallLatticeBudget.swift` (height-band documentation), and the new `RoomArchitecturalWallSharedLevelTests.swift`. Probe, campaign, and baseline outputs stay outside the repository in `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m2-r8-b02-shared-head-sill-closure/`.

Defect: HEAD realized each distinct exact level once. A level that bounded one void as its bottom and another as its top rounded to nearest. The monotone `max(height, previous)` clamp could also lift a bottom above its own level, so an authored aperture could lose up to one ulp of its opening to wall.

Fix:

- Each void bound rounds outward: a bottom rounds down and a top rounds up. Each void is realized between its two rounded bounds, and no height is clamped to a neighbor.
- A shared level realizes once per role. Its two heights are adjacent doubles, and the one-ulp band between them lies inside both voids.
- Coverage uses each void's realized range. The band is void in both aperture columns and solid in the pier between them.
- The wall top rounds to nearest, and it rises to meet any void bound that rounds above it.
- Height bands stay at `2c + 1` for `c` cuts. The heights are the base, the top, and at most one bottom and one top per cut, so the existing bound covers the extra band. The fail-closed budget check is unchanged.

Tests (`RoomArchitecturalWallSharedLevelTests.swift`, five tests):

- `testSharedHeadAndSillLevelStaysOutsideBothAperturesThroughPublicGenerator`: base 0.1 m, one portal with sill 0 and head 0.2 m, and another with sill 0.2 m and head 0.4 m, through the public generator. Checks closedness, exact world containment of every vertex and triangle, the band in both columns, the solid pier, and occupancy probes.
- `testSharedHeadAndSillLevelStaysOutsideBothAperturesAtFarTranslation`: the same scene at (32768, 32768) m.
- `testSharedLevelBandsFillTheTwoCutHeightBandBudget`: two cuts budget five bands. The wall realizes six heights, which is five bands, and a limit of four throws `resourceBudgetExceeded(required: 5, limit: 4)`.
- `testPinchedHeadBelowSharedSillRealizesOverlappingRangesConservatively`: a head 2^-60 m below the shared sill builds with overlapping ranges, stays closed, and keeps every realized vertex and triangle outside both apertures. It replaces the round-1 fail-closed expectation.
- `testOpenBoxFaceTestSeparatesKnownTrianglesExactly`: self-check of the exact triangle-box oracle.

Oracles: vertex containment uses `RoomWallAuthoredVoidOracle`, and triangle containment uses `OpenBoxFaceTest`. The triangle test is an exact separating-axis check on the authored scene inputs, using expansion arithmetic. Neither reads production transforms, and neither uses a height tolerance.

Red, mutation, and restoration (`b02/summary-head.json` and `b02/summary.json`, outside the repository):

| Run | Build | Test | Result |
| --- | --- | --- | --- |
| HEAD realization against the final test file | 0 | 1 | 5 executed, 13 assertion failures in 4 tests; the OpenBox self-check passed |
| Fixed | 0 | 0 | 5 executed, 0 failures |
| Nearest-rounding mutant (shared level rounds to nearest) | 0 | 1 | 5 executed, 9 assertion failures in 3 tests |
| Restored fixed bytes | 0 | 0 | 5 executed, 0 failures |

- HEAD failures are behavioral. Triangles at y = 0.30000000000000004 meet the open apertures, the sill and void counts are wrong, and the budget test reports 5 != 6.
- Mutant failures are `testSharedHeadAndSillLevelStaysOutsideBothAperturesAtFarTranslation`, `testSharedHeadAndSillLevelStaysOutsideBothAperturesThroughPublicGenerator`, and `testSharedLevelBandsFillTheTwoCutHeightBandBudget`, with the same messages as HEAD. The pinched test stays green under the mutant because its two levels are not equal. It guards the monotone-lift defect, not the nearest mutant.
- Digests: fixed `RoomArchitecturalWallLattice.swift` is `805b37fb79644b87cd0d4ba1569cfc563164e68b9776c862c7ef4301d9067079`, and the restored bytes match it. Fixed `RoomWallLatticeBudget.swift` is `417f93cd2de47482c5877d782b5f1fa2d11a258ea3f771046cd033a322c51788`. The mutant lattice is `bd00fdbbf30cd9863ca66ef651c365d3b165e00044099b73432059775d9fed38`.
- The red and restored name inventories both equal the five expected names. Their diff is empty, and the normalized diff is empty. Source and test digests, git status, and the git diff were identical after restoration.

Final checks on the committed tree (raw output under `final/`):

- `swift build --build-tests` (`final/focused-build.log`): exit 0, with no warnings from the changed files.
- Focused `swift test --filter 'RoomArchitecturalWall|RoomWall'` (`final/focused-test.log`): exit 0, `Executed 93 tests, with 0 failures (0 unexpected)`.
- `swift test` on the full Core package (`final/core-full.log`): exit 0, `Executed 1574 tests, with 0 failures (0 unexpected) in 1440.256 (1440.390) seconds`, and `Test Suite 'All tests' passed`. The previous entry recorded 1,569 tests, and the five new tests account for the difference.
- Existing controls in the full run passed without edits. They include the translated-void and far-origin tests in `RoomArchitecturalWallVoidClosureTests` and `RoomArchitecturalWallVolumeTests`, the unequal-thickness miter tests in `RoomArchitecturalWallJoinRegressionTests`, and the exact-contact tests in `RoomArchitecturalWallVoidClosureTests`.
- `python3 -B Scripts/verify_xcode_scaffold.py` (`final/scaffold.log`): exit 0, `static structure passed`.
- `python3 -B Scripts/verify_agent_guides.py` (`final/guides.log`): exit 0, `PASS: 9 tracked guides`, `0 findings`.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (`final/python-tests.log`): exit 0, `Ran 196 tests`, `OK`.
- `git diff --check` (`final/diff-check.log`): exit 0, no output.
- Warnings: `RoomWallGeometryBudgetTests.swift` emits non-Sendable closure warnings. The same warnings appear in the HEAD build log (`b02/head-build.log`), and that file is unchanged.

Evidence tier: macOS SwiftPM XCTest for RoomScanCore, plus static Python, scaffold, guide, and whitespace checks. Not run: unsigned iOS build, iPhone and iPad schemes, Simulator, and device checks. The change is internal to Core. No app, PBX, resource, or public API changed.

Limitations: the nearest-rounding mutant applies only to the new code, and the HEAD baseline runs the unmodified HEAD lattice and budget against the final test file. Round-1 evidence was archived outside the repository and is superseded. The untracked plan, specification, and guide-verifier files stay outside this commit.

## 2026-11-26, ArchViz Milestone 2 round-8 B02 native compile reconciliation (`m2-r8-b02-shared-head-sill-closure`)

Scope: adds native compile and compiled-artifact evidence for the B02 closure committed in `7cbca61`. No source, test, or fixture changed in this reconciliation. Raw outputs stay under `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m2-r8-b02-shared-head-sill-closure/final/`.

Checks:

- `python3 -B Scripts/select_simulators.py --self-test` (`final/simulator-selector.log`): exit 0, `simulator selector self-test passed`.
- `xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath <evidence>/native/build-derived CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build` (`final/unsigned-build.log`): exit 0, `** BUILD SUCCEEDED **`. The arm64 compile of target `RoomScanCore` includes `RoomArchitecturalWallLattice.swift` and `RoomWallLatticeBudget.swift`.
- `python3 -B Scripts/inspect_slice6_ios_artifact.py --app <derived>/Build/Products/Debug-iphoneos/RoomScanStudio.app --output final/ios-artifact-inspection.json` (`final/ios-artifact-inspection.log`): exit 0, status `PASS`, forbidden-marker positive control `PASS`, and Slice 5 required markers retained `PASS`.
- Disk gate before the build: 41.1 GB important usage and about 25 GiB raw free.

Not run: the full RoomScanStudio scheme (XCTest and XCUITest) on iPhone and iPad Simulator destinations. That is the milestone-level native gate. The change is internal to RoomScanCore, and no app, PBX, resource, or public API changed.

Evidence tier: unsigned generic iOS compilation and compiled-artifact inspection, in addition to the macOS Core evidence in the entry above. No Simulator, device, signing, or provider checks were run.

## 2026-11-26, ArchViz Milestone 2 round-8 B02 shared-level evidence correction (`m2-r8-b02-shared-head-sill-closure`)

Scope: corrects three statements in the two round-8 B02 entries above and reruns the closure evidence on the committed test file. Commits: `7cbca61` (fix), `5e5ff5e` (native compile addendum), and `2170208` (test header comment). The production lattice and budget bytes are the same as in `7cbca61`. The earlier entries are otherwise unchanged. The earlier campaign and baseline outputs stay in `b02/` as pre-correction evidence.

Corrections:

- Oracle mapping. The first entry says vertex containment uses `RoomWallAuthoredVoidOracle` and triangle containment uses `OpenBoxFaceTest`. That holds for the public-generator and far-translation tests. The pinched-head test checks both vertices and triangles with `OpenBoxFaceTest`. Commit `2170208` changes only the test file header comment to say so.
- Test file digest. The first entry did not record the test file digest. The pre-correction campaign snapshot (`b02/digests-before.json`) binds `RoomArchitecturalWallSharedLevelTests.swift` at `3aa50adead77b77efe01771c73c35ddeafa948a3cad1a97c5989889f4bb6b696`. The committed file is `23ea95d74f0ad1d4066732d195fab1afb3c3f759903e94fcf6a392f72a795512`. The lattice and budget digests are unchanged.
- Disk figures. The native compile addendum's sentence "Disk gate before the build: 41.1 GB important usage and about 25 GiB raw free" is withdrawn. No gate output was retained for the native build. Retained raw free values in this session were 22.7 to 24.2 GiB, so "about 25 GiB" is not supported.

Reruns on the committed test file (`2170208`):

- Focused build: `swift build --build-tests --scratch-path <evidence>/core-scratch` (`final/focused-build-final.log`): exit 0, `Build complete! (4.07s)`.
- Focused tests: `swift test --filter 'RoomArchitecturalWall|RoomWall' --scratch-path <evidence>/core-scratch` (`final/focused-test-final.log`): exit 0, `Executed 93 tests, with 0 failures (0 unexpected) in 90.037 (90.045) seconds`.
- Mutation campaign (`b02/final-rerun/b02_campaign_final.py`; result `b02/final-rerun/summary.json`): exit 0. Fixed bytes: build 0, test 0, 5 executed, 0 failures. Nearest-rounding mutant (lattice `bd00fdbbf30cd9863ca66ef651c365d3b165e00044099b73432059775d9fed38`): build 0, red test 1, 5 executed, 9 failures in exactly `testSharedHeadAndSillLevelStaysOutsideBothAperturesAtFarTranslation`, `testSharedHeadAndSillLevelStaysOutsideBothAperturesThroughPublicGenerator`, and `testSharedLevelBandsFillTheTwoCutHeightBandBudget`. Restored fixed bytes: build 0, test 0, 5 executed, 0 failures, and lattice digest `805b37fb79644b87cd0d4ba1569cfc563164e68b9776c862c7ef4301d9067079`. Digests, git status, and git diff are identical before and after restoration. Red and restored name inventories equal the five expected names, and both diffs are empty.
- HEAD baseline (`b02/final-rerun/head_baseline_final.py`; result `b02/final-rerun/summary-head.json`): HEAD lattice and budget from `dc431ba` against the final test file. Build 0, test 1, 5 executed, 13 failures in 4 tests (pinched-head, far-translation, public-generator, budget). `testOpenBoxFaceTestSeparatesKnownTrianglesExactly` passes. Fixed bytes restored and identical.
- Full Core suite: `swift test` (`final/core-full-final.log`): exit 0, `Executed 1574 tests, with 0 failures (0 unexpected) in 1442.019 (1442.153) seconds`, and `Test Suite 'All tests' passed`. `RoomArchitecturalWallSharedLevelTests` passed. The five warnings in `RoomWallGeometryBudgetTests.swift` match the HEAD build.
- `python3 -B Scripts/verify_xcode_scaffold.py` (`final/scaffold-final.log`): exit 0, `static structure passed`.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (`final/python-tests-final.log`): exit 0, `Ran 196 tests`, `OK`.
- `python3 -B Scripts/verify_agent_guides.py` (`final/guides-final.log`): exit 0, `PASS: 9 tracked guides`, `0 findings`.
- `git diff --check` (`final/diff-check-final.log`): exit 0, no output.

Script changes: the campaign and baseline scripts in `b02/` expected HEAD `dc431ba` and uncommitted lattice and budget changes, so they refuse to run on `2170208`. The copies in `b02/final-rerun/` accept the committed state (HEAD plus the four pre-existing untracked files) and write their output there. Their only other change is the output folder.

Disk gate for the reruns: the campaign read important usage 40,481,685,568 bytes (40.5 GB) and raw free 25,971,810,304 bytes (24.2 GiB). The full-suite gate read 40,433,803,328 bytes (40.4 GB) and 25,923,928,064 bytes (24.1 GiB). Both passed the 40 GB and 10 GiB thresholds, with about 0.4 GB above 40 GB.

Evidence tier: macOS SwiftPM Core tests and static Python, scaffold, guide, and whitespace checks on the committed test file. The native compile in `5e5ff5e` compiled the production sources from `7cbca61`, and no production source changed after that. No Simulator, device, signing, or provider checks were run.

Limitations: the full RoomScanStudio scheme on iPhone and iPad Simulator was not run, as the native addendum states. The campaign and baseline cover the five-test filter. The full Core suite covers all 1574 Core tests. The native build's disk figures remain unrecorded.

## 2026-11-27, ArchViz Milestone 2 round-8 B07 ACT positive-cell closure (`m2-r8-b07-act-positive-cell-closure`)

Scope: round-8 M2-B07 against HEAD `982fc3e`. Committed changes: `RoomArchitecturalACTPlanClip.swift`, its test file `RoomArchitecturalACTCeilingTests.swift`, and this entry. No other source file changed. The test file diff only adds lines.

Defect: HEAD merged vertices within `coincidenceTolerance` (1e-9 m) and snapped points within 1e-9 m of a rectangle side onto that side. It then took the sign of the merged ring. A legal positive sliver from an angled edge, in the lower-right cell of a 2-by-2 lattice, was therefore lost at d = 1e-12 m and d = 2e-9 m. HEAD fails `testAngledEdgeSliverAt1e12MetresKeepsItsPositiveCell` and `testAngledEdgeSliverAt2e9MetresKeepsItsPositiveCell`.

Fix (`RoomArchitecturalACTPlanClip.swift`):

- The exact sign of each clipped intersection's doubled area is read from the unmodified clip before any vertex is identified. A positive intersection keeps its polygon at any size.
- A crossing with a rectangle side is the exact point on its triangle edge, rounded to the nearest double. A crossing that lands exactly on a rectangle corner is that corner. The rounding depends only on the edge's canonical endpoints and the side, so neighboring cells derive the same doubles for a shared crossing.
- Each crossing comes from its edge's origin rather than from an earlier clipped copy, so no half-plane pass rounds a later crossing.
- Vertices merge only when their coordinates are identical doubles, with negative zero folded to zero. No tolerance decides a merge. `coincidenceTolerance` and `bucketSize` no longer exist in the clip.
- The existing ACT tests for seating, solids, and interfaces pass unchanged, including the six-suite inventory below.

Tests (`RoomArchitecturalACTCeilingTests.swift`, five new public-generator tests):

- `testAngledEdgeSliverAt1e12MetresKeepsItsPositiveCell`, `testAngledEdgeSliverAt2e9MetresKeepsItsPositiveCell`, `testAngledEdgeSliverAt5e9MetresKeepsItsPositiveCell`, and `testAngledEdgeSliverAt1e6MetresKeepsItsPositiveCell` use the edge from (0, 0) to (2p, 2p - d) in a 2-by-2 lattice, with p the pitch. Each asserts one surviving sliver tile in the lower-right cell, its undoubled area (labeled `undoubled sliver area`, within 1e-3 relative) and doubled area (labeled `doubled sliver area`, within 2e-3 relative), and its signed volume. They also assert closedness, the left crossing exactly at (p, apex / 2), the top crossing as the nearest double to 2p^2 / apex, and exact sharing of each crossing by two tiles. Points inside the sliver are covered once, points below the edge are not covered, and twelve barycentric samples are each covered once.
- `testExactZeroAreaContactAtALatticeCornerEmitsNoCell` uses the edge from (0, 0) to (2p, 2p), which passes exactly through lattice corner (p, p). The lower-right cell gets no tile and no vertex. The total area is 2p^2, and the tiles cover the footprint, are closed, and do not overlap.

Oracles, kept apart from the clip's own logic:

- Area: `localUpwardArea` takes the shoelace area of each upward triangle from a nearby origin. Absolute sums at coordinates near 0.6 m lose the sliver's area to rounding, so the origin is subtracted first.
- Coverage and footprint coverage use the test's own point-coverage helpers.
- Closedness uses the production `RoomNeutralMeshValidator.closedSolidReport`.
- No positive overlap: `assertNoExactPositivePlanOverlap` tests every pair of upward triangles with a separating-edge test. It uses `RoomClearanceExactPredicates.orientation`, the same exact predicate the clip uses for its edge tests, so this oracle shares that predicate with production code.

Mutation and red evidence (outside the repository, under `native/campaign/`):

- Mutant: a snap-before-classify proxy. Its one hunk routes each clipped intersection through `snapAndMerge`, which snaps points within 1e-9 m of a rectangle side onto it and drops a point within 1e-9 m of its predecessor, before the sign test. The diff is `mutant.diff`.
- Selection: the six-suite ACT inventory `RoomArchitecturalACTCeilingTests|RoomArchitecturalShellMeshTests|RoomNeutralSceneGridMaterialTests|RoomNeutralSceneGeneratorTests|RoomArchitecturalMaterialCompatibilityTests|RoomNeutralSceneGeneratorFailureTests`, 85 tests, identical in every lane.

| Lane | Build exit | Test exit | Executed, failures | Failing cases |
| --- | --- | --- | --- | --- |
| Fixed bytes | 0 | 0 | 85, 0 | none |
| Snap-before-classify mutant | 0 | 1 | 85, 2 | `testAngledEdgeSliverAt1e12MetresKeepsItsPositiveCell`, `testAngledEdgeSliverAt2e9MetresKeepsItsPositiveCell` |
| Restored fixed bytes | 0 | 0 | 85, 0 | none |
| HEAD clip control | 0 | 1 | 85, 2 | the same two names |

- The two mutant failures are assertion failures: `d=1e-12: the lower-right sliver must survive as one tile` and `d=2e-09: the lower-right sliver must survive as one tile`. The red is behavioral, not a compile error. No lane printed a crash or a trap.
- The 5e-9, 1e-6, and zero-area tests pass under both the mutant and HEAD. They guard the other scales and exact contact rather than serving as reds for this mutant.
- The red and restored name inventories each list the same 85 names. The normalized diff of the two lists is empty, and the campaign checks that in code.
- The clip, test file, and two-file diff digests were identical before the campaign, after the red restoration, and after the HEAD control. The restored clip equals the fixed clip byte for byte.

Digests (SHA-256):

- Final clip: `f26b7ea30ba9a8805ee8726138f9436dc67564e8347bbbcd1b00206097a0fedc`
- Final test file: `3152906ded87193e9585c77bd3db97824b399733a44f3431572c98392b9b4a5f`
- Two-file diff against `982fc3e` (matches `b07-current-uncommitted-final-bytes.patch`): `fa4918f7f40a8ed3e43b14299873caac26f1f7028af9e417f1c460cdfafd8882`
- HEAD clip: `99bdeb16aaf6d6a13a9aba9d61b2b525e5558dceed5e4bb6ff62598010c2a8a2`
- Mutant clip: `4e481dc449add8849ea03111805e43f78ec4b5cef3484025176f694c8801d732`

Authorization and capacity gate:

- On 2026-11-27 the user authorized a one-time B07-only exception. B07's native campaign and full Core suite may run while important-use capacity (`NSURLVolumeAvailableCapacityForImportantUsageKey`) is at least 39 GB and raw free space is at least 10 GiB. The standing 40 GB rule applies again to every other validator, feature, and later native work. The raw floor is unchanged.
- The campaign and the full Core suite ran under the 39 GB floor. The structural and Python checks ran under the standing 40 GB floor.
- Each lane or check step waited for a passing gate reading before it started. A sampler read both values every 20 seconds, so the minima below are samples, not continuous readings. No reading fell below either floor, and no sample was unreadable.

| Run | Samples | Minimum important use | Minimum raw free | Readings below floor |
| --- | --- | --- | --- | --- |
| Campaign, 5 gates, all passed | 7 | 41,932,349,504 bytes (41.93 GB) | 26,854,166,528 bytes (25.0 GiB) | 0 |
| Full Core `swift test`, 39 GB floor, 1 gate, passed | 73 | 41,817,186,368 bytes (41.82 GB) | 26,622,914,560 bytes (24.8 GiB) | 0 |
| Structural and Python checks, 40 GB floor, 5 gates, all passed | 22 | 41,846,022,208 bytes (41.85 GB) | 26,621,095,936 bytes (24.8 GiB) | 0 |

Commands and results (macOS SwiftPM from the repository root, with build and scratch output under `native/` outside the repository):

| Command | Exit | Observation |
| --- | --- | --- |
| `swift build --build-tests`, then `swift test --filter` for the six-suite ACT inventory, fixed bytes (`native/campaign/fixed-test.log`) | 0, 0 | `Executed 85 tests, with 0 failures (0 unexpected)` |
| `swift test` on the final bytes, full Core (`native/final-checks/full-core-swift-test.log`) | 0 | `Executed 1579 tests, with 0 failures (0 unexpected) in 1451.397 (1451.538) seconds`, and `Test Suite 'All tests' passed` |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed` |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | `Ran 196 tests`, `OK`. The log has one `controlled child failed with exit 7` line from a Slice 4 hosted verifier self-test, which expects that failure. |
| `python3 -B Scripts/select_simulators.py --self-test` | 0 | `simulator selector self-test passed` |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | `PASS: 9 tracked guides; 57 recognized commands (19 root-table); 3 links; 45 script/document/manifest references; 0 findings.` |
| `git diff --check` | 0 | no output |

A second structural run, on the tree that includes this entry, is kept in `native/final-checks-structural-after-ledger/`.

Limitations:

- Not run: the unsigned iOS build, the iPhone and iPad Simulator schemes, and device or hardware checks. This feature's gate is the ACT inventory, the full Core suite, and the structural checks. The change is Core-only, and no app, PBX, resource, or public API changed.
- The standalone harness and typecheck outputs are supplementary. The harness source is an earlier WIP clip (SHA-256 `1b6c3cc...`), not the final bytes, and the typecheck logs were not rerun on the final bytes. Neither is cited as closure evidence.
- The no-overlap oracle shares `RoomClearanceExactPredicates.orientation` with the clip, as stated above.
- The capacity minima are 20-second samples, not continuous monitoring.
- Scrutiny and user-testing validators must review round-8 M2-B07 at milestone close.
- The round-8 WIP stash (`stash@{0}`) held superseded bytes. It is dropped only after this commit.
- The untracked user inputs (`Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md`, `Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md`, `Scripts/test_verify_agent_guides.py`, and `Scripts/verify_agent_guides.py`) are not part of this entry or its commit.

## 2026-11-27, ArchViz Milestone 2 round-8 B11 Rx exact residue closure (`m2-r8-b11-rx-exact-residue-closure`)

Scope: round-8 M2-B11 against HEAD `f674791`, governed by VAL-MESH-015 and architecture section 4.1. Committed changes: `RoomPharmacyRxResidue.swift` (new), `RoomPharmacyRxCounter.swift`, `RoomPharmacyRxCounterAssembly.swift`, the new test file `RoomPharmacyRxResidueTests.swift`, and this entry. No public signature, catalog default, storage admission rule, or overhang rule changed. External evidence (outside the repository): `room-scanner-archviz-readiness/m2-r8-b11-rx-exact-residue-closure/` (`measurements/`, `native/`).

Defect: HEAD had two boundary defects in the Rx counter.

- Knee boundary: HEAD read a knee within 1e-9 m of the section height as full height, and rejected any such knee whose depth behind it was at most 1e-9 m. That rejected two feasible neighbours as `accessibleSectionInvalid` at `kneeClearanceDepthMeters`: an equal-height knee one representable step shallower than the counter depth, and a full-depth knee one representable step below the section height.
- Residue boundary: HEAD dropped each side remainder, and rejected each total, at or below 1e-9 m. The 48-inch straight witness with 0.75 nm (7.5e-10 m) remainders on both sides emitted no transaction run, no storage bin, and no privacy divider. A storage depth at roundoff scale also passed the unchanged storage admission, then reached the public generator as a collapsed bin and failed with `degenerate triangle` at `fixture.rx.residue.underCounterStorage.interior.0`.

Fix:

- `RoomPharmacyRxResidue` (new, Foundation only) holds one bound, `boundMeters = 1e-12` m. Validation and assembly both read it through `isPositive(_:)` and `sideRemainders(runLengthMeters:sectionStartMeters:sectionWidthMeters:)`, so they accept and emit the same runs.
- Validation (`RoomPharmacyRxCounter.swift`): the knee rule compares the two authored operands with exact `==`, and rejects only their conjunction, before any part is built. The straight total check accepts when either side remainder is positive, and otherwise rejects as `transactionLevelInvalid`. The section overhang check (line 252) and the L-return overlap check (line 271) keep the 1e-9 m tolerance. The storage admission check (line 206) is unchanged.
- Assembly (`RoomPharmacyRxCounterAssembly.swift`): a transaction run is emitted only where its side remainder is positive. The storage bin is emitted only for positive storage depth. The accessible section uses `gap = height - knee`. A positive gap gives a cap of thickness `min(1.5 in, gap)` over the knee volume, with a body behind the knee only where the depth there is positive. Otherwise, a positive depth behind the knee gives a body and a top there. Exact zero emits no run, bin, cap, body, or top.

Measured roundoff (external, `measurements/`):

- Inch-to-meter conversion: worst 4.43e-16 m, at 165.96875 in (`measure_residue.json`).
- Exact-fit remainders on a 1/8-inch grid, 775,969 cases: worst predicate 8.88e-16 m, and no zero remainder above the bound (`measure_predicate.json`).
- Random remainders on a 1/64-inch grid, 400,000 cases: worst error 1.226e-15 m, and no zero remainder above the bound (`measure_predicate.json`).
- Witness predicate: 7.4999984e-10 m, positive (`measure_predicate.json`).
- The bound is about 800 times the worst roundoff and 750 times smaller than the 0.75 nm witness. It is not the 1e-9 m geometry tolerance.
- Knee neighbours: top depths of 5.55e-17 m to 2.22e-16 m collapsed to zero at several placements (`measure_residue.json`, `placementTopDepth`). The bound sits above that scale, so such tops are not emitted.

Tests (`RoomPharmacyRxResidueTests.swift`, 18 new tests, all passing with the fix):

- Split remainders: `testWitnessWithSevenHundredFiftyPicometreRemaindersKeepsBothRunsStorageAndDivider`; `testExactZeroRemainderEmitsNoRunOnThatSideAndTheOtherSideKeepsItsRun`; `testExactFitRoundoffOnOneSideEmitsNoSliverRun`; `testTotalRemainderBelowTheResidueBandIsRejectedAsTransactionLevelInvalid` (total 5e-13 m); `testBothSideRemaindersBelowTheResidueBandAreRejectedEvenWhenTheirSumIsNot` (sides of 0.5e-12 and 0.9e-12 m, total 1.4e-12 m); `testTotalRemainderBetweenTheResidueBandAndTheOldToleranceKeepsBothRuns`; `testLShapedSectionEndingAtTheReturnLegKeepsTheRunAndReturnExact`.
- Storage: `testRoundoffScaleStorageIsAdmittedAndEmitsNoBinThatCouldCollapse`; `testStorageAtExactlyTheKneeFreeDepthKeepsItsBinAndBackLineExact`.
- Knee: `testExactFullHeightAndFullDepthPairIsRejectedBeforeAnyPartIsBuilt`; `testEqualHeightKneeOneRepresentableStepShallowOfFullDepthIsAcceptedWithNoTopOrBodyBehindTheKnee`; `testFullDepthKneeOneRepresentableStepBelowTheSectionHeightIsAcceptedWithNoRoundoffCapOrBody`; `testFullDepthKneeHalfNanometreBelowTheSectionHeightKeepsACapOverTheWholeDepth`; `testEqualHeightRemainingTopOfOneTenthNanometreIsBuiltAsAPositiveTop`; `testTinyCapOneTenthNanometreBelowTheSectionHeightIsBuiltAsACap`; `testLowerKneeOneRepresentableStepShallowOfFullDepthKeepsTheCapAndOmitsTheRoundoffBody`.
- Overhang: `testSectionOverhangWithinToleranceIsAcceptedWithItsDeclaredExtentAndNoRightRun`; `testSectionOverhangingTheRunByMoreThanANanometreIsRejectedAsOutside`.

Oracles: vertex comparisons are exact (bit-exact box bounds, and strict interval relations for shared volume). The new file uses no tolerance constant. The overhang test uses 5e-10 m as an input to the unchanged 1e-9 m overhang rule, and it still compares exact vertices. Closedness and positive volume come from the production `RoomNeutralMeshValidator.closedSolidReport`. Public-generator checks run at four straight placements and two L-shaped placements, in inches: (72, 30), (72, 60), (72, 72), (48, 60) and (60, 30), (60, 60).

Mutation and red evidence (external, `native/campaign/`, final bytes): the campaign applied each mutant as one anchored text change, built, and ran the 49-test focused selection (`RoomPharmacyRxResidueTests|RoomPharmacyRxCounter`). It then restored the final bytes and reran that selection. The HEAD control built the committed `f674791` product files with the final tests.

| Mutant | Change to the final bytes | Required reds | Failures (unexpected) | Failing cases |
| --- | --- | --- | --- | --- |
| m01 knee guard removed | exact-pair guard replaced by `true` | exact pair | 4 (0) | the exact-pair case, plus 2 existing: `testInfeasibleBoundariesAreRejectedAsTypedValidationBeforeAnyPartIsBuilt`, `testKneeAsHighAsTheSectionMustLeaveDepthBehindTheTop` |
| m02 knee height band | full-height test uses a 1e-9 m band | full-depth next-down, full-depth half-nanometre | 2 (2) | both required cases |
| m03 knee depth band | full-depth test uses a 1e-9 m band | equal-height next-down, equal-height top of 0.1 nm | 2 (2) | both required cases |
| m04 knee disjunction | guard rejects when either test holds | full-depth half-nanometre, equal-height top of 0.1 nm | 12 (8) | 10 cases: the 4 new knee tests and 6 existing Rx counter tests |
| m05 validation exact zero | straight total check uses `> 0` for each side | both-sides-below-band, total-below-band | 2 (0) | both required cases |
| m06 assembly right run 1e-9 | right run emitted only above 1e-9 m | witness, between-band total | 26 (0) | both required cases |
| m07 assembly storage exact zero | storage bin emitted for any positive depth | roundoff storage | 2 (1) | the required case |
| m08 cap gap exact zero | cap emitted for any positive gap | full-depth next-down | 8 (0) | the required case |
| m09 cap body exact zero | body behind knee emitted for any positive depth | lower knee shallow | 2 (1) | the required case |
| m10 top behind knee exact zero | top behind knee emitted for any positive depth | equal-height next-down | 2 (1) | the required case |
| m11 residue bound 1e-9 | residue bound set to 1e-9 m | witness, between-band total | 39 (2) | 5 cases, including both required |
| m12 residue bound zero | residue bound set to 0 | exact-fit roundoff, roundoff storage | 17 (4) | 7 cases, including both required |

Restoration: all 13 restore points (12 mutants and the HEAD control) returned the final bytes, checked against the expected SHA-256 digests, and matched the pre-campaign repository snapshot, tracked diff, and `git status`. The red and restored runs executed the same 49 names (18 new, 31 existing `RoomPharmacyRxCounter*`). The normalized name diff of every mutant was empty, and the campaign checked it in code. Mutant patches are `native/campaign/m*.diff`.

HEAD control: build exit 0, test exit 1, 49 executed with 42 failures (6 unexpected). The eight failing cases are the required reds: witness, roundoff storage, tiny cap, between-band total, equal-height next-down knee, full-depth next-down knee, full-depth half-nanometre, and equal-height top. The exact-pair test passes at HEAD, because HEAD already rejected that pair.

Digests (SHA-256, final bytes):

- `RoomPharmacyRxCounter.swift`: `f005b8a977f01415329f32acdb41af3992d4b288c8aa9de1181caeac340e5355`
- `RoomPharmacyRxCounterAssembly.swift`: `6bb94546b3735ae3ea95cab6e5287a3d2d8e3c734e18f128482325ebd9f6df21`
- `RoomPharmacyRxResidue.swift`: `8c9cf4599be8e334d67be659cf5ea41a76805f7161ec7ededdd10c9e81c7e080`
- `RoomPharmacyRxResidueTests.swift`: `fdd4c9b24aff388345ff76e20fdd4509b55f2953ddc74452d337d57415fea3af`
- Tracked two-file diff against `f674791`: `ff8221886065a3fffc026d293fcc90a24c13165837717a869e2ce3dfd2d45542`

Authorization and capacity gate: every native lane in this entry ran under the standing gate, at least 40 GB important-use capacity (`NSURLVolumeAvailableCapacityForImportantUsageKey`) and at least 10 GiB raw free. The one-time B07 exception was not used. Each lane waited for a passing reading before it started, and a 20-second sampler read both values during it, so the minima below are samples.

| Run | Lanes | Samples | Minimum important use | Minimum raw free | Readings below floor |
| --- | --- | --- | --- | --- | --- |
| Mutation campaign | 30 | 66 | 40,738,582,592 bytes (40.74 GB) | 25,155,186,688 bytes (23.43 GiB) | 0 |
| Full Core build and `swift test` | 2 | 77 | 40,694,661,184 bytes (40.69 GB) | 25,111,265,280 bytes (23.39 GiB) | 0 |
| Structural and Python checks | 5 | 22 | 40,701,419,584 bytes (40.70 GB) | 25,118,023,680 bytes (23.39 GiB) | 0 |

Commands and results (macOS SwiftPM from the repository root, with build output under `native/core-scratch` outside the repository):

| Command | Exit | Observation |
| --- | --- | --- |
| `python3 -B b11_campaign.py --check` (preconditions) | 0 | `"problems": []`, 12 mutants, 18 names |
| `python3 -B b11_campaign.py` (mutation campaign, 30 lanes) | 0 | Verdict `pass`. Fixed bytes: `Executed 49 tests, with 0 failures`. All 12 mutants red on their required cases. All 13 restore points identical. Restored bytes: `Executed 49 tests, with 0 failures`. HEAD control red. |
| `swift build --build-tests --scratch-path native/core-scratch` | 0 | 0 warnings, `Build complete!` |
| `swift test --scratch-path native/core-scratch` (full Core, final bytes) | 0 | `Executed 1597 tests, with 0 failures (0 unexpected) in 1508.110 (1508.251) seconds`; `Test Suite 'All tests' passed`; no failed case line or crash marker |
| `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | `static structure passed`, with its evidence note that only static host checks ran |
| `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | `Ran 196 tests`, `OK`; one `controlled child failed with exit 7` line from a self-test that expects it |
| `python3 -B Scripts/select_simulators.py --self-test` | 0 | `simulator selector self-test passed` |
| `python3 -B Scripts/verify_agent_guides.py` | 0 | `PASS: 9 tracked guides; 57 recognized commands (19 root-table); 3 links; 45 script/document/manifest references; 0 findings.` |
| `git diff --check` | 0 | no output |

Limitations:

- Not run: the unsigned iOS build, the iPhone and iPad Simulator schemes, and device checks. The change is Core-only, and no app, PBX, resource, or public signature changed.
- The one-step neighbours have roundoff-scale remainders, so their sections emit no top or cap at that step. They are accepted without a degenerate body, but the accessible surface is absent for those inputs. Scrutiny should confirm that this is the intended outcome.
- The existing `steppedFailures` helper in `RoomPharmacyRxCounterRetrievalGeometryTests.swift` (line 173) still decides cap presence with the 1e-9 m tolerance. It agrees with the assembly for every gap above 1e-9 m and for every existing fixture. It would disagree for a cap gap between 1e-12 and 1e-9 m, which the new exact tests cover. The helper is outside this feature's scope and is unchanged.
- Earlier full Core, structural, and campaign runs were done before a doc-comment-only edit to `RoomPharmacyRxResidue.swift`. They are superseded by the final-bytes runs above and kept outside the repository.
- A second structural run, on the tree that includes this entry, is kept under `native/final-bytes-after-ledger/` in the external evidence root.
- Scrutiny and user-testing validators for round-8 are pending at milestone close.
- The four untracked user files (`Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md`, `Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md`, `Scripts/test_verify_agent_guides.py`, and `Scripts/verify_agent_guides.py`) are not part of this entry or its commit.

## 2026-11-28, ArchViz Milestone 2 round-9 wall ACT exact topology checkpoint (`m2-r9-wall-act-exact-topology-closure`, partial)

Status: partial checkpoint, not a closure. B02 is committed as `2656e83` with focused, regression, and campaign evidence, and its full Core run is pending. B07 is implemented in the working tree but not committed. Its campaign and full Core run are blocked because important-use capacity has stayed below the scoped 39 GB floor since 05:37Z. Every accepted step ran with readings at or above the floor. The two aborted attempts stopped at their first breach, and their logs are kept.

Authorization: the 2026-11-27 mission directive authorizes a scoped 39 GB important-use gate for this feature's Core builds, tests, and mutation campaigns. The 10 GiB raw floor is unchanged. Scrutiny, unsigned builds, Simulator lanes, user testing, and all other work keep the standing 40 GB gate.

### B02, committed as `2656e83`

Files: `RoomScanCore/Sources/RoomScanCore/RoomArchitecturalWallLattice.swift` and `RoomScanCore/Tests/RoomScanCoreTests/RoomArchitecturalWallCornerTopologyTests.swift`.

- Defect: at the shared corner (0.125, 0), the north void top rounds up and the south void bottom rounds down. The step wall's two solid quadrants then touch only at that corner. Four reveal faces weld onto one edge, and the closed-volume check fails with `solidVerificationFailed`.
- Fix: `liftTouchingTops` raises a touching void top by one ulp. `separateBandPinches` voids all but the largest touching solid group at a pinch inside a one-ulp band, and throws in a taller band. No pier is removed and no aperture is refilled. Voids only grow.
- Tests: seven public-generator tests at the origin and at 32768 m, with exact occupancy, reveal-face incidence, orientation, and closedness oracles that do not reuse production transforms.
- Red on HEAD bytes (`campaign-b02/summary.json`): 7 test cases, 5 failing and 2 passing. The passing cases are the wide-gap control and the taller-overlap fail-closed case. The XCTest summary line reports 6 failures because one case has two failed assertions.
- Mutants: `no-band-split` 5 failing; `no-lift` 1 failing.
- Restored fixed bytes: 7 of 7 passing. The restored bytes match the fixed copy, the names match the red and mutant inventories, and all inventory diffs are empty.
- Focused green on final bytes (`b02-green-2.log`): 7 of 7 executed, 0 failures.
- Regression filter `RoomArchitectural|RoomWall|RoomNeutralScene|RoomClearanceZeroOffsetCrossing|RoomNeutralMesh` (`b02-regression-1.log`): 412 executed, 0 failures, including the crossing tests.
- Pending: full Core run.

### B07, uncommitted working-tree changes

Files: `RoomScanCore/Sources/RoomScanCore/RoomArchitecturalACTCrossingTable.swift` (new), `RoomArchitecturalACTPlanClip.swift`, `RoomArchitecturalACTGrid.swift`, and `RoomScanCore/Tests/RoomScanCoreTests/RoomArchitecturalACTCrossingTests.swift` (new).

- Defect: at HEAD, the round-9 outline rounds one crossing onto a cell corner. That collapses the lower-right cell and drops its exact-positive tile. HEAD fails `testRoundNineShallowEdgeKeepsItsExactPositiveLowerRightCell` and `testSeededShallowCrossingsKeepEveryExactPositiveCellWithoutOverlap`. `testExactGridNodeAndGridLineCollisionsKeepEveryPositiveCell` and `testEdgePassingExactlyThroughAGridNodeMeetsItsCellsAtThatNode` pass at HEAD, so they are regression guards, not reds.
- Fix: each rectangle family (tiles, and tee members) has its own crossing table. The table realizes each (line, edge) crossing once, in exact order, clamped strictly into the gap between its neighbors. The clip reads every crossing from its original triangle edge.
- Evidence so far, all on earlier bytes: crossing tests 4 of 4 (`b07-green-3.log`); round-8 and neutral-scene regression subset 92 of 92 (`b07-regression-1.log`, before the B02 edits); campaign attempt 1 fixed lane 89 executed, 0 failures (`campaign-b07-attempt-1-aborted-capacity/fixed-test.log`). The attempt 1 redhead build compiled. Its test stopped at a capacity breach.
- Two comment-only edits came after those runs, both in `RoomArchitecturalACTPlanClip.swift`. Code did not change. Current sha256: clip `1457362c84f28ca95791835ac2d5a70783908d4d138319bcf213c61ab2a58ed2`, grid `00c174d95529824aa195ef46e444259e6d35039f4cfb4b0c67114c359995dfa3`, table `1bd31cceb7c0a03d377e473be8f6dcb27e1e147618fb5609ac3a18e3cc79ee2c`.
- Pending: red, mutant, and restored campaign; full Core run; B07 commit.

### Capacity record

Scoped floor 39,000,000,000 B important use. Raw floor 10 GiB.

- Session start: 40,162,263,104 B important use; 24,085,757,952 B raw.
- B02 build and test steps: readings before each step from 39,217,844,288 B to 39,588,134,976 B. Raw readings recorded in that window were 25.77 GB or more.
- B02 campaign: 39,113,715,776 B to 39,167,946,816 B important use; raw 25,332,428,800 B or more.
- Campaign attempt 1: preflight 39,104,249,920 B passed at 05:37:20Z. The redhead test stopped at 05:39:05Z on a breach at 38,991,679,552 B.
- Campaign attempt 2: preflight 39,161,729,088 B passed at 05:41:35Z. The fixed build stopped at 05:41:55Z on a breach at 38,962,917,440 B.
- Gate wait 1: readings 38.89 to 38.91 GB. Stopped by hand (SIGTERM) to extend the wait.
- Gate wait 2 (05:51Z to about 06:07Z): readings 38.83 to 38.89 GB. Stopped by hand.
- Gate wait 3 (06:12:56Z to 07:13:09Z, the full 3,600 s): readings never reached 39 GB. Minimum 38,388,281,408 B at 06:24:40Z. Last reading 38,555,254,848 B at 07:12:57Z. Raw minimum 23,633,485,824 B. The campaign preflight exited with `disk gate failed at campaign preflight`, and no repository file changed.

Evidence for each attempt and wait is in `room-scanner-archviz-readiness/m2-r9-wall-act-exact-topology-closure/native/` (`campaign-b07-attempt-1-aborted-capacity/`, `campaign-b07-attempt-2-aborted-capacity/`, `campaign-b07-gate-wait-1/`, `campaign-b07-gate-wait-2/`, and `campaign-b07-gate-wait-3/`).

### Commands and results in this checkpoint

- `python3 -B -c "import ast..."` parse of `b07_campaign.py` after the expected-status update: exit 0.
- `git diff --cached --check` before the B02 commit: exit 0. The commit created `2656e83`.
- `python3 -B b07_campaign.py` (gate wait 3): exit 1 at preflight.

Not run: full Core `swift test` on the final bytes; `python3 -B Scripts/verify_xcode_scaffold.py`; `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`; unsigned iOS build; iPhone and iPad Simulator schemes; scrutiny and user-testing validators.

### Limitations and residual risks

- A B07 crossing realized one ulp off can overhang the footprint by less than one ulp. A double cannot place it exactly and keep the adjacent sliver positive.
- A B07 interior pinch split is a horizontal cut at a hole vertex that touches the outer loop. That cut can add a vertex on a rectangle side that the neighboring rectangle lacks. This split code is unchanged from HEAD, and no round-9 witness covers it. It is residual risk, not proven safe.
- The B07 focused runs predate the two comment-only edits. Their capacity readings are not recorded in the worklog.
- The round-9 Rx work (B11, `m2-r9-rx-authored-geometry-closure`) is not touched by this checkpoint.

## 2026-11-28, ArchViz Milestone 2 round-9 wall and ACT exact topology closure (`m2-r9-wall-act-exact-topology-closure`, partial)

Status: partial. Core evidence is complete on the final bytes. That covers the B02 red, mutant, and restored campaign, the B07 red, mutant, and restored campaign, and the full Core suite (1608 tests, 0 failures). The structural checks have not passed. The standing 40 GB important-use gate blocked every attempt, so this feature is not closed. Closure needs both structural checks to pass on the final tree, and a dated reconciliation will record them.

Commits: B02 `2656e83`, B07 `f12c86b`. This entry follows both.

Authorization: the 2026-11-27 mission directive authorizes a scoped 39 GB important-use gate for this feature's Core builds, tests, and mutation campaigns. The 10 GiB raw floor is unchanged. The standing 40 GB gate applies to the structural checks, which count as other work.

### Correction to the 2026-11-28 checkpoint

The checkpoint says important-use capacity "has stayed below the scoped 39 GB floor since 05:37Z". The records do not support that. The last passing reading before the sustained shortfall was 05:41:35Z.

- Passing readings: 05:37:20Z (39,104,249,920 B, campaign preflight) and 05:38:25Z to 05:38:45Z (about 39.01 GB, attempt 1).
- Last passing reading before the shortfall: 05:41:35Z (39,161,729,088 B, attempt 2 preflight).
- First failing reading after it: 05:41:55Z (38,962,917,440 B).
- Gate waits 1 to 3 recorded 232 readings from 05:49:54Z to 07:12:57Z. All were below 39 GB.
- Readings at or above 39 GB returned later. The B02 final lanes logged 39.11 to 39.19 GB at about 17:00Z by log timestamps. The B07 campaign preflight passed at 17:56:18Z (39,250,227,264 B).

The checkpoint's other figures are unchanged.

### B02, committed as `2656e83`, final-byte campaign

Evidence: `native/campaign-b02-final/summary.json` and `native/logs/b02-final-*.log`. The red reference is `2656e83^`, the lattice before the fix, with the committed tests. Driver: `native/b02_campaign.py`.

sha256: `RoomArchitecturalWallLattice.swift` `826a24cc642599ce8c595a93a409e940a351ab9676c34ade5d7570138b11b995`; `RoomArchitecturalWallCornerTopologyTests.swift` `c1f6248eef892ebacb88656c51a56df13b96d1e34820994d85218b48c76eeb08`.

- Red: 7 tests, 5 failing cases, 6 failed assertions. XCTest reports "Executed 7 tests, with 6 failures (4 unexpected)". `testExactCoincidentCornerWallsAreClosedAndKeepAuthoredOccupancy` has 2 failed assertions. Four other cases have 1 each: `testPositiveGapCornerKeepsAuthoredOccupancyAtOriginAndFarTranslation`, `testSharedLevelCornerKeepsAuthoredOccupancyAtOriginAndFarTranslation`, `testSharedLevelCornerWallsAreClosedTwoManifoldsAtFarTranslation`, and `testSharedLevelCornerWallsAreClosedTwoManifoldsAtOrigin`. Passing: `testWideGapCornerControlKeepsThreeWallsAndAuthoredOccupancy` and `testTallerCornerOverlapFailsClosedInsteadOfPinching`.
- Mutant `no-band-split`: 5 failing cases, the same five as red.
- Mutant `no-lift`: 1 failing case, `testExactCoincidentCornerWallsAreClosedAndKeepAuthoredOccupancy`.
- Restored fixed bytes: 7 of 7 passing and byte-identical to the fixed lattice. Inventories equal the red and mutant inventories, and every inventory diff is empty.
- Capacity: 39,113,289,792 B to 39,188,770,880 B important-use, and at least 27.63 GB raw.

### B07, committed as `f12c86b`, final-byte campaign and full Core

Evidence: `native/campaign-b07/summary.json` and `native/campaign-b07/*-test.log`. Driver: `native/b07_campaign.py`. The campaign ran at HEAD `588e933` on the same ACT grid, clip, table, and crossing-test bytes that `f12c86b` commits. Build: `swift build --build-tests --scratch-path <external scratch> --disable-index-store`. Tests: `swift test --filter` over seven suites (ACT ceiling, ACT crossing, shell mesh, neutral scene grid material, neutral scene generator, material compatibility, and neutral scene generator failure), with the same scratch path and flag.

sha256: `RoomArchitecturalACTCrossingTable.swift` `1bd31cceb7c0a03d377e473be8f6dcb27e1e147618fb5609ac3a18e3cc79ee2c` (new); `RoomArchitecturalACTGrid.swift` `00c174d95529824aa195ef46e444259e6d35039f4cfb4b0c67114c359995dfa3`; `RoomArchitecturalACTPlanClip.swift` `1457362c84f28ca95791835ac2d5a70783908d4d138319bcf213c61ab2a58ed2`; `RoomArchitecturalACTCrossingTests.swift` `697b112dfe4723ca3d36cf05cc1feaa2636dbe87c18698d2adee7b7b650eff65` (new).

- Fixed: 89 executed, 0 failures.
- Red (HEAD grid and clip, crossing table held outside the tree): 89 executed, 5 failed assertions in 2 cases. `testRoundNineShallowEdgeKeepsItsExactPositiveLowerRightCell` has 2 failed assertions, and `testSeededShallowCrossingsKeepEveryExactPositiveCellWithoutOverlap` has 3. The two grid collision tests pass on HEAD and serve as regression guards.
- Mutant `table-no-clamp` (clamp removed from `RoomArchitecturalACTCrossingTable.swift`): 89 executed, 5 failed assertions in the same 2 cases. Killed.
- Mutant `origin-dropped` (crossing vertex takes the `.side(side)` origin in `RoomArchitecturalACTPlanClip.swift`): 89 executed, 172 failed assertions in 50 cases. Killed.
- Restored fixed bytes: 89 executed, 0 failures, byte-identical, inventory equal.
- Inventory diffs: 0 lines in the red, both mutant, and restored lanes.
- Capacity: 12 readings, minimum 39,188,942,912 B important-use and 27,704,905,728 B raw. None below floor.

Full Core on the final bytes, with no code change after the campaign:
- Command: `swift test --scratch-path <external feature scratch> --disable-index-store` from the repository root (`native/full_core_run.py`). Exit 0.
- Result: `Executed 1608 tests, with 0 failures (0 unexpected) in 1528.153 (1528.299) seconds`. The log has 0 `error:` lines (`native/logs/full-core-after-b07.log`).
- Started 18:01:48Z, finished 18:27:59Z. Capacity: 79 readings, minimum 39,079,374,912 B important-use and 27,595,337,728 B raw.
- Toolchain: Apple Swift 6.2.4 (swiftlang-6.2.4.1.4), target arm64-apple-macosx26.0, macOS 26.3.1.

### Structural checks: not passed

- `python3 -B Scripts/verify_xcode_scaffold.py` and `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: no result.
- Attempt 1 (`native/structural_checks.py`, started 18:29:24Z under the sampler): readings were 40,032,821,312 B at 18:29:24Z, 40,032,940,096 B at 18:29:44Z, then 39,964,766,272 B at 18:30:05Z. The scaffold was stopped at 18:30:06Z with an empty log and no exit status. The unittest run was stopped at 18:30:09Z after partial dot output. Records: `native/structural-attempt-1-blocked/` and `native/structural-attempt-1-blocked-stdout.log`.
- Attempt 2 precheck at 18:36:05Z read 39,962,980,416 B, below the 40 GB floor. The structural checks did not start. Record: `native/structural-attempt-2-precheck.log`.
- Not run: the unsigned iOS build and the iPhone and iPad Simulator schemes. No app-target code changed.

### Limitations and residual risks

- A B07 crossing realized one ulp off can overhang the footprint by less than one ulp. A double cannot place it exactly and keep the adjacent sliver positive. The table is not a proof that every shared-boundary case is exact.
- The interior pinch split (`split` and `splitCrossing` in `RoomArchitecturalACTPlanClip.swift`) still rounds through `lineCrossing`, not the crossing table. No round-9 witness covers it. This is residual risk, not proven safe.
- A hole-on-grid neighbor-chain control was tried during this round and then removed as optional, not an approved requirement. No result from it is claimed.
- The evidence is SwiftPM XCTest on this macOS host. There is no Simulator, device, or live-provider evidence.
- The ledger draft named in the feature WORKLOG (`ledger-entry-draft.md`) was a temporary helper of this worker. It was removed earlier and is not present, so it was not inspected. This entry was written from the campaign and Core summaries, not from that draft.
- Scrutiny and user-testing validators for round 9 are pending at milestone close.
- The earlier focused and regression logs (`b02-green-2`, `b02-regression-1`, `b07-green-3`, `b07-regression-1`) predate the final edits. They are kept for history, and the final-byte campaigns and full Core supersede them.

### Artifact binding and commands

- Repository: `feat/pharmacy-archviz-studio`. Commits: B02 `2656e83`, checkpoint `588e933`, B07 `f12c86b`. The four approved user files remain untracked and untouched: `Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md`, `Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md`, `Scripts/test_verify_agent_guides.py`, and `Scripts/verify_agent_guides.py`.
- Readiness root: `room-scanner-archviz-readiness/m2-r9-wall-act-exact-topology-closure/` (`WORKLOG.md`, `native/`). Drivers: `native/b02_campaign.py`, `native/b07_campaign.py`, `native/capacity_gate.py`, `native/full_core_run.py`, `native/structural_checks.py`.
- Campaign exit codes. B02: red 1, no-band-split 1, no-lift 1, restored 0. B07 builds: 0 in every lane. B07 tests: fixed 0, red 1, table-no-clamp 1, origin-dropped 1, restored 0.
- Full Core, `swift test --scratch-path <external feature scratch> --disable-index-store`: exit 0.
- `git diff --check` on the tree at `f12c86b`: exit 0.

### Correction to this entry (2026-11-28, after the 18:42Z precheck)

- The B02 final lanes ran from 18:00:04Z to 18:01:08Z (`native/campaign-b02-final-stdout.log`, `native/logs/b02-final-*.log`). They logged 39.11 to 39.19 GB. The gate section above says "at about 17:00Z", which is wrong. The B07 campaign ended at 18:00:04Z, so the two campaigns did not overlap.
- The B02 lattice was last written at 18:01:03Z, and the B07 ACT files at 17:59:28Z or earlier. Both were written before the full Core run started at 18:01:48Z, so the Core suite ran on the committed bytes.
- The scaffold and Python unittest checks were not run. The standing 40 GB gate read 39,587,917,888 B at 18:42:09Z (`native/structural-attempt-3-precheck.log`). This correction changes no count and no status.

## 2026-11-29, ArchViz Milestone 2 round-9 structural checks under the 2026-11-28 approval (`m2-r9-wall-act-exact-topology-closure`, partial)

Status: partial. Neither structural check ran under the approval. Important-use capacity never reached the approved 39.2 GB level in a window that could hold a check, so the structural gate for this feature stays open and the feature is not closed. The Core, B02, and B07 evidence in the entries above is unchanged. This entry only appends text. No earlier line changed.

Authorization: the one-time approval recorded in the mission `AGENTS.md` on 2026-11-28, at about 39.2 GB important-use, for only `python3 -B Scripts/verify_xcode_scaffold.py` and `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`. Builds, xcodebuild, Swift and UI tests, app installs, and file or cache deletions are excluded. The 40 GB rule applies to all other work. The 10 GiB raw floor is unchanged. Times are UTC.

Repository state: HEAD `910b8b0`, tracked tree clean, and the four approved user inputs untracked and unchanged. Run 4 recorded the same HEAD and the same four input hashes before and after its run.

### Gate runs, in order

- Run 1: driver `native/structural_checks_approved_39gb.py`, gate 39.0 GB (39,000,000,000 B), output `native/structural-approved-39gb/`. The gate passed at 22:47:42Z at 41,583,951,936 B. The scaffold attempt stopped at 22:48:14Z when a reading fell to 38,464,774,208 B. Its aborted log `scaffold-aborted-1.log` is empty. The unittest check never started. The run was then cancelled and wrote no summary.
- Run 2: driver `native/structural_checks_approved_39gb_run2.py`, gate 39.0 GB, output `native/structural-approved-39gb-run2/`. No gate passed. Readings from 22:52:06Z to 23:09:12Z ranged from 38.168 to 38.458 GB. I stopped it at 23:09Z while it waited, before any check started, because the 39.0 GB floor is below the approved level. It wrote no summary.
- Run 3: driver `native/structural_checks_approved_392gb_run3.py`, gate 39.2 GB (39,200,000,000 B), output `native/structural-approved-392gb-run3/`. The driver ended at 23:40:05Z with `disk gate failed at scaffold attempt 1`. That was a driver defect, not a capacity result: each gate wait was capped at 1800 s, and the cap ended the whole run. No check started. Readings from 23:09:51Z to 23:40:02Z ranged from 37.736 to 38.242 GB.
- Run 4: driver `native/structural_checks_approved_392gb_run4.py`, gate 39.2 GB, driver deadline 3600 s, output `native/structural-approved-392gb-run4/`. Each gate wait ran to the deadline. The driver ended at 00:41:06Z with `disk gate failed at scaffold attempt 1` and exit code 1. No check started: `runs` is empty, and no attempt was accepted or aborted.

### Capacity evidence

- Runs 1 to 4 wrote 416 sampler readings from 22:20:44Z to 00:40:54Z, one every 20 s. One reading reached 39.2 GB: 42,606,575,680 B at 22:47:54Z, inside run 1's scaffold attempt. That attempt ended at 38,464,774,208 B at 22:48:14Z.
- Run 4 alone: 180 readings from 23:40:53Z to 00:40:54Z. Minimum important-use 37,683,531,840 B, maximum 38.134 GB, minimum raw 26,233,753,600 B. No unreadable reading. None at or above 39.2 GB. The gate recorded 240 readings in run 4.
- From 22:52Z to 00:41Z, important-use capacity stayed between 37.68 and 38.46 GB, and no reading reached 39.2 GB. Raw availability stayed above the 10 GiB floor (minimum 23.168 GB in run 1, 26.234 GB in run 4).

### Commands and results

- `python3 -B Scripts/verify_xcode_scaffold.py`: not run. No check started under the approval, so there is no exit code or output for this checkpoint.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: not run, for the same reason.
- Structural checks: not passed, unchanged from the 2026-11-28 entries.

### Limitations and next steps

- Neither structural check has a result under this approval, so the structural status stays not passed.
- A later run needs important-use capacity at or above 39.2 GB for the whole length of each check, or a new approval at another level. Deleting files or caches was not authorized, so this entry does not rely on that.
- `Docs/AGENTS.md` asks for both checks after verifier-facing doc changes. The scaffold verifier's Phase 7 document contract reads this file for a fixed string, so this append may count as verifier-facing. The checks could not run to confirm it. The edit only appends text. A text search still finds the contract string `Phase 7 release/accessibility/CI checkpoint`.
- Not run, and outside this approval: the unsigned iOS build, the iPhone and iPad Simulator schemes, and the Swift test lanes.

## 2026-11-29, ArchViz Milestone 2 round-9 direct structural checks under the 38.1 GB approval (`m2-r9-wall-act-exact-topology-closure`, not run, partial)

Status: partial. Neither structural check ran. Important-use capacity stayed below the approved 38.1 GB floor in all sixteen readings taken over a bounded one-hour window. The structural gate for this feature stays open, so the feature is not closed. The Core, B02, and B07 evidence in the entries above is unchanged. This entry only appends text. No earlier line changed.

Authorization: the direct one-time approval recorded in the mission `AGENTS.md` on 2026-11-29, at 38.1 GB important-use (38,100,000,000 B), for only `python3 -B Scripts/verify_xcode_scaffold.py` and `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`. Builds, xcodebuild, Swift and UI tests, app installs, and file or cache deletions are excluded. The 40 GB rule applies to all other work. The 10 GiB raw floor is unchanged. No sampler and no new gate tooling were used. Times are UTC.

Repository state: HEAD `9461243`, tracked tree clean. The four approved user inputs stayed untracked and unchanged before and after this entry. SHA-256:

- `Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md` `a651d7add9a1add25dca0ac9645d3ba802142ee82c34a21acad216952b9c243a`
- `Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md` `31428461b0051a3ed8e13ead5db6f6a5b599bcdc8587c7b62a2d425174c7c531`
- `Scripts/test_verify_agent_guides.py` `a0f210dddafd1541ba6ff7e6d1ef89afe876776865f21eac864ff956ba874fe4`
- `Scripts/verify_agent_guides.py` `bde3730c05b3aab7f4de2e2b8d0b3368dce8b29f98f54b572c95e5e7367cbec9`

### Gate readings

Each reading was one direct query, roughly every four minutes, from 03:54:35Z to 04:54:16Z. Important use used the same query as the earlier gate (`NSURLVolumeAvailableCapacityForImportantUsageKey`). Raw free used `df -k /`. Evidence: `room-scanner-archviz-readiness/m2-r9-wall-act-exact-topology-closure/native/structural-direct-38p1gb-2026-11-29/gate-readings.txt`.

| Reading (UTC) | Important use (bytes) | Raw free (bytes) | At 38.1 GB? |
| --- | ---: | ---: | --- |
| 03:54:35Z | 37,552,296,000 | 24,355,610,624 | no |
| 03:58:44Z | 37,552,410,688 | 24,355,725,312 | no |
| 04:02:09Z | 37,547,106,368 | 24,350,420,992 | no |
| 04:05:36Z | 37,545,697,344 | 24,349,011,968 | no |
| 04:09:25Z | 37,555,933,248 | 24,359,247,872 | no |
| 04:13:11Z | 37,549,760,576 | 24,353,075,200 | no |
| 04:17:17Z | 37,461,422,144 | 24,264,736,768 | no |
| 04:21:24Z | 37,407,567,936 | 24,210,882,560 | no |
| 04:25:31Z | 37,561,745,472 | 26,635,829,248 | no |
| 04:29:38Z | 37,567,819,840 | 26,641,903,616 | no |
| 04:33:44Z | 37,563,482,176 | 26,637,565,952 | no |
| 04:37:54Z | 37,559,906,368 | 26,633,990,144 | no |
| 04:42:00Z | 37,559,074,880 | 26,633,158,656 | no |
| 04:46:05Z | 37,556,166,720 | 26,630,250,496 | no |
| 04:50:12Z | 37,554,466,880 | 26,628,550,656 | no |
| 04:54:16Z | 37,552,570,432 | 26,626,654,208 | no |

Important use never reached 38,100,000,000 B. The closest reading, 37,567,819,840 B at 04:29:38Z, was 532,180,160 B short. Raw free stayed above the 10 GiB floor in every reading.

### Commands and results

- `python3 -B Scripts/verify_xcode_scaffold.py`: not run. The gate was not met, so there is no exit code or output.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: not run, for the same reason.
- Not run, outside this approval: builds, xcodebuild, Swift and UI tests, app installs, the Simulator lanes, and the scrutiny and user-testing validators.

### Limitations and next steps

- Neither structural check has a result, so the structural status stays not passed. The full Core suite (1608 tests) and the B02 and B07 campaigns in the 2026-11-28 entries are unchanged.
- The one-hour window was a judgment call. No check started, so no readings exist from inside any command's run.
- A later run needs a fresh important-use reading of at least 38.1 GB taken directly before each command, or a new approval at another level. No file or cache was deleted to create capacity, because that was not authorized.
- The scaffold verifier's Phase 7 document contract reads this file for a fixed string, and this append may count as verifier-facing. The verifier did not run, so it has not confirmed this. A text search still finds `Phase 7 release/accessibility/CI checkpoint`.

## 2026-11-29, ArchViz Milestone 2 round-9 structural checks under the no-floor approval (`m2-r9-wall-act-exact-topology-closure`, passed)

Status: passed. Both approved structural checks ran once each from the repository root on the tree at `d73d343`, and both exited 0. This closes the structural gate that the 2026-11-28 checkpoint and the earlier 2026-11-29 entries left open. The Core, B02, and B07 evidence above is unchanged. This entry only appends text.

Authorization: the controlling direct approval recorded in the mission `AGENTS.md` after the 38.1 GB attempt started neither command. It allows one run of each of `python3 -B Scripts/verify_xcode_scaffold.py` and `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`, with no important-use capacity floor. No capacity reading was taken or used as a gate, and no sampler or gate tooling was used. Builds, xcodebuild, Swift and UI tests, app installs, and file or cache deletions were excluded. This session started none of them and deleted nothing. The 40 GB rule applies to all other work. Times are UTC.

Environment: macOS 25.3.0 (darwin), repository `/Users/philipnora/room-scanner/room-scanner-archviz-mission` on `feat/pharmacy-archviz-studio`.

Repository state: HEAD `d73d343` before and after the runs, and `910b8b0` is an ancestor. The tracked tree was clean before the runs. Afterward, `git status` lists only the four approved untracked inputs, and `git diff --stat` is empty. Their SHA-256 values match the 38.1 GB entry and did not change:

- `Docs/superpowers/plans/2026-11-12-pharmacy-archviz-studio-mission-plan.md` `a651d7add9a1add25dca0ac9645d3ba802142ee82c34a21acad216952b9c243a`
- `Docs/superpowers/specs/2026-11-12-pharmacy-archviz-studio-design.md` `31428461b0051a3ed8e13ead5db6f6a5b599bcdc8587c7b62a2d425174c7c531`
- `Scripts/test_verify_agent_guides.py` `a0f210dddafd1541ba6ff7e6d1ef89afe876776865f21eac864ff956ba874fe4`
- `Scripts/verify_agent_guides.py` `bde3730c05b3aab7f4de2e2b8d0b3368dce8b29f98f54b572c95e5e7367cbec9`

### Commands and results

- `python3 -B Scripts/verify_xcode_scaffold.py`: ran once. Started 2026-11-29T05:29:02Z, ended 05:33:42Z, exit 0. Output: `static structure passed`, followed by an evidence-limitation line that says the run covered static host checks only, with no Xcode build, Swift tests, or Simulator work.
- `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`: ran once. Started 05:33:42Z, ended 05:35:10Z, exit 0. Output: `Ran 196 tests in 87.818s` and `OK`. The log has no `FAIL:`, `ERROR:`, skip, or traceback lines. It also prints messages from failure-path controls, such as `controlled child failed with exit 7`, and the run reports no failures.

Artifacts: `room-scanner-archviz-readiness/m2-r9-wall-act-exact-topology-closure/native/structural-no-floor-direct-2026-11-29/`, with these SHA-256 digests:

- `verify_xcode_scaffold.log` `d158a487710f46f6d70f53f12079a3bcd0d03a371be60ccfe2c1691091e6af60`
- `verify_xcode_scaffold.meta` `5428464fe3a4347cdf8ac7bf6b55ee8906ce7ab41bc3450bcdb36d415e4b9c46`
- `unittest_discover.log` `15e57b93b26adcaa1cbc3737c46cb90b65348547e1d9a0f1bec6d21969e271f8`
- `unittest_discover.meta` `cd84a3ca82937ecc1e4a769afe4cf1b10e1d382e3ade6f82f8a38bc1a77760bd`

Evidence tier: static and Python-verifier evidence only. This is not compiled-app, Simulator, device, or live-provider evidence.

### Limitations and next steps

- Both checks ran on `d73d343`. This reconciliation commit changes only this ledger file, and the approval did not allow a rerun. The scaffold's Phase 7 contract string, `Phase 7 release/accessibility/CI checkpoint`, remains in this file after the append.
- Earlier attempts, recorded here and in the readiness worklog, produced no result for either command.
- Not run, outside this approval: the unsigned iOS build, the iPhone and iPad Simulator schemes, the Swift test lanes, and the scrutiny and user-testing validators. The full Core suite (1608 tests, 0 failures) passed earlier on the final bytes, as recorded in the 2026-11-28 entries.

## 2026-11-29, ArchViz Milestone 2 round-9 Rx authored geometry closure (`m2-r9-rx-authored-geometry-closure`, partial)

Status: partial. Round-9 B11 P2 is implemented and verified by the Core focused, campaign, and full lanes. Round-9 B11 P1 is not closed. A knee one representable step shallower than the counter depth leaves a rear body and remaining top whose placed faces coincide at most existing Straight and L placements, and at the 24-inch catalog depth at all six. Under the approved exact coordinates and no-transform rule, those surfaces cannot be emitted at those placements. The exact full-height and full-depth knee pair is still rejected before mesh generation. A decision is needed, and the options are under Limitations. No feature record was created.

Scope: round-9 M2-B11 P1 and P2 for the Rx counter, against HEAD `b674410`. Code commit `7b0f79beb5a9ccda43a7d2036041dd391b3db7f0` (9 files, 713 insertions, 168 deletions) holds the tested bytes. Production: `RoomPharmacyRxResidue.swift`, `RoomPharmacyRxCounter.swift`, `RoomPharmacyRxCounterAssembly.swift`, and `RoomPharmacyFixtureAssembly.swift`. Tests: `RoomPharmacyRxResidueTests.swift` (rewritten, 18 tests, the same count as HEAD), `RoomPharmacyRxCounterRetrievalGeometryTests.swift` (modified, 8 tests, the same count as HEAD), and new `RoomPharmacyRxAuthoredExtentTests.swift` (7 tests), with helpers `RoomPharmacyRxCounterOracle.swift` and `RoomPharmacyRxCounterLayout.swift`.

Authorization: the mission `AGENTS.md` entry dated 2026-11-29, which followed 443 readings below 39 GB, approves this feature's Core builds, tests, and mutation campaign with no important-use capacity floor. No important-use reading was used as a gate. No sampler ran, and no capacity-wait loop ran. The retained 10 GiB raw-free minimum was checked before each lane. Nothing was deleted. The approval does not cover scaffold or Python checks, unsigned builds, Simulator lanes, scrutiny, user testing, or later milestones. Their 40 GB gate is unchanged. Times are UTC.

Supersession: this change supersedes the round-8 B11 residue API and its 1e-9 m decisions without rewriting them. `RoomPharmacyRxResidue.sideRemainders(...)` is removed. `rightRemainder(...)` returns the calculated right remainder, `leftRunIsEmitted(...)` tests the authored start, and `isPositive(_:)` applies only to the calculated right remainder. The cap, rear body, storage bin, and left run no longer pass through the residue bound. Two round-8 notes are superseded. The note at line 9396 that the one-step neighbours emit no top or cap holds only where their faces coincide at placement. The note at line 9397 that `steppedFailures` decides cap presence with the 1e-9 m tolerance no longer holds, because cap presence is now exact. Older entries are unchanged.

Production behavior:
- Validation (`RoomPharmacyRxCounter.swift`): a straight counter is accepted when `leftRunIsEmitted` or `isPositive(rightRemainder)` holds. A positive authored start below the old 1e-12 m bound now counts as a left run, as round-9 requires. The exact pair guard, storage admission (1e-9 m), and overhang (1e-9 m) are unchanged.
- Assembly (`RoomPharmacyRxCounterAssembly.swift`): the right run needs `isPositive(rightRemainder)`, and the left run needs `leftRunIsEmitted`. The cap is emitted when `height > knee`, with bottom `height - min(1.5 in, height - knee)`. The rear body and top are emitted when `kneeDepth < depth`. The storage bin is emitted at its authored coordinates through the same guard as every box. A private `addBox` emits a box only when its extents are positive on all three axes.
- Placement (`RoomPharmacyFixtureAssembly.swift`): for `.rxCounter` only, a placed part with any degenerate triangle is omitted. Other fixtures keep the generator's behavior.
- `leftRunIsEmitted` is `start > 0 && start - half > -half`. The second clause is a computed left-edge test in double arithmetic. It matters only for starts below about half a unit in the last place of the run half-length, about 1.1e-16 m for the 96-inch run. Such a start has no extent in stored coordinates, so validation and assembly both treat it as no run. Reviewers should confirm that this satisfies "left run uses `section.startMeters > 0`".

Placement analysis (`native/analysis/placement-rounding.txt`, an IEEE double emulation of the placement sum `center + local`; placements are (x, z) in inches):
- 24-inch catalog depth, one representable step shallow (`nextDown`): rear remainder 1.11e-16 m. Placed faces coincide at all four Straight placements, (72,30), (72,60), (72,72), and (48,60), and at both L placements, (60,30) and (60,60).
- 0.625 m witness depth, equal-height `nextDown`: placed faces are distinct only at (72,72) and at the witness centre (1.2192 m, 0.5 m). They coincide at (72,30), (72,60), (48,60), (60,30), and (60,60).
- Control at 0.1 nm (catalog depth minus 1e-10 m): faces are distinct at all four Straight placements.
- The full-depth cap one step below the section height keeps distinct faces at every placement, as its test asserts.

Round-9 P1 status: a rear body or top whose faces coincide at a placement has no volume there. Round-9 forbids collapsed placed bodies and forbids rejecting feasible variants, so the tests cannot satisfy P1 as written. The tests assert omission where faces coincide and presence where they stay distinct. They show that no collapsed body is emitted, but they do not show P1 emission. The placement filter is silent. An Rx part with a degenerate triangle from any other cause is also dropped, with no diagnostic.

Test changes:
- `RoomPharmacyRxAuthoredExtentTests.swift` (new, 7 tests): a sub-nanometre authored start on Straight and L counters keeps distinct placed faces at every placement; a 50-inch run with a 2-inch start emits only the authored left top; a sub-nanometre authored storage emits its bin with an open retrieval channel on both shapes; a full-depth knee one step below the section height keeps its cap at every placement; an equal-height knee one step shallow of the 0.625 m depth keeps its top and body where their faces stay distinct and asserts omission where they coincide; the exact full-height and full-depth pair at 0.625 m is rejected before any part is built.
- `RoomPharmacyRxResidueTests.swift` (rewritten, 18 tests): the 0.75 nm split witness, exact-zero and exact-fit remainders, a total below the band, an authored left start below the band, one-step knee neighbours, roundoff storage, the exact pair, 1e-10 tops and caps, the L return leg, and overhang.
- `RoomPharmacyRxCounterRetrievalGeometryTests.swift` (8 tests): `steppedFailures` decides cap presence with exact `height > knee` (line 174), and `inOpenKneeVoid` decides the open void with exact `height <= knee` (line 230). The attachment check uses exact positive shared extents (lines 191-193), but its edge alignment (lines 189-190) uses `Support.tolerance`, 1e-9 m. So do its position and bound checks (`tol`, defined at line 142) and its cap coverage checks (lines 199-213). Cap coverage goes through `Support.capCovers`, which matches a face height within the same tolerance. The footprint helper (lines 253-254 and 432-433) uses it too. Callers are the declared-variant, 34-inch, mutant, and knee-at-section-height tests (lines 288, 339, 345-388). None of the one-step witnesses calls `steppedFailures`.
- `RoomPharmacyRxCounterOracle.swift` and `RoomPharmacyRxCounterLayout.swift` (new helpers): exact box, overlap, closed-solid, open-channel, and knee-void oracles, and a catalog-style counter with canonical meter lengths, so a test can name a representable neighbour.

Counts: the full Core run executed 1615 tests, the 1608 recorded at HEAD plus the 7 new AuthoredExtent tests. The ResidueTests and RetrievalGeometry counts equal HEAD (18 and 8 `func test` declarations).

Native evidence (macOS host, SwiftPM, arm64; Swift 6.2.4, swiftlang-6.2.4.1.4; target arm64-apple-macosx26.0). Each Swift lane used `--disable-index-store` and the scratch path `native/core-scratch` in the readiness directory. Invocations: `python3 native/rx_campaign.py focused`, then `campaign`, then `full`, in that order, each run once. The script's docstring asks for `python3 -B`. The script imports only the standard library.

Focused (`summary-focused.json`, verdict pass, 19:27:07Z to 19:28:42Z, HEAD `b674410`): `swift build --build-tests` exit 0. `swift test --filter` over six suites exit 0. The log reports `Executed 71 tests, with 0 failures (0 unexpected)`, and no crash.

Campaign (`summary-campaign.json`, verdict pass, 19:29:07Z to 19:42:38Z): anchors were unique, one per mutant. Each lane ran once.

| Lane | Build exit | Test exit | Tests | Failure events | Failing methods against intended reds |
| --- | --- | --- | --- | --- | --- |
| fixed | 0 | 0 | 71 | 0 | 0 |
| redhead (HEAD production, new tests) | 0 | 1 | 71 | 97 (1 unexpected) | 10, equal to the 10 intended |
| residue-left-gate | 0 | 1 | 71 | 26 | 3, equal to the 3 intended |
| residue-box-gate | 0 | 1 | 71 | 106 | 10, the 3 intended plus 7 more |
| authored-knee-cap | 0 | 1 | 71 | 32 | 2, equal to the 2 intended |
| authored-knee-body | 0 | 1 | 71 | 24 | 3, equal to the 3 intended |
| placement-filter-removed | 0 | 1 | 71 | 6 (6 unexpected) | 4, the 2 intended plus 2 more |
| exact-pair-guard-removed | 0 | 1 | 71 | 5 | 4, the 2 intended plus 2 more |
| restored | 0 | 0 | 71 | 0 | 0 |

Additional failures and unexpected events:
- Redhead, 1 unexpected: `RoomPharmacyRxCounter.swift:266` threw `transactionLevelInvalid` at `variant.accessibleSection.widthMeters` in `testAuthoredLeftStartBelowTheResidueBandEmitsItsRunWhileTheCalculatedRightRemainderEmitsNone`. HEAD rejects the counter because neither side passes its 1e-12 m bound.
- Residue-box-gate, 7 extra: the one-step neighbour tests and the L-shaped and residue authored-left-start tests.
- Placement-filter-removed, 6 unexpected: three `degenerate triangle` errors thrown at `RoomPharmacyRxAuthoredExtentTests.swift:336` for (72,30), (72,60), and (48,60), and three thrown at `RoomNeutralSceneGenerator.swift:307` in residue tests. The two extra failing methods are the residue tests for the equal-height and lower-knee one-step neighbours.
- Exact-pair-guard-removed, 2 extra: `RoomPharmacyRxCounterRetrievalGeometryTests.testInfeasibleBoundariesAreRejectedAsTypedValidationBeforeAnyPartIsBuilt` and `RoomPharmacyRxCounterTests.testKneeAsHighAsTheSectionMustLeaveDepthBehindTheTop`, which assert the same guard.

Restoration: each rewriting lane, the HEAD lane and each mutant, restored the fixed bytes in a `finally` block. After each lane, the script compared the 336-file source and test digest snapshot, the tracked diff, and `git status` with their pre-campaign values, and every check was true. `digests-before.json` and `digests-final.json` are byte-identical. The `native/campaign-rx/fixed/` copies of the four production files match the repository bytes. All eight inventory diffs are empty, and each inventory has the same 71 names as the fixed inventory.

Full Core suite (`summary-full.json`, verdict pass, 22:12:03Z to 22:37:27Z): `swift test --scratch-path ... --disable-index-store` exit 0. The log reports `Executed 1615 tests, with 0 failures (0 unexpected) in 1521.073 (1521.216) seconds` and `Test Suite 'All tests' passed`. `full-core-test.log` has 0 `error:` lines and 0 `warning:` lines. An earlier full run was cancelled at about 1274 s. Its log, `full-core-test-interrupted-attempt.log`, shows 1095 passed lines and no failed line. It is kept as evidence of that interruption, not of the final run.

Capacity: raw free space was the only capacity measure. Across the 21 recorded lanes, raw free at lane start ranged from 26,943,164,416 bytes (25.09 GiB, at the full suite start) to 27,140,726,784 bytes (25.28 GiB). The floor was 10,737,418,240 bytes (10 GiB). No lane was blocked. Important-use capacity was not measured and was not a gate.

Artifacts (`room-scanner-archviz-readiness/m2-r9-rx-authored-geometry-closure/`, SHA-256):
- `native/campaign-rx/summary-focused.json` `adb85c726ab6e82b34360a8648cae4dc51bb1a20157478adc1718514dae483aa`
- `native/campaign-rx/summary-campaign.json` `1352796e97c988f87c4a684c3e3c5b970bcfe626d7e1f33a6a009009f2f5f19b`
- `native/campaign-rx/summary-full.json` `c26e69272338429c045236cfca8c1c91d271b06db86603e36fb88cfcf83c1e3a`
- `native/campaign-rx/focused-fixed-test.log` `0339d6d7bc956c3081cf6de189244753f6ac1194b0d7f6d6aa0d7e9449fb27a7`
- `native/campaign-rx/full-core-test.log` `3d8ec34fe9a2ba0ded015488b6c07f08083ebc92405d0385ebc5e132acef9460`
- `native/campaign-rx/digests-before.json` and `digests-final.json` `0fec218f85dc4682d55e37383ab96b2512a66eda86cb074ecb21894809954870`
- `native/analysis/placement-rounding.txt` `d95faa41490d4960b953990388f60a08de1084df8064187ec47a7ea9881ecce4`
- `native/analysis/placement-rounding.js` `6569f07e45fb54f899c1412837ffb9a81b75c0388e08ea283a339f447634e83d`

Tested bytes, identical to the blobs at `7b0f79b` (SHA-256):
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyFixtureAssembly.swift` `0d8ef99f0bbe38a702f25f59c8ce2bf6d175ddbe5e22bbb686401842104011e9`
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxCounter.swift` `1de548319ce16bbccc9dea3a529ab08275dfc8a96f953aa83b6644f7c6f3c67a`
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxCounterAssembly.swift` `21b632ebf62b70769418ae3864c6f357ad2c4adf7c55506832a3602b328cc236`
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxResidue.swift` `3b2dc92d66ad45e64d20f60987367e33e156257d1f7050512cd7532816862b4e`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRxCounterRetrievalGeometryTests.swift` `f9deec359bfb52db3bc1b8fc84169736d48c58b2a3b2b434019c0f19a6d52a84`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRxResidueTests.swift` `9b9a8f43a057e347ccd92c17281ab6535c3c6fe9389813269d9e1dd0ddf6f4f3`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRxAuthoredExtentTests.swift` `c471a74966e897547ca8f22188a3df845b55b5798aa6b9fb2c8aefa744a9d605`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRxCounterLayout.swift` `6b7a6692ca0f40468a0c4b71f6887234b01df005b7d7edc593e6285530556688`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRxCounterOracle.swift` `ee5b28b8182e9cfde8999a3c4588266b7fc8857f29f1cdaaf5ab0ed7fd8b8e6e`

Verification log before this entry: 9,664 lines, SHA-256 `3bcb541667cf4b3d528ba5ce389bff6b0d82ade84a5c9fd0c8275e12b3df3949`.

Evidence tier: macOS host SwiftPM build and XCTest for Core. This is not Simulator, device, unsigned Xcode build, or live-provider evidence.

Not run under this approval: `python3 -B Scripts/verify_xcode_scaffold.py`, `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`, the unsigned iOS build, the iPhone and iPad Simulator lanes, and the scrutiny and user-testing validators. The round-9 structural pass recorded above, on `d73d343`, predates the three new test files and this entry. `RoomScanCore/AGENTS.md` asks for the scaffold check after source membership changes, and `Docs/AGENTS.md` asks for both structural commands after verifier-facing doc changes. Both are owed under the standing 40 GB gate before milestone closure. The unsigned build and full device lanes stay with the pending milestone validators.

Limitations and decision needed:
1. P1 is open. Options for the orchestrator or user:
   a. Approve an explicit exception. A rear remainder one representable step shallower than the counter depth is not emitted at a placement where its faces coincide, and the round-9 wording states that exception.
   b. Approve typed validation rejection of configurations whose rear remainder collapses at a supported placement. This needs approval, because round-9 forbids rejecting feasible variants, and the feature preconditions keep the exact full-height and full-depth pair as the sole typed infeasible configuration.
   c. Change the representation so placed positions are not stored as rounded sums of centre and local coordinates, for example local coordinates with a placement transform. This lifts the exact-coordinate and no-transform constraints and is a contract change. Wider arithmetic alone would not help, because the stored doubles still round.
2. The placement filter is silent (see above). It has two effects. At the P1 placements it omits the collapsed rear remainder, which P1 forbids as a silent omission. For the 1e-16 storage control, it omits the collapsed bin, and that control asserts the omission. Without the filter, those placements throw `degenerate triangle` (campaign lane placement-filter-removed, 6 unexpected failures).
3. The computed clause in `leftRunIsEmitted` needs reviewer confirmation (see above).
4. The campaign verdict checks that each mutant fails its intended reds. That is a subset test, so extra failures pass. They are recorded above and not gated. The campaign ran once.
5. `steppedFailures` decides cap presence and the open knee void exactly. It keeps the 1e-9 m `Support.tolerance` for position and bound checks, for the edge alignment of its attachment check, and for its cap coverage checks through `Support.capCovers`. Those checks accept a face within 1e-9 m of the expected height. No one-step witness calls `steppedFailures`. The witnesses use exact vertex oracles in the AuthoredExtent and Residue tests, so no approved witness is weakened, and no correction was made. Reviewers should confirm that reading.
6. Storage admission (1e-9 m) and overhang (1e-9 m) are unchanged, as the directives require for storage admission.
7. Earlier evidence is kept and superseded, not deleted: `native/campaign-rx/*-stopped*`, `native/campaign-rx/capacity-samples-focused-stopped.log`, `native/rx_campaign-gated-superseded.py`, and `native/campaign-rx/full-core-test-interrupted-attempt.log`.

## 2026-11-30, ArchViz Milestone 2 round-9 Rx authored geometry closure, P1 rear realization (`m2-r9-rx-authored-geometry-closure`)

Status: round-9 B11 P1 and P2 are implemented and verified by the Core focused, campaign, and full lanes. This entry adds to the 2026-11-29 partial entry above and changes none of its lines. The feasible one-step knee neighbours now emit real closed rear bodies and tops at every existing Straight and L placement. The exact full-height and full-depth knee pair is still rejected before mesh generation. No feature record was created.

Scope: against HEAD `0fb68f5` (P2 code `7b0f79b`). Production: `RoomPharmacyRxRearRealization.swift` (new), `RoomPharmacyRxCounterAssembly.swift`, `RoomPharmacyFixtureAssembly.swift`, `RoomPharmacyRxCounter.swift`, and `RoomPharmacyRxResidue.swift`. Tests: `RoomPharmacyRxAuthoredExtentTests.swift` (10 tests, was 7), `RoomPharmacyRxResidueTests.swift` (18 tests, two renamed and rewritten), and the new helper `RoomPharmacyRxRearOracle.swift`.

Authorization: the 2026-11-29 approval in the mission `AGENTS.md` (no important-use floor for this feature's Core builds, tests, and mutation campaign; no readings as gates; no sampler; no wait loop; 10 GiB raw minimum; no deletion), and the 2026-11-30 user approval of bounded rearward widening for only the affected one-ulp accessible rear body and top. Raw free space at lane start ranged from 26,052,399,104 to 26,585,464,832 bytes across the 33 lanes. Nothing was deleted. Times are UTC.

Production behavior:
- Left run: validation and assembly both use exactly `section.startMeters > 0`. `RoomPharmacyRxResidue.leftRunIsEmitted`, with its computed `start - half > -half` clause, is removed. Only the calculated right remainder uses `RoomPharmacyRxResidue.isPositive`. Storage admission, overhang, the 1e-12 m residue bound, clearance, and catalog defaults are unchanged.
- Knee comparisons: the cap uses `height > knee`. The rear body and top use `kneeDepth < depth` in the new `RoomPharmacyRxCounterAssembly.rearInterval`, which returns the local interval `(-depth/2 + kneeDepth, depth/2)`. Assembly and placement read the same two values.
- Rear realization (`RoomPharmacyRxRearRealization.realize`, called from `RoomPharmacyFixtureAssembly.parts` for `.rxCounter` before the existing collapsed-part filter): at an unturned placement (`cos == 1` and `sin == 0`), it computes the knee-side face as the least Double at or behind the exact sum of the local knee back and the center z, using an exact two-sum error term. When that face is not strictly in front of the realized rear bound (`back + center.z`, the face every neighbouring part uses), the accessible-section parts whose local depth is exactly the rear interval take that knee-side face, and their rear face becomes `max(rearBound, kneeFace.nextUp)`. That is the fewest representable rearward steps that keep the faces distinct. Every other placement, part, and fixture keeps the nearest coordinates. This covers every placement where nearest placement collapses the interval, and the surviving 0.625 m witness at (72, 72), where the nearest knee-side face 2.1412999999999998 lies inside the exact knee void.
- The placement filter remains for other collapsed Rx parts. The accepted collapsed `1e-16 m` storage control still omits its bin.

Exact analysis (`native/analysis/p1-rear-realization.txt`, rational arithmetic in Python): for the 24-inch depth `nextDown` neighbour at z = 30, 60, and 72 inches and z = 0.5 m, the nearest knee face lies behind the exact knee back and equals the rear bound, so the rear face moves one step (for example 1.0668 to 1.0668000000000002). For the 0.625 m neighbour, z = 30 and 60 inches collapse and move one step. At z = 72 inches the knee face moves from 2.1412999999999998 to 2.1413 and the rear face to 2.1413000000000006, one step past the bound. At z = 0.5 m the faces are exact and nothing moves. The ordinary 11-inch and 1e-10 m controls are not affected and keep nearest coordinates.

Tests:
- `RoomPharmacyRxRearOracle` compares depth faces as exact integer counts of 2^-60 m, independent of the production two-sum. For each rear part it requires: one match moved by the center in x and unchanged in y; a knee-side face at or behind the exact knee back, and the tightest such Double; distinct faces; a rear face at or behind the realized rear bound; and no smaller rear face that meets both. Its driver also requires no omitted part, an open knee void, open storage retrieval channels, the declared top height and width, the same mesh names and count from the public scene generator, and closed outward solids with positive volume.
- Rewritten to require real surfaces at every placement: `testEqualHeightKneeOneStepShallowOfAMeterDepthKeepsItsTopAndBodyAtEveryPlacement` (Straight, meter center, and L; it also pins the meter center as unmoved and (72, 72) as moved one step), `testEqualHeightKneeOneRepresentableStepShallowOfFullDepthKeepsItsTopAndBodyAtEveryPlacement`, and `testLowerKneeOneRepresentableStepShallowOfFullDepthKeepsTheCapAndItsBodyAtEveryPlacement` (both require one rear step at every placement).
- New: `testLowerKneeOneStepShallowOfAMeterDepthKeepsTheCapAndItsBodyAtEveryPlacement`; `testOrdinaryCountersKeepEveryNearestPlacedCoordinate` (catalog, 1e-10 m top, 0.625 m depth with the catalog knee, and L catalog; every placed box equals one nearest addition of its local box); `testPositiveAuthoredStartBelowTheHalfRunRoundingIsValidatedAsALeftRun` (a 2^-60 m start with a full-run section is accepted).
- Unchanged and still green: the full-depth `nextDown(34 in)` cap, the 0.75 nm split, exact-zero and exact-fit sides, the 2^-41 m start and storage tests, the 50-inch run with a 2-inch start, the 1e-16 m storage control, and both exact-pair rejections.

Native evidence (macOS host SwiftPM, arm64, Swift 6.2.4). Each lane ran `python3 -B native/rx_campaign.py <mode>` from the repository root, serially, in the order focused, campaign, full. The script is the P1 revision. The P2 revision is preserved unchanged as `native/rx_campaign-p2.py`, and its outputs stay in `native/campaign-rx/`. P1 outputs are in `native/campaign-rx-p1/`. For the HEAD lane the script writes HEAD bytes for the four tracked production files and an empty file for the new one.

Focused (`summary-focused.json`, pass): build exit 0. The filtered test over six suites exited 0 with `Executed 74 tests, with 0 failures`.

Campaign (`summary-campaign.json`, pass, 20:21:49Z to 20:47:02Z, HEAD `0fb68f5`): every anchor was unique, and every lane built with exit 0 and ran the same 74 names as the fixed lane, with an empty inventory diff.

| Lane | Test exit | Failing methods | Intended reds failed | Extra failing methods |
| --- | --- | --- | --- | --- |
| fixed | 0 | 0 | none | none |
| redhead (P2 production, new tests) | 1 | 5 | 5 of 5: the four rear tests and the 2^-60 m start | none |
| residue-left-gate (assembly `isPositive(start)`) | 1 | 3 | 3 of 3 | none |
| residue-left-validation-gate (validation `isPositive(start)`) | 1 | 2 | 2 of 2 | none |
| computed-left-edge-cutoff (old clause restored) | 1 | 1 | 1 of 1 | none |
| residue-right-gate (`rightRemainder > 0`) | 1 | 2 | 1 of 1, the 192-inch exact fit | the 0.5e-12 m left-start test |
| residue-box-gate | 1 | 11 | 3 of 3 | 8: the four rear tests, both one-step caps, the L sub-nanometre start, the 0.5e-12 m start |
| authored-knee-cap (`isPositive(height - knee)`) | 1 | 2 | 2 of 2 | none |
| authored-knee-body (`isPositive(depth - kneeDepth)`) | 1 | 4 | 4 of 4 | none |
| rear-realization-removed | 1 | 4 | 4 of 4 | none |
| rear-knee-face-nearest | 1 | 2 | 2 of 2, the 0.625 m tests at (72, 72) | none |
| rear-extra-step | 1 | 4 | 4 of 4 | none |
| rear-realization-unconditional | 1 | 3 | 1 of 1, the ordinary control | the 1e-10 m top and 1e-10 m cap tests |
| placement-filter-removed | 1 | 1 | 1 of 1, the 1e-16 m storage control | none |
| exact-pair-guard-removed | 1 | 4 | 2 of 2 | the two older exact-pair tests |
| restored | 0 | 0 | none | none |

Restoration: every rewriting lane restored the fixed bytes in a `finally` block. After each, the 337-file digest snapshot, the tracked diff, and `git status` matched their pre-campaign values. `digests-before.json` and `digests-final.json` are byte-identical.

Full Core suite (`summary-full.json`, pass, 20:47:15Z to 21:12:57Z): `swift test --scratch-path native/core-scratch --disable-index-store` exit 0, `Executed 1618 tests, with 0 failures (0 unexpected) in 1540.132 (1540.276) seconds`. That is the 1615 recorded above plus the three new tests. `full-core-test.log` has 0 `error:` and 0 `warning:` lines.

Artifacts (`room-scanner-archviz-readiness/m2-r9-rx-authored-geometry-closure/native/`, SHA-256):
- `campaign-rx-p1/summary-focused.json` `06173362f0194320e8dac4481c5d51bb2b5fcc0758cc87ef92189f7a9062fd2f`
- `campaign-rx-p1/summary-campaign.json` `9e73632a885fc374a828de56b1c7e9c85bd552457f458790f472e65444250e6e`
- `campaign-rx-p1/summary-full.json` `d202ff37d9c12af06951397ea467838cc8c544063346cb38991573ea6767bc38`
- `campaign-rx-p1/focused-fixed-test.log` `b71e89fb2de0c6c2d99c298d6484b1100ffe3144e7e5fa698baa6324dce8216c`
- `campaign-rx-p1/full-core-test.log` `87422234f59a6918b5c30fff6463f0a9a91f494b4399cc631f61a76945f1eafe`
- `campaign-rx-p1/digests-before.json` and `digests-final.json` `5c75e4b3df434bf9d9c7775ed721728fe53a5c0496d531070c60aabae459a446`
- `analysis/p1-rear-realization.txt` `bc0f93aa23081f72002ecf3ff91046eef8ba52822ae81ca866629fafe9e2d4cd`
- `rx_campaign.py` `d1974f707f82a6ad5cc65243edeaadfcdee26435a7ce8649af5806c998270399`; `rx_campaign-p2.py` `2db7de06c17d3d93535db9b7a41fcacd91cf169a9aa6c0a850d0d029dac3458b`

Tested bytes (SHA-256):
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyFixtureAssembly.swift` `28379f7bbe8796baaf1916968f93763069a2275249f47441daac9b2d9e5ea745`
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxCounter.swift` `3acf403727e0363f958f99df5c799a787d5d228ce6e7b47b41eba4c57e916121`
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxCounterAssembly.swift` `c3a03a5453a8dea73ca357e190125539aabf5431a657c0824c1f076458111334`
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxResidue.swift` `8308cb8fdccc2730a1396cb2d8f19899740385ba06c1b563766d274db4672bf7`
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxRearRealization.swift` `371d09d79911aa2622a1244bd8ba02d65378443ea2f183ee274a95902e492a27`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRxAuthoredExtentTests.swift` `33b62f253360884565904ff0988c16d0b5a3d425ce78217ce7fced4df82f823b`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRxResidueTests.swift` `42d30cca6ccef742c9ca4e6fb3b9cfc926421ae4f8c46dbd9472586ae92cf825`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRxRearOracle.swift` `22b480f3ec89aa90fd0364e03ac44721ef25c8902894ba2fa2a0fa4a9353d7a2`

Verification log before this entry: 9,765 lines, SHA-256 `e27c3b18d8613268b9b1a91c352c56dabe6cd60f6614d947de1a290c1462e2b1`.

Evidence tier: macOS host SwiftPM build and XCTest for Core. This is not Simulator, device, unsigned Xcode build, or live-provider evidence.

Not run: `python3 -B Scripts/verify_xcode_scaffold.py` and `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`. The mission `AGENTS.md` says not to rerun them in B11. One important-use reading at 21:13:12Z was 40,754,122,816 bytes. It was taken only to record capacity and gated nothing. The unsigned iOS build and the iPhone and iPad Simulator lanes stay with the pending milestone validators.

Limitations for review:
1. The rear exception applies only at unturned placements. A turned placement already rounds through `cos` and `sin`, so it keeps the generator's coordinates. A one-step rear interval at a turned placement can still collapse there, and the existing filter would omit it. No existing Straight or L test placement is turned.
2. Unaffected placements keep nearest rounding, as the ordinary-controls rule requires. There, a knee-side face can lie up to half an ulp inside the exact knee back, as at z = 30 inches for the catalog 11-inch knee. The mutant that applies the realization everywhere moves those faces and turns the ordinary controls red.
3. With `start > 0` and no computed clause, a 2^-60 m start beside a full-run section is accepted, but it has no extent beside the half run in stored coordinates. That counter therefore emits no transaction top, because the generic box guard emits nothing for a box with no extent.
4. The campaign verdict checks that each mutant fails its intended reds, a subset test. Extra failures are listed above and were not gated.

## 2026-12-01, ArchViz Milestone 2 round-12 wall and ACT exact topology closure (`m2-r9-wall-act-exact-topology-closure`)

Status: round-12 B02 and B07 are implemented and verified by the Core campaign and full lanes. B02 is evidence only: four new public exact-output tests pass on the unchanged lattice. B07 fixes the frozen four-vertex ACT outline's shallow-edge coverage loss in both upper tiles. Earlier B02 and B07 entries above stay as historical evidence, and this entry changes none of their lines. No feature record was created.

Scope: against HEAD `0b2ac34`. Production: `RoomArchitecturalACTCrossingTable.swift` and `RoomArchitecturalACTPlanClip.swift`. `RoomArchitecturalWallLattice.swift` is unchanged. Tests: `RoomArchitecturalACTCrossingTests.swift` (10 tests, was 4) and `RoomArchitecturalWallCornerTopologyTests.swift` (11 tests, was 7).

Authorization: the 2026-12-01 user approval for this reopened feature's new Core build, tests, and mutation campaign, with no important-use floor, no readings as gates, no sampler, and no wait loop. The 10 GiB raw-free minimum was checked before each lane. Raw free space at lane start ranged from 25,059,954,688 to 27,052,138,496 bytes. Nothing was deleted. Times are UTC.

Production behavior (B07):
- The crossing table keeps each contour edge, used once, in triangle winding order. Each crossing records the side of the footprint it faces. When every crossing in a group agrees, the contour crossing is realized at the nearest Double toward the footprint instead of the nearest Double, so the realized crossing never lies outside the authored edge.
- `covering()` in the plan clip replaces each clipped edge that lies along a contour edge with a chain of realized points. Next to each crossing, for 16 columns, the chain passes through the representable point of each column on the footprint's side nearest the edge. It then steps to the nearest representable point outside the edge. Spans of 34 columns or fewer use the exact convex chain of their points. Chain points stay strictly inside the other edges of the clipped polygon, so no piece reaches into another, and neighbouring cells share bit-identical boundary points.
- With this change, the frozen outline covers `(p.nextUp, 2.75, zHat)` in the upper-right tile and `(p - 2u, 2.75, zHat + u)` in the upper-left tile. `(p, 2.75, zHat + u)` and `(p + u, 2.75, zHat + u)` stay outside coverage, as the authored outline requires.

Tests:
- B07 (6 new): `testFrozenOutlineCoversBothUpperTileProbesWhileBothOutsideControlsStayUncovered`; `testFrozenOutlineTwoSidedRepresentableWindowMatchesAuthoredCoverageOnBothAxes` (every representable point in a two-sided window on both clip axes must match authored coverage exactly); `testOutwardRoundingVariantTwoSidedRepresentableWindowMatchesAuthoredCoverageOnBothAxes` (a variant outline whose crossing ties round outward under nearest; the exact oracle uses a two-sum helper); `testFrozenOutlineRetainsExactColumnsAtTheSharedLineAndTheRoundNineProbe`; `testSeededShallowCrossingsCoverEveryAuthoredPointBesideEachCrossing`; `testGridNodeAndGridLineCollisionsCoverEveryAuthoredPointBesideEachCrossing`. The round-9 lower-right exact-positive cell, the `(0.9375, 2.75, p.nextUp)` probe, the round-8 d = 1e-12, 2e-9, 5e-9, and 1e-6 slivers, exact zero-area contact, visible-sliver, exposed-flange, member-fit, and ACT inventory controls are unchanged and green.
- B02 (4 new): `testSharedLevelCornerExactOutputMatchesAuthoredBoundsAtOriginAndFarTranslation`, and the same test for the positive-gap (2^-56 m), exact-coincident, and wide-gap fixtures. Each runs at the origin and at a 32768 m translation. The oracle does not reuse production transforms. It reads coordinates as exact Int64 counts of 2^-58 m, computes orientation with exact integers, and checks emitted-face incidence along vertical probe lines at 15 plan positions with alternation and closure checks. It reads occupancy at every Double and at every odd unit inside each band within three steps of each authored level, and at each Double neighbour of every critical one-ulp band. It requires no aperture intrusion and allows enlargement only within one step of directed rounding. It also pins the exact corner level set and the reveal-face rectangle, orientation, and coverage. Readings: shared-level 2,778 (90 band neighbours, 100 enlargement readings), positive-gap 2,776 (75, 100), exact-coincident 3,466 (90, 32), wide-gap 3,742 (120, 84). Every fixture had 0 intrusions.

Native evidence (macOS host SwiftPM, arm64). The campaign ran `python3 -B native/round12/round12_campaign.py` from the repository root, serially, from 19:57:44Z to 20:11:49Z on HEAD `0b2ac34`. Every lane built with exit 0, ran the same named inventory as its fixed lane, and had an empty script-checked inventory diff. Failing counts are test methods.

| Family and lane | Failing methods | New names failed | Historical names failed |
| --- | --- | --- | --- |
| B07 fixed (95 names, 7 suites) | 0 | 0 | 0 |
| B07 red (HEAD table and clip) | 6 | 6 of 6 | 0 |
| B07 nudge-only (one nextUp nudge, no chain) | 6 | 6 of 6 | 0 |
| B07 nearest-contour (nearest rounding for contour crossings) | 1 | the outward-rounding variant | 0 |
| B07 table-no-clamp | 5 | the seeded and collision coverage tests | 3: exact collisions, round-9 lower-right cell, seeded exact-positive cells |
| B07 origin-dropped | 56 | 6 of 6 | 50 |
| B07 restored | 0 | 0 | 0 |
| B02 fixed (47 names, 4 suites) | 0 | 0 | 0 |
| B02 red (lattice at `2656e83^`) | 8 | shared-level, positive-gap, exact-coincident | 5 |
| B02 no-band-split | 8 | shared-level, positive-gap, exact-coincident | 5 |
| B02 no-lift | 2 | exact-coincident | 1 |
| B02 nearest-bottom | 8 | shared-level, positive-gap, wide-gap | 5 |
| B02 nearest-top | 7 | shared-level, positive-gap, wide-gap | 4 |
| B02 restored | 0 | 0 | 0 |

Restoration: every rewriting lane restored the fixed bytes. The final production bytes equal the fixed bytes (`finalBytesIdentical: true`), and the 338-file digest snapshot matched before and after.

Full Core suite (20:12:08Z to 20:37:59Z): `swift test --scratch-path native/core-scratch --disable-index-store` exit 0, `Executed 1628 tests, with 0 failures (0 unexpected) in 1547.921 (1548.065) seconds`. That is the 1618 recorded above plus the 10 new tests. `full-core-test.log` has 0 `error:` and 0 `warning:` lines.

Artifacts (`room-scanner-archviz-readiness/m2-r9-wall-act-exact-topology-closure/native/round12/`, SHA-256):
- `campaign/summary.json` `a7a76dac8ff3d0492e1974e8126323aa8e5e0387670d161427f93184f4f098e2`
- `campaign/digests-before.json` `d634e2baea395c38ec979669f5ad3d010c6bace19e94455c72beb05053109a35`
- `campaign/b07-fixed-test.log` `b73c082539e20559c9a9872fe1cccc64d93458694c72d7900dd90a069555c14c`
- `campaign/b02-fixed-test.log` `df9f6ec10a13ee5d11ca5c1beb67ffe6287255b0c7479f30ce8978b00786cfa5`
- `full-core-test.log` `93e1efaec79ff3c50c209db9c4469859e12d2f7083c62da66803288e4c8ae0d9`
- `round12_campaign.py` `38b8517618ca123dcc6f5e4a4cf800a79e71364f312fa448c3e6b857e2077c84`

Tested bytes (SHA-256):
- `RoomScanCore/Sources/RoomScanCore/RoomArchitecturalACTCrossingTable.swift` `c09e5d0d5e2b5f6d1cd82c3e56bfd30d8dba268bfe8e171d53774d155d310fcd`
- `RoomScanCore/Sources/RoomScanCore/RoomArchitecturalACTPlanClip.swift` `6670232c88c706b9b5e0240250413e0ef9fc55ab378ec10834967b5b57b58ba9`
- `RoomScanCore/Sources/RoomScanCore/RoomArchitecturalWallLattice.swift` (unchanged) `826a24cc642599ce8c595a93a409e940a351ab9676c34ade5d7570138b11b995`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomArchitecturalACTCrossingTests.swift` `be756936b2f9191603b8bd1a25b93caa46752db2dc9e42e3350af7adfd855031`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomArchitecturalWallCornerTopologyTests.swift` `2d596aeb6066f6e68450c6705adc97e02616238d1009985f9a105da9f395db80`

Verification log before this entry: 9,848 lines, SHA-256 `de60d19173b857f1ff5099c2004d6946936da886de84e294ebe0027967ed7262`.

Evidence tier: macOS host SwiftPM build and XCTest for Core. This is not Simulator, device, unsigned Xcode build, or live-provider evidence.

Not run: xcodebuild, Swift app and UI tests, app installs, `python3 -B Scripts/verify_xcode_scaffold.py`, and `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`. None were authorized for this feature. No capacity reading gated anything.

Limitations for review:
1. B02 has no production change. Its red lane uses the pre-fix lattice at `2656e83^`, because the current lattice already passes the new oracles. The mutants show the oracles reject removing the band split, removing the coincident lift, and nearest rounding at either band edge.
2. Exact representable-point coverage, where a point is covered exactly when it is inside the footprint, holds within the 16-column window on each side of a contour crossing. Past that window the chain steps to the nearest representable point outside the edge. Every footprint point there stays covered, but some representable points just outside the edge can be covered too.
3. The fixed code also covers some representable points just outside the authored contour beside grid-node and grid-line collision crossings. These are not positive overlap between cells. A one-sided "no overreach" check was tried in the seeded and collision tests and was not kept for this reason.
4. The campaign verdict checks that each lane fails its intended reds, a subset test. Extra historical failures are listed above and were not gated.

## 2026-12-07, ArchViz Milestone 2 round-12 follow-up: ACT exact representable-hull realization and approved zero-hull exception (`m2-r9-wall-act-exact-topology-closure`)

Status: round-12 follow-up for B07 is implemented and verified by the fresh Core mutation campaign and full Core suite; B02 remains evidence-only on the unchanged lattice (`RoomArchitecturalWallLattice.swift`) with all four exact-output controls and matched red/restored inventories preserved. This entry resolves the round-12 B07 overreach disclosures (`9733e94`) without altering any prior ledger line or creating any new feature record.

Scope: against HEAD `9733e94`. Production: new `RoomArchitecturalACTExactHull.swift`, updated `RoomArchitecturalACTPlanClip.swift` and `RoomArchitecturalACTCrossingTable.swift`; `RoomArchitecturalWallLattice.swift` is unchanged. Tests: new `RoomArchitecturalACTExactHullTests.swift` (4 public behavioral tests, replacing the diagnostic untracked `ZZProbeACTCoverageTests.swift` without touching the four protected untracked user files).

Authorization: the continuing 2026-12-01 user approval (Core build/tests and mutation campaign with no important-use floor, no readings as gates, no sampler, no wait loop, 10 GiB raw-free floor checked before each lane, no deletion) and the 2026-12-07 user approval of the narrow local zero-hull exception for exact-positive sub-ulp ACT components whose exact representable interior hull has zero area. Raw free space across the 14 campaign lanes ranged from 24,332,259,328 to 26,593,062,912 bytes (24.51 GiB before the full Core suite). Times are UTC.

Production behavior (B07):
- `RoomArchitecturalACTExactHull.swift` computes the exact rational half-plane clipped polygon and the exact convex hull of all representable IEEE-754 `Double` points lying inside the clipped region across the full cell span (using arbitrary-precision `RoomACTExactInteger`/`RoomACTExactRational` arithmetic, 1-ulp-step fast paths, and closed-form Stern-Brocot lattice hulls for uniform exponent bands). No fixed 16-column window, floating tolerance, area floor, or general cell-removal rule is used.
- For every positive-area exact representable interior hull, realization stays strictly inward with zero representable points covered outside the authored contour, across the entire tile and at grid-node/grid-line collision crossings.
- For an exact-positive clipped component whose exact representable interior hull has zero area (collinear representable interior points), `zeroHullRealization(...)` retains at least two existing collinear endpoints and adds only the deterministic lexicographically selected cell-interior representable point exactly one representable step outward; components with fewer than two collinear representable endpoints fail closed with `RoomNeutralMeshError.invalidMesh`. Crossing-table and shared-side vertices remain bit-identical and adjacent cells are unaffected.
- `RoomArchitecturalACTCrossingTable.swift` preserves exact inward-directed contour crossings without outward clamping while keeping interior crossings ordered within their feasible double bounds.

Tests:
- B07 (4 new in `RoomArchitecturalACTExactHullTests.swift`, using an independent exact oracle over bit-pattern binary search and exact rational membership):
  - `testFrozenAndVariantOutlinesHaveZeroOverreachAndZeroLossBeyondFormerSixteenColumnWindow`: proves zero authored-coverage loss and zero outside-contour overreach across the full tile span beyond the former 16-column window (covering all positive-area hulls strictly inward and matching the approved single-point zero-hull exception where exact interior hulls are collinear), while keeping both upper-tile probes covered and both outside controls uncovered.
  - `testGridNodeAndGridLineCollisionControlsHaveZeroUnapprovedOverreachAndZeroLoss`: proves zero loss and zero unapproved overreach at the disclosed grid-node and grid-line collision controls, bit-identical shared boundaries, zero cracks, and zero positive inter-cell overlap.
  - `testSeededShallowCrossingsMatchExceptionAwareExactHullOracleWithoutUnapprovedOverreach`: checks seeded shallow crossings across both clip axes against the independent exception-aware exact-hull oracle.
  - `testSubUlpComponentWithFewerThanTwoCollinearEndpointsFailsClosed`: constructs an exact-positive sub-ulp ACT component containing only a single representable interior point and proves public generation fails closed with `RoomNeutralMeshError.invalidMesh` rather than fabricating outside points or silently dropping the component.
- All round-8, round-9, and round-12 B07 and B02 controls remain unchanged and green.

Native evidence (macOS host SwiftPM, arm64). The campaign ran `python3 -B native/round12-followup/round12_followup_campaign.py` serially from 2026-12-07T20:14:06Z to 2026-12-07T20:52:35Z on HEAD `9733e94`. Every lane built with exit 0, ran the exact same named inventory as its fixed lane (0 diff lines across all 12 inventory diffs), and recorded 0 crashes. Failing counts are test methods.

| Family and lane | Failing methods | New names failed | Historical names failed |
| --- | --- | --- | --- |
| B07 fixed (99 names, 8 suites) | 0 | 0 | 0 |
| B07 red (HEAD `9733e94` table and clip) | 4 | 4 of 4 | 0 |
| B07 mutant-zero-hull-drop (omit zero-hull realization) | 7 | 4 of 4 | 3 (`RoomArchitecturalACTCrossingTests`) |
| B07 mutant-zero-hull-allow-one-point (bypass `< 2` fail-closed guard) | 1 | 1 (`testSubUlpComponentWithFewerThanTwoCollinearEndpointsFailsClosed`) | 0 |
| B07 mutant-zero-hull-lex-reverse (reverse lexicographic selection) | 3 | 3 of 4 | 0 |
| B07 mutant-naive-vertex-floor (replace exact hull with naive vertex floor) | 10 | 4 of 4 | 6 (`RoomArchitecturalACTCrossingTests`) |
| B07 restored | 0 | 0 | 0 |
| B02 fixed (47 names, 4 suites) | 0 | 0 | 0 |
| B02 red (lattice at `2656e83^`) | 8 | 3 (shared-level, positive-gap, exact-coincident) | 5 |
| B02 mutant-no-band-split | 8 | 3 (shared-level, positive-gap, exact-coincident) | 5 |
| B02 mutant-no-lift | 2 | 1 (exact-coincident) | 1 |
| B02 mutant-nearest-bottom | 8 | 3 (shared-level, positive-gap, wide-gap) | 5 |
| B02 mutant-nearest-top | 7 | 3 (shared-level, positive-gap, wide-gap) | 4 |
| B02 restored | 0 | 0 | 0 |

Restoration: every rewriting lane restored the fixed bytes and verified the complete 340-file `Sources` + `Tests` SHA-256 snapshot, tracked git diff, and `git status --porcelain=v1`. Final bytes matched fixed bytes bit-for-bit (`finalBytesIdentical: true`; `digests-before.json` and `digests-final.json` share identical SHA-256 `511cab572f72fe85c8828ec4e640b7eb16883064a69cfb0b15ea4eea8763085e`).

Full Core suite: `swift test --scratch-path native/core-scratch --disable-index-store` exit 0, `Executed 1632 tests, with 0 failures (0 unexpected) in 1853.201 (1853.361) seconds` (1,628 from round 12 plus 4 new in `RoomArchitecturalACTExactHullTests`). `full-core-test.log` has 0 `error:` and 0 `warning:` lines.

Artifacts (`room-scanner-archviz-readiness/m2-r9-wall-act-exact-topology-closure/native/round12-followup/`, SHA-256):
- `campaign/summary.json` `98f2e5093c4638ee4845fce3ec7d147b32411113c9e9d46201eb6c01a4ad6315`
- `campaign/digests-before.json` `511cab572f72fe85c8828ec4e640b7eb16883064a69cfb0b15ea4eea8763085e`
- `campaign/digests-final.json` `511cab572f72fe85c8828ec4e640b7eb16883064a69cfb0b15ea4eea8763085e`
- `campaign/b07-fixed-test.log` `337392aea3907a6dbecc938c66d2f70c26026c0d438718f401f1144ac5bf93ce`
- `campaign/b02-fixed-test.log` `56574d145776156f675a781ec0a7b6e21b4879d56afb6792e6632d1536d0190c`
- `full-core-test.log` `bd70d326534dca2646cc08ff7828d53206c974423d3748f2930d03f4f801e870`
- `round12_followup_campaign.py` `53928e40ed5f4c06db6eb82eee1fba31f3be9e3186555f9ce5df662d226febe7`

Tested bytes (SHA-256):
- `RoomScanCore/Sources/RoomScanCore/RoomArchitecturalACTExactHull.swift` `a49ced578aa798a0bf05a5bbb78802a0d458d40cff42b8050ac9cff9ce598a42`
- `RoomScanCore/Sources/RoomScanCore/RoomArchitecturalACTPlanClip.swift` `e280b156f743f60bdc3a9e2305d9115dc926ed08dc75559886661893f259728a`
- `RoomScanCore/Sources/RoomScanCore/RoomArchitecturalACTCrossingTable.swift` `e3287b5b344d57d51715315de0e7e43d632faedd1a8db21ffe1d2465ede690db`
- `RoomScanCore/Sources/RoomScanCore/RoomArchitecturalWallLattice.swift` (unchanged) `826a24cc642599ce8c595a93a409e940a351ab9676c34ade5d7570138b11b995`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomArchitecturalACTExactHullTests.swift` `c23ee1e3434572f5eca06dcde33d11fd5a3be201cdded090d61057b06a8f7035`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomArchitecturalACTCrossingTests.swift` (unchanged) `be756936b2f9191603b8bd1a25b93caa46752db2dc9e42e3350af7adfd855031`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomArchitecturalWallCornerTopologyTests.swift` (unchanged) `2d596aeb6066f6e68450c6705adc97e02616238d1009985f9a105da9f395db80`

Verification log before this entry: 9,915 lines, SHA-256 `a2458359266fef147a8090d3182f76a82fb07ed405ba5545f86395607d7b3c92`.

Evidence tier: macOS host SwiftPM build and XCTest for `RoomScanCore`. This is not Simulator, device, unsigned Xcode build, or live-provider evidence.

Not run: `xcodebuild`, Swift app and UI tests, app installs, `python3 -B Scripts/verify_xcode_scaffold.py`, and `python3 -B -m unittest discover -s Scripts -p 'test_*.py'`. None were authorized for this feature. No capacity reading gated anything.

Limitations for review:
1. B02 remains evidence-only with no production change; its red lane uses the pre-fix lattice at `2656e83^`, and all four mutants prove the exact-output oracles reject removing band splitting, coincident lifting, or directed rounding at either band edge.
2. For exact-positive sub-ulp ACT components whose exact representable interior hull has zero area (collinear representable interior points), the approved 2026-12-07 local exception covers only the single deterministic lexicographically selected cell-interior representable point one representable step outward; all positive-area representable interior hulls have zero outside coverage, and zero-hull components with fewer than two collinear representable endpoints fail closed.

## 2026-12-07 — Round-12 B11 Rx rotated/survivor rear realization and exact stored-zero sole-left-run closure (`m2-r9-rx-authored-geometry-closure`)

Status: round-12 reopening of consolidated B11 (`m2-r9-rx-authored-geometry-closure`, `VAL-CORE-018` / `VAL-CORE-019`) is implemented and verified by fresh focused Rx tests, a 13-pair red/restored mutation campaign, and the full Core suite. Prior round-9 evidence (`0b2ac34`, 1,618 tests) and round-12 B02/B07 evidence (`3e26c81`, 1,632 tests) remain untouched historical checkpoints.

Scope: against HEAD `3e26c81`. Production: updated `RoomArchitecturalScene.swift` (additive `RoomArchitecturalValidationReason.transactionRunUnrepresentable`), `RoomPharmacyRxCounter.swift` (exact stored-zero sole-left-run + exact-zero right-remainder typed rejection before mesh generation), and `RoomPharmacyRxRearRealization.swift` (unturned survivor and general legal rotated-frame conservative realization strictly gated to approved one-/two-ulp rear witnesses). `RoomPharmacyRxCounterAssembly.swift` and `RoomPharmacyRxResidue.swift` are unchanged. Tests: new independent arbitrary-precision dyadic rotated-frame oracle `RoomPharmacyRxRotatedRearOracle.swift` and updated `RoomPharmacyRxAuthoredExtentTests.swift` (+4 net tests; 14 tests in `RoomPharmacyRxAuthoredExtentTests`, 63 tests across the 5 `RoomPharmacyRx*` suites). The four untracked user files remain untouched.

Authorization: the continuing B11 no-important-use-floor Core/mutation approval (no important-use readings as gates, no sampler, no wait loop, unchanged 10 GiB raw-free minimum checked before each run, no deletion) and the 2026-12-01 user approvals covering (a) the same minimal rearward rule for the reproduced two-ulp rear witness while preserving ordinary/catalog nearest-coordinate controls, and (b) typed rejection before mesh generation when a straight counter's sole stored left run width is exactly zero and calculated right remainder is exactly zero. Raw free space remained above 18.4 GiB throughout (19,810,725,888 bytes / 18.45 GiB after completion). Times are UTC.

Production behavior (B11 round-12):
- `RoomPharmacyRxRearRealization.swift`: strictly gates conservative realization to `isApprovedRearWitness(counter)` (`kneeDepth == depth.nextDown || kneeDepth == depth.nextDown.nextDown`), leaving ordinary, catalog, `0.1 nm`, and `3-ulp` counters on bit-identical nearest placement at unturned and rotated placements.
- For approved one-/two-ulp rear witnesses at any legal placement (unturned, half-turns, quarter-turns, and oblique rotations), evaluates exact rotated local-Z signed distance `W(X, Z) - (c^2 + s^2) * z0` via `RoomClearanceExactArithmetic`, moves each knee-side corner to the tightest conservative Double on its non-dominant coordinate line (`W >= (c^2 + s^2) * kneeBack`), keeps each rear corner at or behind its nearest-placed rear bound with minimum representable rearward displacement (preserving `rearSteps == 0` on the unturned survivor `(2, 0x1.0000000000001p-3)` while realizing closed positive-volume solids at half-/quarter-/oblique rotations and the reproduced two-ulp `(2, 4)` witness), and guarantees strictly positive outward top/bottom triangles (`exactCrossYSign > 0`).
- `RoomArchitecturalScene.swift` & `RoomPharmacyRxCounter.swift`: left validation and assembly continue to use `section.startMeters > 0` and only calculated right remainder uses `RoomPharmacyRxResidue.isPositive`. Adds the exact representability guard under `case .straight`: when `hasLeftRun && rightRemainder == 0 && storedLeftRunWidth == 0` (`(section.startMeters - half) - (-half) == 0`), throws `RoomArchitecturalSceneError.invalid(path: "variant.accessibleSection.startMeters", reason: .transactionRunUnrepresentable)` before any fixture/mesh generation call and emits zero partial parts. Not a tolerance cutoff: `2^-41 m` (two-run and sole-left-run), `0.5e-12 m` left start, non-sole `2^-60 m` left start with positive right run, L-shaped `2^-60 m` start, `0.75 nm` split, `50/2/48` exact-fit, `1e-16 m` storage control, and exact full-height/full-depth knee rejection (`.accessibleSectionInvalid`) all remain unchanged.

Tests & independent oracles:
- `RoomPharmacyRxRotatedRearOracle.swift`: self-contained arbitrary-precision dyadic integer arithmetic (`ExactDyadic` built from IEEE-754 bit patterns, completely independent of `RoomClearanceExactArithmetic` and `RoomPharmacyRxRearRealization`) plus independent exact welded closed-manifold and 6-fold signed volume verifier (`independentClosedOutwardFailures`), checking exact rotated knee conservatism, tightest conservative knee face, realized rear bound, minimal rearward displacement, open rotated knee void, open rotated storage retrieval channel, and declared accessible top height/span through both `RoomPharmacyFixtureAssembly.parts(for:)` and `RoomNeutralSceneGenerator.generate(scene)`.
- `RoomPharmacyRxAuthoredExtentTests.swift`:
  - `testUnturnedOneUlpRearSurvivorUsesConservativeKneeFaceWithoutRearWidening`: verifies `(2, 0x1.0000000000001p-3)` equal-height and lower-knee witnesses move knee face to `0x1.bffffffffffffp-2` with rear face unchanged at `0x1.cp-2` (`rearSteps == 0`).
  - `testRotatedOneUlpRearWitnessesKeepClosedPositiveVolumeAndMinimalRearDisplacement`: verifies half-turns (`±pi`), quarter-turns (`±pi/2`, `3pi/2`), and oblique angles (`pi/4`, `0.3`, `-pi/3`) across meter-depth straight (equal-height/lower-knee), inch-depth straight, and L-shaped counters.
  - `testReproducedTwoUlpCollapsedRearWitnessUsesMinimalRearDisplacement`: verifies `0.625.nextDown.nextDown` equal-height and lower-knee witnesses at unturned `(2, 4)` and rotated half-/quarter-turns.
  - `testRotatedOrdinaryAndCatalogCountersKeepExactNearestCoordinates`: verifies bit-identical nearest-placed vertices for catalog, `0.1 nm`, `0.625 m` catalog knee, L catalog, and `3-ulp` non-witness survivor controls at unturned and rotated placements.
  - `testSoleStoredZeroLeftRunWithExactZeroRightRemainderIsRejectedBeforeMeshGeneration`: replaces the old `2^-60 m` acceptance test; verifies direct `RoomPlacedFixture` init and JSON decode both throw `.transactionRunUnrepresentable` at `variant.accessibleSection.startMeters` with `generationCalls == 0` and zero partial parts, alongside positive non-cutoff controls (`2^-41 m` sole left run, non-sole `2^-60 m` left start, L-shaped `2^-60 m`, and distinct `.transactionLevelInvalid` for `start = 0, width = run`).

Native evidence (macOS host SwiftPM, arm64). Executed serially via `python3 -B .../native/round12/rx_round12_campaign.py` on 2026-12-07 with `--scratch-path .../build-r12` outside the repository. Every mutation lane built cleanly with 0 compile errors, produced the intended behavioral red, restored byte-identically (SHA-256 verified), and passed its restored run with an exact equal named inventory (`inventory_diff_count == 0`).

| Lane | Red result | Restored result | Inventory diff | Byte restoration |
| --- | --- | --- | --- | --- |
| Focused Rx suite (`--filter RoomPharmacyRx`) | n/a | 63/63 passed (`122.117s`) | n/a | n/a |
| `redhead` (HEAD `3e26c81` logic + enum decl, `RoomPharmacyRxAuthoredExtentTests`) | 4/14 failed | 14/14 passed | 0 | SHA-256 identical |
| `r12-sole-zero-left-guard-removed` | 1/1 failed | 1/1 passed | 0 | SHA-256 identical |
| `r12-sole-zero-left-tolerance-cutoff` | 1/1 failed | 1/1 passed | 0 | SHA-256 identical |
| `r12-unturned-survivor-bypass` | 1/1 failed | 1/1 passed | 0 | SHA-256 identical |
| `r12-rotated-realization-disabled` | 1/1 failed | 1/1 passed | 0 | SHA-256 identical |
| `r12-two-ulp-gate-dropped` | 1/1 failed | 1/1 passed | 0 | SHA-256 identical |
| `r12-universal-conservative-rewrite` | 1/1 failed | 1/1 passed | 0 | SHA-256 identical |
| `r12-rotated-extra-rear-step` | 1/1 failed | 1/1 passed | 0 | SHA-256 identical |
| `r12-knee-nearest-no-conservatism` | 1/1 failed | 1/1 passed | 0 | SHA-256 identical |
| `r9-right-residue-zero-check` | 1/1 failed | 1/1 passed | 0 | SHA-256 identical |
| `r9-left-uses-residue-gate` | 1/1 failed | 1/1 passed | 0 | SHA-256 identical |
| `r9-knee-height-uses-residue-gate` | 1/1 failed | 1/1 passed | 0 | SHA-256 identical |
| `r9-knee-depth-uses-residue-gate` | 1/1 failed | 1/1 passed | 0 | SHA-256 identical |

Full Core suite: `swift test --scratch-path .../m2-r9-rx-authored-geometry-closure/build-r12` exit 0, `Executed 1636 tests, with 0 failures (0 unexpected)` in `1879.153s` (1,632 from `3e26c81` plus 4 net new in `RoomPharmacyRxAuthoredExtentTests`; non-anchored parser confirmed 1,636/1,636 passed, 0 failed; `full-core.log` has 0 `error:` and 0 `warning:` lines).

Artifacts (`room-scanner-archviz-readiness/m2-r9-rx-authored-geometry-closure/native/round12/`, SHA-256):
- `rx_round12_campaign.py` `4fccf71e90f6358e0db7058ff81100bbe173019487098fff5015439418bc519b`
- `focused.log` `b2bfee038830f5ea5f8171a17b24abdfd97a96becdf5ddabc453de658c716291`
- `redhead-red.log` `45a9ad34a618b105837962a2a2be372f0db76fb77ca011e15e7343cdf7ce33e1`
- `redhead-restored.log` `c261eea3c67db2dde83fa4ece8700ffa80c6078a0f30246bedc582883a87776f`
- `full-core.log` `76dd3fcd301373d8c36c14a3683351a26f4abe562363b3b5573a72512e13c188`
- `summary-full.json` `3692c5e1b6e41c8e0837536e5eb6a9c44af8ac6f07dc0b5a2cd4212f25d25741`
- `summary-round12-reconciled.json` `329af7e2c9a714576fa5f4bb84d559f429c2f3bd8e3eacf18fdcd0e700dbf401`

Tested bytes (SHA-256):
- `RoomScanCore/Sources/RoomScanCore/RoomArchitecturalScene.swift` `33c8637e226ae98b735547fa21e881942dd222b2e7d5e22909dd35cd8ed4dc5a`
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxCounter.swift` `e57cb48babe8b0dcd28314f5be84b2bc90cc04ae41de2f5033f70d9eb6447cdd`
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxRearRealization.swift` `1fc3838d5b3c920f0c1e2dfd337e8e574a8cf68a26b6afdf6a859ee4ee2ceedf`
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxCounterAssembly.swift` (unchanged) `c3a03a5453a8dea73ca357e190125539aabf5431a657c0824c1f076458111334`
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxResidue.swift` (unchanged) `8308cb8fdccc2730a1396cb2d8f19899740385ba06c1b563766d274db4672bf7`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRxAuthoredExtentTests.swift` `8a53f17d128bc6c164bc4ef97e338b3763230c4ebd03da43d206bc34a6f108cb`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRxRotatedRearOracle.swift` `f06b059385a5a05533397ae6d08e30c541858be7c0e739c90527905274d6c669`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRxRearOracle.swift` (unchanged) `22b480f3ec89aa90fd0364e03ac44721ef25c8902894ba2fa2a0fa4a9353d7a2`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRxResidueTests.swift` (unchanged) `42d30cca6ccef742c9ca4e6fb3b9cfc926421ae4f8c46dbd9472586ae92cf825`

Verification log before this entry: 9,988 lines, SHA-256 `4823d520f24f126e4a294383843652391afcbfe1333febb2eeb397ed9c7c0a67`.

Evidence tier: macOS host SwiftPM build and XCTest for `RoomScanCore`. This is not Simulator, device, unsigned Xcode build, or live-provider evidence.

Not run: `xcodebuild`, unsigned iOS build, iPhone/iPad Simulator lanes, `python3 -B Scripts/verify_xcode_scaffold.py`, and `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (structural/native/Simulator lanes remain with milestone validators per feature scope). No capacity reading gated anything.

Limitations for review:
1. Conservative rear realization applies strictly to the approved one-ulp (`depth.nextDown`) and two-ulp (`depth.nextDown.nextDown`) rear witnesses; ordinary, catalog, `0.1 nm`, and deeper counters remain on bit-identical nearest placement across unturned and rotated placements.
2. The exact representability rejection (`.transactionRunUnrepresentable`) applies only to the exact pair `hasLeftRun && rightRemainder == 0 && storedLeftRunWidth == 0` on straight counters; it does not alter `2^-41 m`, `0.5e-12 m`, non-sole `2^-60 m`, L-shaped counters, or exact full-height/full-depth knee rejection (`.accessibleSectionInvalid`).

## 2026-12-08 — `m2-r9-wall-act-exact-topology-closure` Scope Recovery (B07 Diagonal Zero-Hull Closed-Triangle Coverage)

Base commit: `26f3558cb43e565a31058d49b5f535cd22bfcd7a` on `feat/pharmacy-archviz-studio`.
Policy: continuing user no-important-use-capacity-floor approval for this feature's Core build/tests and mutation check (10 GiB raw-free minimum unchanged; observed `df -k` raw free ~22.05 GiB before full Core; no sampler, no readings as gates, no wait loop, no deletion) under the 2026-12-08 scope-recovery directive. No B02 evidence work, exhaustive candidate-set or paired-seam inventories, receipt tooling, or broader mutation campaigns were added.

Product change (`RoomScanCore/Sources/RoomScanCore/RoomArchitecturalACTExactHull.swift`):
- Replaced the diagonal zero-hull candidate's vertex-only representable-hull check in `zeroHullRealization` with exact closed-triangle representable coverage (`closedTriangleCoversOnlyCandidateOutside(_:candidate:exactPolygon:)`, using `clipRationalPolygon` and `verticalSliceSpan` over the four exact closed regions partitioning `Double^2 \ {candidate}` for every violated exterior half-plane of `exactPolygon`), plus candidate seed deduplication.
- Preserved `exactRepresentableHull`, the approved narrow zero-hull exception, exact `(x, z)` lexicographic comparator, positive-hull behavior, endpoints, crossing tables, and shared-side code unchanged.

Focused public test (`RoomScanCore/Tests/RoomScanCoreTests/RoomArchitecturalACTExactHullTests.swift`):
- Added `testDiagonalZeroHullWitnessSelectsOnlyApprovedPointQAndExcludesPAndW` exercising the public `E-Q-V` witness and its transpose through `RoomArchitecturalShellMeshes.ceiling(_:)`, with an independent test-only exact oracle (`pointInSimplePolygonExact` + `exactClosedTriangleOutsidePoints` using only exact orientation and ordered-`Double` binary search, reusing no ACT production code) proving `E`, `V`, and approved `Q` are covered while `P`, `W`, and every other representable point outside the authored outline in the closed emitted cell `(1, 1)` triangle remain uncovered, with bit-identical shared crossing, no positive overlap, and closed manifold solids.

Focused red/green and compiling wrong-coverage mutation (`--filter RoomArchitecturalACTExactHullTests/testDiagonalZeroHullWitnessSelectsOnlyApprovedPointQAndExcludesPAndW`):
- Target file fixed SHA-256: `4a717ce4ebaaa8719cd0ca8cf35afd7a3728876afe2535c758ee13bfa15f3baa`.
- Pre-fix red on `HEAD` `26f3558`: `swift build --build-tests` exit 0, `swift test` exit 1 (1/1 failed: both `E-Q-V` and transpose covered both `P` and `Q` outside); byte-identical restoration verified (`sha256` identical); restored green exit 0 (1/1 passed, equal 1-test named inventory).
- Compiling wrong-coverage mutation (`closedTriangleCoversOnlyCandidateOutside` short-circuited to `return true`): `swift build --build-tests` exit 0, `swift test` exit 1 (1/1 failed: both `E-Q-V` and transpose covered both `P` and `Q` outside); byte-identical restoration verified (`sha256` identical); restored green exit 0 (1/1 passed, equal 1-test named inventory).

Relevant ACT and B02 regressions (`swift test --filter ...`, exit 0, 98/98 passed, 0 failures in `302.570s`):
- `RoomArchitecturalACTCeilingTests`: 29/29 passed
- `RoomArchitecturalACTCrossingTests`: 10/10 passed
- `RoomArchitecturalACTExactHullTests`: 5/5 passed
- `RoomArchitecturalShellMeshTests`: 13/13 passed
- `RoomArchitecturalWallCornerTopologyTests`: 11/11 passed
- `RoomArchitecturalWallJoinRegressionTests`: 18/18 passed
- `RoomArchitecturalWallSharedLevelTests`: 5/5 passed
- `RoomArchitecturalWallVoidClosureTests`: 7/7 passed

Full Core suite (`swift test --scratch-path .../m2-r9-wall-act-exact-topology-closure/native/round14/tdd-scratch`):
- Exit 0, `Executed 1637 tests, with 0 failures (0 unexpected)` in `1837.895 (1838.045) seconds` (1,636 from `26f3558` plus 1 new test in `RoomArchitecturalACTExactHullTests`).

Artifacts (`room-scanner-archviz-readiness/m2-r9-wall-act-exact-topology-closure/native/round14-scope-recovery/`, SHA-256):
- `prefix-red-26f3558.log` `8cbb6cd52fb6b40bba49bc4f452f63f6e4a6d5e6155b1dcd7c5509c155e72848`
- `restored-after-prefix-red.log` `c95aff4fd1e1c4beb4edf0da02298cd24802c3deee193aef627805d753022db9`
- `wrong-coverage-mutant.log` `d3392d8f87188508a96aae61e56889c080a3debb8d822a246afe42522f1b311d`
- `restored-after-mutant.log` `adb9de3f5109aa2c100fb894effff9525606c9be4eb9065f31cf225eac951305`
- `act-b02-regressions.log` `913b5f279eccf9709cdbe59a410dd2ae3d749987447004631e7c3a1e773d7529`
- `core-full-test.log` `2f6c5883a790670758a4bec7cc7891e94d9570cf008a9aaefc36f351ab0d1d02`

Tested bytes (SHA-256):
- `RoomScanCore/Sources/RoomScanCore/RoomArchitecturalACTExactHull.swift` `4a717ce4ebaaa8719cd0ca8cf35afd7a3728876afe2535c758ee13bfa15f3baa`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomArchitecturalACTExactHullTests.swift` `7a849fd2f34f817f070644ae1f254ac14994abede4ba1eb95c6955157276a165`

Verification log before this entry: 10,061 lines, SHA-256 `5d3a1e6e0ed19af0f53bb34cfb248fd57df0f89d78387f9d1c329b3e2e6a67ed`.

Evidence tier: macOS host SwiftPM build and XCTest for `RoomScanCore`. This is not Simulator, device, unsigned Xcode build, or live-provider evidence.

Not run: `xcodebuild`, unsigned iOS build, iPhone/iPad Simulator lanes, `python3 -B Scripts/verify_xcode_scaffold.py`, and `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (excluded by feature scope and milestone validator split).

## 2026-12-08 — `m2-r9-rx-authored-geometry-closure` Scope Recovery (B11 Ordered-Finite-Double Rear/Knee Search & Adjacent Sole-Surviving Right Run)

Base commit: `e1c371b` (on top of `26f3558cb43e565a31058d49b5f535cd22bfcd7a`) on `feat/pharmacy-archviz-studio`.
Policy: continuing user no-important-use-capacity-floor approval for this feature's Core build/tests and mutation checks (10 GiB raw-free minimum unchanged; observed `df -k /` raw free 21.47 GiB before build, 20.99 GiB before full Core, 20.62 GiB after full Core; no sampler, no readings as gates, no wait loop, no deletion) under the 2026-12-08 scope-recovery directive. No receipt tooling, exhaustive campaigns, historical-digest reconstruction, or other proof-only work was added.

Product changes:
- P1 (`RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxRearRealization.swift`): replaced every linear per-ULP knee/rear search and triangle re-tightening loop with bounded ordered-finite-Double bit-index (`OrderedFiniteDouble`, excluding NaN/infinity and unifying `-0.0`/`+0.0` as `0.0`) exponential bracketing plus binary search (`firstRearIndex`) over the existing exact monotone `signedDepthSign` and `exactCrossYSign` predicates, keeping `estimateDom` strictly as a hint, preserving the fixed non-dominant coordinate, solving `br` then `bl` directly with exact slope checks, and verifying tightness with the existing one-step check. `isApprovedRearWitness` remains strictly gated to approved one-/two-ulp rear witnesses.
- P2 (`RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxCounterAssembly.swift`): added the four-condition narrow sole-survivor right-run emission (`counter.shape == .straight && !RoomPharmacyRxResidue.isPositive(rightRemainder) && section.startMeters > 0 && (left - (-half)) == 0 && rightRemainder > 0 && mainEnd > right`) over the existing exact `(right, mainEnd)` bounds, and applied zero end-panel inset only when that sole surviving storage run's normal `width / 4` interior collapses (`!(normalInterior.1 > normalInterior.0)`). `RoomPharmacyRxCounter.swift` and `RoomPharmacyRxResidue.swift` are unchanged; exact zero/zero rejection (`.transactionRunUnrepresentable`), `RoomPharmacyRxResidue.isPositive` threshold, authored bounds, and all existing controls are unchanged.

Focused public tests (`RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRxAuthoredExtentTests.swift`):
- `testCancellationHalfTurnAndNearZeroRotatedWitnessesReturnPromptlyWithTightExactBounds`: exercises the legal one-ULP half-turn at `(2, 0x1.4000000000004p-2, .pi)` (equal-height and lower-knee) plus near-zero / across-zero placements covering all four `(domZ, positiveRear)` orientations through `RoomPharmacyRxRotatedRearOracle.assertRealRotatedRear`, verifying prompt completion (`5.993s`), exact knee coordinates `0x1.c69898cc51701p-52`/`0x1.39676733ae8fep-52`, exact rear coordinates `0x1.4000000000000p-52`/`0x1.8000000000000p-53`, zero rear steps, closed positive-volume solids, and exact rotated knee conservatism.
- `testAdjacentSoleSurvivingRightRunEmitsRequiredPartsOverExactBoundsAndZeroInsetOnlyWhenCollapsed`: exercises the 96-inch `start = 2^-60 m`, `width = run.nextDown`, `rightRemainder = 2^-51 m` witness at origin and all four straight placements through both `RoomPharmacyFixtureAssembly.parts(for:)` and `RoomNeutralSceneGenerator.generate(scene)`, proving exact `(right, half)` 42-inch top, single open-channel storage bin, privacy divider, closed positive-volume meshes (neutral validator + independent exact dyadic verifier), and zero knee intrusion; verifies the non-collapsed `width = run.nextDown.nextDown` sole-survivor keeps normal `width / 4` inset; and retains narrow-condition controls (`start = 0` rejected, exact zero/zero rejected `.transactionRunUnrepresentable`, positive stored left `2^-41 m` suppresses sub-`1e-12` right sliver, ordinary right run keeps normal 0.75-inch inset).

Focused red/green and one compiling wrong-result mutation per fixed path:
- P1 (`--filter RoomPharmacyRxAuthoredExtentTests/testCancellationHalfTurnAndNearZeroRotatedWitnessesReturnPromptlyWithTightExactBounds`):
  - Fixed SHA-256 (`RoomPharmacyRxRearRealization.swift`): `a930f3597c7ee78e6af82d4b188cf5f7c79de9b28d6c5312cc0432101748aad9`.
  - Trillion-step pre-fix path was not replayed as a red per directive.
  - Compiling wrong-result mutation (`tightKnee` returning `withDom(p0, hintDom)` directly without ordered-finite-Double bracketing/binary search): `swift build --build-tests` exit 0, `swift test` exit 1 (1/1 failed: knee intrusion and non-tightness at `(2, 0x1.4000000000004p-2, .pi)` and `(2, 0x1.4p-2, .pi)`); byte-identical restoration verified (`sha256` identical); restored green exit 0 (1/1 passed, equal 1-test named inventory, inventory diff 0).
- P2 (`--filter RoomPharmacyRxAuthoredExtentTests/testAdjacentSoleSurvivingRightRunEmitsRequiredPartsOverExactBoundsAndZeroInsetOnlyWhenCollapsed`):
  - Fixed SHA-256 (`RoomPharmacyRxCounterAssembly.swift`): `b8b885b1e32adc5187f6b6e953266d89f9a01b04cc57f5764276512dfb143a3a`.
  - Pre-fix red on base `e1c371b`: `swift build --build-tests` exit 0, `swift test` exit 1 (1/1 failed: 0 tops, 0 storage bins, 0 privacy dividers emitted across all placements); restored green exit 0 (1/1 passed, equal 1-test named inventory, inventory diff 0).
  - Compiling wrong-result mutation (`useZeroInset = false && ...` disabling zero-inset fallback on collapsed normal interior): `swift build --build-tests` exit 0, `swift test` exit 1 (1/1 failed: storage bin collapses and emits 0 bins across all placements of the 96-inch witness); byte-identical restoration verified (`sha256` identical); restored green exit 0 (1/1 passed, equal 1-test named inventory, inventory diff 0).

Relevant existing Rx regressions (`swift test --filter RoomPharmacyRx`, exit 0, 65/65 passed, 0 failures in `130.868s`):
- `RoomPharmacyRxAuthoredExtentTests`: 16/16 passed
- `RoomPharmacyRxCounterAssemblyTests`: 3/3 passed
- `RoomPharmacyRxCounterRetrievalGeometryTests`: 8/8 passed
- `RoomPharmacyRxCounterTests`: 20/20 passed
- `RoomPharmacyRxResidueTests`: 18/18 passed

Full Core suite (`swift test --skip-build --scratch-path .../m2-r9-rx-authored-geometry-closure/native/round14-scope-recovery/scratch --disable-index-store`):
- Exit 0, `Executed 1639 tests, with 0 failures (0 unexpected)` in `1876.142 (1876.288) seconds` (1,637 from `e1c371b` plus 2 new tests in `RoomPharmacyRxAuthoredExtentTests`; log parser verified 1,639 passed, 0 failed, 0 `error:`, 0 `warning:`).

Artifacts (`room-scanner-archviz-readiness/m2-r9-rx-authored-geometry-closure/native/round14-scope-recovery/`, SHA-256):
- `p2-prefix-red.log` `a79e1b289b8ac119cb089a95ad252e9d5bae2619efb0960448f82b38da2c9ecc`
- `p1-fixed-green.log` `b0d9a15a8dece4b018f2ad697682352f8a9d7c01ce268cf7c789ede49ad0954f`
- `p2-fixed-green.log` `3be0a8fac8bd7b2d71178bcf75e0d9f4b5c280d86b3530a7c22ba56d060afe47`
- `p1-mutant-red.log` `f86538c0ecc610aa0b778f8a61c01afbc810cfba79268b113264fc5686786abd`
- `p1-restored-green.log` `1bea85f66f378ac755f21e524c5315236f39b88a40261a2cfe7f0af90636032b`
- `p2-mutant-red.log` `ae6f052cadb91570f6f06e03882e4b47f6219e4a4b900e2c18c56607c674fa06`
- `p2-restored-green.log` `06120969974ced963c97b8c14781c97ccde178386747a4743ae481565ad1c147`
- `rx-regressions.log` `809809a5a55ed588287336124e6766fcb21b02d8ecc453fbe8e90803cb1f31a6`
- `core-full-test.log` `5b2b274a1853bdf7bdea61fcc1f4dd772d8bb63757555ddd53be125d194adca4`

Tested bytes (SHA-256):
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxRearRealization.swift` `a930f3597c7ee78e6af82d4b188cf5f7c79de9b28d6c5312cc0432101748aad9`
- `RoomScanCore/Sources/RoomScanCore/RoomPharmacyRxCounterAssembly.swift` `b8b885b1e32adc5187f6b6e953266d89f9a01b04cc57f5764276512dfb143a3a`
- `RoomScanCore/Tests/RoomScanCoreTests/RoomPharmacyRxAuthoredExtentTests.swift` `fa66d4b6cd8f901d6d264fcdb2eb68b4f8f7a7051c610947759ec842ac7a6b3d`

Verification log before this entry: 10,109 lines, SHA-256 `179fee33d9691fb46d50fa9b2e188cdf0f737a6584d7d112d3ca45f70e608e06`.

Evidence tier: macOS host SwiftPM build and XCTest for `RoomScanCore`. This is not Simulator, device, unsigned Xcode build, or live-provider evidence.

Not run: `xcodebuild`, unsigned iOS build, iPhone/iPad Simulator lanes, `python3 -B Scripts/verify_xcode_scaffold.py`, and `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` (excluded by feature scope and milestone validator split).

## 2026-12-08, ArchViz Milestone 2 user testing, round 1

Validated source: `c881582b2b51b49522fc941696840abb996d436b`. This round
started no native test or build. The approved Foundation important-use preflight
(`osascript -l JavaScript` reading `NSURLVolumeAvailableCapacityForImportantUsageKey`
on `/`) returned 24,420,106,304 bytes, below the 40,000,000,000-byte floor.
`df -k` for the readiness volume showed 20,236,220 KiB (19.30 GiB), above the
10 GiB raw floor. The scrutiny exception does not cover user testing. No
capacity retry, deletion, package fetch, or network change was attempted.

Four serial flow reviewers adjudicated `VAL-MESH-001` through `VAL-MESH-021`
and `VAL-CORE-018/019`: 23 passed on retained execution, none failed or blocked
at the assertion level. The current-source scrutiny evidence is under
`room-scanner-archviz-readiness/scrutiny-m2-r15-c881582-ca9005ad/`:

- `swift test --scratch-path <evidence-root>/core-scratch` exited 0 with
  1,639 passed and no failures or skips (`swift-test.log`). This run needed
  no Core package fetch; the host was not taken offline for Core.
- The scaffold and guide checks, the Python verifier suite (196 passed), the
  selector self-test, pinned package resolution and unsigned generic iOS
  build exited 0. The compiled-app inspectors passed. The ArchViz bundle
  inventory (`compiled-archviz-resources.json`) verified 55 files and
  133,288,066 bytes (127.11 MiB); 97 MiB is a target, not a threshold.
- The 2026-11-24 authorized iPhone Simulator offline resource run above
  passed all 18 cases with route denial confirmed from the host and test
  process. Its decoder paths remain unchanged and all compiled resource
  bytes match. The later 14 finish resolver tests also passed in their
  focused run, which was not host-offline. These are scoped results,
  not current full-scheme or visual-accessibility evidence.

Overall Milestone 2 user testing remains blocked by capacity. The shared
`build-for-testing`, complete serial iPhone and iPad `test-without-building`
lanes, and XCTest attachment export/review were not started. Resume only
those outstanding lanes after the approved capacity requirements are met. The
mission's `validation/milestone-2/user-testing/synthesis.json` binds the flow
reports to the retained runs. No physical-device or release claim follows.

## 2026-12-09, ArchViz Milestone 2 user testing, round 2

The shared build and both full Simulator lanes ran. **The device gate failed.**
The 23 mapped assertions (`VAL-MESH-001` through `VAL-MESH-021` and
`VAL-CORE-018/019`) stay passed on applicable retained executions. Only this
ledger changed between their source `c881582` and the round-2 build source
`13fc9710857e44c4e98412d3866f0779b1db40b9`. Core, structural checks, package
resolution, unsigned device build and compiled-artifact results are retained
from scrutiny, not fresh round-2 results.

macOS 26.3.1, Xcode 26.3 (`17C529`), Swift 6.2.4, and iOS Simulator 26.3.1
(`23D8133`, arm64). Output is in the external evidence root
`room-scanner-archviz-readiness/user-testing-m2-r2-a31b9b54/`. One-time user
approval removed only the important-use floor for this gate. Raw `df -k`
phase checkpoints remained above 10 GiB (lowest observed: 22,646,588 KiB);
no sampler, capacity wait loop, deletion, device reset, or network change
was used. `python3 -B Scripts/select_simulators.py --github-output
<evidence-root>/simulators.txt` discovered the mission-owned pair.

All three Xcode commands used `xcodebuild -project RoomScanStudio.xcodeproj
-scheme RoomScanStudio -destination "$destination" -derivedDataPath
"$evidence/xcode-derived" -resultBundlePath "$result" -parallel-testing-enabled
NO -collect-test-diagnostics never CODE_SIGNING_ALLOWED=NO
CODE_SIGNING_REQUIRED=NO`. The result path was fresh for each action; the two
device lanes used the same build in sequence with no test filters and a
7,200-second timeout per lane.

| Action | Exit | Wall time | Result |
| --- | ---: | ---: | --- |
| `build-for-testing`, iPhone destination | 0 | 132.63 s | Both test targets built; existing Swift concurrency and AppIntents warnings remained. |
| `test-without-building`, iPhone 17 Pro | 65 | 6,013.19 s | 444 total: 439 passed, 3 failed, 2 skipped. |
| `test-without-building`, iPad (A16) | 65 | 5,618.82 s | 444 total: 439 passed, 3 failed, 2 skipped. |

On each family: app XCTest 385 passed and one skipped, including 17 passing
`ArchVizResourceLibraryTests` and 14 passing `ArchVizFinishResolverTests`.
XCUITest had 54 passes, three failures and one skip. Increase Contrast was off
and no validation canary URL was configured. The earlier 18/18 host-offline
resource evidence remains applicable; there was no fresh host-offline run.

Observed UI failures in `RoomScanStudioUITests.swift`:

- iPhone `testSimulatedCaptureDiscardCreatesNoProfile` (line 1072): stayed on
  Ready to scan after Discard; the Home button did not appear.
- iPhone `testSlice2QualityScreenshotMatrix` (847): live capture and Stop
  remained visible; the light/accessibility review summary did not appear.
- iPhone `testTrashReaperOnTokenRelaunchHonorsBoundaryAndPreservesRecentTrashAndActiveProject`
  (1851): Trash remained selected; Archived did not become selected.
- iPad `testTrashAccessibilityXXXLKeepsFiltersRowsBannerAndActionsReachableInOrder`
  (1851): Active stayed selected; Trash did not become selected.
- iPad `testTrashLifecycleConfirmationRestoreArchiveAndDeleteNowPreserveOtherProject`
  (1950): the archived row stayed visible and the room detail did not appear.
- iPad `testTrashOrderingUsesTrashDateNotProjectIDOrLastRevision` (1851):
  Archived stayed selected; the test did not reach the Trash ordering check.

For each result bundle, `xcrun xcresulttool get test-results summary --path
<bundle>`, `xcrun xcresulttool get test-results tests --path <bundle>`, and
`xcrun xcresulttool export attachments --path <bundle> --output-path
<attachments>` exited 0. The round-2 synthesis and iPhone/iPad flow reports
bind the real passing UI captures, accessibility frames/order where available,
and all six failure screenshots/hierarchies to their tests. Snapshots show
the failed UI states, not the underlying cause, data loss, or a confirmed
flake. Both Simulators ended Shutdown; no test runner remained. This does not
close the device gate or establish physical-device, manual VoiceOver,
measured contrast, or release evidence.

## 2026-12-09, ArchViz Milestone 2 user testing, round 3

**The device gate remains incomplete.** At source
`5c8270da5f4d7d22bf0d2de6eff41c20739ec235`, only this ledger differs from
`c881582`, the source of the retained programmatic evidence. All 23 mapped
assertions retain their passes; no assertion was newly adjudicated. The
round-2 full suites still stand as failures (three UI failures per family).
The six separate focused reruns were diagnostic: four passed, one failed at
Simulator launch (`Busy`), and one failed earlier waiting for
`mockReview.title` instead of at the archived-row interaction. None reproduced
the original symptom. Raw focused results are in
`room-scanner-archviz-readiness/m2-ui-r2-focused-repro-20261209/report.json`.

The fresh run used macOS 26.3.1, Xcode 26.3 (`17C529`), Swift 6.2.4, and
arm64 iOS Simulator 26.3.1 (`23D8133`). The external evidence root is
`room-scanner-archviz-readiness/user-testing-m2-r3-386a601c/`.
`python3 -B Scripts/select_simulators.py --github-output "$evidence/simulators.txt"`
selected the mission iPhone 17 Pro and iPad (A16), both initially Shutdown.
The successful shared build and the interrupted iPhone action used
`xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio
-destination "$destination" -derivedDataPath "$evidence/xcode-derived"
-resultBundlePath "$result" -parallel-testing-enabled NO
-collect-test-diagnostics never CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO`.
The build action was `build-for-testing`; the iPhone action was unfiltered
`test-without-building`, with a 7,200-second timeout.

| Action | Outcome |
| --- | --- |
| Shared build | Exit 0 in 77 s. The generated configuration enables both test targets with no test filters. |
| iPhone full scheme | Canceled about 26 min after start at the raw disk floor. No final exit code or scheme result. |
| iPad full scheme | Not started. |
| Result extraction and attachment review | Not performed. The interrupted iPhone `.xcresult` was not finalized. |

The harness low-disk warning prompted a single `df -k` check:
10,471,424 KiB available (9.986 GiB), below the required 10,485,760 KiB
(10 GiB). The pre-build and pre-iPhone readings were 22,360,704 KiB and
21,556,960 KiB. The iPhone run was canceled, both Simulators were verified
Shutdown, and no native runner remained. No important-use capacity check,
sampler, capacity wait, retry, deletion, device reset, or network change
was performed.

In the **partial** `iphone-test.log`, app XCTest completed with 385 passes
and the unconfigured canary skip. XCUITest logged nine passes and one
failure before cancellation, with one case in progress and no final target
summary. `testAccessibilityDynamicTypeKeepsPrimaryAndMockReviewActionsHittable`
failed at `RoomScanStudioUITests.swift:53` after waiting for `mockReview.title`
to appear (log lines 1968–2004). The later
`testBackupRecordDeletionRequiresConfirmationAndReportsHonestOutcome` has no
terminal outcome (lines 3142–3367). The `iphone-gate-r3` flow report binds
these observations and the logged failure-attachment names; it did not inspect
the images or hierarchy files. The partial log does not establish a
deterministic product defect or the cause of the test failure.

The scoped 2026-11-24 host-offline resource run remains the applicable
offline evidence (18 passed, route denial and restoration recorded); the
current canary skip is not an offline result. No production code, tests, or
fixtures changed. Milestone 2 still needs both complete unfiltered Simulator
lanes and actual attachment review. These results do not establish
physical-device or release approval.

## 2026-12-09, ArchViz Milestone 2 user testing, round 4

**The device gate remains blocked by raw disk capacity.** At source
`bdb374c95bd7938ce267f3eb3f4b279593819898`, only this ledger differs from
the retained programmatic source `c881582`. All 23 mapped assertions retain
their passes; none was newly adjudicated. Round 2's six full-suite UI
failures, the separate focused diagnostic outcomes, and round 3's partial
`testAccessibilityDynamicTypeKeepsPrimaryAndMockReviewActionsHittable`
failure at `mockReview.title` remain actual recorded outcomes. This
incomplete run does not supersede them or establish a deterministic defect.

Environment: macOS 26.3.1, Xcode 26.3 (`17C529`), Swift 6.2.4, iOS
Simulator SDK 26.2, and arm64 iOS 26.3.1 runtime (`23D8133`). The fresh
external root is `room-scanner-archviz-readiness/user-testing-m2-r4-fa813c74/`.
`xcrun simctl list devices available -j` and
`python3 -B Scripts/select_simulators.py --input "$evidence/devices-before.json"
--github-output "$evidence/simulators.txt"` selected the mission iPhone 17 Pro
and iPad (A16), both initially Shutdown. The command prefix, captured in the
evidence root's `build-command.txt` and `iphone-command.txt`, was:

```sh
xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "$destination" -derivedDataPath "$evidence/xcode-derived" \
  -resultBundlePath "$result" -parallel-testing-enabled NO \
  -collect-test-diagnostics never CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
```

| Action | Outcome |
| --- | --- |
| Shared `build-for-testing` | Exit 0 in 69 s. The generated `.xctestrun` enables both test targets with no only/skip filters. |
| Unfiltered iPhone `test-without-building` | Canceled about 34 min after start, before its 7,200-second timeout. No final scheme result or exit code. |
| iPad scheme | Not started. |
| Result extraction and attachment review | Not performed. The iPhone bundle is unfinalized; the log names 42 attachments, none exported or visually reviewed. |

Raw `df -k` showed 21,898,628 KiB available before the build and 21,156,940
KiB before iPhone. A single check in response to the harness low-disk
warning read 9,317,164 KiB (8.89 GiB), below the 10,485,760 KiB floor.
The iPhone run was canceled, both Simulators were verified Shutdown, and
no native test runner remained. No important-use gate, sampler, capacity
wait, retry, deletion, device reset, or network change was performed.

`iphone-test.log` records a complete app XCTest target: 385 passed,
zero failed, one skipped. The skip was the unconfigured
`testHostNetworkCanaryMatchesExpectedReachability` (lines 108–109). The
partial XCUITest log records 20 passes, zero logged failures or skips, and
one test with no terminal result:
`testFakeCloudBackupRequiresExplicitListBackupAndRecoverCopyAction` was
setting up its automation session (lines 7026–7032). The `iphone-gate-r4`
flow report binds the individual results to the raw log. The partial counts
are not a passing scheme or evidence that the remaining cases ran.

The scoped 2026-11-24 run (18/18, with documented route denial and
restoration) remains the applicable host-offline resource evidence. The
latest canary skip is not new offline evidence. No production code, tests,
or fixtures changed and no new feature record was created. The complete
iPhone/iPad schemes, final attachment review, and physical-device and
release evidence remain unverified.

## 2026-12-10, ArchViz Milestone 2 user testing, round 5

**Both full Simulator schemes finished and failed.** At source
`bd71c5b50c9048826f830c5c3b24af5fcf3f734c`, only this ledger differs from
`c881582`. The 23 mapped geometry, catalog, and resource assertions remain
passed on applicable retained evidence, with no new assertion adjudication.
The separate mandatory Simulator gate did not pass.

On macOS 26.3.1 (`25D771280a`), Xcode 26.3 (`17C529`), Swift 6.2.4 and
iOS Simulator SDK 26.2, `xcrun simctl list devices available -j` and
`python3 -B Scripts/select_simulators.py --input "$evidence/devices-before.json"
--github-output "$evidence/simulators.txt"` selected the mission iPhone 17 Pro
and iPad (A16) on arm64 iOS 26.3.1 (`23D8133`). They were initially Shutdown.
Raw evidence is under `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/user-testing-m2-r5-a618f77a/`.
The exact invocations are retained in `build-for-testing-command.txt`,
`iphone-command.txt`, and `ipad-command.txt`; they share this prefix:

```sh
xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "$destination" -derivedDataPath "$evidence/xcode-derived" \
  -resultBundlePath "$result" -parallel-testing-enabled NO \
  -collect-test-diagnostics never CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
```

| Action | Exit | Wall seconds | Passed | Failed | Skipped |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fresh shared `build-for-testing` | 0 | 71.25 | — | — | — |
| Full iPhone `test-without-building` | 65 | 5,636.49 | 441 | 1 | 2 |
| Full iPad `test-without-building` | 65 | 4,967.27 | 440 | 2 | 2 |

The shared `.xctestrun` enabled both targets without only/skip filters.
Test lanes ran serially with a 7,200-second limit each and no retries.
Each completed 444 cases. On each, app XCTest had 385 passes, zero failures,
and one skip. XCUITest had 56 passes, one failure, and one skip on iPhone;
55 passes, two failures, and one skip on iPad. The only skips were
`testHostNetworkCanaryMatchesExpectedReachability` (no configured canary URL)
and `testTrashIncreaseContrastKeepsListOrderAndDetailLegible` (Increase
Contrast off). The separately authorized 2026-11-24 18/18 resource lane
remains the applicable host-offline evidence; no networking setting changed.

| Family and failed method | Observed failure |
| --- | --- |
| iPhone `testDeleteNowKeepBackupNeverJournalsAndLeavesRecordListed` | `RoomScanStudioUITests.swift:1950`: the Active Library row tap did not lead to `detail.roomName` within 10 seconds (`iphone-test.log:4005–4056`). The screenshot and hierarchies remain on Existing Rooms. The backup, retention, and journal checks were not reached. |
| iPad `testEditorSaveCreatesOneEditAndCancelLeavesHeadUnchanged` | `RoomScanStudioUITests.swift:2653`: the `mockReview.title` wait timed out after pressing Review MockRoom-v1 (`ipad-test.log:6334–6412`). The failure capture and hierarchies still show New Room Scan. No editor operation was reached. |
| iPad `testSlice7PersonalReleaseEndToEnd` | `RoomSlice7EndToEndUITests.swift:41`: `ai.workspace` did not appear after the AI Redesign tap (`ipad-test.log:26952–27069`). The waiter hierarchy still shows Room profile. There is no exact failure PNG; earlier captures are not substitutes. |

Each failed method passed on the other device in this round. All six methods
that failed in round 2 and the method that failed in interrupted round 3 passed
on both devices here. That does not erase the earlier failures, the separate
round-2 focused diagnostics (four passes, one Simulator Busy failure, one
different `mockReview.title` failure), or the partial round-3 and round-4
results. The current waits do not establish their cause or a deterministic
ArchViz product defect.

On each finalized bundle, `xcrun xcresulttool get test-results summary`,
`xcrun xcresulttool get test-results tests` (each with `--path "$result"
--format json`) and `xcrun xcresulttool export attachments --path "$result"
--output-path "$attachments"` ran serially and exited 0. The manifests bind
299 iPhone and 339 iPad exports. The `simulator-gate-r5-attachments` flow and
its synthesis record five failure hierarchies, both available exact failure
PNGs, nine representative text files (including accessibility frames and
order), and eleven representative PNGs actually reviewed. The XXXL iPhone
Trash banner and Delete required separate scroll positions; on iPad the
actions fit below the banner. The legacy viewer's horizontal strip shows
partially visible chips in some captures. This is representative Simulator
review, not a review of every export or manual VoiceOver, measured contrast,
physical-device or release proof.

The user's 2026-12-10 instruction waived both capacity floors for this
existing gate only. The low-disk warnings did not interrupt the suites. No
capacity sampling or wait loop, cleanup deletion, device reset, test or code
change, or new feature record was made. Both mission Simulators were
Shutdown after testing; no native test process remained. Later milestones
retain their standing capacity requirements.

### 2026-12-11 | Milestone 2 round 6, bounded XCUITest correction

`2858294` changes only the two UI test files. Seven interaction paths allow
one logged 0.15-second re-press if the expected destination or selection is
still absent after ten seconds and the source still exists and is hittable.
Existing assertions and timeouts remain unchanged. This mitigates missed
activations; it does not establish their cause.

Evidence root: `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/user-testing-m2-r6-7044188c/`.
macOS 26.3.1 (25D771280a), Xcode 26.3 (17C529), iOS 26.3 mission pair.
`commands.jsonl` records exact focused filters, commands and both successful
builds. The first worker stopped without a handoff during `full-iphone`
(438 logged passes, two skips, no logged re-press, no finalized result).
The completion run preserved that partial bundle, reused `full-derived`
from the fresh shared build and did not repeat the focused controls.
`python3 -B Scripts/select_simulators.py --github-output "$root/resume-devices.txt"`
confirmed the same pair. For `family` iphone then ipad, with the matching
destination from that file and `base="$root/resume-$family"`:

```sh
xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio \
  -destination "$destination" -derivedDataPath "$root/full-derived" \
  -resultBundlePath "$base.xcresult" -parallel-testing-enabled NO \
  -collect-test-diagnostics never CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  test-without-building > "$base.log" 2> "$base.stderr.log"
```

| Bundle stem | Exit | Passed | Failed | Skipped | Re-press activities |
| --- | ---: | ---: | ---: | ---: | ---: |
| focused-iphone | 65 | 4 | 1 | 0 | 1 |
| focused-ipad | 0 | 5 | 0 | 0 | 0 |
| resume-iphone | 0 | 442 | 0 | 2 | 0 |
| resume-ipad | 0 | 442 | 0 | 2 | 0 |

Focused iPhone `testAccessibilityDynamicTypeKeepsPrimaryAndMockReviewActionsHittable`
failed at launch (`SBMainWorkspace` Busy preflight, UI test line 2418).
Its recording showed SpringBoard. It passed in both complete schemes.
Focused iPhone `testTrashReaperOnTokenRelaunchHonorsBoundaryAndPreservesRecentTrashAndActiveProject`
logged `Re-press library.showTrash: selection not reached` at 412.76 s:
a recovered first activation, not a first-press pass. Each full scheme
skipped only `testHostNetworkCanaryMatchesExpectedReachability` and
`testTrashIncreaseContrastKeepsListOrderAndDetailLegible`.

For all four finalized bundles, serial `xcrun xcresulttool get test-results`
with `summary` and `tests` (`--path "$base.xcresult" --format json`) and
`xcrun xcresulttool export attachments --path "$base.xcresult" --output-path "$base-attachments"`
exited 0. The `simulator-gate-r6-attachments` flow binds five screenshots
and three accessibility texts reviewed per full family (285 exports each).
Trash dates and action order were visible, with scrolling needed on iPhone.
Quality controls, backup retention and AI disclosure were visible. This
is representative Simulator evidence, not manual VoiceOver or device proof.
The 23 mapped passes and scoped 18/18 host-offline checks are retained,
not rerun. Earlier failures and interruptions remain historical results.
Both mission devices ended Shutdown. No capacity checks, deletion, reset
or network changes; the capacity waiver applies only to this gate.

### 2026-12-12 | Milestone 3 `m3-dependency-adapters` dependency pins, vendored xatlas, and narrow adapters

Implemented exact Satin pinning (`https://github.com/Hi-Rez/Satin.git` at
`a91c469f517cef1946d5ed4dd9771df4843a30ef`, zero transitive Swift packages),
vendored exact upstream `jpcy/xatlas` (`f700c7790aaa030e794b52ba7791a05c085faf0c`,
MIT `LICENSE`, `xatlas.h`, `xatlas.cpp`, and `XAtlasProvenanceManifest.json`),
isolated both behind narrow app-owned adapters (`ArchVizRenderContracts.swift`,
`ArchVizRenderFault.swift`, `RoomSatinRendererAdapter.swift`,
`RoomXAtlasBridge.h`, `RoomXAtlasBridge.cpp`, `RoomXAtlasUVAdapter.swift`),
and synchronized `Package.resolved`, `Docs/dependencies.md`,
`Scripts/verify_xcode_scaffold.py`, `Scripts/verify_archviz_dependencies.py`,
and `Scripts/test_verify_archviz_dependencies.py` in one commit. Existing
`Package.resolved` pins (`metalsplatter`, `spz-swift` 2.1.0,
`swift-argument-parser` 1.8.2) and dependency-free `RoomScanCore` remain
unchanged.

Evidence root: `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m3-dependency-adapters/`.

| Tier | Command | Exit | Result |
| --- | --- | ---: | --- |
| Static / mutation verifier | `python3 -B Scripts/verify_archviz_dependencies.py --report .../dependency-report.json` | 0 | Passed (Satin pin, xatlas digests/MIT license/inventory/symlinks/unexpected files, adapter isolation, PBX membership, `Docs/dependencies.md`) |
| Static / scaffold gate | `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | Passed (`static structure passed`, 288.87s) |
| Static / Python verifier suite | `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | Passed (205 tests, including 9 positive/negative + restored mutation controls in `test_verify_archviz_dependencies.py`) |
| Static / guide check | `python3 -B Scripts/verify_agent_guides.py` | 0 | Passed (9 tracked guides, 0 findings) |
| Static / simulator selector | `python3 -B Scripts/select_simulators.py --self-test` | 0 | Passed |
| macOS C++17 ASan+UBSan probe | `clang++ -std=c++17 -O1 -g -fsanitize=address,undefined -fno-omit-frame-pointer -Wall -Wextra ... xatlas.cpp RoomXAtlasBridge.cpp probe.cpp` | 0 | Passed (zero warnings, zero sanitizer findings across valid cube parameterization, double-free, 3 invalid inputs, and all 7 injected fault paths with strictly zeroed output) |
| macOS Core build | `swift build --build-tests` | 0 | Passed (0.32s; `RoomScanCore` remains dependency-free) |
| Unsigned generic iOS arm64 build | `xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO -derivedDataPath .../derived build` | 0 | `** BUILD SUCCEEDED **` (`Satin.o`, `xatlas.o`, `RoomXAtlasBridge.o`, and all Swift adapters compiled for arm64 iOS) |
| Focused iPhone Simulator XCTest | `xcodebuild ... -destination 'platform=iOS Simulator,id=B6BA41DF-228F-4FF6-B7C4-98176EAB7B1E' -only-testing:RoomScanStudioTests/ArchVizDependencyAdapterTests test` (iOS 26.3 runtime via `select_simulators.py`) | 0 | `** TEST SUCCEEDED **` (4/4 tests passed: Satin backend/geometry/material prep, Satin fault translation, xatlas owned UV1 + attribute preservation, xatlas invalid/injected fault translation without partial output) |

Limitations: Simulator tests do not establish physical-device Metal GPU
behavior or full iPhone+iPad scheme closure (full cross-device validation runs
at milestone verification). Temporary DerivedData and upstream probe clones
under the external readiness directory were removed after verification to
preserve host disk headroom (~10.2 GiB raw free).

### 2026-12-12 | Milestone 3 `m3-unified-pbr-viewport` shared render snapshot and unified Satin/Metal PBR viewport

Implemented the shared immutable composed-scene render snapshot (`ArchVizRenderSnapshot`,
`ArchVizRenderSnapshotBuilder`, `ArchVizRenderCamera` with `.twoPoint` vertical
perspective correction, `ArchVizGhostUnderlaySettings`, and stale-head rejection)
and unified Satin/Metal PBR offscreen + `MTKView` renderer (`RoomArchVizRenderer`,
`RoomArchVizViewportView`, `ArchVizTextureLibrary`, `ArchVizImageAnalysis`,
`RoomArchVizShaders.metal`), while preserving strict Satin import isolation inside
`RoomSatinRendererAdapter.swift` and zero external dependencies in `RoomScanCore`.
Added comprehensive offscreen pixel-verified XCTest coverage (`RoomArchVizOffscreenRenderTests.swift`)
for `VAL-RENDER-008`, `VAL-RENDER-009`, `VAL-RENDER-010`, `VAL-RENDER-011`,
`VAL-RENDER-012`, `VAL-RENDER-035`, negative pixel controls, shared snapshot identity,
and typed fault translation across shader, texture, pipeline, acceleration-structure,
allocation, command-buffer, cancellation, and image-writer failures.

Evidence root: `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m3-unified-pbr-viewport-evidence/`.

| Tier | Command | Exit | Result |
| --- | --- | ---: | --- |
| Static / dependency isolation | `python3 -B Scripts/verify_archviz_dependencies.py` | 0 | Passed (`ArchViz dependency verification passed`; `import Satin` remains isolated to `RoomSatinRendererAdapter.swift`) |
| Static / scaffold gate | `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | Passed (`static structure passed`) |
| Static / Python verifier suite | `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | Passed (205 tests, `OK`) |
| Unsigned generic iOS arm64 build | `xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath .../m3-pbr-unsigned-derived CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build` | 0 | `** BUILD SUCCEEDED **` (Swift, C++, and `RoomArchVizShaders.metal` compiled cleanly for arm64 iOS) |
| Focused iPhone Simulator Metal XCTest (Metal API Validation enabled) | `TEST_RUNNER_METAL_DEVICE_WRAPPER_TYPE=1 TEST_RUNNER_ARCHVIZ_RENDER_EVIDENCE_DIR=... xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -destination 'platform=iOS Simulator,id=B6BA41DF-228F-4FF6-B7C4-98176EAB7B1E' -derivedDataPath .../m3-pbr-sim-derived -only-testing:RoomScanStudioTests/RoomArchVizOffscreenRenderTests -only-testing:RoomScanStudioTests/ArchVizDependencyAdapterTests -parallel-testing-enabled NO -collect-test-diagnostics never CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO test` | 0 | `** TEST SUCCEEDED **` (13/13 tests passed: 4/4 `ArchVizDependencyAdapterTests`, 9/9 `RoomArchVizOffscreenRenderTests`, zero Metal API validation errors) |

Key decoded Simulator-Metal pixel evidence (`Apple iOS simulator GPU`, `Metal API Validation Enabled`):
- `VAL-RENDER-008`: `meanLinearLuminance = 0.549`, `luminanceStandardDeviation = 0.269`, `distinctQuantizedRGBCount = 21,744`, `validFiniteRatio = 1.0`, `commandBufferStatus = 4 (.completed)`, 0 Metal validation errors.
- `VAL-RENDER-009`: transmission changed `92.9%` of storefront glass mask (`>0.03` RGB distance); emissive sign changed `99.7%` of sign mask and raised surrounding wall luminance `0.090 -> 0.937` (`100%` of wall mask changed).
- `VAL-RENDER-010`: repeat MAE `0.000`; IBL HDRI/rotation changed `84.7%`; directional sun shadow ON vs OFF changed `15.7%` of floor/shadow mask; AgX vs ACES changed `95.7%`.
- `VAL-RENDER-011`: two-point vertical correction reduced column edge drift from `95.09 px/1000 px` and `95.10 px/1000 px` down to `0.00215 px/1000 px` and `0.00003 px/1000 px` (threshold `<= 1.0 px/1000 px`) while preserving camera position, target, and scene/head identity.
- `VAL-RENDER-012`: ghost underlay opacity MAE increased strictly monotonically (`0.041` at 0.15, `0.101` at 0.50, `0.179` at 1.00), outside-mask MAE `0.000`, and `.offlineFinalRender` vs no-ghost MAE `0.000`.
- `VAL-RENDER-035`: recessed 2x4 area troffer raised controlled receiver luminance `0.0069 -> 0.265` (`100%` of receiver mask) and produced a soft nonbinary penumbra with `27` distinct intermediate luminance levels (`78.9%` of shadow transition region).

Limitations: Simulator-Metal offscreen tests verify visual, shader, material, shadow, two-point, ghost, and typed fault correctness only and make no physical-device GPU performance claim. Full iPhone + iPad scheme runs remain part of the milestone validation gate. Temporary DerivedData caches under `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/` were removed after verification (~10 GiB raw disk free retained).

### 2026-12-12 | Milestone 3 `m3-xatlas-uv-cache` validated xatlas UV1 generation and canonical UV/bake cache identity

Implemented vendor-neutral canonical UV and bake cache identity contracts and
validated in-memory artifact caching in `RoomScanCore`
(`RoomArchVizCacheIdentity.swift`, `RoomArchVizCacheIdentityTests.swift`) while
keeping `RoomScanCore` completely dependency-free. Hardened the C++/Swift xatlas
adapter (`RoomXAtlasBridge.h`, `RoomXAtlasBridge.cpp`,
`ArchVizRenderContracts.swift`, `RoomXAtlasUVAdapter.swift`) with pre-xatlas
input validation (empty, count mismatch, non-multiple-of-3/out-of-range indices,
non-finite positions/normals/tangents/UV0, invalid submeshes, and
degenerate/zero-area/collinear triangles in both Double and Float32), single-atlas
enforcement (`atlasCount == 1`), unmapped chart rejection, and canonical
input/settings/cache/artifact digests. Added independent 2D UV1 chart validation
(bounds, source position/UV0 preservation within `1e-6`, positive UV area, exact
SAT penetration + Sutherland-Hodgman overlap area check allowing shared boundary
edges within `1e-5`), CoreGraphics 1024x1024 UV chart PNG visualization
(`ArchVizUVValidation.swift`), and an atomic symlink-rejecting disk+memory
fail-closed UV cache service with `ArchVizRenderSnapshot`-integrated bake cache
identity derivation (`ArchVizUVCacheService.swift`,
`RoomArchVizUVCacheTests.swift`).

Evidence root: `/Users/philipnora/room-scanner/room-scanner-archviz-readiness/m3-xatlas-uv-cache/`.

| Tier | Command | Exit | Result |
| --- | --- | ---: | --- |
| Static / dependency isolation | `python3 -B Scripts/verify_archviz_dependencies.py` | 0 | Passed (`ArchViz dependency verification passed`; xatlas/Satin boundaries preserved) |
| Static / scaffold gate | `python3 -B Scripts/verify_xcode_scaffold.py` | 0 | Passed (`static structure passed`, 304.3s) |
| Static / Python verifier suite | `python3 -B -m unittest discover -s Scripts -p 'test_*.py'` | 0 | Passed (205 tests in 90.4s, `OK`) |
| Static / guide check | `python3 -B Scripts/verify_agent_guides.py` | 0 | Passed (9 tracked guides, 0 findings) |
| macOS Core tests (focused) | `swift test --filter RoomArchVizCacheIdentityTests` | 0 | Passed (4/4 tests in 0.10s; determinism, order/UI invariance, mutation matrix, validated cache corruption refusal) |
| macOS Core tests (full + serial timing rerun) | `swift test --parallel` followed by `swift test --filter 'RoomMeshFrameAnalysisTests\|RoomArchVizCacheIdentityTests'` | 1 / 0 | 1,641/1,643 passed under 8-core `--parallel` contention (only 2 pre-existing CPU-timing assertions in `RoomMeshFrameAnalysisTests` tripped); serial rerun passed 14/14 (`0.406s < 0.6s`, `0.502s < 1.0s`, `RoomArchVizCacheIdentityTests` 4/4) |
| Unsigned generic iOS arm64 build | `xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath .../m3-xatlas-uv-cache/unsigned-derived CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build` | 0 | `** BUILD SUCCEEDED **` (0 warnings across all touched files) |
| Focused iPhone Simulator XCTest | `xcodebuild -project RoomScanStudio.xcodeproj -scheme RoomScanStudio -destination 'platform=iOS Simulator,id=B6BA41DF-228F-4FF6-B7C4-98176EAB7B1E' -derivedDataPath .../m3-xatlas-uv-cache/sim-derived -resultBundlePath .../m3-xatlas-uv-cache/focused-result.xcresult -only-testing:RoomScanStudioTests/RoomArchVizUVCacheTests -only-testing:RoomScanStudioTests/ArchVizDependencyAdapterTests -parallel-testing-enabled NO -collect-test-diagnostics never CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO test` | 0 | `** TEST SUCCEEDED **` (8/8 tests passed: 4/4 `ArchVizDependencyAdapterTests`, 4/4 `RoomArchVizUVCacheTests`, 0 warnings in touched files) |

Key `VAL-RENDER-014` / `015` / `016` evidence (`focused-result.xcresult`, exported under `attachments/`):
- `VAL-RENDER-014`: All 35 Milestone 2 static shell and millwork meshes (`452` triangles, `904` vertices, `214` charts) passed independent UV1 validation (`invalidCount = 0`, `maxPositionError = 0`, `maxUV0Error = 0`, `overlapPairCount = 0`, `maxObservedOverlapPenetration = 2.22e-16`, `minTriangleUVArea = 0.000819`, normalized UV1 bounds `[0.000797, 0.999203] x [0.000632, 0.999368]`). Independent checker negative controls rejected overlapping triangles, out-of-bounds/non-finite UV1, zero-area UV1, and mutated source position/UV0 while accepting shared boundary edges. Visually inspected 1024x1024 UV1 chart PNG attachments (`wall.south` and `fix.rx.consult.consultationDesk.counterTop.0`).
- `VAL-RENDER-015`: Empty, zero-area/collinear, non-finite position/normal/tangent/UV0, out-of-range/non-multiple-of-3 indices, mismatched attribute lengths, invalid submesh partitions, wrapper addMesh/generate/empty/null/multi-atlas/allocation faults, and cache-promotion allocation faults all returned typed `ArchVizRenderFault` errors and left both memory and disk cache state digests strictly unchanged.
- `VAL-RENDER-016`: Canonical UV and bake cache identities remained identical across mesh/material/light reordering and camera/selection/ghost/tone-map/UI changes, invalidated on every relevant geometry, UV1, material, light/environment, resolution, xatlas, and baker mutation, served verified memory and disk cache hits without re-invoking xatlas, and refused corrupted memory or disk entries.

Limitations: Simulator tests do not establish physical-device performance or full iPhone + iPad scheme closure (full cross-device schemes run at the milestone validation gate). Disposable `sim-derived` and `unsigned-derived` directories were removed after verification, retaining `focused-result.xcresult` and exported attachments (~9.3 GiB raw disk free on `/`).
