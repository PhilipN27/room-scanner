import Foundation

/// The world-frame realization of the accessible section's body and top behind the knee (VAL-CORE-018, VAL-CORE-019).
///
/// Placement rotates and translates each local coordinate to the nearest Double. For the user-approved one-ulp and
/// two-ulp rear witnesses (`kneeDepth == depth.nextDown` or `depth.nextDown.nextDown`), nearest rounding can push a
/// knee-side corner forward into the exact rotated knee void or collapse the rear solid onto a single plane. For those
/// approved witnesses only, each rear corner pair takes the tightest conservative Double at or behind the exact rotated
/// knee-back plane, and each rear corner moves rearward from its nearest-placed rear bound by the fewest representable
/// Double steps needed to stay distinct, strictly behind its knee corner, and positive-area across both top/bottom
/// triangles. Every knee and rear selector uses bounded ordered-finite-Double bracketing and binary search with exact
/// monotone predicates and an explicit one-step tightness check. Ordinary, catalog, and deeper counters retain
/// untouched nearest-placed coordinates.
enum RoomPharmacyRxRearRealization {
    private typealias Exact = RoomClearanceExactArithmetic

    /// Order-preserving bijection between finite IEEE-754 Doubles (excluding NaN and ±infinity, unifying `-0.0` and
    /// `+0.0` as `0.0`) and `UInt64` indices `0 ... maxIndex`.
    private enum OrderedFiniteDouble {
        private static let maxFiniteMag: UInt64 = Double.greatestFiniteMagnitude.bitPattern
        static let maxIndex: UInt64 = maxFiniteMag &* 2

        static func index(of value: Double) -> UInt64 {
            precondition(value.isFinite, "OrderedFiniteDouble excludes NaN and infinity")
            if value == 0 {
                return maxFiniteMag
            }
            let bits = value.bitPattern
            if (bits >> 63) == 0 {
                return maxFiniteMag &+ bits
            } else {
                let mag = bits & 0x7FFF_FFFF_FFFF_FFFF
                return maxFiniteMag &- mag
            }
        }

        static func value(at index: UInt64) -> Double {
            precondition(index <= maxIndex, "OrderedFiniteDouble index out of finite range")
            if index == maxFiniteMag {
                return 0.0
            }
            if index > maxFiniteMag {
                return Double(bitPattern: index &- maxFiniteMag)
            } else {
                return Double(bitPattern: 0x8000_0000_0000_0000 | (maxFiniteMag &- index))
            }
        }
    }

    private struct PlanPoint: Equatable {
        let x: Double
        let z: Double
    }

    private struct RotatedFrame {
        let ox: Double
        let oz: Double
        let c: Double
        let s: Double
        let domZ: Bool
        let positiveRear: Bool
        let oxExp: Exact.Expansion
        let ozExp: Exact.Expansion
        let cExp: Exact.Expansion
        let sExp: Exact.Expansion
        let norm2: Exact.Expansion

        init(_ placement: RoomPlacedFixturePlacement) {
            self.ox = placement.center.x
            self.oz = placement.center.z
            let angle = placement.rotationRadians
            let cosVal = cos(angle)
            let sinVal = sin(angle)
            self.c = cosVal
            self.s = sinVal
            self.domZ = abs(cosVal) >= abs(sinVal)
            self.positiveRear = domZ ? (cosVal > 0) : (sinVal > 0)
            self.oxExp = Exact.expansion(ox)
            self.ozExp = Exact.expansion(oz)
            self.cExp = Exact.expansion(cosVal)
            self.sExp = Exact.expansion(sinVal)
            self.norm2 = Exact.sum(Exact.product(cExp, cExp), Exact.product(sExp, sExp))
        }

        func placeNearest(x: Double, z: Double) -> PlanPoint {
            PlanPoint(x: x * c + z * s + ox, z: -x * s + z * c + oz)
        }

        func dom(_ p: PlanPoint) -> Double { domZ ? p.z : p.x }
        func nonDom(_ p: PlanPoint) -> Double { domZ ? p.x : p.z }

        func withDom(_ p: PlanPoint, _ value: Double) -> PlanPoint {
            domZ ? PlanPoint(x: p.x, z: value) : PlanPoint(x: value, z: p.z)
        }

        func rearIndex(of domValue: Double) -> UInt64 {
            let ord = OrderedFiniteDouble.index(of: domValue)
            return positiveRear ? ord : (OrderedFiniteDouble.maxIndex &- ord)
        }

        func domValue(atRearIndex r: UInt64) -> Double {
            let ord = positiveRear ? r : (OrderedFiniteDouble.maxIndex &- r)
            return OrderedFiniteDouble.value(at: ord)
        }

        func point(withNonDomFrom base: PlanPoint, rearIndex r: UInt64) -> PlanPoint {
            withDom(base, domValue(atRearIndex: r))
        }

        func stepForward(_ p: PlanPoint) -> PlanPoint {
            if domZ {
                return PlanPoint(x: p.x, z: positiveRear ? p.z.nextDown : p.z.nextUp)
            } else {
                return PlanPoint(x: positiveRear ? p.x.nextDown : p.x.nextUp, z: p.z)
            }
        }

        /// Exact rotated local-Z projection `W(X, Z) = s*(X - ox) + c*(Z - oz)`.
        func exactW(_ p: PlanPoint) -> Exact.Expansion {
            let dx = Exact.difference(Exact.expansion(p.x), oxExp)
            let dz = Exact.difference(Exact.expansion(p.z), ozExp)
            return Exact.sum(Exact.product(dx, sExp), Exact.product(dz, cExp))
        }

        /// Sign of exact signed distance from plane `z = localZ` along local +Z, scaled by `c^2 + s^2 > 0`.
        func signedDepthSign(_ p: PlanPoint, from targetW: Exact.Expansion) -> Int {
            Exact.sign(Exact.difference(exactW(p), targetW))
        }

        /// Floating-point hint for the dominant coordinate solving `W(p) == targetW` at fixed `other`.
        /// Used strictly as a starting hint for bounded ordered-finite-Double bracketing and binary search.
        func estimateDom(other: Double, targetW: Exact.Expansion, fallback: Double) -> Double {
            let guess: Double
            if domZ {
                let dx = Exact.difference(Exact.expansion(other), oxExp)
                let num = Exact.difference(targetW, Exact.product(dx, sExp))
                guess = oz + Exact.rounded(num) / c
            } else {
                let dz = Exact.difference(Exact.expansion(other), ozExp)
                let num = Exact.difference(targetW, Exact.product(dz, cExp))
                guess = ox + Exact.rounded(num) / s
            }
            return guess.isFinite ? guess : fallback
        }

        /// Finds the smallest finite rear-ordered index `r` in `minIndex...OrderedFiniteDouble.maxIndex`
        /// satisfying monotone `predicate(r)`, using `hintIndex` only as a starting hint for exponential
        /// bracketing followed by binary search, and verifying one-step tightness before returning.
        func firstRearIndex(
            minIndex: UInt64,
            hintIndex: UInt64,
            predicate: (UInt64) -> Bool
        ) -> UInt64 {
            let maxIndex = OrderedFiniteDouble.maxIndex
            let clampedHint = min(max(hintIndex, minIndex), maxIndex)

            let lo: UInt64
            let hi: UInt64

            if predicate(clampedHint) {
                if clampedHint == minIndex {
                    return minIndex
                }
                if !predicate(clampedHint &- 1) {
                    return clampedHint
                }
                var upper = clampedHint &- 1
                var step: UInt64 = 1
                var foundLower: UInt64?
                while upper > minIndex {
                    let candidate = (upper &- minIndex) > step ? (upper &- step) : minIndex
                    if !predicate(candidate) {
                        foundLower = candidate
                        break
                    }
                    upper = candidate
                    if upper == minIndex {
                        return minIndex
                    }
                    step = step <= (UInt64.max / 2) ? (step &* 2) : UInt64.max
                }
                guard let lower = foundLower else {
                    return minIndex
                }
                lo = lower
                hi = upper
            } else {
                var lower = clampedHint
                var step: UInt64 = 1
                var foundUpper: UInt64?
                while lower < maxIndex {
                    let candidate = (maxIndex &- lower) > step ? (lower &+ step) : maxIndex
                    if predicate(candidate) {
                        foundUpper = candidate
                        break
                    }
                    lower = candidate
                    step = step <= (UInt64.max / 2) ? (step &* 2) : UInt64.max
                }
                guard let upper = foundUpper else {
                    preconditionFailure("Monotone rear predicate unsatisfied across all finite Doubles")
                }
                lo = lower
                hi = upper
            }

            var searchLo = lo
            var searchHi = hi
            while searchLo &+ 1 < searchHi {
                let mid = searchLo &+ (searchHi &- searchLo) / 2
                if predicate(mid) {
                    searchHi = mid
                } else {
                    searchLo = mid
                }
            }

            precondition(
                predicate(searchHi) && (searchHi == minIndex || !predicate(searchHi &- 1)),
                "Ordered-finite-Double binary search failed one-step tightness proof"
            )
            return searchHi
        }

        /// Tightest representable point on `p0`'s non-dominant line with `exactW(p) >= targetW`.
        func tightKnee(near p0: PlanPoint, targetW: Exact.Expansion) -> PlanPoint {
            let hintDom = estimateDom(other: nonDom(p0), targetW: targetW, fallback: dom(p0))
            let idx = firstRearIndex(minIndex: 0, hintIndex: rearIndex(of: hintDom)) { r in
                signedDepthSign(point(withNonDomFrom: p0, rearIndex: r), from: targetW) >= 0
            }
            let result = point(withNonDomFrom: p0, rearIndex: idx)
            precondition(
                signedDepthSign(result, from: targetW) >= 0
                    && (idx == 0 || signedDepthSign(stepForward(result), from: targetW) < 0),
                "tightKnee failed exact one-step tightness check"
            )
            return result
        }

        /// Least rearward point on `b0`'s non-dominant line that stays at or behind `b0`, distinct from `k`,
        /// strictly behind `k` along local +Z (`exactW(b) > exactW(k)`), and satisfies monotone `extraConstraint`.
        func minimalRear(
            near b0: PlanPoint,
            behind k: PlanPoint,
            extraConstraint: (PlanPoint) -> Bool = { _ in true }
        ) -> PlanPoint {
            let wK = exactW(k)
            func isValid(_ p: PlanPoint) -> Bool {
                p != k && signedDepthSign(p, from: wK) > 0 && extraConstraint(p)
            }
            if isValid(b0) {
                return b0
            }
            let minIdx = rearIndex(of: dom(b0))
            let hintDom = estimateDom(other: nonDom(b0), targetW: wK, fallback: dom(b0))
            let hintIdx = max(minIdx, rearIndex(of: hintDom))
            let idx = firstRearIndex(minIndex: minIdx, hintIndex: hintIdx) { r in
                isValid(point(withNonDomFrom: b0, rearIndex: r))
            }
            if idx == minIdx {
                return b0
            }
            let result = point(withNonDomFrom: b0, rearIndex: idx)
            precondition(
                isValid(result) && !isValid(stepForward(result)),
                "minimalRear failed exact one-step tightness check"
            )
            return result
        }

        /// Exact sign of the Y-component of `(b - a) x (c - a)` for top/bottom box triangulation.
        static func exactCrossYSign(_ a: PlanPoint, _ b: PlanPoint, _ c: PlanPoint) -> Int {
            let abx = Exact.difference(Exact.expansion(b.x), Exact.expansion(a.x))
            let abz = Exact.difference(Exact.expansion(b.z), Exact.expansion(a.z))
            let acx = Exact.difference(Exact.expansion(c.x), Exact.expansion(a.x))
            let acz = Exact.difference(Exact.expansion(c.z), Exact.expansion(a.z))
            return Exact.sign(Exact.difference(Exact.product(abz, acx), Exact.product(abx, acz)))
        }
    }

    /// Conservative rear realization is limited to the approved one-ulp and two-ulp rear witnesses.
    static func isApprovedRearWitness(_ counter: RoomPharmacyRxCounterVariant) -> Bool {
        let depth = counter.depthMeters
        let kneeDepth = counter.accessibleSection.kneeClearanceDepthMeters
        return kneeDepth == depth.nextDown || kneeDepth == depth.nextDown.nextDown
    }

    static func realize(
        local: [RoomPharmacyAssemblyPart],
        placed: [RoomPharmacyAssemblyPart],
        counter: RoomPharmacyRxCounterVariant,
        placement: RoomPlacedFixturePlacement
    ) throws -> [RoomPharmacyAssemblyPart] {
        guard let interval = RoomPharmacyRxCounterAssembly.rearInterval(counter),
              isApprovedRearWitness(counter) else {
            return placed
        }
        let frame = RotatedFrame(placement)
        let kneeTargetW = Exact.product(frame.norm2, Exact.expansion(interval.kneeBack))

        return try zip(local, placed).map { source, target in
            guard isRear(source, interval) else { return target }
            let xs = source.mesh.positions.map(\.x)
            guard let loX = xs.min(), let hiX = xs.max(), loX < hiX else { return target }

            let kl0 = frame.placeNearest(x: loX, z: interval.kneeBack)
            let kr0 = frame.placeNearest(x: hiX, z: interval.kneeBack)
            let bl0 = frame.placeNearest(x: loX, z: interval.back)
            let br0 = frame.placeNearest(x: hiX, z: interval.back)

            let kl = frame.tightKnee(near: kl0, targetW: kneeTargetW)
            let kr = frame.tightKnee(near: kr0, targetW: kneeTargetW)

            // Guarantee strictly positive outward top/bottom triangles `(KL, BL, BR)` and `(KL, BR, KR)`.
            // `(KL, BR, KR)` depends only on `BR` and is strictly monotone increasing in `BR`'s rear index, so solve
            // `BR` first and then `BL` (given `BR`) via bounded ordered-finite-Double binary search.
            let brCrossSlope = frame.domZ
                ? Exact.sign(Exact.difference(Exact.expansion(kr.x), Exact.expansion(kl.x)))
                : Exact.sign(Exact.difference(Exact.expansion(kl.z), Exact.expansion(kr.z)))
            precondition(
                brCrossSlope != 0 && (brCrossSlope > 0) == frame.positiveRear,
                "exactCrossYSign(kl, br, kr) is not monotone increasing rearward"
            )
            let br = frame.minimalRear(near: br0, behind: kr) { candidate in
                RotatedFrame.exactCrossYSign(kl, candidate, kr) > 0
            }

            let blCrossSlope = frame.domZ
                ? Exact.sign(Exact.difference(Exact.expansion(br.x), Exact.expansion(kl.x)))
                : Exact.sign(Exact.difference(Exact.expansion(kl.z), Exact.expansion(br.z)))
            precondition(
                blCrossSlope != 0 && (blCrossSlope > 0) == frame.positiveRear,
                "exactCrossYSign(kl, bl, br) is not monotone increasing rearward"
            )
            let bl = frame.minimalRear(near: bl0, behind: kl) { candidate in
                RotatedFrame.exactCrossYSign(kl, candidate, br) > 0
            }

            if kl == kl0, kr == kr0, bl == bl0, br == br0 {
                return target
            }

            var positions = target.mesh.positions
            for index in positions.indices {
                let localPos = source.mesh.positions[index]
                let isLeft = localPos.x == loX
                let isKnee = localPos.z == interval.kneeBack
                let realized: PlanPoint
                switch (isLeft, isKnee) {
                case (true, true): realized = kl
                case (false, true): realized = kr
                case (true, false): realized = bl
                case (false, false): realized = br
                }
                positions[index].x = realized.x
                positions[index].z = realized.z
            }
            let mesh = try RoomNeutralMesh(
                name: target.mesh.name,
                positions: positions,
                normals: target.mesh.normals,
                tangents: target.mesh.tangents,
                uv0: target.mesh.uv0,
                indices: target.mesh.indices,
                submeshes: target.mesh.submeshes
            )
            return RoomPharmacyAssemblyPart(component: target.component, materialSlot: target.materialSlot, mesh: mesh)
        }
    }

    /// True for the section's body and top behind the knee: local depth runs exactly from the knee back to the back line.
    private static func isRear(_ part: RoomPharmacyAssemblyPart, _ interval: (kneeBack: Double, back: Double)) -> Bool {
        guard part.component == .accessibleSection else { return false }
        let depths = Set(part.mesh.positions.map(\.z))
        return depths == [interval.kneeBack, interval.back]
    }
}
