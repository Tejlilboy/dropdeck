import QtQuick
import QtQuick.Shapes
import "mocha.js" as Mocha

// Body grounded on the top screen edge: the upper corners flare into the edge like a water
// meniscus, the lower corners use `radius` (keep it concentric with what's inside).
// The outline is open along the top so it melts into the edge.
Shape {
    id: shape

    property real flare: 28
    property real radius: 30

    readonly property real w: width
    readonly property real h: height
    readonly property real f: flare
    readonly property real r: radius

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: theme.mantle
        strokeColor: "transparent"
        startX: 0; startY: 0
        PathCubic {
            x: shape.f; y: shape.f
            control1X: shape.f * 0.6; control1Y: 0
            control2X: shape.f; control2Y: shape.f * 0.4
        }
        PathLine { x: shape.f; y: shape.h - shape.r }
        PathArc { x: shape.f + shape.r; y: shape.h; radiusX: shape.r; radiusY: shape.r; direction: PathArc.Counterclockwise }
        PathLine { x: shape.w - shape.f - shape.r; y: shape.h }
        PathArc { x: shape.w - shape.f; y: shape.h - shape.r; radiusX: shape.r; radiusY: shape.r; direction: PathArc.Counterclockwise }
        PathLine { x: shape.w - shape.f; y: shape.f }
        PathCubic {
            x: shape.w; y: 0
            control1X: shape.w - shape.f; control1Y: shape.f * 0.4
            control2X: shape.w - shape.f * 0.6; control2Y: 0
        }
        PathLine { x: 0; y: 0 }
    }

    ShapePath {
        fillColor: "transparent"
        strokeColor: theme.surface1
        strokeWidth: 1.5
        startX: 0; startY: 0.75
        PathCubic {
            x: shape.f; y: shape.f
            control1X: shape.f * 0.6; control1Y: 0.75
            control2X: shape.f; control2Y: shape.f * 0.4
        }
        PathLine { x: shape.f; y: shape.h - shape.r }
        PathArc { x: shape.f + shape.r; y: shape.h - 0.75; radiusX: shape.r; radiusY: shape.r; direction: PathArc.Counterclockwise }
        PathLine { x: shape.w - shape.f - shape.r; y: shape.h - 0.75 }
        PathArc { x: shape.w - shape.f; y: shape.h - shape.r; radiusX: shape.r; radiusY: shape.r; direction: PathArc.Counterclockwise }
        PathLine { x: shape.w - shape.f; y: shape.f }
        PathCubic {
            x: shape.w; y: 0.75
            control1X: shape.w - shape.f; control1Y: shape.f * 0.4
            control2X: shape.w - shape.f * 0.6; control2Y: 0.75
        }
    }
}
