import SwiftUI
import BoardCore

/// The island on the board screen, to be looked at closer: pinch to zoom, drag to move
/// around while zoomed, double-tap to zoom in where tapped and again to fit it back.
///
/// The island can never be dragged out of sight: it stops where its sea frame meets the
/// edges, and an axis on which it already fits stays centred.
///
/// While the fingers move the picture is only stretched, which is quick. Once it comes to
/// rest the island is laid out again at the new size, so the numbers and lines are sharp
/// however close one looks; stretching alone would blur the classic tokens' numbers.
struct ZoomableBoard: View {
    let island: Island
    let look: Look
    var stage: SetupStage? = nil

    static let maxScale: CGFloat = 3
    /// Where a double-tap zooms to.
    static let tapScale: CGFloat = 2.2

    /// How far the island is zoomed, at rest.
    @State private var scale: CGFloat = 1
    /// The size the island was last laid out at, as a multiple of the view. The picture is
    /// stretched from this to `scale`.
    @State private var layoutScale: CGFloat = 1
    /// How far it is moved from the middle, at rest, in points.
    @State private var offset: CGSize = .zero
    /// A pinch in progress: how far it has stretched, and where it started.
    @State private var pinch: Pinch?
    /// A drag in progress.
    @State private var drag: CGSize = .zero
    /// Where the drag stood when a pinch took over, so the picture does not jump after it.
    @State private var dragBase: CGSize?

    private struct Pinch: Equatable {
        var factor: CGFloat
        var start: CGPoint
    }

    private var zoomed: Bool { scale > 1.01 }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let shown = picture(in: size)
            BoardCanvas(island: island, look: look, stage: stage)
                .accessibilityZoomAction { action in
                    zoom(by: action.direction == .zoomIn ? 1.5 : 1 / 1.5, around: CGPoint(x: size.width / 2, y: size.height / 2), in: size)
                }
                .frame(width: size.width * layoutScale, height: size.height * layoutScale)
                .scaleEffect(shown.scale / layoutScale)
                .offset(shown.offset)
                .frame(width: size.width, height: size.height)
                .contentShape(Rectangle())
                .clipped()
                .gesture(dragGesture(size), including: zoomed ? .all : .subviews)
                .simultaneousGesture(pinchGesture(size))
                .onTapGesture(count: 2) { location in
                    if zoomed {
                        fit()
                    } else {
                        zoom(by: ZoomableBoard.tapScale, around: location, in: size)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if zoomed && pinch == nil {
                        Button(action: fit) {
                            Image(systemName: "arrow.down.right.and.arrow.up.left")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Theme.chocolate)
                                .frame(width: 40, height: 40)
                                .background(Theme.card, in: Circle())
                                .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1))
                                .shadow(color: Theme.chocolate.opacity(0.12), radius: 6, y: 2)
                                .padding(4)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 12)
                        .padding(.top, 4)
                        .accessibilityLabel("Haritayı sığdır")
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                    }
                }
        }
        // A new island, or the other look, starts with the whole island in view.
        .onChange(of: island.config) { reset() }
        .onChange(of: look) { reset() }
        .onDisappear { PieceArt.dropFullDetail() }
    }

    // MARK: What is shown

    /// The zoom and position on screen right now, gestures included.
    private func picture(in size: CGSize) -> (scale: CGFloat, offset: CGSize) {
        if let pinch {
            // Allow a little give past the limits; letting go springs back.
            let total = min(max(scale * pinch.factor, 0.85), ZoomableBoard.maxScale * 1.15)
            return (total, zoomed(to: total, around: pinch.start, in: size))
        }
        let moved = CGSize(width: offset.width + drag.width, height: offset.height + drag.height)
        return (scale, clamp(moved, at: scale, in: size))
    }

    /// The offset that keeps the spot under `point` still while zooming from `scale` to `total`.
    private func zoomed(to total: CGFloat, around point: CGPoint, in size: CGSize) -> CGSize {
        let k = total / scale
        let x = point.x - size.width / 2, y = point.y - size.height / 2
        return CGSize(width: x - (x - offset.width) * k, height: y - (y - offset.height) * k)
    }

    /// Keeps the island's sea frame over the edges of the view, or centred on an axis where
    /// the whole frame fits.
    private func clamp(_ offset: CGSize, at scale: CGFloat, in size: CGSize) -> CGSize {
        guard scale > 1.001 else { return .zero }
        let layout = BoardLayout(geometry: island.geometry, look: look, size: size, bleed: true)
        // The frame, and a little room round it for the ports and the 3D pieces' height.
        let frame = layout.framePath.boundingRect.insetBy(dx: -layout.unit * 0.12, dy: -layout.unit * 0.25)
        func axis(_ value: CGFloat, _ lo: CGFloat, _ hi: CGFloat, _ length: CGFloat) -> CGFloat {
            let mid = length / 2
            let a = mid + (lo - mid) * scale, b = mid + (hi - mid) * scale
            if b - a <= length { return 0 }
            return min(max(value, length - b), -a)
        }
        return CGSize(width: axis(offset.width, frame.minX, frame.maxX, size.width),
                      height: axis(offset.height, frame.minY, frame.maxY, size.height))
    }

    // MARK: Gestures

    private func pinchGesture(_ size: CGSize) -> some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.01)
            .onChanged { value in
                if pinch == nil {
                    // A drag that was already going is folded in, so both fingers count from here.
                    offset = clamp(CGSize(width: offset.width + drag.width, height: offset.height + drag.height), at: scale, in: size)
                    dragBase = drag == .zero ? nil : drag
                    drag = .zero
                }
                pinch = Pinch(factor: value.magnification, start: value.startLocation)
            }
            .onEnded { value in
                let start = value.startLocation
                let shown = min(max(scale * value.magnification, 0.85), ZoomableBoard.maxScale * 1.15)
                let target = min(max(shown, 1), ZoomableBoard.maxScale)
                // Where the picture is now, then where it settles.
                let here = zoomed(to: shown, around: start, in: size)
                var settled = here
                if target != shown {
                    let k = target / shown, x = start.x - size.width / 2, y = start.y - size.height / 2
                    settled = CGSize(width: x - (x - here.width) * k, height: y - (y - here.height) * k)
                }
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) {
                    pinch = nil
                    scale = shown
                    offset = here
                }
                withAnimation(.snappy(duration: 0.3), completionCriteria: .logicallyComplete) {
                    scale = target
                    offset = clamp(settled, at: target, in: size)
                } completion: {
                    sharpen()
                }
            }
    }

    private func dragGesture(_ size: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                if pinch != nil {
                    dragBase = value.translation
                    return
                }
                let base = dragBase ?? .zero
                drag = CGSize(width: value.translation.width - base.width, height: value.translation.height - base.height)
            }
            .onEnded { value in
                let moved = CGSize(width: offset.width + drag.width, height: offset.height + drag.height)
                let speed = value.predictedEndTranslation
                let fling = CGSize(width: (speed.width - value.translation.width) * 0.25,
                                   height: (speed.height - value.translation.height) * 0.25)
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) {
                    offset = clamp(moved, at: scale, in: size)
                    drag = .zero
                    dragBase = nil
                }
                // A quick flick carries on a little way.
                withAnimation(.snappy(duration: 0.35)) {
                    offset = clamp(CGSize(width: offset.width + fling.width, height: offset.height + fling.height), at: scale, in: size)
                }
            }
    }

    // MARK: Actions

    private func zoom(by factor: CGFloat, around point: CGPoint, in size: CGSize) {
        let target = min(max(scale * factor, 1), ZoomableBoard.maxScale)
        withAnimation(.snappy(duration: 0.3), completionCriteria: .logicallyComplete) {
            offset = clamp(zoomed(to: target, around: point, in: size), at: target, in: size)
            scale = target
        } completion: {
            sharpen()
        }
    }

    private func fit() {
        withAnimation(.snappy(duration: 0.3), completionCriteria: .logicallyComplete) {
            scale = 1
            offset = .zero
        } completion: {
            sharpen()
        }
    }

    /// Lays the island out again at the zoom it came to rest at. The picture does not
    /// move: only the stretch is swapped for real size.
    private func sharpen() {
        guard pinch == nil, abs(layoutScale - scale) > 0.001 else { return }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { layoutScale = scale }
        // Back near the whole island, the ordinary pictures are sharp enough.
        if scale < 1.5 { PieceArt.dropFullDetail() }
    }

    private func reset() {
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            scale = 1
            layoutScale = 1
            offset = .zero
            pinch = nil
            drag = .zero
            dragBase = nil
        }
        PieceArt.dropFullDetail()
    }
}
