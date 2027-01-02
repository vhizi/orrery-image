/*
    What the lock screen shows and does. Signing in, and everything that talks to KDE, follows Breeze's LockScreenUi.qml.
    SPDX-FileCopyrightText: 2014 Aleix Pol Gonzalez <aleixpol@blue-systems.com>
    SPDX-FileCopyrightText: 2026 Kristen McWilliam <kristen@kde.org>
    SPDX-FileCopyrightText: 2026 Orrery
    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Effects

import org.kde.breeze.components
import org.kde.kirigami as Kirigami
import org.kde.kscreenlocker as ScreenLocker
import org.kde.plasma.clock as PlasmaClock
import org.kde.plasma.private.accessibility
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator
import org.kde.plasma.private.sessions
import org.kde.plasma.workspace.components as PW
import org.kde.plasma.workspace.keyboardlayout as Keyboards

Item {
    id: ui

    required property var theme
    property Item ownPicture: null // the picture the person picked, in place of the theme's
    onOwnPictureChanged: if (ownPicture) {
        ownPicture.anchors.fill = undefined;
        ownPicture.parent = sky;
        ownPicture.z = 1; // over the theme's
        ownPicture.anchors.fill = sky;
    }

    // The design is drawn at 1920x1080. Everything is measured in its pixels.
    readonly property real u: Math.min(width / 1920, height / 1080) || 1
    readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software
    readonly property bool asking: lockScreenRoot.uiVisible
    // 0 while only the clock shows, 1 while the password is asked for.
    property real shown: asking ? 1 : 0
    Behavior on shown { NumberAnimation { duration: Kirigami.Units.veryLongDuration; easing.type: Easing.InOutQuad } }

    // Set for real when a way of signing in is chosen, as in Breeze.
    property bool expectingPrompt: false
    property bool showPrompt: false
    property string pendingPassword
    readonly property string wrongPassword: "That password didn't work. Try again."

    function colour(text, alpha) { // "#RRGGBB" or "rgba(r,g,b,a)", with another alpha if one is given
        const m = /^rgba\(([^)]*)\)$/.exec(text);
        const c = m ? (p => Qt.rgba(p[0] / 255, p[1] / 255, p[2] / 255, p[3]))(m[1].split(",").map(Number)) : Qt.color(text);
        return alpha === undefined ? c : Qt.rgba(c.r, c.g, c.b, alpha);
    }
    // Manrope stands in for a font that isn't in the image, as it does in the design's pictures. Qt's own list isn't a true
    // array, so asking it directly always says no, and it can add a maker's name: "Space Mono [CF]".
    readonly property var fonts: Array.from(Qt.fontFamilies(), name => name.replace(/ \[.*\]$/, ""))
    function font(name) { return fonts.includes(name) ? name : "Manrope"; }

    readonly property string displayFont: font(theme.display_font)
    readonly property string bodyFont: font(theme.body_font)
    // These two have no medium weight. Asking for it gives a different style instead: Space Mono comes out in italics.
    readonly property int medium: ["Space Mono", "Share Tech Mono"].includes(bodyFont) ? Font.Normal : Font.Medium

    function handleMessage(msg) {
        if (!msg) {
            return;
        }
        if (!root.notification) {
            root.notification = msg;
        } else if (root.notification.includes(msg)) {
            root.notificationRepeated();
        } else {
            root.notification += "\n" + msg;
        }
        lockScreenRoot.uiVisible = true;
    }

    Connections {
        target: authenticator
        ignoreUnknownSignals: true // KDE 6.8's screen locker doesn't have pamTimeout yet, though Breeze already expects it
        function onFailed(kind) {
            if (kind != 0) { // from a fingerprint reader or smart card, which show their own message
                return;
            }
            ui.handleMessage(ui.wrongPassword);
            root.clearPassword();
            authenticator.startAuthenticating();
            notificationRemoveTimer.restart();
            rejectPasswordAnimation.start();
        }
        function onSucceeded() {
            // This stops every other attempt in progress, which prevents timeouts.
            authenticator.stopAuthenticating();
            if (!ui.expectingPrompt || authenticator.hadPrompt) {
                Qt.quit();
            } else {
                form.needsPassword = false; // an account without a password: one press unlocks it
                form.focusBox();
            }
        }
        function onInfoMessageChanged() { ui.handleMessage(authenticator.infoMessage); }
        function onErrorMessageChanged() { ui.handleMessage(authenticator.errorMessage); }
        function onPromptChanged() { ui.handleMessage(authenticator.prompt); }
        function onPromptForSecretChanged() {
            form.focusBox();
            if (ui.showPrompt) {
                ui.handleMessage(authenticator.promptForSecret);
            }
        }
        function onPamTimeoutChanged() {
            if (!authenticator.pamTimeout && ui.pendingPassword.length > 0) {
                authenticator.respond(ui.pendingPassword);
                ui.pendingPassword = "";
                form.enabled = true;
            }
        }
    }

    SessionManagement {
        id: sessionManagement
        onAboutToSuspend: root.clearPassword()
    }
    AccessibilityStatus { id: accessibilityStatus }
    KeyboardIndicator.KeyState { id: capsLockState; key: Qt.Key_CapsLock }
    PlasmaClock.Clock { id: timeSource; trackSeconds: Qt.locale().timeFormat(Locale.ShortFormat).includes("s") }
    RejectPasswordAnimation { id: rejectPasswordAnimation; target: form }

    MouseArea {
        id: lockScreenRoot

        property bool uiVisible: false
        property bool seenPositionChange: false
        property bool blockUI: containsMouse && (form.text.length > 0 || Keyboards.KWinVirtualKeyboard.visible)

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: uiVisible ? Qt.ArrowCursor : Qt.BlankCursor
        drag.filterChildren: true
        onPressed: uiVisible = true
        onPositionChanged: {
            uiVisible = seenPositionChange;
            seenPositionChange = true;
        }
        onUiVisibleChanged: {
            if (uiVisible) {
                Window.window.requestActivate();
                if (!blockUI) {
                    fadeoutTimer.restart();
                }
                authenticator.startAuthenticating();
            } else {
                authenticator.stopAuthenticating();
            }
            if (blockUI) {
                fadeoutTimer.stop();
            }
        }
        onBlockUIChanged: {
            if (blockUI) {
                fadeoutTimer.stop();
                uiVisible = true;
            } else {
                fadeoutTimer.restart();
            }
        }

        Timer { // keeps the part that checks passwords awake while it's needed
            interval: 1000
            running: !authenticator.unlocked && lockScreenRoot.uiVisible
            repeat: true
            onTriggered: authenticator.startAuthenticating()
        }
        ScreenLocker.ActiveScreenMonitor { // with several monitors, only one asks for the password
            lockscreenState: ScreenLocker.LockscreenState
            window: lockScreenRoot.Window.window
            onActiveChanged: {
                if (!active) {
                    lockScreenRoot.uiVisible = false;
                }
            }
        }
        Timer {
            id: fadeoutTimer
            interval: 10000
            onTriggered: {
                if (!lockScreenRoot.blockUI) {
                    lockScreenRoot.uiVisible = false;
                }
            }
        }
        Timer {
            id: notificationRemoveTimer
            interval: 3000
            onTriggered: root.notification = ""
        }

        Keys.onEscapePressed: { // KDE also turns the screen off on Escape, so don't ask for the password then
            if (uiVisible) {
                uiVisible = false;
                Keyboards.KWinVirtualKeyboard.active = false;
                root.clearPassword();
            }
        }

        opacity: 0
        Component.onCompleted: opacity = 1
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.veryLongDuration } }

        // --- The theme's sky, dimmed. It softens while the password is asked for. ---
        Rectangle { anchors.fill: parent; color: ui.theme.background }
        Item {
            id: sky
            anchors.fill: parent
            Image {
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                source: {
                    const folder = "Orrery" + ui.theme.name.split(/[^A-Za-z0-9]+/).map(w => w.charAt(0).toUpperCase() + w.slice(1).toLowerCase()).join("");
                    const real = ui.width * Screen.devicePixelRatio;
                    const size = real > 2560 ? "3840x2160" : real > 1920 ? "2560x1440" : "1920x1080";
                    return `file:///usr/share/wallpapers/${folder}/contents/images/${size}.jpg`;
                }
            }
            layer.enabled: ui.shown > 0 && !ui.softwareRendering
            layer.effect: MultiEffect {
                autoPaddingEnabled: false
                blurEnabled: true
                blurMax: 32
                blurMultiplier: ui.u * 0.5
                blur: ui.shown
            }
        }
        Rectangle { anchors.fill: parent; color: ui.theme.background; opacity: ui.theme.dim_wallpaper }
        Rectangle { anchors.fill: parent; color: ui.theme.background; opacity: 0.157 * ui.shown }

        Image { // the mark
            x: 50 * ui.u; y: 50 * ui.u; width: 44 * ui.u; height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: "marks/orrery-mark-" + ui.theme.id + ".svg"
        }

        // --- Clock and date, placed by their baselines so every font sits at the same height ---
        Words {
            id: clock
            readonly property real line: (467 - 115 * ui.shown) / 1080 * ui.height
            anchors.horizontalCenter: parent.horizontalCenter
            y: line - baselineOffset
            text: Qt.formatTime(timeSource.dateTime, Qt.locale(), Locale.ShortFormat)
            font.family: ui.displayFont
            font.weight: ui.theme.display_weight
            readonly property int size: Math.round((168 - 36 * ui.shown) * ui.u)
            font.pixelSize: size
            font.letterSpacing: size * ui.theme.letter_spacing_em
        }
        Words {
            anchors.horizontalCenter: parent.horizontalCenter
            y: clock.line + (68 - 7 * ui.shown) * ui.u - baselineOffset
            text: { // the long date without its year, in the order this language uses
                const month = Qt.locale().dateFormat(Locale.LongFormat);
                const first = month.replace(/dddd?/, "").indexOf("M") < month.replace(/dddd?/, "").indexOf("d");
                return Qt.locale().toString(timeSource.dateTime, first ? "dddd, MMMM d" : "dddd d MMMM");
            }
            color: ui.theme.dim_text
            font.pixelSize: Math.round(30 * ui.u)
            font.letterSpacing: 30 * ui.u * ui.theme.letter_spacing_em
        }

        Words {
            anchors.horizontalCenter: parent.horizontalCenter
            y: ui.height - 80 * ui.u - height / 2
            text: "Press any key to unlock"
            color: ui.theme.dim_text
            opacity: 1 - ui.shown
            font.pixelSize: Math.round(22 * ui.u)
        }

        MainBlock {
            id: form
            anchors.fill: parent
            focus: true
            // Never "visible: false": it has to hear the key that wakes the screen.
            opacity: ui.shown
            asking: ui.asking
            message: {
                const parts = [];
                if (capsLockState.locked) {
                    parts.push("Caps Lock is on");
                }
                if (accessibilityStatus.slowKeysEnabled) {
                    parts.push("Slow Keys are on");
                }
                if (root.notification) {
                    parts.push(root.notification);
                }
                return parts.join(" • ");
            }
            onWoken: lockScreenRoot.uiVisible = true
            onPasswordResult: password => {
                if (authenticator.pamTimeout) {
                    ui.pendingPassword = password;
                    enabled = false;
                } else {
                    authenticator.respond(password);
                }
            }
        }

        // --- Along the bottom ---
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: ui.height - 56 * ui.u - height / 2
            spacing: 56 * ui.u
            opacity: ui.shown
            enabled: ui.asking

            component Action: Words {
                id: action
                signal chosen()
                color: activeFocus || area.containsMouse ? ui.theme.text : ui.theme.dim_text
                font.pixelSize: Math.round(20 * ui.u)
                font.weight: ui.medium
                font.underline: activeFocus
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: text
                Accessible.onPressAction: chosen()
                Keys.onReturnPressed: chosen()
                Keys.onEnterPressed: chosen()
                Keys.onSpacePressed: chosen()
                MouseArea {
                    id: area
                    anchors { fill: parent; margins: -16 * ui.u }
                    hoverEnabled: true
                    onClicked: action.chosen()
                }
            }

            Action {
                text: "Sleep"
                visible: sessionManagement.canSuspend
                onChosen: sessionManagement.suspend()
            }
            Action {
                text: "Switch user"
                visible: sessionManagement.canSwitchUser
                onChosen: sessionManagement.switchUser()
            }
            Action {
                text: "Keyboard: " + layouts.layoutNames.longName
                visible: layouts.layoutNames.longName !== ""
                onChosen: layouts.keyboardLayout.switchToNextLayout()
                PW.KeyboardLayoutSwitcher { id: layouts; anchors.fill: parent; acceptedButtons: Qt.NoButton }
            }
            Action {
                text: Keyboards.KWinVirtualKeyboard.visible ? "Hide on-screen keyboard" : "On-screen keyboard"
                // Orrery is for a mouse and keyboard, so this only shows where there's a touch screen.
                visible: Keyboards.KWinVirtualKeyboard.available && (Kirigami.Settings.tabletMode || Kirigami.Settings.hasTransientTouchInput)
                onChosen: {
                    if (Keyboards.KWinVirtualKeyboard.visible) {
                        Keyboards.KWinVirtualKeyboard.active = false;
                    } else {
                        form.focusBox(); // otherwise the box loses its focus, and the keys go nowhere
                        Keyboards.KWinVirtualKeyboard.forceActivate();
                    }
                }
            }
        }

        Loader { // KDE's volume and brightness pop-up
            z: 2
            active: root.viewVisible
            source: "LockOsd.qml"
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 100 * ui.u }
        }
    }
}
