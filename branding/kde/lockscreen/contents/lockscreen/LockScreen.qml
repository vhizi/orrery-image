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
    // A picture the person picked for their lock screen in KDE's settings wins over the theme's. KDE has already loaded it: it's the
    // "wallpaper" it puts behind every lock screen. Orrery's own default, the ones Fedora and Bazzite had before it, and a picture that
    // isn't there any more don't count as picked.
    property Item ownPicture: null
    readonly property var notPicked: [/^\/usr\/share\/orrery\/lock-default(\/|$)/, /^\/usr\/share\/wallpapers\/(Fedora|Default|Next)(\/|$)/, /^\/usr\/share\/backgrounds\/(default|f\d+)/,
        /^\/usr\/share\/(wallpapers|backgrounds)\/(convergence|bazzite|ublue|deck|vgui|steamdeck)/i]
    property Item behind: null
    function usePicked() {
        if (!behind) return;
        if (behind.pluginName && behind.pluginName !== "org.kde.image") { ownPicture = behind; return; } // a colour, a slideshow or a picture of the day
        const path = decodeURIComponent(String(behind.configuration?.Image ?? "").replace(/^file:\/\//, ""));
        if (path === "" || notPicked.some(old => old.test(path))) return;
        if (/\.\w+$/.test(path)) probe.source = "file://" + path.split("/").map(encodeURIComponent).join("/");
        else ownPicture = behind; // a folder with one picture in several sizes
    }
    Image { // whether it's still there, and is a picture
        id: probe
        visible: false
        asynchronous: true
        sourceSize: Qt.size(16, 16)
        onStatusChanged: if (status === Image.Ready) root.ownPicture = root.behind
    }
    Component.onCompleted: {
        behind = typeof wallpaper === "undefined" ? null : wallpaper; // each screen has its own, and this name moves on
        // KDE puts it in place just after this, so wait for that.
        Qt.callLater(usePicked);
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
        ownPicture: root.ownPicture
    }
}
