import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import qs.Ui
import qs.Commons
import qs.Commons as Commons

Panel {
  id: root
  moduleName: "caiohat.pen"
  manageIpc: false

  // Bar geometry: one icon slot along the bar, the bar's full thickness across it.
  readonly property bool vertical: bar ? bar.vertical : false
  readonly property int barSize: bar ? bar.barSize : Style.bar.sizeHorizontal

  implicitWidth: vertical ? barSize : button.implicitWidth
  implicitHeight: vertical ? button.implicitHeight : barSize

  readonly property bool hideWhenDisconnected: setting("hideWhenDisconnected", false)
  readonly property bool isVisible: !hideWhenDisconnected || penPresent || penCapacity >= 0 || btConnected
  visible: isVisible

  onOpenedChanged: {
    if (opened && flick) flick.contentY = 0
  }

  // --- Tokens de Tema -----------------------------------------------------
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color accent: Commons.Color.accent
  readonly property color dim: Util.alpha(foreground, 0.66)
  readonly property color rail: Util.alpha(foreground, 0.18)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property string actionBin: "\"" + decodeURIComponent(String(Qt.resolvedUrl("bin/omarchy-pen-action")).replace("file://", "")) + "\""

  // --- Dispositivo Bluetooth Ativo ---------------------------------------
  readonly property var devices: (typeof Bluetooth !== "undefined" && Bluetooth && Bluetooth.devices) ? Bluetooth.devices.values : []

  readonly property var btPenDevice: {
    for (var i = 0; i < devices.length; i++) {
      var d = devices[i]
      if (!d) continue
      var n = ((d.name || "") + " " + (d.deviceName || "") + " " + (d.alias || "")).toLowerCase()
      if (n.indexOf("pen") !== -1 || n.indexOf("stylus") !== -1 || n.indexOf("pn579x") !== -1 || n.indexOf("wacom") !== -1) {
        return d
      }
    }
    return null
  }

  readonly property int btCapacity: (btPenDevice && btPenDevice.batteryAvailable && btPenDevice.battery !== undefined && btPenDevice.battery >= 0)
    ? Math.round(btPenDevice.battery * 100)
    : -1

  property int lastKnownBtBattery: -1
  onBtCapacityChanged: {
    if (btCapacity >= 0) {
      lastKnownBtBattery = btCapacity
      run(actionBin + " set-battery " + btCapacity)
    }
  }

  // --- Dados Coletados ----------------------------------------------------
  property var penData: ({})
  property bool hasData: false

  onPenDataChanged: {
    if (penData && Number(penData.last_battery) >= 0 && lastKnownBtBattery < 0) {
      lastKnownBtBattery = Number(penData.last_battery)
    }
  }

  readonly property int refreshIntervalSec: Math.max(1, Math.min(60, Number(setting("refreshIntervalSec", 3)) || 3))
  readonly property int penLowThreshold: Number(setting("penLowThreshold", 20)) || 20

  readonly property string collectorPath: decodeURIComponent(
    String(Qt.resolvedUrl("pen-collector")).replace("file://", ""))

  readonly property bool btConnected: (btPenDevice && btPenDevice.connected) || penData.bt_connected === true
  readonly property bool penPresent: penData.present === true || btConnected
  readonly property int penCapacity: lastKnownBtBattery >= 0 ? lastKnownBtBattery : (Number(penData.capacity) >= 0 ? Number(penData.capacity) : -1)
  readonly property bool penLow: penCapacity >= 0 && penCapacity <= penLowThreshold
  readonly property bool touchscreenOn: pendingTouch !== undefined ? pendingTouch : (penData.touchscreen !== false)
  property var pendingTouch: undefined

  // Slot em edicao no seletor de acoes ("" = nenhum, "single", "double", "long")
  property string editingSlot: ""

  readonly property var actions: penData.actions || ({
    single: "xournalpp",
    double: "screenshot_region",
    long: "ocr"
  })

  readonly property string sideProfile: penData.side_profile || "study"
  readonly property string pressureProfile: penData.pressure_profile || "medium"
  readonly property string outputTarget: penData.output_target || "eDP-1"



  readonly property bool xoppRunning: penData.xopp_running === true
  readonly property bool rnoteRunning: penData.rnote_running === true

  function sideProfileSummary(p) {
    switch (p) {
      case "study":
        return "• Upper: Translucent Highlighter (Xournal++) / Brush (Rnote)\n• Lower (Tip): Instant Eraser"
      case "art":
        return "• Upper: Selection Lasso (Xournal++ & Rnote)\n• Lower (Tip): Precision Eraser"
      case "productivity":
        return "• Upper: Hand / Pan (Xournal++) / Selector (Rnote)\n• Lower (Tip): Eraser / Tools"
      case "presentation":
        return "• Upper: Laser Pointer (Xournal++) / Tools (Rnote)\n• Lower (Tip): Highlighter / Shapes"
      default:
        return "• Upper: Custom\n• Lower (Tip): Eraser"
    }
  }

  // Action catalog with tested nerd font icons
  readonly property var actionCatalog: [
    { id: "xournalpp", icon: "󰏬", label: "Xournal++ (Notes)" },
    { id: "rnote", icon: "󰕚", label: "Rnote (Sketchbook)" },
    { id: "ocr", icon: "󰴑", label: "Text OCR Capture" },
    { id: "screenshot_region", icon: "󰹑", label: "Region Screenshot" },
    { id: "screenshot_smart", icon: "󰄀", label: "Interactive Capture" },
    { id: "screenshot_fullscreen", icon: "󰹊", label: "Fullscreen Capture" },
    { id: "toggle_touch", icon: "󰐥", label: "Toggle Touchscreen" },
    { id: "menu", icon: "󰍜", label: "Omarchy Menu" },
    { id: "calculator", icon: "󰃬", label: "Calculator" }
  ]

  function actionInfo(actId) {
    for (var i = 0; i < actionCatalog.length; i++) {
      if (actionCatalog[i].id === actId) return actionCatalog[i]
    }
    return { id: actId, icon: "󰘚", label: actId || "None" }
  }

  readonly property var validActions: ["xournalpp", "rnote", "ocr", "screenshot_region", "screenshot_smart", "screenshot_fullscreen", "toggle_touch", "menu", "calculator"]
  readonly property var validSlots: ["single", "double", "long"]
  readonly property var validProfiles: ["study", "art", "productivity", "presentation"]
  readonly property var validPressures: ["soft", "medium", "firm"]
  readonly property var validOutputs: ["eDP-1", "all", "auto"]

  function run(cmd) { if (bar) bar.run(cmd) }

  function setAction(slot, actId) {
    if (validSlots.indexOf(slot) === -1 || validActions.indexOf(actId) === -1) return
    run(actionBin + " set " + slot + " " + actId)
    var updated = Object.assign({}, actions)
    updated[slot] = actId
    penData.actions = updated
    editingSlot = ""
  }

  function triggerAction(actId) {
    if (validActions.indexOf(actId) === -1) return
    run(actionBin + " trigger " + actId)
  }

  function setSideProfile(prof) {
    if (validProfiles.indexOf(prof) === -1) return
    run(actionBin + " set-side-profile " + prof)
    penData.side_profile = prof
  }

  function setPressureProfile(lvl) {
    if (validPressures.indexOf(lvl) === -1) return
    run(actionBin + " set-pressure " + lvl)
    penData.pressure_profile = lvl
  }

  function setPressure(lvl) { setPressureProfile(lvl) }

  function setOutputTarget(tgt) {
    if (validOutputs.indexOf(tgt) === -1 && !/^[a-zA-Z0-9_-]{1,32}$/.test(tgt)) return
    run(actionBin + " set-output " + tgt)
    penData.output_target = tgt
  }

  function setOutput(tgt) { setOutputTarget(tgt) }

  function toggleTouchscreen() {
    pendingTouch = !touchscreenOn
    run(actionBin + " trigger toggle_touch")
  }

  // --- Native C Collector Process -----------------------------------------
  Process {
    id: collectorProc
    command: [root.collectorPath, "--interval", String(root.refreshIntervalSec)]
    running: true

    stdout: SplitParser {
      splitMarker: "\n"
      onRead: function(line) {
        if (!line || line.trim() === "") return
        if (line.length > 4096) return // Bounded producer line limit
        try {
          var parsed = JSON.parse(line.trim())
          if (typeof parsed !== "object" || parsed === null) return
          if (typeof parsed.present !== "boolean") return
          if (typeof parsed.capacity !== "number") return

          root.penData = parsed
          root.hasData = true
          if (root.pendingTouch !== undefined && parsed.touchscreen === root.pendingTouch) {
            root.pendingTouch = undefined
          }
        } catch (e) {}
      }
    }

    onExited: function() { restartTimer.start() }
  }

  Timer {
    id: restartTimer
    interval: 3000
    repeat: false
    onTriggered: { if (!collectorProc.running) collectorProc.running = true }
  }

  Component.onDestruction: {
    restartTimer.stop()
    if (collectorProc.running) {
      collectorProc.running = false
    }
  }

  IpcHandler {
    target: "caiohat.pen"

    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function toggle() { root.toggle() }
  }

  // --- Taskbar Widget Button ----------------------------------------------
  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰏬"
    tooltipText: "Active Stylus & Digitizer\n" +
      (root.penCapacity >= 0 ? "Battery: " + root.penCapacity + "%\n" : "") +
      (root.btConnected ? "󰂱 Bluetooth: Connected\n" : "󰂲 Bluetooth: Standby (BLE)\n") +
      "Click to open stylus panel"
    onPressed: root.toggle()
  }

  // --- Janela Flutuante com KeyboardPanel ----------------------------------
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(720))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight + Style.space(24)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height

        Column {
          id: column
          x: Style.space(12)
          y: Style.space(12)
          width: parent.width - Style.space(24)
          spacing: Style.space(10)

        // ── Header / Identificacao da Caneta ───────────────────────
        Item {
          width: parent.width
          implicitHeight: Math.max(heroBox.implicitHeight, titleCol.implicitHeight, heroBattery.implicitHeight)

          Rectangle {
            id: heroBox
            width: 36
            height: 36
            radius: Style.cornerRadius
            color: Util.alpha(root.accent, 0.14)
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            Text {
              anchors.centerIn: parent
              text: "󰏬"
              color: root.accent
              font.family: root.fontFamily
              font.pixelSize: (Style.font && Style.font.title) ? Style.font.title : 16
            }
          }

          Column {
            id: titleCol
            anchors.left: heroBox.right
            anchors.leftMargin: Style.space(10)
            anchors.right: heroBattery.left
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(1)

            Text {
              width: parent.width
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: root.penData.model || "Active Stylus / Wacom AES"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: (Style.font && Style.font.body) ? Style.font.body : 13
              font.bold: true
            }
            Text {
              width: parent.width
              elide: Text.ElideRight
              textFormat: Text.PlainText
              text: root.penCapacity >= 0
                ? ("Active Digitizer · " + (root.btConnected ? "󰂱 Bluetooth Paired" : "󰂲 BLE Standby"))
                : "Stylus out of range"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            }
          }

          Text {
            id: heroBattery
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.penCapacity >= 0 ? (root.penCapacity + "%") : "--"
            color: root.penLow ? root.urgent : root.foreground
            font.family: root.fontFamily
            font.pixelSize: (Style.font && Style.font.title) ? Style.font.title : 18
            font.bold: true
          }
        }

        PanelSeparator { width: parent.width }
        PanelSectionHeader { width: parent.width; text: "BATTERY & STATUS" }

        // ── Battery Meter ───────────────────────────────────────────
        Column {
          width: parent.width
          spacing: Style.space(4)

          Meter {
            width: parent.width
            label: "Stylus Battery Level"
            valueText: root.penCapacity >= 0 ? (root.penCapacity + "%") : "Waiting for reading"
            fraction: root.penCapacity >= 0 ? (root.penCapacity / 100.0) : 0
            fillColor: root.penLow ? root.urgent : root.accent
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Text {
            width: parent.width
            text: {
              if (root.penCapacity >= 75) return "Battery health excellent."
              if (root.penCapacity >= 30) return "Battery level adequate."
              if (root.penCapacity >= 0) return "Low battery — consider charging or replacing battery."
              return "Bring stylus near the screen to read battery charge."
            }
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
          }
        }

        PanelSeparator { width: parent.width }
        PanelSectionHeader { width: parent.width; text: "TABLET MODE & TOUCH" }

        Button {
          width: parent.width
          bordered: true
          selected: !root.touchscreenOn
          foreground: !root.touchscreenOn ? root.accent : root.foreground
          fontFamily: root.fontFamily
          fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
          text: root.touchscreenOn ? "󰐥  Touchscreen: Enabled" : "󰏬  Tablet Mode: Active (Pen only)"
          tooltipText: "Disables capacitive finger touch so you can rest your hand naturally on the screen without accidental touches."
          onClicked: root.toggleTouchscreen()
        }

        PanelSeparator { width: parent.width }
        PanelSectionHeader { width: parent.width; text: "DISPLAY MAPPING" }

        Row {
          width: parent.width
          spacing: Style.space(6)
          readonly property real cellW: (width - (spacing * 2)) / 3

          Button {
            width: parent.cellW
            bordered: true
            selected: root.outputTarget === "eDP-1" || root.outputTarget === "auto"
            foreground: (root.outputTarget === "eDP-1" || root.outputTarget === "auto") ? root.accent : root.foreground
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰍹  Integrated"
            tooltipText: "Locks pen and touch to internal laptop screen (prevents stretching with external monitors)"
            onClicked: root.setOutputTarget("eDP-1")
          }

          Button {
            width: parent.cellW
            bordered: true
            selected: root.outputTarget === "all"
            foreground: root.outputTarget === "all" ? root.accent : root.foreground
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰍺  All"
            tooltipText: "Maps pen input across all connected external and internal displays"
            onClicked: root.setOutputTarget("all")
          }

          Button {
            width: parent.cellW
            bordered: true
            selected: root.outputTarget !== "eDP-1" && root.outputTarget !== "auto" && root.outputTarget !== "all"
            foreground: (root.outputTarget !== "eDP-1" && root.outputTarget !== "auto" && root.outputTarget !== "all") ? root.accent : root.foreground
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰄀  Auto"
            tooltipText: "Auto-detects active digitizer display"
            onClicked: root.setOutputTarget("auto")
          }
        }

        PanelSeparator { width: parent.width }
        PanelSectionHeader { width: parent.width; text: "PRESSURE SENSITIVITY" }

        Row {
          width: parent.width
          spacing: Style.space(6)
          readonly property real cellW: (width - (spacing * 2)) / 3

          Button {
            width: parent.cellW
            bordered: true
            selected: root.pressureProfile === "soft"
            foreground: root.pressureProfile === "soft" ? root.accent : root.foreground
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰏤  Soft"
            tooltipText: "Soft curve (1.8x): responsive light strokes for effortless handwriting"
            onClicked: root.setPressureProfile("soft")
          }

          Button {
            width: parent.cellW
            bordered: true
            selected: root.pressureProfile === "medium"
            foreground: root.pressureProfile === "medium" ? root.accent : root.foreground
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰏬  Standard"
            tooltipText: "Linear curve (1.0x): standard 1:1 digitizer hardware sensitivity"
            onClicked: root.setPressureProfile("medium")
          }

          Button {
            width: parent.cellW
            bordered: true
            selected: root.pressureProfile === "firm"
            foreground: root.pressureProfile === "firm" ? root.accent : root.foreground
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰠮  Firm"
            tooltipText: "Firm curve (0.5x): high control for precision sketching and calligraphy"
            onClicked: root.setPressureProfile("firm")
          }
        }

        PanelSeparator { width: parent.width }
        PanelSectionHeader { width: parent.width; text: "TOP BUTTON SHORTCUTS (BLUETOOTH)" }

        // ── Top Button Action Slots ────────────────────────────────
        Repeater {
          model: [
            { slot: "single", name: "1 Click", sub: "Single tap", act: root.actions.single || "xournalpp" },
            { slot: "double", name: "2 Clicks", sub: "Double tap", act: root.actions.double || "screenshot_region" },
            { slot: "long",   name: "Hold",   sub: "Press ~1s", act: root.actions.long || "ocr" }
          ]

          delegate: Column {
            id: slotDelegate
            required property var modelData
            readonly property string currentSlot: modelData.slot
            readonly property string currentSlotName: modelData.name
            readonly property string currentSlotSub: modelData.sub
            readonly property string currentSlotAct: modelData.act
            readonly property bool isEditing: root.editingSlot === currentSlot
            width: parent.width
            spacing: Style.space(4)

            // Row 1: Slot title + Test Button
            Item {
              width: parent.width
              implicitHeight: Math.max(slotTitleText.implicitHeight, testBtn.implicitHeight)

              Text {
                id: slotTitleText
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: slotDelegate.currentSlotName + " (" + slotDelegate.currentSlotSub + "):"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
                font.bold: true
              }

              Button {
                id: testBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                bordered: true
                foreground: root.accent
                fontFamily: root.fontFamily
                fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
                text: "Test"
                tooltipText: "Trigger this action now"
                onClicked: root.triggerAction(slotDelegate.currentSlotAct)
              }
            }

            // Row 2: Selected Action Selector Button
            Button {
              width: parent.width
              bordered: true
              selected: slotDelegate.isEditing
              foreground: slotDelegate.isEditing ? root.accent : root.foreground
              fontFamily: root.fontFamily
              fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
              text: root.actionInfo(slotDelegate.currentSlotAct).icon + "  " + root.actionInfo(slotDelegate.currentSlotAct).label + "    " + (slotDelegate.isEditing ? "󰅃" : "󰅂")
              tooltipText: "Click to choose another action from catalog"
              onClicked: {
                if (root.editingSlot === slotDelegate.currentSlot) {
                  root.editingSlot = ""
                } else {
                  root.editingSlot = slotDelegate.currentSlot
                }
              }
            }

            // Quick Selection Grid
            Item {
              width: parent.width
              implicitHeight: slotDelegate.isEditing ? actionGrid.implicitHeight + Style.space(4) : 0
              visible: slotDelegate.isEditing
              clip: true

              Behavior on implicitHeight {
                NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
              }

              Grid {
                id: actionGrid
                width: parent.width
                columns: 2
                spacing: Style.space(4)
                readonly property real cellWidth: (width - spacing) / 2

                Repeater {
                  model: root.actionCatalog
                  delegate: Button {
                    id: actItem
                    required property var modelData
                    width: actionGrid.cellWidth
                    bordered: true
                    selected: slotDelegate.currentSlotAct === modelData.id
                    foreground: slotDelegate.currentSlotAct === modelData.id ? root.accent : root.foreground
                    fontFamily: root.fontFamily
                    fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 10
                    text: modelData.icon + "  " + modelData.label
                    tooltipText: "Assign " + modelData.label + " to " + slotDelegate.currentSlotName
                    onClicked: root.setAction(slotDelegate.currentSlot, modelData.id)
                  }
                }
              }
            }
          }
        }

        PanelSeparator { width: parent.width }
        PanelSectionHeader { width: parent.width; text: "BARREL BUTTON PROFILES (DIGITIZER)" }

        Grid {
          width: parent.width
          columns: 2
          spacing: Style.space(6)
          readonly property real cellW: (width - spacing) / 2

          Button {
            width: parent.cellW
            bordered: true
            selected: root.sideProfile === "study"
            foreground: root.sideProfile === "study" ? root.accent : root.foreground
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰠮  Study"
            tooltipText: "Upper: Highlighter · Lower: Eraser"
            onClicked: root.setSideProfile("study")
          }

          Button {
            width: parent.cellW
            bordered: true
            selected: root.sideProfile === "art"
            foreground: root.sideProfile === "art" ? root.accent : root.foreground
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰏤  Art & Drawing"
            tooltipText: "Upper: Selection Lasso · Lower: Eraser"
            onClicked: root.setSideProfile("art")
          }

          Button {
            width: parent.cellW
            bordered: true
            selected: root.sideProfile === "productivity"
            foreground: root.sideProfile === "productivity" ? root.accent : root.foreground
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰍹  Productivity"
            tooltipText: "Upper: Hand / Pan · Lower: Eraser"
            onClicked: root.setSideProfile("productivity")
          }

          Button {
            width: parent.cellW
            bordered: true
            selected: root.sideProfile === "presentation"
            foreground: root.sideProfile === "presentation" ? root.accent : root.foreground
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰈈  Presentation"
            tooltipText: "Upper: Laser Pointer · Lower: Highlighter"
            onClicked: root.setSideProfile("presentation")
          }
        }

        Rectangle {
          width: parent.width
          implicitHeight: profileSummaryCol.implicitHeight + Style.space(16)
          radius: Style.cornerRadius
          color: Util.alpha(root.foreground, 0.05)
          border.color: Util.alpha(root.foreground, 0.12)
          border.width: 1

          Column {
            id: profileSummaryCol
            anchors.fill: parent
            anchors.margins: Style.space(8)
            spacing: Style.space(4)

            Text {
              width: parent.width
              text: "Active Digitizer Mapping:"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
              font.bold: true
            }

            Text {
              width: parent.width
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: root.sideProfileSummary(root.sideProfile) + ((root.xoppRunning || root.rnoteRunning) ? "\n\n💡 Note-taking app is open in background. Restart the app to reload the selected profile." : "")
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            }
          }
        }

        PanelSeparator { width: parent.width }
        PanelSectionHeader { width: parent.width; text: "QUICK TOOLS" }

        Grid {
          width: parent.width
          columns: 2
          spacing: Style.space(6)
          readonly property real cellW: (width - spacing) / 2

          Button {
            width: parent.cellW
            bordered: true
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰏬  Xournal++"
            tooltipText: "Open Xournal++ note-taking application"
            onClicked: root.triggerAction("xournalpp")
          }

          Button {
            width: parent.cellW
            bordered: true
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰕚  Rnote"
            tooltipText: "Open Rnote vector sketching application"
            onClicked: root.triggerAction("rnote")
          }

          Button {
            width: parent.cellW
            bordered: true
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰴑  Text OCR"
            tooltipText: "Extract text from screen area directly to clipboard"
            onClicked: root.triggerAction("ocr")
          }

          Button {
            width: parent.cellW
            bordered: true
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰹑  Screenshot"
            tooltipText: "Capture screen region and copy to clipboard"
            onClicked: root.triggerAction("screenshot_region")
          }
        }
      }
    }
  }
}
}
