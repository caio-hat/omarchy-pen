import QtQuick
import qs.Commons
import qs.Commons as Commons

Item {
  id: root

  property string label: ""
  property string valueText: ""
  property real fraction: 0                 // 0..1
  property color fillColor: Commons.Color.accent
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family

  readonly property color dim: Util.alpha(foreground, 0.66)
  readonly property color rail: Util.alpha(foreground, 0.18)

  implicitHeight: labelText.implicitHeight + track.height + Style.space(5)

  Text {
    id: labelText
    anchors.left: parent.left
    textFormat: Text.PlainText
    text: root.label
    color: root.dim
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
  }

  Text {
    anchors.right: parent.right
    textFormat: Text.PlainText
    text: root.valueText
    color: root.fillColor
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
    font.bold: true
  }

  Rectangle {
    id: track
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: labelText.bottom
    anchors.topMargin: Style.space(3)
    height: Style.space(4)
    radius: height / 2
    color: root.rail
  }

  Rectangle {
    anchors.left: track.left
    anchors.top: track.top
    height: track.height
    radius: track.radius
    width: Math.max(0, Math.min(1, root.fraction)) * track.width
    color: root.fillColor
    Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
  }
}
