/*
    Orrery's lock screen, one for all 14 themes. Based on Breeze's.
    SPDX-FileCopyrightText: 2014 Aleix Pol Gonzalez <aleixpol@blue-systems.com>
    SPDX-FileCopyrightText: 2026 Orrery
    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtCore
import "Themes.js" as Themes // made from kde/lockscreen-theme/*.json when the image is built

Item {
    id: root

    property string notification
    signal clearPassword()
    signal notificationRepeated()

    // KDE's screen locker looks for this one by name.
    property bool viewVisible: false

    // The theme in use. Each lock starts a new copy of this, so it's always the current one. No entry means KDE is on
    // Orrery's default, and any theme that isn't Orrery's gets that one too. It's read once everything is made, because
    // before that the reader doesn't know its file yet.
    property var theme: Themes.all.calm
    Settings {
        id: kdeSettings
        category: "KDE"
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/kdeglobals"
    }
    Component.onCompleted: {
        const found = /^org\.orrery\.(\w+)\.desktop$/.exec(kdeSettings.value("LookAndFeelPackage", ""));
        theme = (found && Themes.all[found[1]]) || Themes.all.calm;
    }

    LayoutMirroring.enabled: Application.layoutDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true

    implicitWidth: 800
    implicitHeight: 600

    // KDE puts its own wallpaper behind every lock screen. Without this it shows while ours fades in, and on a slow machine that
    // can take seconds.
    Rectangle { anchors.fill: parent; color: root.theme.background }
    LockScreenUi {
        anchors.fill: parent
        theme: root.theme
    }
}
