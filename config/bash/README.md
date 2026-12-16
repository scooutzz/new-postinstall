# The zsh shell in bash

The syntax highlighting of the shell is the one of **zsh-syntax-highlighting**,
the plugin the shell used when it was zsh. It was ported to ble.sh: the same
palette, the same rules and the same regions, so the line you type looks exactly
like it did before.

The suggestion is the one of **zsh-autosuggestions**, the other zsh plugin. ble.sh
already knows how to suggest (the history entry that starts with the typed line
appears after the cursor, the right arrow accepts it, `Enter` runs only what was
typed), but it paints the suggestion with the face of the completion menu, with
a grey background. Here it is painted the way the plugin paints it: grey text,
no background.

```
new-postinstall/
├── config/bash/
│   ├── init.sh                        what ble.sh loads
│   ├── zsh-syntax-highlighting.bash   the port of the plugin
│   ├── zsh-autosuggestions.bash       the port of the suggestion
│   └── README.md                      this file
└── tests/bash/
    ├── setup.sh                   prepares zsh and the reference plugins
    ├── difftest.sh                compares the port with the real plugin
    ├── colour-test.sh             compares the colors of both sides
    ├── autosuggest-test.sh        compares the suggestion with the plugin's
    ├── extract-corpus.sh          extracts the test cases from the plugin
    ├── corpus.txt                 the test cases of the shell itself
    ├── corpus-history.txt         the commands of the real shell history
    └── suggest-corpus.txt         the prefixes of the suggestion
```

In `~/.config/blesh/` the files are links to the repository, like the rest of
the configuration.

## How it works

* `zsh-syntax-highlighting.bash` is a lexer and a colorizer of its own, written
  in bash. It follows the rules of the plugin's *main highlighter*: the type of
  each word (command, builtin, function, alias, reserved word, precommand,
  option, assignment, path, ...), quotes, expansions, globs, redirections,
  comments and the nested constructs (`$(...)`, `` `...` ``, `<(...)`, `$((...))`).

* The colors are the plugin's, with the same terminal codes: the `fg=green` of
  zsh is `ESC[32m`, not the light green of the 256-color palette that ble.sh
  would use by default under the name `green`.

* The result is painted by a ble.sh layer (`zshhl`), which sits right after the
  syntax layer of ble.sh itself; the native syntax of ble.sh is turned off
  (`bleopt highlight_syntax=0`), so it is not done twice.

* The cost is about 2 ms for a 100-character line, and the computation is only
  redone when the text changes.

## The tests

The plugin has a test suite of its own (287 cases, in
`highlighters/*/test-data`). They are the reference: `difftest.sh` runs the real
plugin in a zsh and the port, and compares the regions of both.

```sh
new-postinstall/tests/bash/setup.sh        # once: downloads the plugin and zsh
new-postinstall/tests/bash/difftest.sh     # the regions
new-postinstall/tests/bash/colour-test.sh  # the colors
```

`setup.sh` needs no root: when zsh is not installed, the package is simply
unpacked into `/tmp/opencode/zshroot`.

Results:

| set | cases | identical |
|---|---|---|
| `tests/bash/corpus.txt` (bash) | 69 | 69 |
| `tests/bash/corpus-history.txt` (the real shell history) | 120 | 120 |
| the plugin's own cases (zsh) | 271 | 179 |

The 92 plugin cases that still differ are syntax that exists only in zsh and
therefore cannot appear in bash:

* array assignments (`a=(foo bar)`, `a+=(x)`);
* zsh arithmetic (`(( x == 42 ))`, `$(( ... ))` with the zsh grammar);
* anonymous functions (`() { ... }`), `repeat`, `noglob`, `end`, `always`;
* the `=command` expansion of zsh;
* unclosed constructs (`$(( 1`, `"foo$bar`), which zsh still counts as a syntax
  error;
* `[[ ... ]]` with the zsh grammar (the `[[` of bash is similar, but not the
  same).

## The differences that remain, on purpose

* **The zsh reserved words that bash does not have.** In zsh, `export`,
  `typeset`, `readonly`, `local`, `declare`, `float`, `integer`, `repeat`,
  `foreach`, `end` and `nocorrect` are reserved words, and the plugin painted
  them yellow. Here they are painted yellow too, so the appearance is the same.
  To use the classification of bash (those names as builtin, green), set:

  ```sh
  ZSHHL_ZSH_RESERVED_WORDS=0
  ```

  before `init.sh` is loaded, for example in `~/.bashrc`.

* **The `]` of a test.** In zsh, `]` is a builtin; in bash it is not a command
  (bash uses `[[ ... ]]`). Here the `]` that closes a `[` is painted the way the
  plugin paints it.

* **The `interactive_comments` option.** The plugin only treats `#` as a comment
  when the option is on, and bash follows the same rule.

* **`autocd`.** The plugin paints a directory as `autodirectory` (green,
  underlined) when the `autocd` of zsh is on; here the `autocd` of bash is
  respected.

## Tweaks

The styles are the ble.sh faces with the `zshhl_` prefix. To change a color, use
`ble/color/setface` after the shell has loaded `init.sh`:

```sh
ble/color/setface zshhl_arg0 'fg=2,bold'   # the command, in green and bold
```

The full list of styles is in `zshhl_palette`, at the top of
`zsh-syntax-highlighting.bash`.

## The suggestion

The suggestion is the one of `zsh-autosuggestions`, and it is configured in
`zsh-autosuggestions.bash`:

* the `auto_complete` face (the suggestion) is painted with the style of
  `ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE`, which is `fg=8` by default: the same grey
  as the plugin, with the same bytes in the terminal (SGR 90);
* the suggestion comes **only from the history**, like the default strategy of
  the plugin (`ZSH_AUTOSUGGEST_STRATEGY=(history)`); system commands are not
  suggested;
* the entries that match `ZSH_AUTOSUGGEST_HISTORY_IGNORE` are never suggested.

The suggestion follows the line. The plugin recomputes it on every change, while
ble.sh recomputes it only after a character is typed, which left the line
without a suggestion after a deletion until the next keystroke. The port
accepts the widgets that delete as well, so deleting a letter brings the
suggestion back for what is left.

To change the color of the suggestion:

```sh
ble/color/setface auto_complete 'fg=4'   # the suggestion, in blue
```

## The keys

`C-f` opens the **sessionizer**, the same key that opens it inside tmux and in
Neovim. Outside tmux the shell runs it; inside tmux, tmux opens it in a popup.

As in zsh, the key belongs to the sessionizer: the history suggestion is
accepted with the right arrow, with the end of the line (`C-e`), or word by word
with `M-f`.

`C-r`, `C-t` and `Alt-C` still belong to fzf, and the keys of the Omarchy inputrc
(`TAB`, `↑`, `↓`) still apply.

`C-p` and `C-n` search the history for what is already typed, the same thing the
arrows do. ble.sh does not inherit the bindings of readline, and its own `C-p`
and `C-n` walk the whole history instead of filtering it, so `init.sh` gives
them the widgets the arrows have. On an empty line they walk the history like
readline does.

### The differences that remain

* **The suggestion is part of the line.** In the plugin it is drawn after the
  line, without being part of it; here it is marked, and therefore painted with
  the face of the suggestion, and it goes away with the line when the suggestion
  is refused. The line that runs is the same.

* **The suggestion only shows with the cursor at the end of the line.** The
  plugin looks the history entry up by the *whole content* of the line, and
  shows the suggestion even with the cursor in the middle of it; here the lookup
  is done by the text up to the cursor, and the suggestion only appears when it
  is at the end.

* **`ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE` is not used.** ble.sh has no such limit.

## Diagnostics

To see the regions the port computes for a line:

```sh
bash ~/.config/blesh/zsh-syntax-highlighting.bash --regions 'ls -la /tmp'
```

And to see the state of the colorizer at every word:

```sh
ZSHHL_DEBUG=1 bash ~/.config/blesh/zsh-syntax-highlighting.bash --regions 'ls -la /tmp'
```

The tests compare both ends with the real plugins, in a real zsh:

```sh
new-postinstall/tests/bash/setup.sh             # once: zsh and the plugins
new-postinstall/tests/bash/difftest.sh          # the regions of the highlighting
new-postinstall/tests/bash/colour-test.sh       # the colors of the highlighting
new-postinstall/tests/bash/autosuggest-test.sh  # the suggestion and its color
```
