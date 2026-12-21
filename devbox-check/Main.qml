import QtQuick

// Workbench check: opens a window, reports that it drew a frame, then closes itself.
Window {
    id: root
    width: 480
    height: 240
    visible: true
    title: "Orrery devbox check"
    color: "#0b1020"

    property bool drawn: false
    onFrameSwapped: if (!drawn) { drawn = true; console.log("hello from Orrery: first frame drawn") }

    Text {
        anchors.centerIn: parent
        text: "Hello from Orrery"
        color: "#cfe3ff"
        font.pixelSize: 32
    }

    Timer { interval: 3000; running: true; onTriggered: Qt.exit(root.drawn ? 0 : 2) }
}
