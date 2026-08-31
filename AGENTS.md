# Diretivas do Projeto — Omarchy Pen (`caiohat.pen`)

## 📌 1. Visão Geral do Repositório
Este repositório (`/home/caiotechlabs/Work/omarchy-pen`) é o código-fonte oficial do plugin e ferramentas da caneta **Dell Active Pen PN579X** e digitalizador **Wacom AES** no **Google Pixelbook (Eve)**.
O diretório `~/.config/omarchy/plugins/caiohat.pen` é um **symlink** para este repositório. Toda edição aqui tem efeito imediato no Omarchy Shell (`omarchy restart shell`).

---

## 🎯 2. Estado Atual do Projeto

### ✅ O que está 100% Funcional e Testado:
1. **Botão Superior Bluetooth da Caneta**:
   - **1 Clique**: Scancode `0x7006f` / evdev `190` $\rightarrow$ XKB `XF86AudioMicMute`. Hyprland desvinculou o mute padrão (`hl.unbind("XF86AudioMicMute")`) e aciona `omarchy-pen-action run single` (Abre Xournal++).
   - **2 Cliques**: Scancode `0x7006e` / evdev `189` $\rightarrow$ XKB `F19`. Aciona `omarchy-pen-action run double` (Captura de Região).
   - **Segurar (~1s)**: Scancode `0x7006d` / evdev `188` $\rightarrow$ XKB `XF86Launch9`. Aciona `omarchy-pen-action run long` (Captura OCR / Calculadora).
2. **Botões Laterais do Corpo no Xournal++ (Wacom AES)**:
   - **Ponta**: Canal `Stylus` (`deviceClass=2 - Pen`) $\rightarrow$ Caneta padrão.
   - **Botão Superior (Mais acima)**: Canal `Stylus` com botão `stylus` $\rightarrow$ Marca-texto amarelo translúcido (`#ffffff00`, `size="medium"`).
   - **Botão Inferior (Perto da ponta)**: Canal de indução `Stylus (Eraser)` (`deviceClass=3 - Eraser`, `eraserMode="default"`, `size="medium"`) $\rightarrow$ Borracha instantânea.
3. **Mapeamento de Monitores e Digitalizador no Hyprland**:
   - `input.tablet.output = "eDP-1"` e `input.touchdevice.output = "eDP-1"` em `~/.config/hypr/input.lua` para evitar drift com telas externas.
4. **Backend de Ações (`bin/omarchy-pen-action` e `~/.local/bin/omarchy-pen-action`)**:
   - Debounce de 400ms para evitar disparos duplicados.
   - Desacoplamento via `setsid` para todos os apps gráficos.
   - Calculadora apontada para o binário nativo do Omarchy (`/usr/bin/omacalc`).
   - Lançador de menu apontado para `/usr/share/omarchy/bin/omarchy-menu toggle root`.
5. **Coletor em C (`collector.c` & `pen-collector`)**:
   - Coleta contínua em C (< 0.1% CPU) para `/sys/class/power_supply/hid-0018:2D1F:5143.*` (Pilha AAAA), Bluetooth e Touchscreen.
6. **Interface Quickshell (`Panel.qml` & `Meter.qml`)**:
   - 100% Nerd Fonts (Zero emojis conforme regras do `CLAUDE.md`).
   - Grade compacta de 2 colunas para troca de ação com 1 único clique.
   - Largura ajustada para 420px (`fittedContentWidth`).

---

## ⚠️ 3. Pontos Pendentes e Próximos Passos Imediatos

### 🔴 Ponto 1: Instalação e Suporte ao Rnote
* Avaliar se o usuário deseja instalar o Rnote (`sudo pacman -S rnote` ou via AUR) ou manter o Xournal++ como app principal.

### 🔴 Ponto 2: Comportamento do Slurp na Captura de Região com a Caneta
* No `slurp`, ao usar a ponta da caneta, avaliar o comportamento de arrasto para seleções de área personalizadas.

### 🔴 Ponto 3: Validação Visual Contínua
* Sempre que editar o `Panel.qml` ou componentes visuais:
  ```bash
  omarchy restart shell && sleep 1.5 && omarchy-shell shell toggle caiohat.pen && sleep 0.5 && grim /tmp/pen-panel-check.png
  ```
* Inspecione a imagem `/tmp/pen-panel-check.png` via ferramenta `view_file` para validar o layout visualmente antes de confirmar com o usuário.

### 🔴 Ponto 2: Aplicativos da Grade de Ações
* **Rnote**: Não está instalado por padrão (`which rnote` falha). Se o usuário desejar, pode ser instalado (`sudo pacman -S rnote` ou flatpak). Atualmente há um fallback no script que abre o Xournal++.
* **Verificação das 9 ações**:
  1. `xournalpp` -> ✅ Funcionando (`setsid xournalpp &`)
  2. `rnote` -> Fallback ativo
  3. `ocr` -> ✅ `omarchy capture text`
  4. `screenshot_region` -> ✅ `omarchy capture screenshot region copy`
  5. `screenshot_smart` -> ✅ `omarchy screenshot`
  6. `screenshot_fullscreen` -> ✅ `omarchy capture screenshot fullscreen save`
  7. `toggle_touch` -> ✅ `omarchy toggle touchscreen`
  8. `menu` -> ✅ `omarchy-menu toggle root`
  9. `calculator` -> ✅ `omacalc`

### 🔴 Ponto 3: Validação Visual Contínua
* Sempre que editar o `Panel.qml` ou componentes visuais:
  ```bash
  omarchy restart shell && sleep 1.5 && omarchy-shell shell toggle caiohat.pen && sleep 0.5 && grim /tmp/pen-panel-check.png
  ```
* Inspecione a imagem `/tmp/pen-panel-check.png` via ferramenta `view_file` para validar o layout visualmente antes de confirmar com o usuário.

---

## 🛠️ Comandos Úteis de Diagnóstico
* **Monitorar eventos brutos da caneta e botões**:
  ```bash
  /home/caiotechlabs/Work/omarchy-pen/pen-debugger 30
  ```
* **Testar disparador de ações manualmente**:
  ```bash
  ~/.local/bin/omarchy-pen-action run single
  ~/.local/bin/omarchy-pen-action run double
  ~/.local/bin/omarchy-pen-action run long
  ```
* **Compilar o coletor**:
  ```bash
  cd /home/caiotechlabs/Work/omarchy-pen && make
  ```
