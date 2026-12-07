import Foundation
import XCTest
@testable import RoomScanCore

/// Independent exact rotated-frame oracle for accessible Rx counter rear parts (VAL-CORE-018, VAL-CORE-019).
///
/// Evaluates all rotated plane distances, triangle areas, and closed-solid 3D volumes in self-contained
/// arbitrary-precision dyadic integer arithmetic, completely independent of `RoomClearanceExactArithmetic` and
/// `RoomPharmacyRxRearRealization`.
enum RoomPharmacyRxRotatedRearOracle {
    typealias Part = RoomPharmacyAssemblyPart
    typealias Envelope = RoomPharmacyAssemblyTestSupport.Envelope

    struct Placement: CustomStringConvertible {
        let x: Double
        let z: Double
        let rotationRadians: Double

        var description: String {
            "(x: \(x), z: \(z), rot: \(rotationRadians))"
        }
    }

    struct Realized {
        let name: String
        let leftKneeMoved: Bool
        let rightKneeMoved: Bool
        let leftRearSteps: Int
        let rightRearSteps: Int
        let leftKneeDom: Double
        let rightKneeDom: Double
        let leftRearDom: Double
        let rightRearDom: Double
    }

    // MARK: - Independent exact arbitrary-precision dyadic arithmetic

    /// Exact dyadic rational `sign * magnitude * 2^exponent` built directly from IEEE-754 Double bit patterns.
    struct ExactDyadic: Equatable, Comparable {
        /// Little-endian base-2^64 unsigned magnitude. Empty iff value is zero.
        var limbs: [UInt64]
        var negative: Bool
        var exponent: Int

        static let zero = ExactDyadic(limbs: [], negative: false, exponent: 0)

        init(limbs: [UInt64], negative: Bool, exponent: Int) {
            var trimmed = limbs
            while trimmed.last == 0 { trimmed.removeLast() }
            guard !trimmed.isEmpty else {
                self.limbs = []
                self.negative = false
                self.exponent = 0
                return
            }
            // Strip trailing zero words and bits so canonical form stays compact and unique.
            var zeroWords = 0
            while zeroWords < trimmed.count && trimmed[zeroWords] == 0 {
                zeroWords += 1
            }
            if zeroWords > 0 {
                trimmed.removeFirst(zeroWords)
            }
            let tz = trimmed[0].trailingZeroBitCount
            if tz > 0 {
                var shifted = [UInt64](repeating: 0, count: trimmed.count)
                for i in 0..<trimmed.count {
                    let lo = trimmed[i] >> tz
                    let hi = (i + 1 < trimmed.count) ? (trimmed[i + 1] << (64 - tz)) : 0
                    shifted[i] = lo | hi
                }
                while shifted.last == 0 { shifted.removeLast() }
                trimmed = shifted
            }
            self.limbs = trimmed
            self.negative = negative
            self.exponent = exponent + zeroWords * 64 + tz
        }

        init(_ value: Double) {
            precondition(value.isFinite, "ExactDyadic requires finite Double")
            if value == 0 {
                self = .zero
                return
            }
            let bits = value.bitPattern
            let neg = (bits >> 63) != 0
            let rawExp = Int((bits >> 52) & 0x7FF)
            let frac = bits & 0x000F_FFFF_FFFF_FFFF
            if rawExp == 0 {
                self.init(limbs: [frac], negative: neg, exponent: -1074)
            } else {
                self.init(limbs: [(UInt64(1) << 52) | frac], negative: neg, exponent: rawExp - 1075)
            }
        }

        var sign: Int {
            limbs.isEmpty ? 0 : (negative ? -1 : 1)
        }

        static prefix func - (value: ExactDyadic) -> ExactDyadic {
            guard !value.limbs.isEmpty else { return .zero }
            return ExactDyadic(limbs: value.limbs, negative: !value.negative, exponent: value.exponent)
        }

        static func + (lhs: ExactDyadic, rhs: ExactDyadic) -> ExactDyadic {
            if lhs.limbs.isEmpty { return rhs }
            if rhs.limbs.isEmpty { return lhs }
            let baseExp = min(lhs.exponent, rhs.exponent)
            let a = shiftLeft(lhs.limbs, by: lhs.exponent - baseExp)
            let b = shiftLeft(rhs.limbs, by: rhs.exponent - baseExp)
            if lhs.negative == rhs.negative {
                return ExactDyadic(limbs: addUnsigned(a, b), negative: lhs.negative, exponent: baseExp)
            }
            let cmp = compareUnsigned(a, b)
            if cmp == 0 { return .zero }
            if cmp > 0 {
                return ExactDyadic(limbs: subUnsigned(a, b), negative: lhs.negative, exponent: baseExp)
            } else {
                return ExactDyadic(limbs: subUnsigned(b, a), negative: rhs.negative, exponent: baseExp)
            }
        }

        static func - (lhs: ExactDyadic, rhs: ExactDyadic) -> ExactDyadic {
            lhs + (-rhs)
        }

        static func * (lhs: ExactDyadic, rhs: ExactDyadic) -> ExactDyadic {
            if lhs.limbs.isEmpty || rhs.limbs.isEmpty { return .zero }
            return ExactDyadic(
                limbs: mulUnsigned(lhs.limbs, rhs.limbs),
                negative: lhs.negative != rhs.negative,
                exponent: lhs.exponent + rhs.exponent
            )
        }

        static func < (lhs: ExactDyadic, rhs: ExactDyadic) -> Bool {
            (lhs - rhs).sign < 0
        }

        private static func shiftLeft(_ limbs: [UInt64], by bits: Int) -> [UInt64] {
            if bits == 0 || limbs.isEmpty { return limbs }
            let wordShift = bits / 64
            let bitShift = bits % 64
            var out = [UInt64](repeating: 0, count: wordShift + limbs.count + (bitShift > 0 ? 1 : 0))
            if bitShift == 0 {
                for i in 0..<limbs.count { out[i + wordShift] = limbs[i] }
            } else {
                var carry: UInt64 = 0
                for i in 0..<limbs.count {
                    let v = limbs[i]
                    out[i + wordShift] = (v << bitShift) | carry
                    carry = v >> (64 - bitShift)
                }
                out[wordShift + limbs.count] = carry
            }
            while out.last == 0 { out.removeLast() }
            return out
        }

        private static func compareUnsigned(_ a: [UInt64], _ b: [UInt64]) -> Int {
            if a.count != b.count { return a.count < b.count ? -1 : 1 }
            for i in stride(from: a.count - 1, through: 0, by: -1) {
                if a[i] != b[i] { return a[i] < b[i] ? -1 : 1 }
            }
            return 0
        }

        private static func addUnsigned(_ a: [UInt64], _ b: [UInt64]) -> [UInt64] {
            let n = max(a.count, b.count)
            var out = [UInt64](repeating: 0, count: n)
            var carry: UInt64 = 0
            for i in 0..<n {
                let av = i < a.count ? a[i] : 0
                let bv = i < b.count ? b[i] : 0
                let (s1, o1) = av.addingReportingOverflow(bv)
                let (s2, o2) = s1.addingReportingOverflow(carry)
                out[i] = s2
                carry = (o1 ? 1 : 0) + (o2 ? 1 : 0)
            }
            if carry > 0 { out.append(carry) }
            return out
        }

        private static func subUnsigned(_ a: [UInt64], _ b: [UInt64]) -> [UInt64] {
            var out = [UInt64](repeating: 0, count: a.count)
            var borrow: UInt64 = 0
            for i in 0..<a.count {
                let av = a[i]
                let bv = i < b.count ? b[i] : 0
                let (d1, o1) = av.subtractingReportingOverflow(bv)
                let (d2, o2) = d1.subtractingReportingOverflow(borrow)
                out[i] = d2
                borrow = (o1 ? 1 : 0) + (o2 ? 1 : 0)
            }
            while out.last == 0 { out.removeLast() }
            return out
        }

        private static func mulUnsigned(_ a: [UInt64], _ b: [UInt64]) -> [UInt64] {
            var out = [UInt64](repeating: 0, count: a.count + b.count)
            for i in 0..<a.count {
                var carry: UInt64 = 0
                for j in 0..<b.count {
                    let (hi, lo) = a[i].multipliedFullWidth(by: b[j])
                    let (s1, o1) = out[i + j].addingReportingOverflow(lo)
                    let (s2, o2) = s1.addingReportingOverflow(carry)
                    out[i + j] = s2
                    carry = hi &+ (o1 ? 1 : 0) &+ (o2 ? 1 : 0)
                }
                out[i + b.count] = out[i + b.count] &+ carry
            }
            while out.last == 0 { out.removeLast() }
            return out
        }
    }

    // MARK: - Independent exact welded closed-solid & positive-volume verifier

    private struct WeldKey: Hashable {
        let x: UInt64
        let y: UInt64
        let z: UInt64

        init(_ p: SIMD3<Double>) {
            self.x = (p.x == 0 ? 0.0 : p.x).bitPattern
            self.y = (p.y == 0 ? 0.0 : p.y).bitPattern
            self.z = (p.z == 0 ? 0.0 : p.z).bitPattern
        }
    }

    private struct EdgeKey: Hashable {
        let a: Int
        let b: Int
    }

    fileprivate struct ExactVec3 {
        let x: ExactDyadic
        let y: ExactDyadic
        let z: ExactDyadic

        static func - (lhs: ExactVec3, rhs: ExactVec3) -> ExactVec3 {
            ExactVec3(x: lhs.x - rhs.x, y: lhs.y - rhs.y, z: lhs.z - rhs.z)
        }

        func cross(_ other: ExactVec3) -> ExactVec3 {
            ExactVec3(
                x: y * other.z - z * other.y,
                y: z * other.x - x * other.z,
                z: x * other.y - y * other.x
            )
        }

        func dot(_ other: ExactVec3) -> ExactDyadic {
            x * other.x + y * other.y + z * other.z
        }

        var isZero: Bool {
            x.sign == 0 && y.sign == 0 && z.sign == 0
        }
    }

    /// Verifies each mesh is a closed, 2-manifold, outward-oriented positive-volume solid with zero degenerate
    /// triangles using exact arbitrary-precision dyadic integer arithmetic (independent of `RoomNeutralMeshValidator`).
    static func independentClosedOutwardFailures(_ meshes: [RoomNeutralMesh]) -> [String] {
        var problems: [String] = []
        for mesh in meshes {
            guard !mesh.positions.isEmpty, !mesh.indices.isEmpty, mesh.indices.count % 3 == 0 else {
                problems.append("\(mesh.name): empty or malformed triangles")
                continue
            }
            var weldMap: [WeldKey: Int] = [:]
            var weldedPoints: [SIMD3<Double>] = []
            var vertexToWelded = [Int](repeating: 0, count: mesh.positions.count)
            for (index, position) in mesh.positions.enumerated() {
                let key = WeldKey(position)
                if let existing = weldMap[key] {
                    vertexToWelded[index] = existing
                } else {
                    let next = weldedPoints.count
                    weldMap[key] = next
                    weldedPoints.append(position)
                    vertexToWelded[index] = next
                }
            }
            let exactPoints = weldedPoints.map {
                ExactVec3(x: ExactDyadic($0.x), y: ExactDyadic($0.y), z: ExactDyadic($0.z))
            }
            let anchor = exactPoints[0]
            let shifted = exactPoints.map { $0 - anchor }

            var edgeCounts: [EdgeKey: Int] = [:]
            var vol6 = ExactDyadic.zero
            var degenerateCount = 0

            for t in stride(from: 0, to: mesh.indices.count, by: 3) {
                let i0 = Int(mesh.indices[t])
                let i1 = Int(mesh.indices[t + 1])
                let i2 = Int(mesh.indices[t + 2])
                guard i0 < mesh.positions.count, i1 < mesh.positions.count, i2 < mesh.positions.count else {
                    problems.append("\(mesh.name): out-of-range triangle index")
                    continue
                }
                let w0 = vertexToWelded[i0]
                let w1 = vertexToWelded[i1]
                let w2 = vertexToWelded[i2]
                if w0 == w1 || w1 == w2 || w2 == w0 {
                    degenerateCount += 1
                    continue
                }
                let p0 = shifted[w0]
                let p1 = shifted[w1]
                let p2 = shifted[w2]
                if (p1 - p0).cross(p2 - p0).isZero {
                    degenerateCount += 1
                }
                vol6 = vol6 + p0.dot(p1.cross(p2))
                edgeCounts[EdgeKey(a: w0, b: w1), default: 0] += 1
                edgeCounts[EdgeKey(a: w1, b: w2), default: 0] += 1
                edgeCounts[EdgeKey(a: w2, b: w0), default: 0] += 1
            }

            if degenerateCount > 0 {
                problems.append("\(mesh.name): \(degenerateCount) degenerate triangles (exact dyadic)")
            }
            var boundaryOrNonManifold = 0
            for (edge, count) in edgeCounts {
                let reverse = edgeCounts[EdgeKey(a: edge.b, b: edge.a), default: 0]
                if count != 1 || reverse != 1 {
                    boundaryOrNonManifold += 1
                }
            }
            if boundaryOrNonManifold > 0 {
                problems.append("\(mesh.name): \(boundaryOrNonManifold) boundary/non-manifold half-edges")
            }
            if vol6.sign <= 0 {
                problems.append("\(mesh.name): non-positive exact dyadic volume (sign=\(vol6.sign))")
            }
        }
        return problems
    }

    // MARK: - Rotated-frame exact rear plane & step helpers

    private struct PlanPoint: Hashable {
        let x: Double
        let z: Double

        var key: PlanKey { PlanKey(x: x, z: z) }
    }

    private struct PlanKey: Hashable {
        let x: UInt64
        let z: UInt64

        init(x: Double, z: Double) {
            self.x = (x == 0 ? 0.0 : x).bitPattern
            self.z = (z == 0 ? 0.0 : z).bitPattern
        }
    }

    private struct RotatedFrame {
        let ox: Double
        let oz: Double
        let c: Double
        let s: Double
        let domZ: Bool
        let positiveRear: Bool
        let exactOx: ExactDyadic
        let exactOz: ExactDyadic
        let exactC: ExactDyadic
        let exactS: ExactDyadic
        let exactNorm2: ExactDyadic

        init(_ placement: Placement) {
            self.ox = placement.x
            self.oz = placement.z
            let cosVal = cos(placement.rotationRadians)
            let sinVal = sin(placement.rotationRadians)
            self.c = cosVal
            self.s = sinVal
            self.domZ = abs(cosVal) >= abs(sinVal)
            self.positiveRear = domZ ? (cosVal > 0) : (sinVal > 0)
            self.exactOx = ExactDyadic(ox)
            self.exactOz = ExactDyadic(oz)
            self.exactC = ExactDyadic(cosVal)
            self.exactS = ExactDyadic(sinVal)
            self.exactNorm2 = exactC * exactC + exactS * exactS
        }

        func placeNearest(x: Double, z: Double) -> PlanPoint {
            PlanPoint(x: x * c + z * s + ox, z: -x * s + z * c + oz)
        }

        func dom(_ p: PlanPoint) -> Double { domZ ? p.z : p.x }
        func nonDom(_ p: PlanPoint) -> Double { domZ ? p.x : p.z }

        func stepRear(_ p: PlanPoint) -> PlanPoint {
            if domZ {
                return PlanPoint(x: p.x, z: positiveRear ? p.z.nextUp : p.z.nextDown)
            } else {
                return PlanPoint(x: positiveRear ? p.x.nextUp : p.x.nextDown, z: p.z)
            }
        }

        func stepForward(_ p: PlanPoint) -> PlanPoint {
            if domZ {
                return PlanPoint(x: p.x, z: positiveRear ? p.z.nextDown : p.z.nextUp)
            } else {
                return PlanPoint(x: positiveRear ? p.x.nextDown : p.x.nextUp, z: p.z)
            }
        }

        func isAtOrBehind(_ a: PlanPoint, _ b: PlanPoint) -> Bool {
            positiveRear ? (dom(a) >= dom(b)) : (dom(a) <= dom(b))
        }

        func stepsRearward(from start: PlanPoint, to end: PlanPoint) -> Int {
            var steps = 0
            var value = dom(start)
            let target = dom(end)
            if positiveRear {
                while value < target && steps < 64 {
                    value = value.nextUp
                    steps += 1
                }
            } else {
                while value > target && steps < 64 {
                    value = value.nextDown
                    steps += 1
                }
            }
            return steps
        }

        /// Exact rotated local-Z projection `W(X, Z) = s*(X - ox) + c*(Z - oz)`.
        func exactW(_ p: PlanPoint) -> ExactDyadic {
            exactS * (ExactDyadic(p.x) - exactOx) + exactC * (ExactDyadic(p.z) - exactOz)
        }

        /// Exact rotated local-X projection `U(X, Z) = c*(X - ox) - s*(Z - oz)`.
        func exactU(_ p: PlanPoint) -> ExactDyadic {
            exactC * (ExactDyadic(p.x) - exactOx) - exactS * (ExactDyadic(p.z) - exactOz)
        }

        /// Exact signed distance along local +Z from plane `z = z0`, scaled by `c^2 + s^2 > 0`.
        func exactSignedDepth(_ p: PlanPoint, from localZ: Double) -> ExactDyadic {
            exactW(p) - exactNorm2 * ExactDyadic(localZ)
        }

        /// Exact 2D Y-component of `(b - a) x (c - a)` (positive for outward +Y top triangles `(KL, BL, BR)` and `(KL, BR, KR)`).
        static func exactCrossY(_ a: PlanPoint, _ b: PlanPoint, _ c: PlanPoint) -> ExactDyadic {
            let abx = ExactDyadic(b.x) - ExactDyadic(a.x)
            let abz = ExactDyadic(b.z) - ExactDyadic(a.z)
            let acx = ExactDyadic(c.x) - ExactDyadic(a.x)
            let acz = ExactDyadic(c.z) - ExactDyadic(a.z)
            return abz * acx - abx * acz
        }
    }

    // MARK: - Public assertion entry point

    static func fixture(_ variant: RoomPharmacyRxCounterVariant, at placement: Placement) throws -> RoomPlacedFixture {
        try RoomPlacedFixture(
            id: RoomPharmacyFixtureTestSupport.identifier("fixture.rx.rotated"),
            fixtureID: .rxCounter,
            placement: RoomPlacedFixturePlacement(
                center: RoomArchitecturalPlanPoint(x: placement.x, z: placement.z),
                elevationMeters: 0,
                rotationRadians: placement.rotationRadians
            ),
            variant: .rxCounter(variant),
            materialAssignments: RoomPharmacyFixtureTestSupport.assignments(for: .rxCounter, material: "mat.wall.paint")
        )
    }

    /// Independently certifies every rear part, full counter closedness & positive volume, exact rotated knee-void
    /// conservatism, exact minimal rearward displacement, open rotated retrieval channel, and declared accessible top
    /// height & width across arbitrary legal rotations.
    @discardableResult
    static func assertRealRotatedRear(
        _ variant: RoomPharmacyRxCounterVariant,
        at placements: [Placement],
        rearCount: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> [[Realized]] {
        let originFixture = try fixture(variant, at: Placement(x: 0, z: 0, rotationRadians: 0))
        let local = try RoomPharmacyFixtureAssembly.parts(for: originFixture)
        let localRearBoxes = RoomPharmacyRxRearOracle.localRear(local, variant)
        XCTAssertEqual(localRearBoxes.count, rearCount, "rear parts at the origin", file: file, line: line)

        let depth = variant.depthMeters
        let front = -depth / 2
        let back = depth / 2
        let section = variant.accessibleSection
        let kneeBack = front + section.kneeClearanceDepthMeters
        let left = section.startMeters - variant.runLengthMeters / 2
        let right = left + section.widthMeters

        var allRealized: [[Realized]] = []

        for placement in placements {
            let frame = RotatedFrame(placement)
            let placedFixture = try fixture(variant, at: placement)
            let placed = try RoomPharmacyFixtureAssembly.parts(for: placedFixture)
            XCTAssertEqual(placed.count, local.count, "no part omitted in assembly at \(placement)", file: file, line: line)

            let scene = try RoomArchitecturalSceneFixtures.pharmacyBay(fixtures: [placedFixture])
            let generated = try RoomNeutralSceneGenerator.generate(scene).meshes.map(\.mesh)
                .filter { $0.name.hasPrefix("fixture.rx.rotated.") }
            XCTAssertEqual(generated.count, local.count, "no part omitted in scene generation at \(placement)", file: file, line: line)
            XCTAssertEqual(
                generated.map(\.name).sorted(),
                placed.map(\.mesh.name).sorted(),
                "generated mesh inventory matches placed assembly at \(placement)",
                file: file,
                line: line
            )
            XCTAssertEqual(
                independentClosedOutwardFailures(generated),
                [],
                "independent exact dyadic closed outward solids at \(placement)",
                file: file,
                line: line
            )
            XCTAssertEqual(
                RoomPharmacyRxCounterOracle.closedOutwardFailures(generated),
                [],
                "neutral validator closed outward solids at \(placement)",
                file: file,
                line: line
            )

            // Match each local rear box to its placed & generated solid and run exact rotated-frame checks.
            let rearParts = placed.filter {
                $0.component == .accessibleSection && ($0.materialSlot == .frame || $0.materialSlot == .accessibleTop)
            }
            var realizedForPlacement: [Realized] = []
            for localBox in localRearBoxes {
                let matching = rearParts.filter { part in
                    let ys = part.mesh.positions.map(\.y)
                    guard let loY = ys.min(), let hiY = ys.max() else { return false }
                    return loY == localBox.lo.y && hiY == localBox.hi.y
                        && (part.mesh.positions.allSatisfy { frame.exactSignedDepth(PlanPoint(x: $0.x, z: $0.z), from: front).sign > 0 })
                }
                XCTAssertEqual(matching.count, 1, "expected 1 rear solid for \(localBox) at \(placement)", file: file, line: line)
                guard let part = matching.first else { continue }

                // Verify generated mesh matches the exact placed rear vertices.
                guard let generatedMesh = generated.first(where: { $0.name == part.mesh.name }) else {
                    XCTFail("missing generated mesh \(part.mesh.name) at \(placement)", file: file, line: line)
                    continue
                }
                XCTAssertEqual(
                    generatedMesh.positions,
                    part.mesh.positions,
                    "generated rear vertices match placed assembly for \(part.mesh.name) at \(placement)",
                    file: file,
                    line: line
                )

                // Extract unique plan corners and verify clean 8-vertex prism structure.
                var planByKey: [PlanKey: PlanPoint] = [:]
                var ysByPlan: [PlanKey: Set<UInt64>] = [:]
                for p in part.mesh.positions {
                    let pt = PlanPoint(x: p.x, z: p.z)
                    planByKey[pt.key] = pt
                    ysByPlan[pt.key, default: []].insert((p.y == 0 ? 0.0 : p.y).bitPattern)
                }
                XCTAssertEqual(planByKey.count, 4, "\(part.mesh.name) has 4 distinct plan corners at \(placement)", file: file, line: line)
                for (_, ys) in ysByPlan {
                    XCTAssertEqual(
                        ys,
                        [(localBox.lo.y == 0 ? 0.0 : localBox.lo.y).bitPattern, (localBox.hi.y == 0 ? 0.0 : localBox.hi.y).bitPattern],
                        "\(part.mesh.name) keeps exact vertical bounds at \(placement)",
                        file: file,
                        line: line
                    )
                }
                let corners = Array(planByKey.values)
                let kl0 = frame.placeNearest(x: localBox.lo.x, z: localBox.lo.z)
                let kr0 = frame.placeNearest(x: localBox.hi.x, z: localBox.lo.z)
                let bl0 = frame.placeNearest(x: localBox.lo.x, z: localBox.hi.z)
                let br0 = frame.placeNearest(x: localBox.hi.x, z: localBox.hi.z)

                guard let (kl, bl) = matchEndCorners(corners: corners, knee0: kl0, rear0: bl0, frame: frame),
                      let (kr, br) = matchEndCorners(corners: corners, knee0: kr0, rear0: br0, frame: frame) else {
                    XCTFail("could not match 4 rotated corners for \(part.mesh.name) at \(placement)", file: file, line: line)
                    continue
                }

                // 1. Exact knee-side conservatism (zero intrusion into exact rotated knee void).
                XCTAssertGreaterThanOrEqual(
                    frame.exactSignedDepth(kl, from: kneeBack).sign, 0,
                    "\(part.mesh.name) left knee corner enters exact rotated knee void at \(placement)",
                    file: file, line: line
                )
                XCTAssertGreaterThanOrEqual(
                    frame.exactSignedDepth(kr, from: kneeBack).sign, 0,
                    "\(part.mesh.name) right knee corner enters exact rotated knee void at \(placement)",
                    file: file, line: line
                )

                // 2. Tightest conservative knee face (one step forward must strictly enter the knee void).
                XCTAssertLessThan(
                    frame.exactSignedDepth(frame.stepForward(kl), from: kneeBack).sign, 0,
                    "\(part.mesh.name) left knee corner is looser than tightest conservative Double at \(placement)",
                    file: file, line: line
                )
                XCTAssertLessThan(
                    frame.exactSignedDepth(frame.stepForward(kr), from: kneeBack).sign, 0,
                    "\(part.mesh.name) right knee corner is looser than tightest conservative Double at \(placement)",
                    file: file, line: line
                )

                // 3. Realized rear bound (rear face never moves forward of nearest placed rear bound).
                XCTAssertTrue(
                    frame.isAtOrBehind(bl, bl0),
                    "\(part.mesh.name) left rear corner stops short of rear bound at \(placement)",
                    file: file, line: line
                )
                XCTAssertTrue(
                    frame.isAtOrBehind(br, br0),
                    "\(part.mesh.name) right rear corner stops short of rear bound at \(placement)",
                    file: file, line: line
                )

                // 4. Strictly distinct faces and strictly positive outward top/bottom triangles.
                XCTAssertNotEqual(bl.key, kl.key, "\(part.mesh.name) left faces collapsed at \(placement)", file: file, line: line)
                XCTAssertNotEqual(br.key, kr.key, "\(part.mesh.name) right faces collapsed at \(placement)", file: file, line: line)
                XCTAssertGreaterThan(
                    (frame.exactW(bl) - frame.exactW(kl)).sign, 0,
                    "\(part.mesh.name) left rear corner not strictly behind knee corner at \(placement)",
                    file: file, line: line
                )
                XCTAssertGreaterThan(
                    (frame.exactW(br) - frame.exactW(kr)).sign, 0,
                    "\(part.mesh.name) right rear corner not strictly behind knee corner at \(placement)",
                    file: file, line: line
                )
                XCTAssertGreaterThan(
                    RotatedFrame.exactCrossY(kl, bl, br).sign, 0,
                    "\(part.mesh.name) top triangle 1 non-positive at \(placement)",
                    file: file, line: line
                )
                XCTAssertGreaterThan(
                    RotatedFrame.exactCrossY(kl, br, kr).sign, 0,
                    "\(part.mesh.name) top triangle 2 non-positive at \(placement)",
                    file: file, line: line
                )

                // 5. Minimal rearward displacement: if a rear corner moved past its nearest rear bound,
                // stepping it 1 Double step forward must violate at least one geometric requirement.
                if bl.key != bl0.key {
                    let prev = frame.stepForward(bl)
                    let stillValid = frame.isAtOrBehind(prev, bl0)
                        && prev.key != kl.key
                        && (frame.exactW(prev) - frame.exactW(kl)).sign > 0
                        && RotatedFrame.exactCrossY(kl, prev, br).sign > 0
                        && RotatedFrame.exactCrossY(kl, br, kr).sign > 0
                    XCTAssertFalse(
                        stillValid,
                        "\(part.mesh.name) left rear corner displaced more than minimum needed at \(placement)",
                        file: file, line: line
                    )
                }
                if br.key != br0.key {
                    let prev = frame.stepForward(br)
                    let stillValid = frame.isAtOrBehind(prev, br0)
                        && prev.key != kr.key
                        && (frame.exactW(prev) - frame.exactW(kr)).sign > 0
                        && RotatedFrame.exactCrossY(kl, bl, prev).sign > 0
                        && RotatedFrame.exactCrossY(kl, prev, kr).sign > 0
                    XCTAssertFalse(
                        stillValid,
                        "\(part.mesh.name) right rear corner displaced more than minimum needed at \(placement)",
                        file: file, line: line
                    )
                }

                realizedForPlacement.append(
                    Realized(
                        name: part.mesh.name,
                        leftKneeMoved: kl.key != kl0.key,
                        rightKneeMoved: kr.key != kr0.key,
                        leftRearSteps: frame.stepsRearward(from: bl0, to: bl),
                        rightRearSteps: frame.stepsRearward(from: br0, to: br),
                        leftKneeDom: frame.dom(kl),
                        rightKneeDom: frame.dom(kr),
                        leftRearDom: frame.dom(bl),
                        rightRearDom: frame.dom(br)
                    )
                )
            }

            // 6. Exact rotated open knee void check across ALL counter parts.
            XCTAssertEqual(
                rotatedKneeVoidFailures(placed, variant: variant, frame: frame),
                [],
                "open rotated knee void at \(placement)",
                file: file,
                line: line
            )

            // 7. Open rotated storage retrieval channel check across ALL storage bins.
            for storage in RoomPharmacyAssemblyTestSupport.select(placed, component: .underCounterStorage, slot: .interior) {
                XCTAssertTrue(
                    rotatedOpenChannel(storage, among: placed, frame: frame),
                    "open rotated retrieval channel for \(storage.mesh.name) at \(placement)",
                    file: file,
                    line: line
                )
            }

            // 8. Declared accessible top height and rotated local-X span.
            let accessibleTops = RoomPharmacyAssemblyTestSupport.select(placed, component: .accessibleSection, slot: .accessibleTop)
            XCTAssertFalse(accessibleTops.isEmpty, "accessible top exists at \(placement)", file: file, line: line)
            let topYs = accessibleTops.flatMap { $0.mesh.positions.map(\.y) }
            XCTAssertEqual(topYs.max(), section.heightMeters, "declared accessible top height at \(placement)", file: file, line: line)
            let topUs = accessibleTops.flatMap { $0.mesh.positions.map { frame.exactU(PlanPoint(x: $0.x, z: $0.z)) } }
            let expectedLeftU = frame.exactNorm2 * ExactDyadic(left)
            let expectedRightU = frame.exactNorm2 * ExactDyadic(right)
            let uTol = ExactDyadic(1e-12)
            if let minU = topUs.min(), let maxU = topUs.max() {
                XCTAssertLessThanOrEqual(minU - expectedLeftU, uTol, "accessible top starts at declared left at \(placement)", file: file, line: line)
                XCTAssertLessThanOrEqual(expectedLeftU - minU, uTol, "accessible top starts at declared left at \(placement)", file: file, line: line)
                XCTAssertLessThanOrEqual(maxU - expectedRightU, uTol, "accessible top ends at declared right at \(placement)", file: file, line: line)
                XCTAssertLessThanOrEqual(expectedRightU - maxU, uTol, "accessible top ends at declared right at \(placement)", file: file, line: line)
            }

            allRealized.append(realizedForPlacement)
        }

        return allRealized
    }

    private static func matchEndCorners(
        corners: [PlanPoint],
        knee0: PlanPoint,
        rear0: PlanPoint,
        frame: RotatedFrame
    ) -> (knee: PlanPoint, rear: PlanPoint)? {
        let kNonDom = frame.nonDom(knee0)
        let rNonDom = frame.nonDom(rear0)
        if kNonDom == rNonDom {
            let pair = corners.filter { frame.nonDom($0) == kNonDom }
            guard pair.count == 2 else { return nil }
            let sorted = pair.sorted { a, b in
                frame.positiveRear ? (frame.dom(a) < frame.dom(b)) : (frame.dom(a) > frame.dom(b))
            }
            return (sorted[0], sorted[1])
        } else {
            let kMatches = corners.filter { frame.nonDom($0) == kNonDom }
            let rMatches = corners.filter { frame.nonDom($0) == rNonDom }
            guard kMatches.count == 1, rMatches.count == 1 else { return nil }
            return (kMatches[0], rMatches[0])
        }
    }

    private static func rotatedKneeVoidFailures(
        _ placed: [Part],
        variant: RoomPharmacyRxCounterVariant,
        frame: RotatedFrame
    ) -> [String] {
        let section = variant.accessibleSection
        let left = section.startMeters - variant.runLengthMeters / 2
        let right = left + section.widthMeters
        let front = -variant.depthMeters / 2
        let kneeBack = front + section.kneeClearanceDepthMeters

        let uLo = frame.exactNorm2 * ExactDyadic(left)
        let uHi = frame.exactNorm2 * ExactDyadic(right)
        let wLo = frame.exactNorm2 * ExactDyadic(front)
        let wHi = frame.exactNorm2 * ExactDyadic(kneeBack)
        let yLo = ExactDyadic(0)
        let yHi = ExactDyadic(section.kneeClearanceHeightMeters)
        // Side-abutting non-section parts use untouched nearest placement and may sit within 1 ulp (~1e-15 m) of x = left/right
        // under oblique rotation; accessible-section parts use zero-tolerance exact separation.
        let sideTol = ExactDyadic(1e-12)

        var failures: [String] = []
        for part in placed {
            let pts = part.mesh.positions.map { (PlanPoint(x: $0.x, z: $0.z), ExactDyadic($0.y)) }
            guard !pts.isEmpty else { continue }
            let us = pts.map { frame.exactU($0.0) }
            let ws = pts.map { frame.exactW($0.0) }
            let ys = pts.map(\.1)
            let minU = us.min()!, maxU = us.max()!
            let minW = ws.min()!, maxW = ws.max()!
            let minY = ys.min()!, maxY = ys.max()!

            if part.component == .accessibleSection {
                let separated = (maxY <= yLo) || (minY >= yHi) || (maxW <= wLo) || (minW >= wHi) || (maxU <= uLo) || (minU >= uHi)
                if !separated {
                    failures.append("\(part.mesh.name) intrudes into exact rotated knee void")
                }
            } else {
                let separated = (maxY <= yLo) || (minY >= yHi)
                    || (maxW <= wLo) || (minW >= wHi)
                    || (maxU <= uLo + sideTol) || (minU >= uHi - sideTol)
                if !separated {
                    failures.append("\(part.mesh.name) enters rotated knee void")
                }
            }
        }
        return failures
    }

    private static func rotatedOpenChannel(
        _ storage: Part,
        among placed: [Part],
        frame: RotatedFrame
    ) -> Bool {
        let pts = storage.mesh.positions.map { (PlanPoint(x: $0.x, z: $0.z), ExactDyadic($0.y)) }
        guard !pts.isEmpty else { return false }
        let sUs = pts.map { frame.exactU($0.0) }
        let sWs = pts.map { frame.exactW($0.0) }
        let sYs = pts.map(\.1)
        let chULo = sUs.min()!, chUHi = sUs.max()!
        let chYLo = sYs.min()!, chYHi = sYs.max()!
        let chWLo = sWs.max()!
        let chWHi = chWLo + frame.exactNorm2 * ExactDyadic(3.0)
        let sideTol = ExactDyadic(1e-12)

        for other in placed where other.mesh.name != storage.mesh.name {
            let oPts = other.mesh.positions.map { (PlanPoint(x: $0.x, z: $0.z), ExactDyadic($0.y)) }
            guard !oPts.isEmpty else { continue }
            let oUs = oPts.map { frame.exactU($0.0) }
            let oWs = oPts.map { frame.exactW($0.0) }
            let oYs = oPts.map(\.1)
            let overlapsU = oUs.max()! > chULo + sideTol && oUs.min()! < chUHi - sideTol
            let overlapsY = oYs.max()! > chYLo && oYs.min()! < chYHi
            let overlapsW = oWs.max()! > chWLo + sideTol && oWs.min()! < chWHi
            if overlapsU && overlapsY && overlapsW {
                return false
            }
        }
        return true
    }
}
