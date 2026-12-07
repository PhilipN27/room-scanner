import Foundation

/// The world-frame realization of the accessible section's body and top behind the knee (VAL-CORE-018, VAL-CORE-019).
///
/// Placement rotates and translates each local coordinate to the nearest Double. For the user-approved one-ulp and
/// two-ulp rear witnesses (`kneeDepth == depth.nextDown` or `depth.nextDown.nextDown`), nearest rounding can push a
/// knee-side corner forward into the exact rotated knee void or collapse the rear solid onto a single plane. For those
/// approved witnesses only, each rear corner pair takes the tightest conservative Double at or behind the exact rotated
/// knee-back plane, and each rear corner moves rearward from its nearest-placed rear bound by the fewest representable
/// Double steps needed to stay distinct, strictly behind its knee corner, and positive-area across both top/bottom
/// triangles. Ordinary, catalog, and deeper counters retain untouched nearest-placed coordinates.
enum RoomPharmacyRxRearRealization {
    private typealias Exact = RoomClearanceExactArithmetic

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

        func moreRearward(_ a: PlanPoint, _ b: PlanPoint) -> PlanPoint {
            isAtOrBehind(a, b) ? a : b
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

        /// Direct floating-point estimate for the dominant coordinate solving `W(p) == targetW` at fixed `other`.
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

        /// Tightest representable point on `p0`'s non-dominant line with `exactW(p) >= targetW`.
        func tightKnee(near p0: PlanPoint, targetW: Exact.Expansion) -> PlanPoint {
            var p = withDom(p0, estimateDom(other: nonDom(p0), targetW: targetW, fallback: dom(p0)))
            while signedDepthSign(p, from: targetW) < 0 {
                p = stepRear(p)
            }
            while true {
                let prev = stepForward(p)
                if signedDepthSign(prev, from: targetW) >= 0 {
                    p = prev
                } else {
                    break
                }
            }
            return p
        }

        /// Least rearward point on `b0`'s non-dominant line that stays at or behind `b0`, distinct from `k`,
        /// and strictly behind `k` along local +Z (`exactW(b) > exactW(k)`).
        func minimalRear(near b0: PlanPoint, behind k: PlanPoint) -> PlanPoint {
            let wK = exactW(k)
            if b0 != k, signedDepthSign(b0, from: wK) > 0 {
                return b0
            }
            let planeGuess = withDom(b0, estimateDom(other: nonDom(b0), targetW: wK, fallback: dom(b0)))
            var p = moreRearward(b0, planeGuess)
            while p == k || signedDepthSign(p, from: wK) <= 0 {
                p = stepRear(p)
            }
            while true {
                let prev = stepForward(p)
                if isAtOrBehind(prev, b0), prev != k, signedDepthSign(prev, from: wK) > 0 {
                    p = prev
                } else {
                    break
                }
            }
            return p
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
            var bl = frame.minimalRear(near: bl0, behind: kl)
            var br = frame.minimalRear(near: br0, behind: kr)

            // Guarantee strictly positive outward top/bottom triangles `(KL, BL, BR)` and `(KL, BR, KR)`.
            while RotatedFrame.exactCrossYSign(kl, bl, br) <= 0 || RotatedFrame.exactCrossYSign(kl, br, kr) <= 0 {
                if RotatedFrame.exactCrossYSign(kl, bl, br) <= 0 {
                    bl = frame.stepRear(bl)
                }
                if RotatedFrame.exactCrossYSign(kl, br, kr) <= 0 {
                    br = frame.stepRear(br)
                }
            }

            // Re-tighten if both were stepped and one can now pull back while preserving all constraints.
            let wKL = frame.exactW(kl)
            let wKR = frame.exactW(kr)
            while bl != bl0 {
                let prev = frame.stepForward(bl)
                if frame.isAtOrBehind(prev, bl0),
                   prev != kl,
                   frame.signedDepthSign(prev, from: wKL) > 0,
                   RotatedFrame.exactCrossYSign(kl, prev, br) > 0,
                   RotatedFrame.exactCrossYSign(kl, br, kr) > 0 {
                    bl = prev
                } else {
                    break
                }
            }
            while br != br0 {
                let prev = frame.stepForward(br)
                if frame.isAtOrBehind(prev, br0),
                   prev != kr,
                   frame.signedDepthSign(prev, from: wKR) > 0,
                   RotatedFrame.exactCrossYSign(kl, bl, prev) > 0,
                   RotatedFrame.exactCrossYSign(kl, prev, kr) > 0 {
                    br = prev
                } else {
                    break
                }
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
