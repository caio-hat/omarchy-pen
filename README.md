# Omarchy Active Pen & Stylus (`caiohat.pen`)

<p align="center">
  <img src="assets/cover-1080p.png" alt="Omarchy Active Pen & Stylus Banner" width="100%">
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License: MIT"></a>
  <a href="https://omarchy.org"><img src="https://img.shields.io/badge/Platform-Omarchy%20Linux-orange.svg" alt="Platform: Omarchy Linux"></a>
  <a href="https://quickshell.outfoxxed.me"><img src="https://img.shields.io/badge/Quickshell-Native-brightgreen.svg" alt="Quickshell: Compatible"></a>
</p>

Comprehensive control center, real-time battery telemetry, and full active stylus suite (**Wacom AES**, **Microsoft Pen Protocol / MPP**, **Universal Stylus Initiative / USI**, **Wacom EMR**, and **Bluetooth Low Energy**) for **Omarchy Linux** and **Hyprland**.

---

## 🚀 Key Features

* 󰏬 **Real-time Stylus Battery Telemetry**: Direct, lightweight `sysfs` kernel power supply monitoring (< 0.1% CPU) for AAAA batteries and rechargeable active styluses with smart BLE standby detection.
* 󰟽 **Tablet Mode & Palm Rejection (1-Click)**: Instantly disable capacitive finger touch to rest your palm naturally across the glass display while drawing or handwriting.
* 󰍹 **Multi-Monitor Display Mapping & Anti-Drift**: Map the digitizer directly to the internal laptop screen (`eDP-1`), across all monitors, or auto-detect to eliminate cursor stretching on external displays.
* 󰏤 **Tip Pressure Sensitivity Curves**: Switch instantly between **Soft (1.8x)**, **Standard (1.0x)**, and **Firm (0.5x)** response curves with synchronized configuration across Xournal++ and Rnote.
* 󰠮 **Dynamic Barrel Button Profiles**: Seamless presets for physical stylus body buttons:
  * **Study**: Upper $\rightarrow$ Translucent Highlighter (`#ffffff00`), Lower $\rightarrow$ Instant Eraser.
  * **Art & Drawing**: Upper $\rightarrow$ Selection Lasso (`selectRect`), Lower $\rightarrow$ Precision Eraser.
  * **Productivity**: Upper $\rightarrow$ Hand / Pan navigation, Lower $\rightarrow$ Eraser / Tools.
  * **Presentation**: Upper $\rightarrow$ Red Laser Pointer (`#ffff0000`), Lower $\rightarrow$ Highlighter.
* 󰜱 **Top Bluetooth Button Shortcuts (Windows Ink BLE)**:
  * Native triggers for **1 Click (Single tap)**, **2 Clicks (Double tap)**, and **Hold (~1s)**.
  * Interactive 2-column quick action grid with 400ms hardware debounce.
  * Immediate in-widget test buttons for each action slot.
* 🎨 **Native Omarchy Aesthetic**:
  * 100% Nerd Fonts icons (zero emojis).
  * Dynamic Catppuccin / Tokyo Night color palette matching system themes.

---

## 🖊️ Supported Hardware & Protocols

| Brand / Line | Tested & Supported Models | Protocols |
| :--- | :--- | :--- |
| **Dell** | Active Pen PN579X, PN771M, PN557W, Premier Rechargeable Pen | Wacom AES 1.0/2.0, MPP 1.5, BLE |
| **Lenovo** | Active Pen 1 & 2, Precision Pen 2, ThinkPad Pen Pro | Wacom AES 1.0/2.0, BLE |
| **Wacom** | Bamboo Ink, Bamboo Ink Plus, Intuos Pen | Wacom AES, MPP, EMR, BLE |
| **HP** | Rechargeable Active Pen G3, Tilt Pen | Wacom AES 2.0, MPP, BLE |
| **Microsoft** | Surface Pen, Surface Slim Pen 2 | MPP 1.5/2.0, BLE |
| **Google** | Pixelbook Pen (Eve) | Wacom AES |
| **Generic** | All Wacom AES, MPP, USI, and libinput tablet digitizers | libinput / evdev |

---

## 🛠️ Installation & Setup

### Install via Omarchy (Recommended once listed)
Search for **Active Pen & Stylus** (`caiohat.pen`) in the Omarchy Marketplace.

### Installation & Manual Setup (`manual-setup`)
Since this plugin is 100% source-only with no pre-bundled binary blobs, building the native C collector is part of the manual setup:

1. Clone or link this repository to your plugin directory:
   ```bash
   git clone https://github.com/caio-hat/omarchy-pen.git ~/.config/omarchy/plugins/caiohat.pen
   ```
2. Build the lightweight native C telemetry collector:
   ```bash
   cd ~/.config/omarchy/plugins/caiohat.pen && make
   ```
3. (Optional for CLI shortcuts) Link or copy the action dispatcher to your user path:
   ```bash
   ln -sf ~/.config/omarchy/plugins/caiohat.pen/bin/omarchy-pen-action ~/.local/bin/omarchy-pen-action
   ```
   *(Note: The Quickshell panel resolves `bin/omarchy-pen-action` autonomously using relative bundle paths, so manual copying is optional for widget operation).*
4. Reload or restart the Omarchy Shell:
   ```bash
   omarchy restart shell
   ```

---

## 🗑️ Uninstallation

```bash
rm -rf ~/.config/omarchy/plugins/caiohat.pen
rm -f ~/.local/bin/omarchy-pen-action
omarchy restart shell
```

---

## ⚙️ Architecture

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
│  Input & Event Dispatcher (omarchy-pen-action)               │
│  ├── Top Bluetooth Button (1-Click / 2-Clicks / Hold)        │
│  │   └── Hyprland -> omarchy-pen-action -> Setsid decoupled  │
│  ├── Digitizer Pressure Curves & Output Mapping              │
│  │   └── ~/.config/xournalpp/settings.xml & Rnote GSettings  │
│  └── Barrel Button Multi-Profile Sync                        │
│      └── Study / Art / Productivity / Presentation           │
└──────────────────────────────────────────────────────────────┘
```

---

## 📄 License

Distributed under the **MIT License**. See [LICENSE](LICENSE) for details.

