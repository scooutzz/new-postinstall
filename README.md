# new-postinstall

Postinstall pessoal para o [Omarchy](https://omarchy.org/), reescrito com os
padrões do próprio Omarchy.

A ideia é simples: cada passo é um script independente, roda uma vez e pode
rodar de novo sem quebrar nada. Nada é apagado sem backup antes, e tudo que
depende do Omarchy passa pelo `omarchy` CLI em vez de `pacman`/`systemctl`
soltos.

## Requisitos

- Omarchy instalado (`omarchy` no `PATH`).
- Rodar como o usuário normal. Os passos pedem a senha do `sudo` quando
  precisam de privilégio; não rode o script inteiro com `sudo`.

## Uso

```bash
cd ~/new-postinstall
./install.sh
```

O script executa todos os passos na ordem, continua depois de uma falha e
fecha com um resumo do que passou e do que falhou.

```bash
./install.sh --list              # lista os passos
./install.sh --only neovim       # roda só um passo
./install.sh --only neovim,browser
./install.sh --skip tailscale    # pula um passo
./install.sh --fail-fast         # para no primeiro erro
```

Cada passo também roda sozinho:

```bash
bash steps/40-tailscale.sh
```

## Passos

| Passo | O que faz |
| --- | --- |
| `neovim` | Instala o Neovim e a config de `github.com/scooutzz/nvim` |
| `browser` | Instala o Brave Origin e define como navegador padrão |
| `shell` | Instala o ble.sh, o line editor do bash |
| `bitwarden` | Instala o Bitwarden (app) e a CLI via mise |
| `virt-manager` | Instala o virt-manager com QEMU/KVM e abre a mídia para as VMs |
| `ente-auth` | Instala o Ente Auth, o autenticador de TOTP |
| `tailscale` | Instala o serviço do Tailscale, ajusta as preferências e o plugin da barra |
| `mongodb` | Instala o MongoDB Compass e gera um launcher adapted à máquina |
| `tmux` | Instala o tmux e aplica a config do repositório |
| `fzf` | Pinta o fzf com as cores do tema do Omarchy |
| `hyprland` | Instala o config do Hyprland e recarrega |

### Neovim

A config fica num checkout do Git em
`~/.local/share/omarchy-postinstall/neovim` e `~/.config/nvim` vira um
symlink para lá. Isso mantém o histórico do Git e permite atualizar com:

```bash
git -C ~/.local/share/omarchy-postinstall/neovim pull
```

Se já existia um `~/.config/nvim` que era um checkout do mesmo repositório, ele
é movido para o novo lugar em vez de ser clonado de novo — nada se perde.

### Bitwarden

O app desktop vem do repositório oficial (`omarchy pkg add bitwarden`) e não
tem conflito nenhum.

A CLI é o problema: o pacote `bitwarden-cli` do Arch é um build em Node e
depende de `nodejs-lts-jod`, que **conflita com `nodejs`** — o pacote que o
`yt-dlp` exige. Instalar a CLI pelo pacman obrigaria a remover o `nodejs` (e
junto o `yt-dlp`), o que não faz sentido.

Por isso a CLI é instalada pelo mise, que é a mesma via que o Omarchy usa para
as outras ferramentas npm:

```bash
omarchy mise install npm:@bitwarden/cli bw
```

Isso cria o wrapper `~/.local/bin/bw` e usa o Node que você já gerencia pelo
mise — o `nodejs` do sistema fica intacto para o `yt-dlp`. Como o mise
instala no primeiro uso, o passo chama `bw --version` uma vez para garantir
que a CLI funciona.

### virt-manager

O gerenciador de máquinas virtuais com aceleração de hardware. O passo instala
a pilha inteira e resolve os três problemas que aparecem quando ele é
instalado sozinho.

**O QEMU em si.** O `virt-manager` não traz o emulador: sem o `qemu-desktop` o
libvirt não consegue sondar as capacidades do host e **toda** conexão em
`qemu:///system` morre com `Timeout was reached`. Com o emulador presente, a
máquina roda com `-accel kvm` de verdade, não em emulação.

**Os daemons.** O libvirt 12 tira os drivers dos daemons monolíticos e os
distribui em daemons separados (`virtqemud`, `virtnetworkd`, `virtstoraged`,
...). Sem o `virtstoraged` rodando, o pool de armazenamento simplesmente não existe:
`virsh pool-list` volta vazio e nenhum `virsh` acha a imagem de disco. O passo
habilita os sockets de todos eles, então eles sobem na primeira conexão.

**O pool e a rede.** O pool `default` aponta para `/var/lib/libvirt/images` e a
rede `default` é a NAT com `dnsmasq` fazendo o DHCP — sem o `dnsmasq` instalado
a rede não sobe. Os dois ficam com autostart.

O firmware UEFI (`edk2-ovmf`), o TPM emulado (`swtpm`, que o Windows 11 exige)
e o `dnf` para as variáveis de firmware também entram. O virt-manager fica
apontando para `qemu:///system` e com **UEFI** como firmware padrão das VMs
novas.

> **Sobre o `pc-q35`.** O QEMU 11 removeu os aliases genéricos `pc` e
> `pc-q35`: quem pedir `-machine pc-q35` recebe `unsupported machine type`. Use
> `q35` ou `pc-i440fx-11.1`. O libvirt escolhe a máquina canônica sozinho ao
> criar a VM, então o assistente não é afetado.

#### A mídia e a permissão de leitura

Este é o problema que mais aparece: **a ISO do pendrive dá "Permission denied"**
no assistente.

A causa é o dono do diretório. O `udisks2` monta os volumes em
`/run/media/<usuário>` e tranca aquele diretório para o dono da sessão — modo
`0750`, com uma ACL só para ele. O processo do QEMU roda como `libvirt-qemu`,
que não atravessa essa porta. O mesmo acontece com o home, que é `0700`, então
uma ISO em `~/Downloads` falha do mesmo jeito. E não adianta um `chmod`: o
diretório é recriado a cada montagem.

O passo resolve com uma **ACL de travessia** (`--x`) para o usuário do QEMU:

- o processo do QEMU **abre** um arquivo cujo caminho ele conhece;
- ele **não lista** os diretórios do usuário.

A concessão é uma ACL **padrão** em `/run/media`, então o diretório que o
`udisks2` cria para a sessão herda a concessão. Como `/run` é um tmpfs, o
serviço `libvirt-media-access` roda a cada boot para reaplicar. Ele vive em
`config/libvirt/` e é linkado para `/usr/local/lib/`.

Um detalhe que custa caro: o `mask` da ACL é um **teto** para as entradas
nomeadas. Se ele cair para `--x`, o próprio dono do diretório perde a
listagem — e o `setfacl` recalcula o mask sozinho quando o diretório ainda não
tem um. O helper lê o mask anterior e o repõe, para o `chmod` do `udisks2` e a
concessão do QEMU continuarem convivendo.

### Ente Auth

O autenticador de TOTP vem do AUR, em `ente-auth-bin`, um pacote mantido pelo
próprio time do Ente que extrai o `.deb` oficial do upstream. Ele traz as
dependências que o app precisa (libsecret para o keyring, a ação do polkit
para os diálogos do sistema) e instala o launcher, que aparece no menu de
aplicativos como "Ente Auth".

O passo também registra o handler do esquema `enteauth://`, que é o que
permite importar um código direto de outro aplicativo.

Como o AUR pode estar alguns patch releases atrás do upstream (o binário
oficial sai em `github.com/ente-io/ente/releases`), se você quiser a versão
mais nova dá para usar o AppImage oficial em
`~/.local/share/ente/enteauth.AppImage` com o launcher correspondente em
`~/.local/share/applications`.

### Tailscale

O passo liga o serviço e aplica as preferências (`--accept-routes` e o
operador da conta). O login precisa de um navegador, então ele nunca é
forçado: se a máquina ainda não estiver autenticada, o script avisa e mostra o
comando para terminar:

```bash
sudo tailscale up
```

### Shell (bash)

O shell continua sendo o **bash padrão do Omarchy**, sem fork nenhum: o
`~/.bashrc` de fábrica, com o prompt do starship, o zoxide, o mise e o fzf. O
postinstall só acrescenta um bloco gerenciado no final dele.

O que entra é o **ble.sh**, um line editor escrito em bash. Ele existe por um
motivo técnico: o **readline não consegue colorir a linha que está sendo
digitada** — os marcadores invisíveis do readline (`\001`/`\002`) saem
literais no buffer. Syntax highlighting em bash, portanto, exige trocar o line
editor.

Em cima do ble.sh rodam as duas portas dos plugins do zsh, que estão no
repositório:

| Arquivo | O que é |
| --- | --- |
| `config/bash/init.sh` | o que o ble.sh carrega: as duas portas, o fzf, o `C-f` do sessionizer e os diagnósticos do ble.sh desligados |
| `config/bash/zsh-syntax-highlighting.bash` | o realce de sintaxe do `zsh-syntax-highlighting`, portado para o ble.sh |
| `config/bash/zsh-autosuggestions.bash` | a sugestão do `zsh-autosuggestions`, com o mesmo cinza e as mesmas teclas |
| `config/bash/README.md` | a documentação da porta |

O **`C-f`** abre o **sessionizer**, a mesma tecla que o abre dentro do tmux e
no Neovim: fora do tmux quem roda é o shell (e o sessionizer cria a sessão e
se liga a ela), e dentro do tmux quem abre é o próprio tmux, num popup. Como
no zsh, a tecla é do sessionizer: a sugestão do histórico continua sendo
aceita com a seta para a direita, com o fim da linha, ou palavra por palavra
com o `M-f`.

O passo `shell` baixa o ble.sh (com a versão e o sha256 fixados), baixa o
contrib dele — que é de onde vem a integração com o fzf — e liga todos os
arquivos de `config/bash/` em `~/.config/blesh/`. Rodar o postinstall deixa o
shell exatamente como ele está agora.

### tmux

A config mora no repositório, em `config/tmux/tmux.conf`, e
`~/.config/tmux/tmux.conf` é um link para lá. Para mudar as binds ou o tema,
edita o arquivo do repositório e recarrega:

```bash
omarchy restart tmux      # ou prefix + q dentro do tmux
```

O que já está no ar (prefixo `C-a`, foco com `C-h/j/k/l`, resize com
`C-M-h/j/k/l`, `M-0` indo para a janela 10 e `window-status-current-style`
sem sublinhado) veio da sua config editada — ela foi copiada para o repositório
e o arquivo original ficou preservado como
`~/.config/tmux/tmux.conf.bak.<data>`.

**Sobre o tema.** As cores do status e das bordas seguem o tema do terminal
porque a config usa `terminal-overrides ",*:RGB"` — o tmux lê a paleta do
terminal, que o Omarchy troca junto com o tema. Só que o
`omarchy-theme-set-tmux` sobrescreve em tempo de execução três opções
sempre que o tema muda: `window-style`, `window-active-style` e
`cursor-colour`. Se você mexer nelas na config, o Omarchy ganha na próxima
troca de tema (e só enquanto houver um servidor tmux rodando).

**Cuidado com `omarchy refresh tmux`.** Ele copia o padrão do Omarchy por
cima do arquivo, e como o destino é um link, a cópia atravessa o link e
substitui o arquivo do repositório. O `.bak` do próprio Omarchy guarda a sua
versão, mas o mais simples é restaurar pelo git:

```bash
git -C ~/new-postinstall checkout config/tmux/tmux.conf
```

**Plugins.** O passo lê as declarações `@plugin` da config e instala o que
estiver lá com o TPM, que é o gerenciador do próprio tmux:

```tmux
set -g @plugin 'tmux-plugins/tpm'
set -g @plugin 'christoomey/vim-tmux-navigator'
```

O TPM fica em `~/.tmux/plugins/tpm` e os plugins em
`~/.config/tmux/plugins/`. Dentro do tmux, `prefix + I` instala o que está
declarado, `prefix + U` atualiza e `prefix + M-u` limpa o que não está mais.
Depois de mexer nas declarações é só rodar `./install.sh --only tmux` de novo.

O `vim-tmux-navigator` troca as binds `C-h/j/k/l` por versões que entregam a
tecla para o Neovim quando o pane está rodando vim/nvim, e movem o pane
quando não está. O lado do Neovim (o plugin `christoomey/vim-tmux-navigator`
no lazy.nvim) já estava na sua config do nvim, então a navegação entre os dois
funciona dos dois lados.

**Sessionizer.** O `tmux-sessionizer` — aquele que o seu keymap `<C-f>` no
Neovim chama — é um script, não uma config de tmux, então ele vai para o
`PATH` em `~/.local/bin/tmux-sessionizer`. O repositório original dele foi
tirado do GitHub e os forks que sobraram só têm a versão em Rust, então o
script está vendorizado em `config/tmux-sessionizer/tmux-sessionizer` (é o
mesmo que você usava). As opções dele ficam em
`config/tmux-sessionizer/tmux-sessionizer.conf`, que é linkado para
`~/.config/tmux-sessionizer/tmux-sessionizer.conf`:

```bash
TS_SEARCH_PATHS=(~/ ~/.config)
TS_SESSION_COMMANDS=(nvim .)
```

Dentro do tmux, `C-f` abre ele num popup flutuante:

```tmux
bind -N "Open the tmux sessionizer" -n C-f run-shell "$HOME/.local/bin/tmux-sessionizer-popup"
```

A bind fica na tabela raiz (`-n`), então o tmux intercepta a tecla **antes**
de ela chegar no Neovim — o popup abre por cima do editor, e é por isso que
o keymap `<C-f>` do nvim deixa de ser acionado dentro do tmux.

O popup em si é aberto por `config/tmux-sessionizer/tmux-sessionizer-popup`,
que resolve as cores do tema no momento em que abre (com
`omarchy-theme-color`) e passa para o fzf via `FZF_DEFAULT_OPTS`. Sem isso o
fzf pinta a lista com o cinza escuro dele (`#1c1c1c`) e o destaque azul de
baixo padrão (`#87afd7`), que destoam do terminal. Com o tema Tokyo Night, por
exemplo, a lista passa a usar o fundo `#1a1b26`, o destaque `#7aa2f7` e a
seleção `#292e42` do próprio tema — e a borda do popup usa o accent.

### fzf

O fzf tem o esquema de cores **fixo no código dele**: fundo cinza escuro
(`#1c1c1c`) e destaque azul (`#87afd7`), que não têm nada a ver com o
terminal. O passo `fzf` resolve as cores do tema e exporta o `FZF_DEFAULT_OPTS`
para o sistema inteiro, então qualquer fzf — no shell, no tmux, dentro de
outro programa — sai com a cara do tema.

As cores vêm das chaves semânticas do tema (`background`, `foreground`,
`accent`, `selection`, `muted`, `bright_foreground`), com cadeia de fallback
por **outra chave de paleta** — `accent` → `blue` → `cyan`, por exemplo. Uma
cor que o tema não define nunca vira um hex fixo: ela sai de outra chave do
mesmo tema. E o que não resolver de jeito nenhum fica de fora das opções, e o
fzf mantém o default dele para aquele elemento.

Funciona em qualquer tema, claro ou escuro:

| Tema | fundo | texto | destaque |
| --- | --- | --- | --- |
| Tokyo Night | `#1a1b26` | `#a9b1d6` | `#7aa2f7` |
| Catppuccin | `#1e1e2e` | `#cdd6f4` | `#89b4fa` |
| Nord | `#2e3440` | `#d8dee9` | `#81a1c1` |
| Catppuccin Latte | `#eff1f5` | `#4c4f69` | `#1e66f5` |
| White | `#ffffff` | `#000000` | `#6e6e6e` |

A variável é publicada em três lugares, todos do Omarchy:

| Arquivo | Quem lê |
| --- | --- |
| `~/.config/uwsm/env.d/90-omarchy-postinstall` | a sessão do uwsm (terminais e apps) |
| `~/.config/environment.d/omarchy-postinstall.conf` | o ambiente do systemd --user |
| `~/.bashrc` (bloco gerenciado) | os shells interativos |

O bloco no `~/.bashrc` é delimitado por marcadores, então roda quantas vezes
quiser sem duplicar nada, e sai de lá só apagando o bloco. Depois de rodar o
passo, os programas novos já saem com a variável; para o shell que estiver
aberto, um `exec bash` ou um terminal novo bastam.

### Hyprland

O Omarchy carrega o config do usuário de `~/.config/hypr`, um arquivo por
assunto, **depois** dos defaults:

```lua
require("default.hypr.omarchy")   -- os defaults do Omarchy
require("hypr.bindings")           -- os seus overrides, por último
require("hypr.input")
```

Por isso a divisão em vários arquivos não é preferência: ela é o que o
framework usa. Um arquivo único exigiria mexer no `hyprland.lua` — que o
`omarchy refresh hyprland` também sobrescreve — e você perderia a estrutura a
cada refresh.

O passo `hyprland` gerencia só o que você customizou. Hoje são dois
arquivos, `bindings.lua` e `input.lua`, que ficam em `config/hypr/` no
repositório e são linkados para `~/.config/hypr/`. Os outros três
(`monitors.lua`, `looknfeel.lua`, `autostart.lua`) continuam sendo o padrão do
Omarchy, semeados, e se atualizam com `omarchy refresh hyprland`.

| Situação | O que o passo faz |
| --- | --- |
| O repositório tem o arquivo | linka `~/.config/hypr/<arquivo>` para ele |
| O arquivo local diverge do padrão do Omarchy | **adota**: copia para o repositório e linka |
| O arquivo local é o padrão do Omarchy | não mexe |

Ou seja: se você editar um arquivo que ainda não é gerenciado, o próximo
`./install.sh` adota a sua versão para o repositório. Nada se perde.

Editar `~/.config/hypr/bindings.lua` **edita o arquivo do repositório** — é o
mesmo inode. Não existe cópia divergindo: o que você digita é o que fica no
git.

Antes de aplicar, o passo roda `luac -p` no arquivo: se a sintaxe Lua
estiver quebrada, ele **não instala** e reporta o erro, em vez de deixar
você com um Hyprland quebrado. Depois ele recarrega com
`omarchy restart hyprctl` e confere com `hyprctl configerrors`.

**Cuidado com `omarchy refresh hyprland`.** Ele sobrescreve os 7 arquivos de
`~/.config/hypr` com `cp -f`, e como o destino é um link, a cópia atravessa o
link e substitui o arquivo do repositório. O `.bak` do próprio Omarchy guarda
a sua versão, mas o mais simples é restaurar pelo git:

```bash
git -C ~/new-postinstall checkout config/hypr/
```

**O Ente Auth abre como modal.** A regra está em `config/hypr/looknfeel.lua`,
no mesmo formato que o Omarchy usa para o Bitwarden e o 1Password — a tag
`+floating-window` é o que faz a janela flutuar, centralizar e tomar o tamanho
de 875x600:

```lua
o.window("^(io|com)\\.ente\\.auth$", { no_screen_share = true, tag = "+floating-window" })
```

A class `io.ente.auth` vem do id do app Flutter (dá pra conferir no binário
com `strings /usr/share/enteauth/enteauth | grep ente`). O `com` do padrão é
uma folga para o caso de o app mudar de id.

### MongoDB Compass

O pacote do AUR (`mongodb-compass-bin`) traz um launcher que não funciona em
todo hardware. O passo gera um launcher próprio em
`~/.local/share/applications/mongodb-compass.desktop`, a partir do arquivo do
sistema, mantendo tudo e trocando apenas a linha `Exec`. Em GPU virtual QXL
(acesso remoto) ele força o renderizador por software do X11.

## Estrutura

```
new-postinstall/
├── install.sh          # ponto de entrada: argumentos, ordem e resumo
├── config/
│   ├── bash/
│   │   └── init.sh       # as opções do ble.sh e as binds
│   ├── fzf/
│   │   └── fzf-theme.sh   # cores do fzf a partir do tema
│   ├── hypr/
│   │   ├── bindings.lua   # suas customizações do Hyprland
│   │   └── input.lua
│   ├── libvirt/
│   │   ├── libvirt-media-access         # abre a mídia para o processo do QEMU
│   │   └── libvirt-media-access.service # a unidade que roda isso no boot
│   ├── tmux/
│   │   └── tmux.conf   # config do tmux (versionada)
│   └── tmux-sessionizer/
│       ├── tmux-sessionizer       # script do sessionizer
│       ├── tmux-sessionizer-popup # popup com as cores do tema
│       └── tmux-sessionizer.conf  # opções do sessionizer
├── lib/
│   ├── common.sh       # helpers (log, backup, symlink, git, pacotes)
│   └── steps.sh        # registro dos passos e o runner
├── steps/
│   ├── 05-remove-preinstalls.sh
│   ├── 10-neovim.sh
│   ├── 15-install-apps.sh
│   ├── 20-browser.sh
│   ├── 25-shell.sh
│   ├── 30-bitwarden.sh
│   ├── 35-virt-manager.sh
│   ├── 40-ente-auth.sh
│   ├── 50-tailscale.sh
│   ├── 60-mongodb-compass.sh
│   ├── 70-tmux.sh
│   ├── 80-fzf-theme.sh
│   └── 90-hyprland.sh
└── tests/
    └── shell-check.sh  # o shell abre, sem erro e sem cor de fundo
```

Os números no nome dos scripts definem a ordem de execução. Para adicionar um
passo novo: crie o script em `steps/`, registre-o em `lib/steps.sh` (`STEP_ORDER`,
`STEP_SCRIPT` e `STEP_TITLE`) e pronto.

## Decisões de projeto

- **Tudo pelo CLI do Omarchy.** `omarchy pkg add`, `omarchy install browser`,
  `omarchy default browser`, `omarchy plugin enable`. Os scripts do Omarchy
  fazem o mesmo e ainda cuidam de política do navegador, integração com o
  tema e do `sudo` por dentro.
- **Idempotência.** Rodar duas vezes não muda nada: pacotes já instalados são
  pulados, links corretos são mantidos e checkouts existentes são
  atualizados com `git pull --ff-only` (e nunca por cima de alterações
  locais).
- **Nada é destruído.** Arquivos que iam ser trocados são renomeados para
  `nome.bak.AAAAmmdd-HHMMSS` antes. O `rm -rf` do `~/.config/nvim` da versão
  antiga sumiu: o que existe é movido, nunca apagado.
- **Falha isolada.** Um passo que falha não derruba os outros; o resumo final
  diz exatamente qual falhou.
