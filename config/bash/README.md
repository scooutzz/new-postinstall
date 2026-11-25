# O shell do zsh no bash

O realce de sintaxe do shell é o do **zsh-syntax-highlighting**, o plugin que o
shell usava quando era zsh.  Ele foi portado para o ble.sh: a mesma paleta, as
mesmas regras e as mesmas regiões, para que a linha que se digita tenha
exatamente a mesma aparência de antes.

A sugestão é a do **zsh-autosuggestions**, o outro plugin do zsh.  O ble.sh
já sabe sugerir (a entrada do histórico que começa com a linha digitada
aparece depois do cursor, a seta para a direita aceita, o `Enter` roda só o
que foi digitado), mas ele pinta a sugestão com a face do menu de completar,
com um fundo cinza.  Aqui ela é pintada como o plugin pinta: um texto cinza,
sem fundo.

```
new-postinstall/
├── config/bash/
│   ├── init.sh                       o que o ble.sh carrega
│   ├── zsh-syntax-highlighting.bash   a porta do plugin
│   ├── zsh-autosuggestions.bash       a porta da sugestão
│   └── README.md                     este arquivo
└── tests/bash/
    ├── setup.sh                   prepara o zsh e os plugins de referência
    ├── difftest.sh                compara a porta com o plugin real
    ├── colour-test.sh             compara as cores das duas partes
    ├── autosuggest-test.sh        compara a sugestão com a do plugin
    ├── extract-corpus.sh          extrai os casos de teste do plugin
    ├── corpus.txt                 os casos de teste do próprio shell
    ├── corpus-history.txt         os comandos do histórico real do shell
    └── suggest-corpus.txt         os prefixos da sugestão
```

No `~/.config/blesh/` os arquivos são links para o repositório, como o resto da
configuração.

## Como funciona

* `zsh-syntax-highlighting.bash` é um lexer e um colorizador próprios, escritos
  em bash.  Ele segue as regras do *highlighter principal* do plugin:
  o tipo de cada palavra (comando, builtin, função, apelido, palavra
  reservada, precomando, opção, atribuição, caminho, ...), aspas, expansões,
  globs, redirecionamentos, comentários e os construtos aninhados
  (`$(...)`, `` `...` ``, `<(...)`, `$((...))`).

* As cores são as do plugin, com os mesmos códigos de terminal: o
  `fg=green` do zsh é `ESC[32m`, e não o verde claro do painel de 256 cores
  que o ble.sh usaria por padrão com o nome `green`.

* O resultado é pintado por uma camada do ble.sh (`zshhl`), que fica logo
  depois da camada de sintaxe do próprio ble.sh; a sintaxe nativa do ble.sh é
  desligada (`bleopt highlight_syntax=0`), para não ser feita duas vezes.

* O custo é de cerca de 2 ms para uma linha de 100 caracteres, e o cálculo só
  é refeito quando o texto muda.

## Os testes

O plugin tem um conjunto de testes próprios (287 casos, em
`highlighters/*/test-data`).  Eles são a referência: o `difftest.sh` executa o
plugin de verdade num zsh e a porta, e compara as regiões das duas.

```sh
new-postinstall/tests/bash/setup.sh        # uma vez: baixa o plugin e o zsh
new-postinstall/tests/bash/difftest.sh     # as regiões
new-postinstall/tests/bash/colour-test.sh  # as cores
```

O `setup.sh` não precisa de root: quando o zsh não está instalado, o pacote é
simplesmente descompactado em `/tmp/opencode/zshroot`.

Resultados:

| conjunto | casos | idênticos |
|---|---|---|
| `tests/bash/corpus.txt` (bash) | 69 | 69 |
| `tests/bash/corpus-history.txt` (o histórico real do shell) | 120 | 120 |
| casos do próprio plugin (zsh) | 271 | 179 |

Os 92 casos do plugin que ainda diferem são sintaxe que existe apenas no zsh
e portanto não pode aparecer no bash:

* atribuições de vetores (`a=(foo bar)`, `a+=(x)`);
* aritmética do zsh (`(( x == 42 ))`, `$(( ... ))` com a gramática do zsh);
* funções anônimas (`() { ... }`), `repeat`, `noglob`, `end`, `always`;
* a expansão `=comando` do zsh;
* construções não fechadas (`$(( 1`, `"foo$bar`), que o zsh ainda conta como
  erro de sintaxe;
* `[[ ... ]]` com a gramática do zsh (o `[[` do bash é parecido, mas não
  igual).

## As diferenças que restam, de propósito

* **As palavras reservadas do zsh que o bash não tem.**  No zsh, `export`,
  `typeset`, `readonly`, `local`, `declare`, `float`, `integer`, `repeat`,
  `foreach`, `end` e `nocorrect` são palavras reservadas, e o plugin as
  pintava de amarelo.  Aqui elas são pintadas de amarelo também, para que a
  aparência seja a mesma.  Para usar a classificação do bash (esses nomes
  como builtin, verde), defina:

  ```sh
  ZSHHL_ZSH_RESERVED_WORDS=0
  ```

  antes de o `init.sh` ser carregado, por exemplo em `~/.bashrc`.

* **O `]` do teste.**  No zsh, `]` é um builtin; no bash ele não é um comando
  (o bash usa `[[ ... ]]`).  Aqui o `]` que fecha um `[` é pintado como o
  plugin o pinta.

* **A opção `interactive_comments`.**  O plugin só trata `#` como comentário
  quando a opção está ligada, e o bash segue a mesma regra.

* **O `autocd`.**  O plugin pinta um diretório como `autodirectory` (verde
  sublinhado) quando o `autocd` do zsh está ligado; aqui o `autocd` do bash
  é respeitado.

## Ajustes

Os estilos são as faces do ble.sh, com o prefixo `zshhl_`.  Para mudar uma
cor, use `ble/color/setface` depois que o shell carregou o `init.sh`:

```sh
ble/color/setface zshhl_arg0 'fg=2,bold'   # o comando, em verde e negrito
```

A lista completa dos estilos está em `zshhl_palette`, no começo de
`zsh-syntax-highlighting.bash`.

## A sugestão

A sugestão é a do `zsh-autosuggestions`, e ela é configurada em
`zsh-autosuggestions.bash`:

* a face `auto_complete` (a sugestão) é pintada com o estilo de
  `ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE`, que é `fg=8` por padrão: o mesmo cinza
  do plugin, com os mesmos bytes no terminal (SGR 90);
* a sugestão vem **só do histórico**, como a estratégia padrão do plugin
  (`ZSH_AUTOSUGGEST_STRATEGY=(history)`); os comandos do sistema não são
  sugeridos;
* as entradas que casam com `ZSH_AUTOSUGGEST_HISTORY_IGNORE` nunca são
  sugeridas.

Para mudar a cor da sugestão:

```sh
ble/color/setface auto_complete 'fg=4'   # a sugestão, em azul
```

## As teclas

O `C-f` abre o **sessionizer**, a mesma tecla que o abre dentro do tmux e no
Neovim.  Fora do tmux quem roda é o shell; dentro do tmux quem abre é o tmux,
num popup.

Como no zsh, a tecla é do sessionizer: a sugestão do histórico é aceita com
a seta para a direita, com o fim da linha (`C-e`), ou palavra por palavra com
o `M-f`.

O `C-r`, o `C-t` e o `Alt-C` continuam sendo do fzf, e as teclas do inputrc do
Omarchy (`TAB`, `↑`, `↓`) continuam valendo.

### As diferenças que restam

* **A sugestão faz parte da linha.**  No plugin ela é desenhada depois da
  linha, sem fazer parte dela; aqui ela é marcada, e por isso é pintada com a
  face da sugestão e some junto com a linha quando a sugestão é recusada.  A
  linha que é rodada é a mesma.

* **A sugestão só aparece com o cursor no fim da linha.**  O plugin procura a
  entrada do histórico pelo *conteúdo inteiro* da linha, e mostra a sugestão
  mesmo com o cursor no meio dela; aqui a procura é feita pelo texto até o
  cursor, e a suggestion só aparece quando ele está no fim.

* **O `ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE` não é usado.**  O ble.sh não tem esse
  limite.

## Diagnóstico

Para ver as regiões que a porta calcula para uma linha:

```sh
bash ~/.config/blesh/zsh-syntax-highlighting.bash --regions 'ls -la /tmp'
```

E para ver o estado do colorizador a cada palavra:

```sh
ZSHHL_DEBUG=1 bash ~/.config/blesh/zsh-syntax-highlighting.bash --regions 'ls -la /tmp'
```

Os testes comparam as duas pontas com os plugins reais, num zsh de verdade:

```sh
new-postinstall/tests/bash/setup.sh            # uma vez: o zsh e os plugins
new-postinstall/tests/bash/difftest.sh         # as regiões do realce
new-postinstall/tests/bash/colour-test.sh      # as cores do realce
new-postinstall/tests/bash/autosuggest-test.sh  # a sugestão e a sua cor
```
