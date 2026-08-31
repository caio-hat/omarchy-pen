# Omarchy Active Pen & Stylus (`caiohat.pen`)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Platform: Omarchy Linux](https://img.shields.io/badge/Platform-Omarchy%20Linux-orange.svg)](https://omarchy.org)
[![Quickshell: Compatible](https://img.shields.io/badge/Quickshell-Native-brightgreen.svg)](https://quickshell.outfoxxed.me)

Central de controle, telemetria de bateria e integração de canetas ativas (**Wacom AES**, **Microsoft Pen Protocol / MPP**, **Wacom EMR** e **Bluetooth Low Energy**) para o **Omarchy Linux**.

---

## 🚀 Funcionalidades

* 󰏬 **Telemetria de Bateria em Tempo Real**: Leitura direta via `sysfs` (< 0.1% CPU) para pilhas AAAA e baterias recarregáveis de canetas ativas.
* 󰟽 **Modo Prancheta (Rejeição de Palma)**: Alternância instantânea de touchscreen para apoiar a mão confortavelmente na tela ao desenhar ou escrever.
* 󰜱 **Personalização de Botões Bluetooth (Windows Ink BLE)**:
  * Suporte nativo a **1 Clique**, **2 Cliques** e **Segurar (~1s)**.
  * Grade de ações rápidas integrada com acionamento em 1 clique.
  * Botão de teste imediato com debounce de 400ms.
* ✂️ **Seleção de Região Nativa com a Caneta (`slurp` Bridge)**:
  * Permite arrastar e desenhar retângulos de seleção diretamente com a ponta da caneta em capturas de tela e OCR (`omarchy capture text` / `screenshot`).
* 󰚥 **Calibração de Botões Laterais**:
  * **Botão Inferior (perto da ponta)**: Borracha instantânea no Xournal++ e Rnote.
  * **Botão Superior (mais acima)**: Marca-texto amarelo translúcido no Xournal++ e clique direito no desktop/navegador.
* 🎨 **Design Nativo Omarchy**:
  * 100% Nerd Fonts (zero emojis).
  * Paleta dinâmica sincronizada automaticamente com o tema ativo do sistema.

---

## 🖊️ Hardware Suportado

| Fabricante / Linha | Modelos Testados e Compatíveis | Protocolos |
| :--- | :--- | :--- |
| **Dell** | Active Pen PN579X, PN771M, PN557W, Premier Pen | Wacom AES 1.0/2.0, MPP 1.5, BLE |
| **Lenovo** | Active Pen 1 & 2, Precision Pen 2, ThinkPad Pen Pro | Wacom AES 1.0/2.0, BLE |
| **Wacom** | Bamboo Ink, Bamboo Ink Plus | Wacom AES, MPP, BLE |
| **HP** | Rechargeable Active Pen G3, Tilt Pen | Wacom AES 2.0, MPP, BLE |
| **Microsoft** | Surface Pen, Surface Slim Pen 2 | MPP 1.5/2.0, BLE |
| **Google** | Pixelbook Pen (Eve) | Wacom AES |

---

## 🛠️ Instalação e Desenvolvimento

### 1. Clonar ou Linkar o Repositório
```bash
# Linkar na pasta de plugins do Omarchy
ln -sf /home/caiotechlabs/Work/omarchy-pen ~/.config/omarchy/plugins/caiohat.pen
```

### 2. Compilar os Binários Nativos em C
```bash
cd /home/caiotechlabs/Work/omarchy-pen
make
```

### 3. Sincronizar os Utilitários no `$PATH`
```bash
cp bin/omarchy-pen-action ~/.local/bin/omarchy-pen-action
chmod +x ~/.local/bin/omarchy-pen-action ~/.local/bin/slurp
```

### 4. Reiniciar o Shell
```bash
omarchy restart shell
```

---

## ⚙️ Arquitetura Técnica

```
┌──────────────────────────────────────────────────────────────┐
│                    OMARCHY PEN ARCHITECTURE                  │
├──────────────────────────────────────────────────────────────┤
│  Quickshell UI (Panel.qml)                                   │
│  └── Process: pen-collector (C native, non-blocking)         │
│      ├── /sys/class/power_supply/* (Battery capacity)        │
│      ├── /sys/class/bluetooth/* (BLE connection state)       │
│      └── omarchy toggle touchscreen (Palm rejection state)   │
├──────────────────────────────────────────────────────────────┤
│  Input & Event Pipeline                                      │
│  ├── BLE Top Button (0x7006f / 0x7006e / 0x7006d)             │
│  │   └── Hyprland -> omarchy-pen-action (1-click / 2-clicks) │
│  ├── Stylus Tip & Barrel Buttons (Wacom AES)                 │
│  │   └── libinput -> Xournal++ (Eraser / Highlighter)        │
│  └── Slurp Bridge (tools/pen-slurp-bridge)                   │
│      └── Translates BTN_TOUCH to virtual BTN_LEFT during OCR │
└──────────────────────────────────────────────────────────────┘
```

---

## 📄 Licença

Distribuído sob a licença **MIT**. Consulte [LICENSE](LICENSE) para mais detalhes.
