/**
 * styles.qml - Centralized color palette for quickshell
 * 
 * All components should import this file and use the defined colors
 * instead of hardcoded hex values. This ensures consistency and
 * makes it easy to apply global color changes.
 */

import QtQuick

// =========================================================
// Core palette (Nord/slate dark)
// =========================================================

// Frame/window color used for corners and outlines
property color frameColor: "#2e3440"

// Shadow color for offset rect shadows
property color shadowColor: "#00000066"

// Accent color for highlights/interactive elements
property color accentColor: "#d2a8ff"

// =========================================================
// Surface colors
// =========================================================

// Base surface for cards/popups
property color cardColor: "#2e3440"

// Surface hover state
property color surfaceHover: "#434c5e"

// =========================================================
// Text/foreground colors
// =========================================================

// Primary foreground text
property color fgColor: "#d8dee9"

// Muted foreground text
property color fgMuted: "#4c566a"

// Secondary accent (used in monitors/lists)
property color secondaryAccent: "#88c0d0"

// =========================================================
// Action/alert colors
// =========================================================

// Danger/warning color
property color dangerColor: "#bf616a"

// Positive/success color
property color positiveColor: "#a3be8c"

// =========================================================
// Bar/launcher specific
// =========================================================

// Background rail color
property color railBg: "#2e3440"

// Rail border color
property color railBorder: "#4c566a"

// Cell background color
property color cellBg: "#3b4252"

// Cell hover color
property color cellHover: "#434c5e"

// =========================================================
// Monitor/dashboard specific
// =========================================================

// Monitor line color
property color lineColor: "#eceff4"

// Monitor fill color (with alpha)
property color fillColor: "#26eceff4"

// =========================================================
// Custom/QML color functions
// =========================================================

// Urgency-based accent for notifications
function urgencyAccent(urgVal) {
    // High urgency = red, medium = yellow, low = green/blue
    if (urgVal >= 0.7) return "#bf616a"
    if (urgVal >= 0.4) return "#ebcb8b"
    return "#88c0d0"
}
