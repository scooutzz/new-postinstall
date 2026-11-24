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
editor. O ble.sh traz o do `zsh-syntax-highlighting` e o do
`zsh-autosuggestions`:

- a **sugestão** aparece em cinza depois do cursor, sem menu nenhum (é o
  `complete_auto_menu` do ble.sh, que vem vazio de propósito);
- o **highlighting** colore o comando enquanto você digita;
- as cores seguem a paleta do terminal, então acompanham o tema do Omarchy.

O que fica igual ao padrão:

| Tecla | O que faz | Veio de |
| --- | --- | --- |
| `TAB` | menu-complete | inputrc do Omarchy ✓ |
| `↑` `↓` | histórico por prefixo | inputrc do Omarchy ✓ |
| `C-r` | histórico com fzf | setup do Omarchy ✓ |

E o que o postinstall acrescenta:

| Tecla | O que faz |
| --- | --- |
| `C-p` / `C-n` | histórico como `↑`/`↓`, com busca por prefixo |
| `M-↑` / `M-↓` | idem |
| `→` `C-f` `C-e` `End` | aceita a sugestão |
| `M-f` | aceita a próxima palavra da sugestão |

O `C-p`/`C-n` e o `M-↑`/`M-↓` fazem a busca por prefixo, igual às setas. As
teclas de aceitar a sugestão já eram as do `zsh-autosuggestions`.

**A sugestão não tem fundo.** O padrão do ble.sh desenha ela num retângulo
cinza claro (`bg=254`), que ignora o tema e tapa opaco o que estiver atrás do
terminal. Aqui ela é só um texto dim, sem fundo, como o `zsh-autosuggestions`
faz — e num terminal transparente o wallpaper aparece por trás:

```bash
ble-face -s auto_complete 'bg=none,fg=8'
```

O `fg=8` é o cinza apagado do tema (a paleta do terminal), então acompanha a
troca de tema sozinho.

**O highlighting é o do `zsh-syntax-highlighting`, face a face, e sem nenhum
fundo.** O padrão do ble.sh pinta o comando desconhecido num retângulo
vermelho (`bg=203`) e usa cores que não têm nada a ver com as do plugin. O
`config/bash/init.sh` troca todas as faces pela tabela padrão do
`zsh-syntax-highlighting`:

| Elemento | Cor (padrão do plugin) |
| --- | --- |
| comando | `fg=green` (o estilo `arg0` do plugin) |
| comando desconhecido | `fg=red,bold` |
| builtin, alias, função | `fg=green` (o `arg0` também) |
| palavra reservada (`if`, `then`…) | `fg=yellow` |
| diretório | `fg=green,underline` |
| palavra entre aspas | `fg=yellow` |
| `$(...)`, `` `...` `` | `fg=magenta` |
| `"$variavel"` | `fg=cyan` |
| glob (`*.txt`) | `fg=blue` |
| expansão de histórico (`!!`) | `fg=blue` |
| comentário | `fg=black,bold` |
| o resto | a cor normal do prompt |

Duas coisas que o plugin faz e o ble.sh não, e que valem um ajuste:

- **A palavra que ainda está sendo digitada fica na cor normal.** O plugin
  não decide nada sobre o texto antes do cursor; o ble.sh pintaria o comando
  de verde desde a primeira letra. Aqui a face do comando só é mudada quando a
  palavra termina.
- **Builtin, alias, função e palavra reservada têm a mesma cor.** O ble.sh dá
  uma cor para cada um deles (o builtin é vermelho, o alias é ciano, a função
  é roxa, a palavra reservada é azul); no plugin, builtin, alias e função caem
  todas no `arg0` (verde) e só a palavra reservada fica amarelada.

O ble.sh não sabe distinguir um comando que existe de um que não existe: a
palavra do comando vai sempre para a face `syntax_command`. Para ficar igual
ao plugin, o `init.sh` olha a primeira palavra da linha quando ela termina
(o espaço que vem depois) e pinta de vermelho o que não existe no `PATH`. A
busca é o builtin `command`, então nenhum processo é criado, e o resultado
fica guardado para não repetir a busca a cada tecla.

Nenhuma dessas cores tem fundo, então nada é desenhado por cima do terminal.
O ble.sh ainda tinha o highlighting de nome de arquivo e de variável, com
fundos próprios; o plugin do zsh não coloriza nenhum dos dois, então foram
desligados (`bleopt highlight_filename=`, `bleopt highlight_variable=`).

Uma face é a exceção: a do filtro do menu de completamento pertence ao módulo
de completion, que só carrega quando alguém aperta TAB. Definir ela antes
falha com `face not found`, então ela espera o módulo com
`blehook/eval-after-load complete`.

### Testes

O shell é a parte mais delicada do postinstall, então ele tem um teste
próprio, que abre um shell de verdade e olha o que ele desenha:

```bash
bash tests/shell-check.sh
```

Ele confere se o shell abre sem erro do ble.sh, se nenhuma cor de fundo
aparece na linha, no menu de completação ou na sugestão, se as cores do
`zsh-syntax-highlighting` saem como esperado, se nenhuma bind ficou sem
ligação e se a configuração não pede nenhum fundo.

Para o **terminal** ficar transparente de verdade (e não só a sugestão), o
Omarchy tem o modo "glass": copie o toggle para o estado do usuário e o tema
aplica o fundo see-through no foot.

```bash
cp /usr/share/omarchy/default/hypr/toggles/window-glassy.lua \
   ~/.local/state/omarchy/toggles/hypr/
omarchy theme set "$(omarchy theme current)"
```

**Custo:** +16 ms na abertura do shell (medido: 78 ms → 94 ms). O ble.sh é
baixado uma vez, com a versão e o sha256 fixados no passo, e o contrib que faz
a ponte com o fzf vem junto na mesma versão.

```bash
# Ver o que o ble.sh está fazendo
ble-bind --list | head
```

Para o **modo vi** (`h` `j` `k` `l` na linha de comando), descomente o
`set -o vi` no `config/bash/init.sh` e rode o passo de novo.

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
