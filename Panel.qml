import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons

/**
 * Plugin caiohat.pen -- Central de Controle da Dell Active Pen & Digitalizador Wacom AES.
 *
 * Visual padronizado conforme diretivas do projeto e tokens do Omarchy.
 * - Iconografia 100% Nerd Fonts (sem emojis e sem glifos conflitantes).
 * - Cores derivadas de tokens de tema (Color.foreground, Color.accent, Color.urgent, Util.alpha).
 * - Grade compacta de 2 colunas para selecao rapida de acoes.
 */
Panel {
  id: root
  moduleName: "caiohat.pen"
  ipcTarget: "caiohat.pen"
  manageIpc: true

  readonly property bool hideWhenDisconnected: setting("hideWhenDisconnected", true)
  readonly property bool isVisible: !hideWhenDisconnected || penPresent || penCapacity >= 0 || btConnected

  implicitWidth: isVisible ? button.implicitWidth : 0
  implicitHeight: isVisible ? button.implicitHeight : 0
  visible: isVisible

  // --- Tokens de Tema -----------------------------------------------------
  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property color accent: Color.accent
  readonly property color dim: Util.alpha(foreground, 0.66)
  readonly property color rail: Util.alpha(foreground, 0.18)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property string binPath: "/home/caiotechlabs/.local/bin"

  // --- Dados Coletados ----------------------------------------------------
  property var penData: ({})
  property bool hasData: false

  readonly property int refreshIntervalSec: Math.max(1, Math.min(60, Number(setting("refreshIntervalSec", 3)) || 3))
  readonly property int penLowThreshold: Number(setting("penLowThreshold", 20)) || 20

  readonly property string collectorPath: decodeURIComponent(
    String(Qt.resolvedUrl("pen-collector")).replace("file://", ""))

  readonly property bool penPresent: penData.present === true
  readonly property int penCapacity: Number(penData.capacity) >= 0 ? Number(penData.capacity) : -1
  readonly property bool penLow: penCapacity >= 0 && penCapacity <= penLowThreshold
  readonly property bool btConnected: penData.bt_connected === true
  readonly property bool touchscreenOn: pendingTouch !== undefined ? pendingTouch : (penData.touchscreen !== false)
  property var pendingTouch: undefined

  // Slot em edicao no seletor de acoes ("" = nenhum, "single", "double", "long")
  property string editingSlot: ""

  readonly property var actions: penData.actions || ({
    single: "xournalpp",
    double: "screenshot_region",
    long: "ocr"
  })

  readonly property string currentSideProfile: penData.side_profile || "study"

  readonly property var sideProfiles: [
    { id: "study", icon: "󰏫", label: "Estudo (Marca-Texto)", desc: "Superior: Marca-Texto Amarelo · Inferior: Borracha Instantânea" },
    { id: "drawing", icon: "󰚥", label: "Desenho (Laço)", desc: "Superior: Laço de Seleção · Inferior: Borracha Instantânea" },
    { id: "geometry", icon: "󰘚", label: "Geometria (Régua)", desc: "Superior: Formas/Retângulo · Inferior: Borracha Instantânea" },
    { id: "pointer", icon: "󰛨", label: "Laser (Apresentação)", desc: "Superior: Apontador Laser · Inferior: Borracha Instantânea" }
  ]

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
    run(binPath + "/omarchy-pen-action set " + slot + " " + actId)
    var updated = Object.assign({}, actions)
    updated[slot] = actId
    penData.actions = updated
    editingSlot = ""
  }

  function setSideProfile(profId) {
    run(binPath + "/omarchy-pen-action profile " + profId)
    var updated = Object.assign({}, penData)
    updated.side_profile = profId
    penData = updated
  }

  function run(cmd) { if (bar) bar.run(cmd) }

  function triggerAction(actId) {
    run(binPath + "/omarchy-pen-action exec " + actId)
  }

  function toggleTouchscreen() {
    pendingTouch = !touchscreenOn
    run(binPath + "/omarchy-pen-action toggle-touch")
  }

  // --- Processo Coletor em C ----------------------------------------------
  Process {
    id: collectorProc
    command: [root.collectorPath, "--interval", String(root.refreshIntervalSec)]
    running: true

    stdout: SplitParser {
      onRead: function(line) {
        if (!line) return
        var trimmed = String(line).trim()
        if (trimmed === "" || !trimmed.startsWith("{")) return
        try {
          var d = JSON.parse(trimmed)
          root.penData = d
          root.hasData = true
          root.pendingTouch = undefined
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

  // --- Botao da Barra de Status -------------------------------------------
  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰏬" + (root.penCapacity >= 0 ? " " + root.penCapacity + "%" : "")
    tooltipText: "Dell Active Pen / Wacom Stylus\n" +
      (root.penCapacity >= 0 ? "Bateria: " + root.penCapacity + "%\n" : "") +
      (root.btConnected ? "󰂱 Bluetooth: Conectado\n" : "󰂲 Bluetooth: Em repouso (Standby)\n") +
      "Clique para abrir o painel da caneta"
    active: root.penLow
    fontSize: Style.font.bodySmall
    horizontalMargin: 6.0
    verticalPadding: 5.0
    onPressed: root.toggle()
  }

  // --- Painel Flutuante (KeyboardPanel) -----------------------------------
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
      onCloseRequested: {
        if (root.editingSlot !== "") {
          root.editingSlot = ""
        } else {
          root.close()
        }
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight + Style.space(20)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height

        Item {
          id: scrollZone
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: Style.space(28)
          z: 1
          HoverHandler { id: flickHover }
        }

        ScrollBar.vertical: ScrollBar {
          id: vbar
          policy: ScrollBar.AlwaysOn
          width: Style.space(4)
          anchors.right: parent.right
          opacity: (flickHover.hovered || vbar.pressed || flick.moving) ? 1.0 : 0.0
          Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
          contentItem: Rectangle {
            implicitWidth: Style.space(4)
            radius: width / 2
            color: Util.alpha(root.foreground, vbar.pressed ? 0.45 : 0.22)
            Behavior on color { ColorAnimation { duration: 150 } }
          }
          background: Item {}
        }

        Column {
          id: column
          x: Style.space(10)
          width: flick.width - Style.space(20)
          spacing: Style.space(10)

          // ── Cabecalho ─────────────────────────────────────────────
          Item {
            width: parent.width
            implicitHeight: Math.max(titleCol.implicitHeight, Style.space(38))

            Rectangle {
              id: heroBox
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(36)
              height: Style.space(36)
              radius: Style.cornerRadius
              color: Util.alpha(root.accent, 0.15)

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
                text: "Dell Active Pen PN579X"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: (Style.font && Style.font.body) ? Style.font.body : 13
                font.bold: true
              }
              Text {
                width: parent.width
                elide: Text.ElideRight
                text: root.penCapacity >= 0
                  ? ("Wacom AES" + (root.btConnected ? " · 󰂱 Bluetooth Pareado" : " · 󰂲 BLE em Repouso"))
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
              text: root.penCapacity >= 0 ? root.penCapacity + "%" : "—"
              color: root.penLow ? root.urgent : root.accent
              font.family: root.fontFamily
              font.pixelSize: (Style.font && Style.font.display) ? Style.font.display : 22
              font.bold: true
            }
          }

          PanelSeparator { width: parent.width }
          PanelSectionHeader { width: parent.width; text: "BATERIA & ESTADO" }

          Meter {
            width: parent.width
            visible: root.penCapacity >= 0
            foreground: root.foreground
            fontFamily: root.fontFamily
            label: "Carga da Pilha AAAA"
            valueText: root.penCapacity >= 0 ? root.penCapacity + "%" : "—"
            fraction: root.penCapacity >= 0 ? root.penCapacity / 100 : 0
            fillColor: root.penLow ? root.urgent : root.accent
          }

          Text {
            width: parent.width
            wrapMode: Text.WordWrap
            color: root.penLow ? root.urgent : root.dim
            font.family: root.fontFamily
            font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: root.penCapacity < 0
              ? "Sem leitura de carga no momento (aproxime a ponta da tela para ler a pilha)"
              : (root.penLow ? "Atenção: Pilha AAAA fraca! Recomendado trocar." : "Pilha em excelente estado de funcionamento.")
          }

          PanelSeparator { width: parent.width }
          PanelSectionHeader { width: parent.width; text: "MODO PRANCHETA & TOQUE" }

          Button {
            width: parent.width
            bordered: true
            foreground: root.touchscreenOn ? root.foreground : root.accent
            fontFamily: root.fontFamily
            fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
            text: root.touchscreenOn ? "󰐥  Touchscreen: Ativado" : "󰏬  Modo Desenho: Touchscreen Desativado"
            tooltipText: "Desativa o toque dos dedos na tela para permitir desenhar/escrever apoiando a mão confortavelmente."
            onClicked: root.toggleTouchscreen()
          }

          PanelSeparator { width: parent.width }
          PanelSectionHeader { width: parent.width; text: "AÇÕES DO BOTÃO SUPERIOR (BLUETOOTH)" }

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
                implicitHeight: slotTitleText.implicitHeight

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
          PanelSectionHeader { width: parent.width; text: "PERFIL DOS BOTÕES LATERAIS (WACOM AES)" }

          Column {
            width: parent.width
            spacing: Style.space(6)

            Grid {
              width: parent.width
              columns: 2
              spacing: Style.space(4)
              readonly property real colW: (width - spacing) / 2

              Repeater {
                model: root.sideProfiles
                delegate: Button {
                  required property var modelData
                  required property int index
                  width: parent.colW
                  bordered: true
                  selected: modelData.id === root.currentSideProfile
                  foreground: selected ? root.accent : root.foreground
                  fontFamily: root.fontFamily
                  fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
                  text: modelData.icon + " " + modelData.label
                  tooltipText: modelData.desc
                  onClicked: root.setSideProfile(modelData.id)
                }
              }
            }

            Rectangle {
              width: parent.width
              implicitHeight: barrelCol.implicitHeight + Style.space(10)
              radius: Style.cornerRadius
              color: Util.alpha(root.foreground, 0.04)

              Column {
                id: barrelCol
                x: Style.space(8)
                y: Style.space(6)
                width: parent.width - Style.space(16)
                spacing: Style.space(4)

                Item {
                  width: parent.width
                  implicitHeight: Math.max(btnInfTitle.implicitHeight, btnInfDesc.implicitHeight)
                  Text {
                    id: btnInfTitle
                    anchors.left: parent.left
                    anchors.top: parent.top
                    text: "󰚥  Botão Inferior:"
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
                    font.bold: true
                  }
                  Text {
                    id: btnInfDesc
                    anchors.left: btnInfTitle.right
                    anchors.leftMargin: Style.space(6)
                    anchors.right: parent.right
                    anchors.top: parent.top
                    elide: Text.ElideRight
                    text: "Borracha Instantânea (ao segurar)"
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
                  }
                }

                Item {
                  width: parent.width
                  implicitHeight: Math.max(btnSupTitle.implicitHeight, btnSupDesc.implicitHeight)
                  Text {
                    id: btnSupTitle
                    anchors.left: parent.left
                    anchors.top: parent.top
                    text: "󰏫  Botão Superior:"
                    color: root.accent
                    font.family: root.fontFamily
                    font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
                    font.bold: true
                  }
                  Text {
                    id: btnSupDesc
                    anchors.left: btnSupTitle.right
                    anchors.leftMargin: Style.space(6)
                    anchors.right: parent.right
                    anchors.top: parent.top
                    elide: Text.ElideRight
                    text: {
                      switch (root.currentSideProfile) {
                        case "drawing": return "Laço / Seleção de Região"
                        case "geometry": return "Formas / Retângulo"
                        case "pointer": return "Apontador Laser Vermelho"
                        default: return "Marca-Texto Amarelo Translúcido"
                      }
                    }
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
                  }
                }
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
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
              text: "󰏬 Xournal++"
              tooltipText: "Abrir o aplicativo de anotações manuscritas"
              onClicked: root.triggerAction("xournalpp")
            }

            Button {
              width: parent.cellW
              bordered: true
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
              text: "󰴑 Captura OCR"
              tooltipText: "Selecionar uma área da tela e extrair o texto para o clipboard"
              onClicked: root.triggerAction("ocr")
            }

            Button {
              width: parent.cellW
              bordered: true
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
              text: "󰹑 Screenshot"
              tooltipText: "Tirar print da região selecionada"
              onClicked: root.triggerAction("screenshot_region")
            }

            Button {
              width: parent.cellW
              bordered: true
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
              text: "󰍜 Menu Omarchy"
              tooltipText: "Abrir o menu de aplicativos"
              onClicked: root.triggerAction("menu")
            }
          }

          PanelSeparator { width: parent.width }

          Rectangle {
            width: parent.width
            implicitHeight: tipCol.implicitHeight + Style.space(12)
            radius: Style.cornerRadius
            color: Util.alpha(root.foreground, 0.04)

            Column {
              id: tipCol
              x: Style.space(8)
              y: Style.space(6)
              width: parent.width - Style.space(16)
              spacing: Style.space(2)

              Text {
                text: "󰛨  Dica de Protocolo (Dell PN579X):"
                color: root.accent
                font.family: root.fontFamily
                font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
                font.bold: true
              }
              Text {
                width: parent.width
                wrapMode: Text.WordWrap
                text: "Para manter a calibração perfeita, segure os dois botões laterais por 2s até o LED piscar 1 vez (Modo Wacom AES)."
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: (Style.font && Style.font.caption) ? Style.font.caption : 11
              }
            }
          }
        }
      }
    }
  }
}
