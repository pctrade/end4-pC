import QtQuick
import qs.modules.dash.common

NumberAnimation {
    duration: Motion.normal
    easing.type: Easing.BezierSpline
    easing.bezierCurve: Motion.decel
}
