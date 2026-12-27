// Sends one of KDE's own events, named on the command line, the way its device watcher does.
import QtQuick
import org.kde.notification
Item {
    Notification { id: event; componentName: "plasma_workspace"; title: "Test"; text: "Test" }
    Timer { interval: 200; running: true; onTriggered: { event.eventId = Qt.application.arguments[Qt.application.arguments.length - 1]; event.sendEvent() } }
    Timer { interval: 4000; running: true; onTriggered: Qt.quit() }
}
