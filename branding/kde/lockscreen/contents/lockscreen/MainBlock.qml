/*
    Who you are, the password box and the line under it. Signing in follows Breeze's MainBlock.qml.
    SPDX-FileCopyrightText: 2016 David Edmundson <davidedmundson@kde.org>
    SPDX-FileCopyrightText: 2026 Orrery
    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Effects
import QtQuick.Shapes

import org.kde.breeze.components
import org.kde.kirigami as Kirigami
import org.kde.kscreenlocker as ScreenLocker

FocusScope {
    id: block

    property bool asking: false
    property string message
    property bool needsPassword: true  // false once KDE says the account has no password
    property bool usesPassword: true   // false for ways of signing in without typing
    readonly property alias text: passwordBox.text
    readonly property real u: ui.u
    readonly property var theme: ui.theme
    readonly property real boxTop: 0.555 * height + 112 * u

    signal woken()
    signal passwordResult(string password)

    function focusBox() { (passwordBox.visible ? passwordBox : unlockButton).forceActiveFocus(); }

    function startLogin() {
        if (!asking) {
            return;
        }
        if (!needsPassword) {
            Qt.quit(); // KDE only lets this through once the account is unlocked
            return;
        }
        const password = passwordBox.text;
        // Moving the focus works round a Qt bug when closing with a focused text box: QTBUG-55460
        unlockButton.forceActiveFocus();
        passwordResult(password);
    }

    Rectangle {
        id: avatar
        width: 84 * block.u; height: width; radius: width / 2
        x: (parent.width - width) / 2; y: 0.555 * parent.height - height / 2
        color: ui.colour(block.theme.surface, Math.max(ui.colour(block.theme.surface).a, 0.157))
        border { color: ui.colour(block.theme.line); width: Math.max(1, 2 * block.u) }
        Text {
            anchors.centerIn: parent
            text: kscreenlocker_userName.charAt(0).toUpperCase()
            color: block.theme.text
            font { family: ui.displayFont; weight: Font.Medium; pixelSize: Math.round(38 * block.u) }
        }
    }
    Words {
        anchors.horizontalCenter: parent.horizontalCenter
        y: avatar.y + avatar.height + 30 * block.u - height / 2
        width: Math.min(implicitWidth, 900 * block.u)
        elide: Text.ElideRight
        text: kscreenlocker_userName
        font { weight: Font.Medium; pixelSize: Math.round(26 * block.u) }
    }

    RectangularShadow { // the glow round the box, in themes that glow
        anchors.fill: box
        visible: block.theme.glow > 0 && !block.theme.light && !ui.softwareRendering
        radius: box.radius
        blur: 28 * block.u
        spread: 4 * block.u
        color: ui.colour(block.theme.accent, Math.min(1, 0.353 * block.theme.glow))
    }
    Rectangle {
        id: box
        width: 420 * block.u; height: 56 * block.u
        x: (parent.width - width) / 2; y: block.boxTop
        radius: block.theme.radius * block.u
        color: block.theme.light ? Qt.rgba(1, 1, 1, 0.745) : ui.colour(block.theme.background, 0.588)
        border { color: block.theme.accent; width: Math.max(1, 2 * block.u) }

        Basic.TextField {
            id: passwordBox
            anchors.fill: parent
            leftPadding: 21 * block.u
            rightPadding: 60 * block.u
            verticalAlignment: TextInput.AlignVCenter
            visible: block.needsPassword && block.usesPassword
            focus: true
            text: PasswordSync.password // the same on every monitor
            echoMode: TextInput.Password
            passwordCharacter: "\u25CF"
            inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
            // A still cursor: a flashing one would redraw the screen for as long as it's locked.
            cursorVisible: block.asking && activeFocus
            color: block.theme.text
            selectionColor: block.theme.accent
            selectedTextColor: block.theme.background
            placeholderText: "Password"
            placeholderTextColor: block.theme.dim_text
            // The dots come from one font, so they're the design's size in every theme.
            font {
                family: text ? "Manrope" : ui.bodyFont
                pixelSize: Math.round((text ? 13 : 20) * block.u)
                letterSpacing: text ? 9 * block.u : 0
            }
            background: null
            Accessible.name: "Password"

            Keys.onPressed: event => {
                if (block.asking || event.key === Qt.Key_Escape) {
                    return;
                }
                // The key that wakes the screen. A letter is the start of the password, but "press any key" also means the
                // space bar and Enter, and those mustn't end up in the box or be sent as an empty password.
                block.woken();
                event.accepted = [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key);
            }
            onAccepted: block.startLogin()

            Connections {
                target: root
                function onClearPassword() {
                    passwordBox.forceActiveFocus();
                    passwordBox.text = "";
                    passwordBox.text = Qt.binding(() => PasswordSync.password);
                }
                function onNotificationRepeated() { again.restart(); }
            }
        }
        Binding { target: PasswordSync; property: "password"; value: passwordBox.text }

        Words { // ways of unlocking without typing
            anchors.centerIn: parent
            visible: !passwordBox.visible && !block.needsPassword
            text: "Unlock"
            font.pixelSize: Math.round(20 * block.u)
        }

        Rectangle {
            id: unlockButton
            width: 42 * block.u; height: width
            anchors { right: parent.right; rightMargin: 7 * block.u; verticalCenter: parent.verticalCenter }
            radius: block.theme.radius >= 20 ? width / 2 : Math.max(2, block.theme.radius / 2) * block.u
            color: block.theme.accent
            opacity: press.pressed ? 0.75 : 1
            border { width: activeFocus ? Math.max(1, 2 * block.u) : 0; color: block.theme.text }
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: "Unlock"
            Accessible.onPressAction: block.startLogin()
            Keys.onReturnPressed: block.startLogin()
            Keys.onEnterPressed: block.startLogin()
            Keys.onSpacePressed: block.startLogin()
            MouseArea { id: press; anchors.fill: parent; enabled: block.asking; cursorShape: Qt.PointingHandCursor; onClicked: block.startLogin() }
            Shape {
                anchors.centerIn: parent
                width: 42; height: 42; scale: block.u
                preferredRendererType: Shape.CurveRenderer
                transform: Scale { origin.x: 21; xScale: root.LayoutMirroring.enabled ? -1 : 1 }
                ShapePath {
                    strokeColor: block.theme.background; strokeWidth: 3; fillColor: "transparent"
                    startX: 13; startY: 21
                    PathLine { x: 28; y: 21 }
                    PathMove { x: 22; y: 14 }
                    PathLine { x: 29; y: 21 }
                    PathLine { x: 22; y: 28 }
                }
            }
        }
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: box.y + box.height + 34 * block.u - Math.round(14 * block.u)
        width: 900 * block.u
        spacing: 10 * block.u

        Words {
            id: line
            width: parent.width
            text: block.message
            color: block.theme.alert
            wrapMode: Text.WordWrap
            font.pixelSize: Math.round(20 * block.u)
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
            SequentialAnimation {
                id: again // the same message a second time
                NumberAnimation { target: line; property: "scale"; to: 1.06; duration: Kirigami.Units.longDuration }
                NumberAnimation { target: line; property: "scale"; to: 1; duration: Kirigami.Units.longDuration }
            }
        }

        component Prompt: Words {
            id: prompt
            required property int kind
            required property string label
            width: parent.width
            visible: authenticator.authenticatorTypes & kind
            text: label
            color: block.theme.dim_text
            font.pixelSize: Math.round(18 * block.u)
            RejectPasswordAnimation { id: reject; target: prompt; onFinished: calm.restart() }
            Connections {
                target: authenticator
                function onNoninteractiveError(kind, authenticator) {
                    if (kind & prompt.kind) {
                        prompt.text = Qt.binding(() => authenticator.errorMessage);
                        reject.start();
                    }
                }
            }
            Timer { id: calm; interval: Kirigami.Units.humanMoment; onTriggered: prompt.text = Qt.binding(() => prompt.label) }
        }
        Prompt { kind: ScreenLocker.Authenticator.Fingerprint; label: "Or scan your fingerprint on the reader" }
        Prompt { kind: ScreenLocker.Authenticator.Smartcard; label: "Or use your smart card" }

        Row { // only if there's more than one way to sign in. The buttons are always made: they set how KDE is asked.
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 24 * block.u
            visible: ways.count > 1
            Repeater {
                id: ways
                model: ScreenLocker.AuthenticatorModel
                delegate: Words {
                    id: way
                    required property int type
                    required property string iconName
                    required property bool passwordField
                    required property bool expectingPrompt
                    required property string tooltip
                    required property bool showPrompt
                    required property bool functional
                    readonly property bool chosen: authenticator.authenticator === type

                    function choose() {
                        authenticator.authenticator = type;
                        root.notification = "";
                        block.usesPassword = passwordField;
                        ui.expectingPrompt = expectingPrompt;
                        ui.showPrompt = showPrompt;
                    }
                    text: tooltip
                    enabled: functional
                    color: chosen ? block.theme.text : block.theme.dim_text
                    opacity: functional ? 1 : 0.5
                    activeFocusOnTab: true
                    font { pixelSize: Math.round(18 * block.u); underline: chosen || activeFocus }
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: text
                    Keys.onReturnPressed: choose()
                    Keys.onSpacePressed: choose()
                    onFunctionalChanged: {
                        if (!functional) {
                            root.notification = "";
                            block.usesPassword = false;
                            ui.handleMessage("That way of signing in isn't working. Try another one.");
                        }
                    }
                    Component.onCompleted: if (chosen) { choose(); }
                    MouseArea { anchors.fill: parent; enabled: block.asking; onClicked: way.choose() }
                }
            }
        }
    }
}
