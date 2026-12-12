import MetalKit
import SwiftUI

/// Interactive Satin/Metal viewport backed by `RoomArchVizRenderer` consuming the same
/// immutable `ArchVizRenderSnapshot` used by offline renders.
struct RoomArchVizViewportView: UIViewRepresentable {
    let snapshot: ArchVizRenderSnapshot
    let onFault: ((ArchVizRenderFault) -> Void)?

    init(snapshot: ArchVizRenderSnapshot, onFault: ((ArchVizRenderFault) -> Void)? = nil) {
        self.snapshot = snapshot
        self.onFault = onFault
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(snapshot: snapshot, onFault: onFault)
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView()
        view.device = MTLCreateSystemDefaultDevice()
        view.colorPixelFormat = .bgra8Unorm_srgb
        view.depthStencilPixelFormat = .depth32Float
        view.sampleCount = 1
        view.enableSetNeedsDisplay = true
        view.isPaused = true
        view.framebufferOnly = false
        view.delegate = context.coordinator
        context.coordinator.ensureRenderer()
        view.setNeedsDisplay()
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.snapshot = snapshot
        context.coordinator.onFault = onFault
        uiView.setNeedsDisplay()
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        var snapshot: ArchVizRenderSnapshot
        var onFault: ((ArchVizRenderFault) -> Void)?
        private var renderer: RoomArchVizRenderer?

        init(snapshot: ArchVizRenderSnapshot, onFault: ((ArchVizRenderFault) -> Void)?) {
            self.snapshot = snapshot
            self.onFault = onFault
        }

        func ensureRenderer() {
            guard renderer == nil else { return }
            do {
                renderer = try RoomArchVizRenderer()
            } catch let fault as ArchVizRenderFault {
                onFault?(fault)
            } catch {
                onFault?(.satinRenderBackendFailed(stage: "viewport-init", reason: error.localizedDescription))
            }
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            view.setNeedsDisplay()
        }

        func draw(in view: MTKView) {
            ensureRenderer()
            guard let renderer else { return }
            do {
                try renderer.render(snapshot: snapshot, into: view)
            } catch let fault as ArchVizRenderFault {
                onFault?(fault)
            } catch {
                onFault?(.satinRenderBackendFailed(stage: "viewport-draw", reason: error.localizedDescription))
            }
        }
    }
}
