# omarchy-pen (caiohat.pen)

Plugin Quickshell (`caiohat.pen`) para o Omarchy Linux dedicado ao controle total da caneta **Dell Active Pen PN579X** e digitalizador **Wacom AES** no **Google Pixelbook (Chromebook Eve)**.

---

## 📌 Identificação do Hardware e Protocolos

| Componente | Tecnologia | Comunicação | Dispositivo no Kernel |
|---|---|---|---|
| **Ponta & Digitalizador** | Wacom AES (4096 níveis de pressão) | I2C (`wcom50c1:00-2d1f:5143-stylus`) | `/dev/input/event8` |
| **Botão Lateral Inferior** | Wacom AES (`BTN_STYLUS` / 331) | Indução Eletrostática | `/dev/input/event8` |
| **Botão Lateral Superior** | Wacom AES (`BTN_STYLUS2` / 332 / Direito) | Indução Eletrostática | `/dev/input/event8` |
| **Botão Superior de Topo** | Bluetooth Low Energy (BLE) | HID Keyboard independente | `/dev/input/event18` (`Dell Active Pen PN579X Keyboard`) |
| **Pilha Digitalizador** | Pilha AAAA (1.5V) | Leitura via Sysfs | `/sys/class/power_supply/hid-0018:2D1F:5143.*` |
| **Bateria Bluetooth** | 2x Moeda 319 (Topo) | Leitura GATT BLE | BlueZ Battery Service (`0000180f-...`) |

> [!IMPORTANT]
> **Modo de Protocolo da Caneta**: Para o digitalizador do Pixelbook (Wacom AES), a caneta deve estar em modo AES. Para alternar, segure os dois botões laterais por 2 segundos até o LED piscar 1 vez. (Se piscar 2 vezes, está em MPP/Surface e falhará no Pixelbook).

---

## 🎹 Mapeamento de Teclas & Tradução XKB

O botão superior Bluetooth emite scancodes HID do padrão Windows Ink. O Linux/XKB traduz esses códigos para teclas específicas no mapa `inet`:

| Gesto | Scancode | evdev Code | Tradução XKB Linux | Hyprland Binding | Ação Padrão |
|---|---|---|---|---|---|
| **1 Clique** | `0x7006f` | `190` (`KEY_F20`) | **`XF86AudioMicMute`** | `SUPER + XF86AudioMicMute` / `XF86AudioMicMute` | `xournalpp` |
| **2 Cliques** | `0x7006e` | `189` (`KEY_F19`) | **`F19`** | `SUPER + F19` / `F19` | `screenshot_region` |
| **Segurar (~1s)** | `0x7006d` | `188` (`KEY_F18`) | **`XF86Launch9`** | `SUPER + XF86Launch9` / `XF86Launch9` | `ocr` |

### ⚠️ Regra Crítica do Hyprland:
O Omarchy traz por padrão a tecla `XF86AudioMicMute` vinculada para mutar o microfone em `/usr/share/omarchy/default/hypr/bindings/media.lua`. Para que o 1 clique da caneta funcione, é **obrigatório** executar `hl.unbind("XF86AudioMicMute")` em `~/.config/hypr/bindings.lua` antes de vincular a ação da caneta.

---

## 🎨 Regras de Design e UI (Omarchy Conventions)

1. **Zero Emojis**:
   - Todo e qualquer ícone DEVE ser um glifo Nerd Fonts puro (`󰏬`, `󰴑`, `󰹑`, `󰍜`, `󰄀`, `󰹊`, `󰐥`, `󰃬`, `󰕚`, `󰚥`, `󰏫`, `󰅃`, `󰅂`).
   - Emojis 3D possuem paleta própria, não herdam o tema ativo e quebram a estética do sistema.
2. **Tokens de Cores Seguros**:
   - Texto secundário: `Util.alpha(foreground, 0.66)`, **nunca** `Qt.darker(...)`.
   - Linhas e bordas: `Util.alpha(foreground, 0.18)` ou `Style.normalBorderWidth`.
   - Destaque: `Color.accent` e `Color.urgent`.
3. **Tipografia e Geometria**:
   - `Style.font.family` (nunca chumbado).
   - `Style.cornerRadius` (espelha o arredondamento do Hyprland).
   - Largura do painel: `panel.fittedContentWidth(Style.space(420))`.

---

## 📂 Estrutura do Repositório

```
Work/omarchy-pen/
├── manifest.json              # Metadados e schema do plugin Quickshell
├── Panel.qml                  # Widget da barra e popover KeyboardPanel
├── Meter.qml                  # Componente visual da barra de carga da pilha
├── collector.c                # Coletor em C de baixo consumo (<0.1% CPU)
├── Makefile                   # Build do coletor (`pen-collector`)
├── pen-debugger.c             # Diagnóstico em tempo real com inotify e evdev
├── bin/
│   └── omarchy-pen-action     # CLI/Backend disparador com debounce e setsid
├── tools/
├── CLAUDE.md                  # Este guia de arquitetura e memória técnica
└── README.md                  # Documentação de uso
```

---

## ⚙️ Configurações Testadas do Xournal++ (Wacom AES)

Em `~/.config/xournalpp/settings.xml`:
* `<property name="inputSystemTPCButton" value="true"/>` (Sincronização de cliques com o toque).
* `<data name="WCOM50C1:00 2D1F:5143 Stylus">`: `deviceClass="2"` (Pen - Caneta normal).
* `<data name="WCOM50C1:00 2D1F:5143 Stylus (Eraser)">`: `deviceClass="3"` (Eraser - Borracha pelo canal de indução do botão inferior).
* `<data name="stylus">`: `tool="highlighter"`, `color="ffffff00"`, `size="medium"` (Marca-texto amarelo ao segurar o botão superior).
* `<data name="eraser">`: `tool="eraser"`, `eraserMode="default"`, `size="medium"`.

---

## 📋 Lista de Tarefas & Próximos Passos

- [ ] **Seleção Retangular na Captura**: No `slurp`, a ponta da caneta opera como clique de ponto/janela inteligente. Avaliar suporte a arrasto retangular direto via mesa digitalizadora ou fallback suave.
- [ ] **Configurador de Botões Laterais**: Permitir customizar dinamicamente o comportamento dos botões laterais (Borracha vs Laço de Seleção vs Marca-Texto) direto pelo widget.
- [ ] **Integração com Rnote e Krita**: Adicionar perfis de atalhos dedicados quando o Rnote ou Krita estiverem em primeiro plano.
- [ ] **Economia de Energia BLE**: Adicionar indicador visual sutil quando o topo Bluetooth estiver em repouso vs conectado.
