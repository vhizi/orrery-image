// SPDX-FileCopyrightText: 2026 Orrery
// SPDX-License-Identifier: GPL-2.0-or-later
// Text in the theme's own font, colour and case. "ui" is LockScreenUi.
import QtQuick

Text {
    color: ui.theme.text
    textFormat: Text.PlainText
    horizontalAlignment: Text.AlignHCenter
    font.family: ui.bodyFont
    font.capitalization: ui.theme.upper_case ? Font.AllUppercase : Font.MixedCase
}
