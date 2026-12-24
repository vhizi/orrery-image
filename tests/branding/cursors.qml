// Eleven areas, one per cursor, for feel.sh. Each click is written down as "clicked shape x y".
import QtQuick
Window {
    visible: true; visibility: Window.FullScreen; color: "#808080"; title: "cursors"
    Repeater {
        model: [Qt.ArrowCursor, Qt.PointingHandCursor, Qt.IBeamCursor, Qt.WaitCursor, Qt.BusyCursor, Qt.SizeAllCursor,
                Qt.SizeVerCursor, Qt.SizeHorCursor, Qt.SizeBDiagCursor, Qt.SizeFDiagCursor, Qt.ForbiddenCursor]
        MouseArea {
            required property int modelData
            required property int index
            x: 160 * index; y: 0; width: 160; height: 1080
            cursorShape: modelData
            onClicked: mouse => console.warn("clicked", index, x + mouse.x, mouse.y)
        }
    }
}
