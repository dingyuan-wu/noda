import NodaCore
import SwiftUI

struct CanvasMinimapView: View {
    @Bindable var store: BoardStore

    private let mapSize = CGSize(width: 176, height: 110)

    var body: some View {
        let _ = store.canvasRevision
        GeometryReader { _ in
            Canvas { context, size in
                let bounds = computedWorldBounds()
                let scaleX = (size.width - 16) / max(bounds.width, 1)
                let scaleY = (size.height - 16) / max(bounds.height, 1)
                let scale = min(scaleX, scaleY)
                let offsetX = (size.width - bounds.width * scale) / 2 - bounds.x * scale
                let offsetY = (size.height - bounds.height * scale) / 2 - bounds.y * scale

                func toMini(_ r: Rect2D) -> CGRect {
                    CGRect(
                        x: r.x * scale + offsetX,
                        y: r.y * scale + offsetY,
                        width: max(r.width * scale, 2.5),
                        height: max(r.height * scale, 2.5)
                    )
                }

                // Draw nodes
                for el in store.document.sortedElements where !el.kind.isConnector {
                    let rect = toMini(el.boundingBox)
                    let c = el.strokeColor.rgba
                    let isSelected = store.selectedIDs.contains(el.id)
                    let color = isSelected
                        ? Color.accentColor
                        : Color(red: c.r, green: c.g, blue: c.b, opacity: el.kind == .frame ? 0.25 : 0.72)
                    context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color))
                }

                // Draw current viewport rectangle
                let vp = store.document.viewport
                let vpWorld = Rect2D(
                    x: -vp.offset.x / vp.zoom,
                    y: -vp.offset.y / vp.zoom,
                    width: store.lastViewportSize.width / vp.zoom,
                    height: store.lastViewportSize.height / vp.zoom
                )
                let vpRect = toMini(vpWorld)
                context.fill(Path(roundedRect: vpRect, cornerRadius: 3), with: .color(Color.accentColor.opacity(0.14)))
                context.stroke(Path(roundedRect: vpRect, cornerRadius: 3), with: .color(Color.accentColor.opacity(0.85)), lineWidth: 1.2)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let bounds = computedWorldBounds()
                        let scaleX = (mapSize.width - 16) / max(bounds.width, 1)
                        let scaleY = (mapSize.height - 16) / max(bounds.height, 1)
                        let scale = min(scaleX, scaleY)
                        let offsetX = (mapSize.width - bounds.width * scale) / 2 - bounds.x * scale
                        let offsetY = (mapSize.height - bounds.height * scale) / 2 - bounds.y * scale
                        let worldX = (value.location.x - offsetX) / scale
                        let worldY = (value.location.y - offsetY) / scale
                        store.centerOn(worldPoint: Point2D(x: worldX, y: worldY))
                    }
            )
        }
        .frame(width: mapSize.width, height: mapSize.height)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func computedWorldBounds() -> Rect2D {
        let vp = store.document.viewport
        let vpWorld = Rect2D(
            x: -vp.offset.x / vp.zoom,
            y: -vp.offset.y / vp.zoom,
            width: store.lastViewportSize.width / vp.zoom,
            height: store.lastViewportSize.height / vp.zoom
        )
        if let content = store.document.contentBounds {
            return content.union(vpWorld).insetBy(dx: -120, dy: -120)
        }
        return vpWorld.insetBy(dx: -120, dy: -120)
    }
}
