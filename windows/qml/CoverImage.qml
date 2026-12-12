import QtQuick
import QtQuick.Shapes

// Cover art with rounded corners (the corners are painted over in `backdrop`, so no shader
// effects are needed). Shows a music note when there's no image.
Item {
    id: cover

    property alias source: img.source
    property color backdrop: theme.base
    property real radius: 10
    readonly property real aspect: img.status === Image.Ready && img.implicitHeight > 0
                                   ? img.implicitWidth / img.implicitHeight : 1

    Rectangle {
        anchors.fill: parent
        color: theme.crust
        Icon {
            anchors.centerIn: parent
            visible: img.status !== Image.Ready
            width: Math.min(parent.width, parent.height) * 0.3
            height: width
            name: "music"
            color: theme.overlay0
        }
    }
    Image {
        id: img
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        mipmap: true
    }
    // Everything outside a rounded rectangle, filled with the backdrop colour.
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: cover.backdrop
            strokeColor: "transparent"
            fillRule: ShapePath.OddEvenFill
            PathRectangle { x: -1; y: -1; width: cover.width + 2; height: cover.height + 2 }
            PathRectangle { x: 0; y: 0; width: cover.width; height: cover.height; radius: cover.radius }
        }
    }
}
