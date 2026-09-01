import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import qs.Ui
import qs.Commons

Panel {
  id: root
  moduleName: "caiohat.pen"
  manageIpc: false

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property bool hideWhenDisconnected: setting("hideWhenDisconnected", false)
  readonly property bool isVisible: !hideWhenDisconnected || penPresent || penCapacity >= 0 || btConnected
  visible: isVisible

  // --- Tokens de Tema -----------------------------------------------------
  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property color accent: Color.accent
  readonly property color dim: Util.alpha(foreground, 0.66)
  readonly property color rail: Util.alpha(foreground, 0.18)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property string actionBin: "omarchy-pen-action"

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

  // Catalogo de acoes com icones testados e compativeis
  readonly property var actionCatalog: [
    { id: "xournalpp", icon: "󰏬", label: "Xournal++ (Notas)" },
    { id: "rnote", icon: "󰕚", label: "Rnote (Quadro)" },
    { id: "ocr", icon: "󰴑", label: "Captura OCR" },
    { id: "screenshot_region", icon: "󰹑", label: "Captura Região" },
    { id: "screenshot_smart", icon: "󰄀", label: "Captura Interativa" },
    { id: "screenshot_fullscreen", icon: "󰹊", label: "Tela Cheia" },
    { id: "toggle_touch", icon: "󰐥", label: "Touchscreen" },
    { id: "menu", icon: "󰍜", label: "Menu Omarchy" },
    { id: "calculator", icon: "󰃬", label: "Calculadora" }
  ]

  function actionInfo(actId) {
    for (var i = 0; i < actionCatalog.length; i++) {
      if (actionCatalog[i].id === actId) return actionCatalog[i]
    }
    return { id: actId, icon: "󰘚", label: actId || "Nenhuma" }
  }

  function setAction(slot, actId) {
    run(actionBin + " set " + slot + " " + actId)
    var updated = Object.assign({}, actions)
    updated[slot] = actId
    penData.actions = updated
    editingSlot = ""
  }

  function run(cmd) { if (bar) bar.run(cmd) }

  function triggerAction(actId) {
    run(actionBin + " exec " + actId)
  }

  function toggleTouchscreen() {
    pendingTouch = !touchscreenOn
    run(actionBin + " toggle-touch")
  }

  // --- Processo Coletor em C ----------------------------------------------
  Process {
    id: collectorProc
    command: [root.collectorPath, "--interval", String(root.refreshIntervalSec)]
    running: true

    stdout: SplitParser {
      splitMarker: "\n"
      onRead: function(line) {
        if (!line || line.trim() === "") return
        try {
          var parsed = JSON.parse(line.trim())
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

  // --- Botão na Barra de Tarefas ------------------------------------------
  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰏬"
    tooltipText: "Caneta Digitalizadora & Wacom\n" +
      (root.penCapacity >= 0 ? "Bateria: " + root.penCapacity + "%\n" : "") +
      (root.btConnected ? "󰂱 Bluetooth: Conectado\n" : "󰂲 Bluetooth: Em repouso (Standby)\n") +
      "Clique para abrir o painel da caneta"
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
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(620))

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
              text: root.penData.model || "Caneta Wacom / Active Stylus"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: (Style.font && Style.font.body) ? Style.font.body : 13
              font.bold: true
            }
            Text {
              width: parent.width
              elide: Text.ElideRight
              text: root.penCapacity >= 0
                ? ("Digitalizador Ativo · " + (root.btConnected ? "󰂱 Bluetooth Pareado" : "󰂲 BLE em Repouso"))
                : "Caneta fora de alcance"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            }
          }

          Text {
            id: heroBattery
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.penCapacity >= 0 ? (root.penCapacity + "%") : "--"
            color: root.penLow ? root.urgent : root.foreground
            font.family: root.fontFamily
            font.pixelSize: (Style.font && Style.font.title) ? Style.font.title : 18
            font.bold: true
          }
        }

        PanelSeparator { width: parent.width }
        PanelSectionHeader { width: parent.width; text: "BATERIA & ESTADO" }

        // ── Barra de Carga ─────────────────────────────────────────
        Column {
          width: parent.width
          spacing: Style.space(4)

          Meter {
            width: parent.width
            label: "Nível de Carga da Bateria"
            valueText: root.penCapacity >= 0 ? (root.penCapacity + "%") : "Aguardando leitura"
            fraction: root.penCapacity >= 0 ? (root.penCapacity / 100.0) : 0
            fillColor: root.penLow ? root.urgent : root.accent
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Text {
            width: parent.width
            text: {
              if (root.penCapacity >= 75) return "Bateria com carga excelente."
              if (root.penCapacity >= 30) return "Nível de bateria adequado."
              if (root.penCapacity >= 0) return "Bateria fraca — considere recarregar ou trocar a pilha."
              return "Aproxime a caneta da tela para ler o nível de carga."
            }
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
          }
        }

        PanelSeparator { width: parent.width }
        PanelSectionHeader { width: parent.width; text: "MODO PRANCHETA & TOQUE" }

        Button {
          width: parent.width
          bordered: true
          selected: !root.touchscreenOn
          foreground: !root.touchscreenOn ? root.accent : root.foreground
          fontFamily: root.fontFamily
          fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
          text: root.touchscreenOn ? "󰐥  Touchscreen: Ativado" : "󰏬  Modo Prancheta: Ativado (Apenas caneta)"
          tooltipText: "Desativa o toque capacitivo dos dedos para desenhar ou escrever apoiando a mão confortavelmente na tela sem toques acidentais."
          onClicked: root.toggleTouchscreen()
        }

        PanelSeparator { width: parent.width }
        PanelSectionHeader { width: parent.width; text: "ATALHOS DO BOTÃO SUPERIOR (BLUETOOTH)" }

        // ── Slots de Ação do Botão Superior ─────────────────────────
        Repeater {
          model: [
            { slot: "single", name: "1 Clique", sub: "Toque simples", act: root.actions.single || "xournalpp" },
            { slot: "double", name: "2 Cliques", sub: "Toque duplo", act: root.actions.double || "screenshot_region" },
            { slot: "long",   name: "Segurar",   sub: "Pressionar ~1s", act: root.actions.long || "ocr" }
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

            // Linha 1: Titulo do slot + Botao Testar
            Item {
              width: parent.width
              implicitHeight: Math.max(slotTitleText.implicitHeight, testBtn.implicitHeight)

              Text {
                id: slotTitleText
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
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
                text: "Testar"
                tooltipText: "Disparar a ação agora"
                onClicked: root.triggerAction(slotDelegate.currentSlotAct)
              }
            }

            // Linha 2: Botao de Selecao de Acao
            Button {
              width: parent.width
              bordered: true
              selected: slotDelegate.isEditing
              foreground: slotDelegate.isEditing ? root.accent : root.foreground
              fontFamily: root.fontFamily
              fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
              text: root.actionInfo(slotDelegate.currentSlotAct).icon + "  " + root.actionInfo(slotDelegate.currentSlotAct).label + "    " + (slotDelegate.isEditing ? "󰅃" : "󰅂")
              tooltipText: "Clique para escolher outra ação na grade"
              onClicked: {
                root.editingSlot = slotDelegate.isEditing ? "" : slotDelegate.currentSlot
              }
            }

            // Linha 3: Grade de 2 colunas para selecao rapida quando aberto
            Rectangle {
              width: parent.width
              visible: slotDelegate.isEditing
              implicitHeight: pickerCol.implicitHeight + Style.space(12)
              radius: Style.cornerRadius
              color: Util.alpha(root.foreground, 0.04)
              border.width: Style.normalBorderWidth
              border.color: Util.alpha(root.accent, 0.35)

              Column {
                id: pickerCol
                x: Style.space(6)
                y: Style.space(6)
                width: parent.width - Style.space(12)
                spacing: Style.space(4)

                Text {
                  text: "Selecione a ação desejada:"
                  color: root.accent
                  font.family: root.fontFamily
                  font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
                  font.bold: true
                }

                Grid {
                  width: parent.width
                  columns: 2
                  spacing: Style.space(4)
                  readonly property real colW: (width - spacing) / 2

                  Repeater {
                    model: root.actionCatalog
                    delegate: Button {
                      required property var modelData
                      required property int index
                      width: parent.colW
                      bordered: true
                      selected: modelData.id === root.actions[slotDelegate.currentSlot]
                      foreground: selected ? root.accent : root.foreground
                      fontFamily: root.fontFamily
                      fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
                      text: modelData.icon + " " + modelData.label
                      onClicked: root.setAction(slotDelegate.currentSlot, modelData.id)
                    }
                  }
                }
              }
            }
          }
        }

        PanelSeparator { width: parent.width }
        PanelSectionHeader { width: parent.width; text: "BOTÕES LATERAIS DO CORPO (DIGITALIZADOR)" }

        Rectangle {
          width: parent.width
          implicitHeight: barrelCol.implicitHeight + Style.space(12)
          radius: Style.cornerRadius
          color: Util.alpha(root.foreground, 0.04)

          Column {
            id: barrelCol
            x: Style.space(8)
            y: Style.space(6)
            width: parent.width - Style.space(16)
            spacing: Style.space(6)

            Item {
              width: parent.width
              implicitHeight: Math.max(btnInfTitle.implicitHeight, btnInfDesc.implicitHeight)
              Text {
                id: btnInfTitle
                anchors.left: parent.left
                anchors.top: parent.top
                text: "󰚥  Botão Inferior (Perto da ponta):"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
                font.bold: true
              }
            }
            Text {
              width: parent.width
              wrapMode: Text.WordWrap
              text: "• No Xournal++: Borracha Instantânea (ao segurar).\n• No Rnote: Apagador rápido."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            }

            PanelSeparator { width: parent.width }

            Item {
              width: parent.width
              implicitHeight: Math.max(btnSupTitle.implicitHeight, btnSupDesc.implicitHeight)
              Text {
                id: btnSupTitle
                anchors.left: parent.left
                anchors.top: parent.top
                text: "󰏫  Botão Superior (Mais acima):"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
                font.bold: true
              }
            }
            Text {
              width: parent.width
              wrapMode: Text.WordWrap
              text: "• No Xournal++: Marca-Texto translúcido (#ffffff00).\n• No Desktop / Navegador: Clique Direito do Mouse."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            }
          }
        }

        PanelSeparator { width: parent.width }
        PanelSectionHeader { width: parent.width; text: "FERRAMENTAS RÁPIDAS" }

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
            tooltipText: "Abrir o aplicativo de anotações Xournal++"
            onClicked: root.triggerAction("xournalpp")
          }

          Button {
            width: parent.cellW
            bordered: true
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰕚  Rnote"
            tooltipText: "Abrir o aplicativo de desenho vetorial Rnote"
            onClicked: root.triggerAction("rnote")
          }

          Button {
            width: parent.cellW
            bordered: true
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰴑  Captura OCR"
            tooltipText: "Extrair texto da tela diretamente para a área de transferência"
            onClicked: root.triggerAction("ocr")
          }

          Button {
            width: parent.cellW
            bordered: true
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: "󰹑  Screenshot"
            tooltipText: "Capturar região da tela e copiar para a área de transferência"
            onClicked: root.triggerAction("screenshot_region")
          }
          }
        }
      }
    }
  }
}
