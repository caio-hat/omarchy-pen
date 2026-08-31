# Omarchy Pen Plugin (`caiohat.pen`)

Widget e suíte de utilitários para integração da **Dell Active Pen PN579X** e digitalizador **Wacom AES** no **Omarchy Linux** (Google Pixelbook Eve).

---

## 🚀 Funcionalidades

* 󰏬 **Status em Tempo Real**: Nível de carga da pilha AAAA (sysfs), estado de repouso/conexão Bluetooth (BLE) e atividade do digitalizador Wacom AES.
* 󰟽 **Modo Prancheta (Rejeição de Palma)**: Alternância rápida de touchscreen para desenhar/escrever com a mão apoiada na tela sem toques acidentais.
* 󰜱 **Personalização de Botões Bluetooth**:
  * 1 Clique, 2 Cliques e Segurar configuráveis diretamente na interface.
  * Grade de 2 colunas com seleção rápida em 1 clique (sem loops de cliques).
  * Botão de teste imediato para cada ação com debounce integrado.
* 󰚥 **Perfis Rápidos para Botões Laterais Wacom AES**:
  * **Estudo / Leitura**: Superior = Marca-Texto Amarelo (`highlighter`) | Inferior = Borracha Instantânea (`eraser`).
  * **Desenho / Edição**: Superior = Laço de Seleção (`selectRegion`) | Inferior = Borracha Instantânea (`eraser`).
  * **Geometria / Formas**: Superior = Régua / Retângulo (`drawRect`) | Inferior = Borracha Instantânea (`eraser`).
  * **Apresentador / Laser**: Superior = Apontador Laser (`laserPointerPen`) | Inferior = Borracha Instantânea (`eraser`).
* 󰴑 **Caixa de Ferramentas Rápidas**: Xournal++, Captura OCR de texto, Screenshot de Região e Menu Omarchy.
* 🎨 **Design Nativo**: 100% Nerd Fonts (zero emojis), paleta de cores dinâmica e compatível com todos os temas do Omarchy.

---

## 🛠️ Instalação e Desenvolvimento

O plugin é instalado em `~/.config/omarchy/plugins/caiohat.pen` via link simbólico apontando para este repositório:

```bash
# Compilar o coletor nativo em C
make

# Linkar no diretório de plugins do Omarchy
ln -sf /home/caiotechlabs/Work/omarchy-pen ~/.config/omarchy/plugins/caiohat.pen

# Reiniciar o shell para carregar alterações
omarchy restart shell
```

---

## 📖 Documentação Técnica

Consulte o arquivo [CLAUDE.md](CLAUDE.md) para a documentação completa de arquitetura, scancodes de hardware, mapeamento XKB/Hyprland e regras de design.
