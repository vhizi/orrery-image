// Orrery's splash: shown by KDE after sign-in, while the desktop starts. One per Orrery theme; only colours differ.
// KDE sets "stage" from 1 to 6 as the desktop gets ready.
import QtQuick

Rectangle {
    id: root
    color: "#03070B"
    property int stage
    property real box: Math.round(Math.min(width, height) * 0.24)
    property real u: box / 200                   // the mark is drawn on a 200 x 200 grid
    property real spin: 0

    onStageChanged: {
        if (stage == 1) intro.start()
        progress.to = Math.min(stage, 6) / 6
        progress.restart()
    }
    Component.onCompleted: intro.start()

    Image { anchors.fill: parent; source: "images/background.svg"; fillMode: Image.PreserveAspectCrop
            sourceSize.width: width; sourceSize.height: height }

    Item {
        id: content
        anchors.fill: parent
        opacity: 0

        Item {
            id: mark
            width: root.box; height: root.box
            x: (root.width - width) / 2
            y: root.height * 0.42 - height / 2
            Image { anchors.fill: parent; source: "images/mark.svg"; sourceSize.width: width * 2; sourceSize.height: height * 2; smooth: true }

            // three planets, each moving round its own orbit
            Repeater {
                model: [
                    { "c": "#5CE1FF", "r": 6, "kind": 0, "start": 0,   "speed": 1.0 },
                    { "c": "#5CE1FF", "r": 8, "kind": 1, "start": 225, "speed": 0.62 },
                    { "c": "#FF9E3D", "r": 5, "kind": 2, "start": 1, "speed": 0.4 }
                ]
                delegate: Item {
                    required property var modelData
                    required property int index
                    property real a: (modelData.start + root.spin * modelData.speed) * Math.PI / 180
                    property real px: modelData.kind === 0 ? 100 + 40 * Math.cos(a)
                                    : modelData.kind === 1 ? 100 + 66 * Math.cos(a)
                                    : 100 + 92 * Math.cos(a) * Math.cos(-0.4189) - 34 * Math.sin(a) * Math.sin(-0.4189)
                    property real py: modelData.kind === 0 ? 100 + 40 * Math.sin(a)
                                    : modelData.kind === 1 ? 100 + 66 * Math.sin(a)
                                    : 100 + 92 * Math.cos(a) * Math.sin(-0.4189) + 34 * Math.sin(a) * Math.cos(-0.4189)
                    x: px * root.u; y: py * root.u
                    Image {       // soft light round the planet
                        source: "images/glow-" + index + ".svg"
                        width: modelData.r * 6 * root.u; height: width
                        x: -width / 2; y: -height / 2
                        sourceSize.width: 64; sourceSize.height: 64
                        opacity: 1.20
                    }
                    Rectangle {
                        width: modelData.r * 2 * root.u; height: width; radius: width / 2
                        x: -width / 2; y: -height / 2
                        color: modelData.c
                    }
                }
            }
        }

        Image {
            id: word
            source: "images/wordmark.svg"
            height: Math.round(root.box * 0.19); width: Math.round(height * 497 / 110)
            sourceSize.width: width * 2; sourceSize.height: height * 2
            x: (root.width - width) / 2
            y: mark.y + mark.height + root.box * 0.16
        }

        Rectangle {   // how far the desktop has got: a hairline that fills from the left
            id: track
            width: word.width; height: Math.max(1, Math.round(root.u * 1.2))
            x: (root.width - width) / 2
            y: word.y + word.height + root.box * 0.2
            radius: height / 2
            color: "#2A3237"
            Rectangle {
                id: bar
                property real done: 0
                width: parent.width * done; height: parent.height; radius: parent.radius
                color: "#5CE1FF"
            }
        }
    }

    NumberAnimation { id: progress; target: bar; property: "done"; duration: 400; easing.type: Easing.OutCubic }
    NumberAnimation { id: intro; target: content; property: "opacity"; from: 0; to: 1; duration: 600; easing.type: Easing.OutCubic }
    NumberAnimation on spin { from: 0; to: 360; duration: 9000; loops: Animation.Infinite; running: true }
}
