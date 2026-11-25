#!/usr/bin/env bash
# zsh-syntax-highlighting for ble.sh
#
# A port of the "main" highlighter of zsh-users/zsh-syntax-highlighting to
# ble.sh, so that the bash prompt is highlighted exactly like the zsh one was.
#
# What is kept from the plugin:
#   * the palette (the ZSH_HIGHLIGHT_STYLES defaults) verbatim, down to the
#     terminal colours (SGR 30-37, not the 256-colour palette);
#   * the token classification rules (arg0, builtin, function, alias, reserved
#     word, precommand, option, assignment, path, glob, redirection, comment,
#     quotes, expansions, ...);
#   * the granularity of the regions: one region per word, plus one region per
#     quote/expansion/glob inside it.
#
# What is adapted to bash:
#   * the command lookup uses bash's own notion of types (alias, function,
#     builtin, keyword, external command);
#   * the reserved words are bash's keywords;
#   * the lexer follows bash's word splitting rules.
#
# The plugin's own test suite is used as the reference: see
# zsh-syntax-highlighting-test.sh, which diffs this implementation against the
# real plugin running in zsh.

# ---------------------------------------------------------------- palette ---

# The colours of the plugin, expressed with the SGR codes zsh emits.
# zsh's "fg=yellow" is SGR 33; ble.sh's colour name "yellow" is index 11,
# which would be emitted as SGR 93 (bright yellow).  The xterm names of the
# first eight colours are used instead, so that the bytes on the wire are the
# same as the ones zsh produced.
#
#   black 0   red 1   green 2   yellow 3   blue 4   magenta 5   cyan 6
declare -gA zshhl_palette=(

  [default]=''
  [unknown-token]='fg=1,bold'
  [reserved-word]='fg=3'
  [suffix-alias]='fg=2,underline'
  [global-alias]='fg=6'
  [precommand]='fg=2,underline'
  [commandseparator]=''
  [autodirectory]='fg=2,underline'
  [path]='underline'
  [path_pathseparator]=''
  [path_prefix_pathseparator]=''
  [globbing]='fg=4'
  [history-expansion]='fg=4'
  [command-substitution]=''
  [command-substitution-delimiter]='fg=5'
  [process-substitution]=''
  [process-substitution-delimiter]='fg=5'
  [single-hyphen-option]=''
  [double-hyphen-option]=''
  [back-quoted-argument]=''
  [back-quoted-argument-delimiter]='fg=5'
  [single-quoted-argument]='fg=3'
  [double-quoted-argument]='fg=3'
  [dollar-quoted-argument]='fg=3'
  [rc-quote]='fg=6'
  [dollar-double-quoted-argument]='fg=6'
  [back-double-quoted-argument]='fg=6'
  [back-dollar-quoted-argument]='fg=6'
  [assign]=''
  [redirection]='fg=3'
  [comment]='fg=0,bold'
  [named-fd]=''
  [numeric-fd]=''
  [arg0]='fg=2'
)

# The fallback chain of the plugin: a style that the user did not define falls
# back to another one.
declare -gA zshhl_fallback=(

  [alias]=arg0
  [suffix-alias]=arg0
  [global-alias]=dollar-double-quoted-argument
  [builtin]=arg0
  [function]=arg0
  [command]=arg0
  [hashed-command]=arg0
  [autodirectory]=arg0
  [path_prefix]=path
  [path_pathseparator]=path
  [path_prefix_pathseparator]=path_prefix
  [single-quoted-argument-unclosed]=single-quoted-argument
  [double-quoted-argument-unclosed]=double-quoted-argument
  [dollar-quoted-argument-unclosed]=dollar-quoted-argument
  [back-quoted-argument-unclosed]=back-quoted-argument
  [command-substitution-quoted]=command-substitution
  [command-substitution-unquoted]=command-substitution
  [command-substitution-delimiter-quoted]=command-substitution-delimiter
  [command-substitution-delimiter-unquoted]=command-substitution-delimiter
  [command-substitution-delimiter]=command-substitution-delimiter
  [process-substitution-delimiter]=process-substitution-delimiter
  [back-quoted-argument-delimiter]=back-quoted-argument-delimiter
)

# The face of every style, as ble.sh sees it.
# the declaration does not reset the array, so that loading the file twice
# does not lose the faces
declare -gA zshhl_face

function zshhl_init_faces {
  local style face base
  for style in "${!zshhl_palette[@]}"; do
    face="zshhl_${style//-/_}"
    zshhl_face[$style]=$face
    ble/color/defface "$face" "${zshhl_palette[$style]}"
  done
  # The styles that only exist as a fallback of another one.
  local -a extra=(alias builtin function command hashed-command path_prefix
    single-quoted-argument-unclosed double-quoted-argument-unclosed
    dollar-quoted-argument-unclosed back-quoted-argument-unclosed
    command-substitution command-substitution-quoted command-substitution-unquoted
    command-substitution-delimiter command-substitution-delimiter-quoted
    command-substitution-delimiter-unquoted
    process-substitution process-substitution-delimiter
    back-quoted-argument back-quoted-argument-delimiter)
  for style in "${extra[@]}"; do
    [[ ${zshhl_face[$style]} ]] && continue
    face="zshhl_${style//-/_}"
    zshhl_face[$style]=$face
    base=${zshhl_fallback[$style]}
    ble/color/defface "$face" "${zshhl_palette[$base]}"
  done
  return 0
}

# --------------------------------------------------------------- tokenizer --

# The tokens of the buffer.
#   zhl_tok_type[i]  word | op
#   zhl_tok_beg[i]   first character of the token
#   zhl_tok_end[i]   one past the last character of the token
#   zhl_tok_text[i]  the text of the token
declare -ga zhl_tok_type zhl_tok_beg zhl_tok_end zhl_tok_text

# The characters that end a word in the middle of the buffer.  '(', '{' and
# '}' do not: zsh keeps "foo(1)" and "a{b}" in one word.
function zshhl_is_word_breaker {
  case $1 in
    (';'|'&'|'|'|'<'|'>'|')') return 0 ;;
  esac
  return 1
}

# The result of the scanners.
zshhl_scan_end=0

# Scan an operator at $2; the length is stored in zshhl_scan_end.
function zshhl_scan_operator {
  local text=$1 i=$2
  local _op_len=0
  local c=${text:i:1}
  case $c in
    (';')
      _op_len=1
      case ${text:i+1:1} in
        (';'|'&'|'|') _op_len=2 ;;
      esac ;;
    ('&')
      _op_len=1
      case ${text:i+1:1} in
        ('&') _op_len=2 ;;
        ('!'|'|') _op_len=2 ;;
        ('>')
          _op_len=2
          [[ ${text:i+2:1} == '>' ]] && _op_len=3 ;;
      esac ;;
    ('|')
      _op_len=1
      case ${text:i+1:1} in
        ('|') _op_len=2 ;;
        ('&') _op_len=2 ;;
      esac ;;
    ('<')
      _op_len=1
      case ${text:i+1:1} in
        ('<')
          _op_len=2
          case ${text:i+2:1} in
            ('-'|'<') _op_len=3 ;;
          esac ;;
        ('&'|'>') _op_len=2 ;;
      esac ;;
    ('>')
      _op_len=1
      case ${text:i+1:1} in
        ('>'|'&'|'|') _op_len=2 ;;
      esac ;;
    (')'|'('|'{'|'}') _op_len=1 ;;
  esac
  zshhl_scan_end=$_op_len
  return 0
}

# Scan a word starting at $2; the end position is stored in zshhl_scan_end.
# The scanner understands the quoting rules of the shell, so that the
# characters of a quoted string never end the word.
function zshhl_scan_word {
  local __text=$1 __i=$2
  local -i __len=${#__text}
  while ((__i<__len)); do
    local __c=${__text:__i:1}
    case $__c in
      (' '|$'\t'|$'\n')
        break ;;
      ('\')
        ((__i+=2)); continue ;;
      ("'")
        # single quotes: everything up to the next quote is literal
        ((__i++))
        while ((__i<__len)) && [[ ${__text:__i:1} != "'" ]]; do ((__i++)); done
        ((__i<__len)) && ((__i++)); continue ;;
      ('"')
        ((__i++))
        while ((__i<__len)); do
          case ${__text:__i:1} in
            ('\') ((__i+=2)); continue ;;
            ('"') break ;;
            ('$')
              zshhl_scan_expansion "$__text" $__i
              ((zshhl_scan_end>__i)) && { ((__i=zshhl_scan_end)); continue; } ;;
          esac
          ((__i++))
        done
        ((__i<__len)) && ((__i++)); continue ;;
      ('`')
        ((__i++))
        while ((__i<__len)) && [[ ${__text:__i:1} != '`' ]]; do ((__i++)); done
        ((__i<__len)) && ((__i++)); continue ;;
      ('$')
        zshhl_scan_expansion "$__text" $__i
        if ((zshhl_scan_end>__i)); then ((__i=zshhl_scan_end)); continue; fi
        ((__i++)); continue ;;
      ('<'|'>')
        # <(...) and >(...) are process substitutions
        if [[ ${__text:__i+1:1} == '(' ]]; then
          zshhl_scan_balanced "$__text" $((__i+1)) ')' 
          ((__i=zshhl_scan_end)); continue
        fi
        zshhl_is_word_breaker "$__c" && break
        ((__i++)); continue ;;
      ('('|'{'|'}')
        # these do not end a word
        ((__i++)); continue ;;
      (*)
        zshhl_is_word_breaker "$__c" && break
        ((__i++)); continue ;;
    esac
  done
  zshhl_scan_end=$__i
  return 0
}

# Scan an expansion that starts at $2 ('$' or '<'), the end is stored in
# zshhl_scan_end.
function zshhl_scan_expansion {
  local __text=$1 __i=$2
  local __c=${__text:__i:1}
  local -i __len=${#__text}
  zshhl_scan_end=$__i
  if [[ $__c == '<' || $__c == '>' ]]; then
    # <( ... ) and >( ... )
    if [[ ${__text:__i+1:1} == '(' ]]; then
      zshhl_scan_balanced "$__text" $((__i+1)) ')'
    fi
    return 0
  fi
  [[ $__c == '$' ]] || return 0
  case ${__text:__i+1:1} in
    ('(')
      if [[ ${__text:__i+2:1} == '(' ]]; then
        # $(( ... )) is closed by two parentheses
        local -i __j=$((__i+3))
        while ((__j<__len)); do
          if [[ ${__text:__j:2} == '))' ]]; then
            zshhl_scan_end=$((__j+2))
            return 0
          fi
          ((__j++))
        done
        zshhl_scan_end=$__len
        return 0
      fi
      # $( ... )
      zshhl_scan_balanced "$__text" $((__i+1)) ')'
      return 0 ;;
    ('{')
      zshhl_scan_balanced "$__text" $((__i+1)) '}'
      return 0 ;;
    ("'")
      # $'...'
      local -i __j=$((__i+2))
      while ((__j<__len)) && [[ ${__text:__j:1} != "'" ]]; do ((__j++)); done
      zshhl_scan_end=$((__j+1))
      return 0 ;;
  esac
  # $name, $1, $@, $?, $#, $*, $-
  local -i __j=$((__i+1))
  if [[ ${__text:__j:1} == '[' ]]; then
    while ((__j<__len)) && [[ ${__text:__j:1} != ']' ]]; do ((__j++)); done
    zshhl_scan_end=$((__j+1))
    return 0
  fi
  while [[ ${__text:__j:1} == [A-Za-z0-9_] ]]; do ((__j++)); done
  ((__j>__i+1)) && zshhl_scan_end=$__j
  return 0
}

# Scan a balanced group that starts at $2 (the opening bracket) and ends with
# the bracket $3; the end position is stored in zshhl_scan_end.
function zshhl_scan_balanced {
  local __text=$1 __i=$2 __close=$3
  local -i __len=${#__text}
  while ((__i<__len)); do
    local __c=${__text:__i:1}
    case $__c in
      ('\') ((__i+=2)); continue ;;
      ("'")
        ((__i++))
        while ((__i<__len)) && [[ ${__text:__i:1} != "'" ]]; do ((__i++)); done
        ((__i++)); continue ;;
      ('"')
        ((__i++))
        while ((__i<__len)); do
          case ${__text:__i:1} in
            ('\') ((__i+=2)); continue ;;
            ('"') break ;;
          esac
          ((__i++))
        done
        ((__i++)); continue ;;
      ('`')
        ((__i++))
        while ((__i<__len)) && [[ ${__text:__i:1} != '`' ]]; do ((__i++)); done
        ((__i++)); continue ;;
      ('$'|'<'|'>')
        zshhl_scan_expansion "$__text" $__i
        if ((zshhl_scan_end>__i)); then ((__i=zshhl_scan_end)); continue; fi
        ((__i++)); continue ;;
      ('('|'['|'{')
        [[ $__c == "$__close" ]] && { ((__i++)); zshhl_scan_end=$__i; return 0; }
        ((__i++)); continue ;;
      (')'|']'|'}')
        [[ $__c == "$__close" ]] && { ((__i++)); zshhl_scan_end=$__i; return 0; }
        ((__i++)); continue ;;
    esac
    ((__i++))
  done
  zshhl_scan_end=$__i
  return 0
}

# Split the buffer into tokens, the way zsh's ${(z)} does.
function zshhl_tokenize {
  local text=$1
  local -i i=0 len=${#text}
  zhl_tok_type=() zhl_tok_beg=() zhl_tok_end=() zhl_tok_text=()
  while ((i<len)); do
    local c=${text:i:1}
    if [[ $c == ' ' || $c == $'\t' ]]; then ((i++)); continue; fi
    if [[ $c == $'\n' ]]; then
      zhl_tok_type+=(op) zhl_tok_beg+=($i) zhl_tok_end+=($((i+1))) zhl_tok_text+=($'\n')
      ((i++)); continue
    fi
    # [[ and ]] are words of their own
    if [[ ${text:i:2} == '[[' || ${text:i+2} == ']]' ]]; then
      zhl_tok_type+=(word) zhl_tok_beg+=($i) zhl_tok_end+=($((i+2))) zhl_tok_text+=("${text:i:2}")
      ((i+=2)); continue
    fi
    # {} and () are words of their own
    if [[ ${text:i:2} == '{}' || ${text:i+2} == '()' ]]; then
      zhl_tok_type+=(word) zhl_tok_beg+=($i) zhl_tok_end+=($((i+2))) zhl_tok_text+=("${text:i:2}")
      ((i+=2)); continue
    fi
    # a process substitution is a word of its own
    if [[ ${text:i:2} == '<(' || ${text:i:2} == '>(' ]]; then
      zshhl_scan_word "$text" $i
      local -i wend=$zshhl_scan_end
      ((wend>i)) || ((wend=i+1))
      zhl_tok_type+=(word) zhl_tok_beg+=($i) zhl_tok_end+=($wend) zhl_tok_text+=("${text:i:wend-i}")
      ((i=wend)); continue
    fi
    # a file descriptor number belongs to the redirection operator
    local -i j=$i
    while [[ ${text:j:1} == [0-9] ]]; do ((j++)); done
    if ((j>i)); then
      zshhl_scan_operator "$text" $j
      if ((zshhl_scan_end)) && [[ ${text:j:1} == '<' || ${text:j:1} == '>' ]]; then
        local -i fdlen=$((j-i+zshhl_scan_end))
        zhl_tok_type+=(op) zhl_tok_beg+=($i) zhl_tok_end+=($((i+fdlen))) zhl_tok_text+=("${text:i:fdlen}")
        ((i+=fdlen)); continue
      fi
    fi
    zshhl_scan_operator "$text" $i
    local -i oplen=$zshhl_scan_end
    if ((oplen)); then
      zhl_tok_type+=(op) zhl_tok_beg+=($i) zhl_tok_end+=($((i+oplen))) zhl_tok_text+=("${text:i:oplen}")
      ((i+=oplen)); continue
    fi
    zshhl_scan_word "$text" $i
    local -i wend=$zshhl_scan_end
    ((wend>i)) || ((wend=i+1))
    zhl_tok_type+=(word) zhl_tok_beg+=($i) zhl_tok_end+=($wend) zhl_tok_text+=("${text:i:wend-i}")
    ((i=wend))
  done
  return 0
}

# -------------------------------------------------------------- classifier --

# The regions of the buffer.
#   zhl_reg_beg[i] zhl_reg_end[i] zhl_reg_style[i]
declare -ga zhl_reg_beg zhl_reg_end zhl_reg_style

# The regions that are collected while a word is scanned; they are added
# after the region of the word itself, like the plugin does.
declare -ga zhl_pend_beg zhl_pend_end zhl_pend_style

# When this is not empty, the regions are not added: the plugin does not
# highlight the contents of an alias expansion.
zshhl_suppress=0

function zshhl_add_region {
  ((zshhl_suppress)) && return 0
  local beg=$1 end=$2 style=$3
  ((beg<end)) || return 0
  zhl_reg_beg+=("$beg") zhl_reg_end+=("$end") zhl_reg_style+=("$style")
  return 0
}

function zshhl_add_pending {
  zhl_pend_beg+=("$1") zhl_pend_end+=("$2") zhl_pend_style+=("$3")
  return 0
}

# The precommands of the plugin, with the options that take an argument.
declare -gA zshhl_precommand_options=(
  ['-']=''
  ['command']=':pvV'
  ['exec']='a:cl'
  ['doas']='aCu:Lns'
  ['nice']='n:'
  ['pkexec']=''
  ['sudo']='Cgprtu:AEHPSbilns:eKkVv'
  ['run0']='ugD:h'
  ['stdbuf']='ioe:'
  ['eatmydata']=''
  ['catchsegv']=''
  ['nohup']=''
  ['setsid']=':wc'
  ['env']='u:i'
  ['ionice']='cn:t:pPu'
  ['strace']='IbeaosXPpEuOS:ACdfhikqrtTvVxyDc'
  ['proxychains']='f:q'
  ['torsocks']='idq:upaP'
  ['torify']='idq:upaP'
  ['ssh-agent']='aEPt:csDd:k'
  ['tabbed']='gnprtTuU:cdfhs:v'
  ['chronic']=':ev'
  ['ifne']=':n'
  ['grc']=':n'
  ['cpulimit']='elp:ivz'
  ['ktrace']='fgpt:aBCcdiT'
)

# The builtins of bash, so that the lookup needs no fork.
zshhl_builtins='. : [ alias bg bind break builtin caller cd command compgen complete compopt continue declare dirs disown echo enable eval exec exit export false fc fg getopts hash help history jobs kill let local logout mapfile popd printf pushd pwd read readarray readonly return set shift shopt source suspend test times trap true type typeset ulimit umask unalias unset wait'

# The keywords of bash, which are the reserved words of the plugin.
zshhl_keywords='if then else elif fi for while until do done case esac in function select time coproc'

# The words that zsh treats as reserved words, and bash does not.  In zsh they
# were yellow; the plugin highlighted them as such.  Set
# ZSHHL_ZSH_RESERVED_WORDS=0 to use the classification of bash instead.
zshhl_zsh_reserved_words='export declare float end typeset integer readonly repeat nocorrect foreach local'
if [[ ${ZSHHL_ZSH_RESERVED_WORDS:-1} == 0 ]]; then
  zshhl_zsh_reserved_words=
fi

# The type of a command, as the plugin's _zsh_highlight_main__type does.
# The result is one of: alias, reserved, function, builtin, command, none.
declare -gA zshhl_type_cache=()
zshhl_cmd_type=none
function zshhl_command_type {
  local name=$1
  [[ -n $name ]] || { zshhl_cmd_type=none; return 0; }
  if [[ ${zshhl_type_cache[$name]+set} ]]; then
    zshhl_cmd_type=${zshhl_type_cache[$name]}
    return 0
  fi
  local res=none
  if [[ ${BASH_ALIASES[$name]+set} ]]; then
    res=alias
  elif declare -F -- "$name" >/dev/null 2>&1; then
    res=function
  elif [[ " $zshhl_keywords " == *" $name "* ]]; then
    res=reserved
  elif [[ -n $zshhl_zsh_reserved_words && " $zshhl_zsh_reserved_words " == *" $name "* ]]; then
    res=reserved
  elif [[ " $zshhl_builtins " == *" $name "* ]]; then
    res=builtin
  elif [[ $name == '{' || $name == '}' || $name == '!' || $name == '[[' || $name == ']]' ]]; then
    res=reserved
  elif type -P -- "$name" >/dev/null 2>&1; then
    res=command
  fi
  zshhl_type_cache[$name]=$res
  zshhl_cmd_type=$res
  return 0
}

# Is the token a redirection operator?
function zshhl_is_redirection {
  local arg=$1
  local rest=${arg#[0-9]}
  local -a ops=('<' '<>' '>' '>>' '>|' '<<' '<<-' '<<<' '<&' '&<'
    '>&' '>>&' '&>' '&>>' '&>|' '&>!')
  local op
  for op in "${ops[@]}"; do
    [[ $rest == "$op" ]] && return 0
  done
  return 1
}

# Is the token a command separator?
# The list is the one of the plugin: ';;' and friends are not separators.
function zshhl_is_commandseparator {
  case $1 in
    ('|'|'||'|';'|'&'|'&&'|'|&'|'&!'|'&|'|$'\n') return 0 ;;
  esac
  return 1
}

# Is the token an assignment (name=value)?
# When it is, the index of the value (the part after the '=') is stored in
# zshhl_assign_value.
function zshhl_is_assignment {
  local arg=$1
  local -i i=0 len=${#arg}
  local c=${arg:0:1}
  zshhl_assign_value=-1
  if [[ $c == [A-Za-z_] ]]; then
    ((i++))
    while ((i<len)) && [[ ${arg:i:1} == [A-Za-z0-9_] ]]; do ((i++)); done
  elif [[ $c == [0-9] ]]; then
    while ((i<len)) && [[ ${arg:i:1} == [0-9] ]]; do ((i++)); done
  else
    return 1
  fi
  # an array subscript
  if [[ ${arg:i:1} == '[' ]]; then
    local -i j=$((i+1))
    while ((j<len)) && [[ ${arg:j:1} != ']' ]]; do ((j++)); done
    ((j<len)) || return 1
    ((i=j+1))
  fi
  [[ ${arg:i:1} == '+' ]] && ((i++))
  [[ ${arg:i:1} == '=' ]] || return 1
  zshhl_assign_value=$((i+1))
  return 0
}

# Is the token the prefix of an existing path?
function zshhl_is_path_prefix {
  local path=$1
  [[ -n $path ]] || return 1
  local -a files
  local restore_nullglob=
  [[ $- == *f* ]] || { shopt -s nullglob; restore_nullglob=1; }
  files=("$path"*)
  [[ $restore_nullglob ]] && shopt -u nullglob
  ((${#files[@]})) && return 0
  return 1
}

# The body of an alias, or nothing.
zshhl_alias_value=
function zshhl_alias_body {
  local name=$1
  [[ ${BASH_ALIASES[$name]+set} ]] || return 1
  zshhl_alias_value=${BASH_ALIASES[$name]}
  return 0
}

# Is the character $1 in the set of flags $2?
function zshhl_in_flagset {
  local c=$1 set=$2
  local -i i
  for ((i=0;i<${#set};i++)); do
    [[ ${set:i:1} == "$c" ]] && return 0
  done
  return 1
}

# The kind of option of a precommand:
#   1 the option takes an argument
#   2 the argument is in the same word
#   3 the option takes no argument
#   4 the option is a "solo" one
#   0 the word is not an option
#
# The patterns of the plugin are zsh patterns with extendedglob: the flags
# that take no argument may precede the one that takes an argument.
function zshhl_option_kind {
  local arg=$1 with=$2 sans=$3 solo=$4
  [[ ${arg:0:1} == '-' ]] || return 0
  local rest=${arg:1}
  local -i rlen=${#rest}
  # the flags that take no argument may come first
  local -i i=0
  while ((i<rlen)) && zshhl_in_flagset "${rest:i:1}" "$sans"; do ((i++)); done
  # is the next flag one of those that take an argument?
  local -i withpos=-1
  if [[ -n $with ]] && ((i<rlen)) && zshhl_in_flagset "${rest:i:1}" "$with"; then
    withpos=$i
  fi
  if ((withpos>=0)); then
    ((withpos+1==rlen)) && return 1
    return 2
  fi
  # a flag that takes no argument
  if [[ -n $sans ]] && ((i>0)); then
    return 3
  fi
  # a "solo" flag
  if [[ -n $solo ]] && ((rlen>=1)) && zshhl_in_flagset "${rest:0:1}" "$solo"; then
    return 4
  fi
  return 0
}

# The flags of the precommand that is in effect.
zshhl_flags_with_argument=
zshhl_flags_sans_argument=
zshhl_flags_solo=

# Highlight the buffer and fill zhl_reg_*.
function zshhl_highlight {
  local text=$1
  zhl_reg_beg=() zhl_reg_end=() zhl_reg_style=()
  zshhl_suppress=0
  zshhl_highlight_list "$text" 0 '' 1
  return 0
}

# The main loop of the plugin's main highlighter.
#
#   $1  the text to highlight
#   $2  the offset of the text in the buffer
#   $3  the stack of the enclosing constructs (S R Y T Q D : ?)
#   $4  whether the text ends the buffer
function zshhl_highlight_list {
  local text=$1 buf_offset=$2 braces_stack=$3 has_end=$4
  # the tokens are global, so a nested call keeps its own copy of them
  local -a saved_tokens=("${zhl_tok_type[@]}" "${zhl_tok_beg[@]}" "${zhl_tok_end[@]}" "${zhl_tok_text[@]}")
  local -i saved_n=${#zhl_tok_beg[@]}
  local -i i n
  local this_word='' next_word=':start::start_of_pipeline:'
  local -i in_redirection=0
  local style='' arg
  local -i start_pos end_pos
  local -i in_alias=0
  # the type of the last command word; the plugin only expands a parameter
  # when the command before it is not known
  local res=''

  zshhl_tokenize "$text"
  n=${#zhl_tok_beg[@]}

  for ((i=0;i<n;i++)); do
    local type=${zhl_tok_type[i]}
    arg=${zhl_tok_text[i]}
    start_pos=$((buf_offset + zhl_tok_beg[i]))
    end_pos=$((buf_offset + zhl_tok_end[i]))

    # the positions of the words of an alias expansion are those of the alias
    if ((in_alias)); then
      start_pos=$zshhl_alias_beg
      end_pos=$zshhl_alias_end
    fi

    # Initialize this_word and next_word, the way the plugin does.
    if ((in_redirection==0)); then
      this_word=$next_word
      next_word=':regular:'
    else
      ((--in_redirection))
    fi
    [[ ${ZSHHL_DEBUG:-} ]] && printf 'TOKEN=[%s] this=[%s] next=[%s] redir=[%s] res=[%s]\n' \
      "$arg" "$this_word" "$next_word" "$in_redirection" "$res" >&2

    style=unknown-token

    # -- comments -------------------------------------------------------
    # the comment is only a comment when the shell is told to treat it as one
    if [[ ${arg:0:1} == '#' ]] && zshhl_interactive_comments; then
      if [[ $this_word == *':regular:'* || $this_word == *':start:'* ]]; then
        style=comment
      fi
      zshhl_add_region "$start_pos" "$end_pos" "$style"
      in_redirection=1
      continue
    fi

    # -- operators ------------------------------------------------------
    if [[ $type == op ]]; then
      # inside a test, '&&' and '||' are not command separators
      if zshhl_is_commandseparator "$arg" &&
         [[ $braces_stack != *T* || $arg != '&&' && $arg != '||' ]]; then
        if [[ $this_word == *':regular:'* ]]; then
          style=commandseparator
        elif [[ $this_word == *':start:'* ]] && [[ $arg == $'\n' ]]; then
          style=commandseparator
        else
          style=unknown-token
        fi
        zshhl_add_region "$start_pos" "$end_pos" "$style"
        next_word=':start::start_of_pipeline:'
        continue
      fi
      if zshhl_is_redirection "$arg"; then
        zshhl_add_region "$start_pos" "$end_pos" redirection
        in_redirection=2
        continue
      fi
      case $arg in
        ('(')
          zshhl_add_region "$start_pos" "$end_pos" reserved-word
          braces_stack='R'"$braces_stack"
          next_word=':start::start_of_pipeline:'
          continue ;;
        (')')
          if [[ $braces_stack == R* ]]; then
            braces_stack=${braces_stack:1}
            zshhl_add_region "$start_pos" "$end_pos" reserved-word
            next_word=':regular:'
            continue
          fi
          zshhl_add_region "$start_pos" "$end_pos" unknown-token
          continue ;;
        ('{')
          if [[ $this_word == *':start:'* ]]; then
            zshhl_add_region "$start_pos" "$end_pos" reserved-word
            braces_stack='Y'"$braces_stack"
            next_word=':start::start_of_pipeline:'
            continue
          fi
          # not in command position: it is an ordinary word
          zshhl_highlight_argument "$text" "$start_pos" "$end_pos" "$arg" \
            $((in_redirection)) "$this_word" '' $((has_end && end_pos>=${#text}))
          continue ;;
        ('}')
          if [[ $braces_stack == Y* ]]; then
            braces_stack=${braces_stack:1}
            zshhl_add_region "$start_pos" "$end_pos" reserved-word
            next_word=':start::start_of_pipeline:'
            continue
          fi
          zshhl_add_region "$start_pos" "$end_pos" unknown-token
          continue ;;
      esac
      # the other operators are words for the plugin (';;' for instance)
      local last_op_arg=''
      ((i>0)) && last_op_arg=${zhl_tok_text[i-1]}
      zshhl_highlight_argument "$text" "$start_pos" "$end_pos" "$arg" \
        $((in_redirection)) "$this_word" "$last_op_arg" \
        $((has_end && end_pos>=${#text}))
      continue
    fi

    # -- the type of the word, when it is in command position -------------
    if [[ $this_word == *':start:'* ]] && ! ((in_redirection)); then
      zshhl_command_type "$arg"
      res=$zshhl_cmd_type
      if [[ $res == alias ]]; then
        zshhl_highlight_alias "$arg" "$start_pos" "$end_pos" "$braces_stack" \
          "$this_word" "$next_word" "$in_redirection"
        next_word=':regular:'
        continue
      fi
    fi

    # -- a parameter that expands to nothing is a comment ----------------
    if [[ $res == none ]] && zshhl_parameter_of "$arg"; then
      local value
      value=$(zshhl_parameter_value "$zshhl_parameter_name")
      if [[ -z $value ]]; then
        zshhl_add_region "$start_pos" "$end_pos" comment
        in_redirection=1
        continue
      fi
    fi

    # -- the options of the precommand that is in effect ----------------
    if ! ((in_redirection)); then
      if [[ $this_word == *':sudo_opt:'* ]]; then
        local kind
        zshhl_option_kind "$arg" "$zshhl_flags_with_argument" \
          "$zshhl_flags_sans_argument" "$zshhl_flags_solo"
        kind=$?
        case $kind in
          (1) # the option takes an argument
            this_word=${this_word//:start:/}
            next_word=':sudo_arg:' ;;
          (2) # the argument is in the same word
            this_word=${this_word//:start:/}
            next_word+=':start:'
            next_word+=':sudo_opt:' ;;
          (3) # the option takes no argument
            this_word=':sudo_opt:'
            next_word+=':start:'
            next_word+=':sudo_opt:' ;;
          (4) # a solo option
            this_word=':sudo_opt:'
            next_word=':regular:' ;;
          (0)
            if [[ ${arg:0:1} == '-' ]]; then
              # an unknown option: we cannot know whether it takes an argument
              this_word=':sudo_opt:'
              next_word+=':start:'
              next_word+=':sudo_opt:'
            else
              # not an option at all
              this_word=${this_word//:sudo_opt:/}
            fi ;;
        esac
      elif [[ $this_word == *':sudo_arg:'* ]]; then
        next_word+=':sudo_opt:'
        next_word+=':start:'
      fi
    fi

    # -- the classification of the word ----------------------------------
    if [[ $this_word == *':start:'* ]] && ! ((in_redirection)); then
      if [[ ${zshhl_precommand_options[$arg]+set} ]] && [[ $res != none ]]; then
        zshhl_add_region "$start_pos" "$end_pos" precommand
        local opts=${zshhl_precommand_options[$arg]}
        zshhl_flags_with_argument=${opts%%:*}
        local rest=${opts#*:}
        zshhl_flags_sans_argument=${rest%%:*}
        zshhl_flags_solo=${rest#*:}
        next_word=${next_word//:regular:/}
        next_word+=':sudo_opt:'
        next_word+=':start:'
        continue
      fi

      case $res in
        (reserved)
          style=reserved-word
          case $arg in
            ('time')
              next_word=${next_word//:regular:/}
              next_word+=':start:'
              ;;
            ('{')
              braces_stack='Y'"$braces_stack"
              ;;
            ('}')
              if [[ $braces_stack == Y* ]]; then
                braces_stack=${braces_stack:1}
              else
                style=unknown-token
              fi
              ;;
            ('[[')
              braces_stack='T'"$braces_stack"
              ;;
            (']')
              if [[ $braces_stack == Q* ]]; then
                braces_stack=${braces_stack:1}
              else
                style=unknown-token
              fi
              ;;
            ('do')
              braces_stack='D'"$braces_stack"
              ;;
            ('done')
              if [[ $braces_stack == D* ]]; then
                braces_stack=${braces_stack:1}
              else
                style=unknown-token
              fi
              ;;
            ('if')
              braces_stack=':?'"$braces_stack"
              ;;
            ('then')
              if [[ $braces_stack == ':'* ]]; then
                braces_stack=${braces_stack:1}
              else
                style=unknown-token
              fi
              ;;
            ('elif')
              if [[ $braces_stack == '?'* ]]; then
                braces_stack=':'"$braces_stack"
              else
                style=unknown-token
              fi
              ;;
            ('else')
              if [[ $braces_stack != '?'* ]]; then
                style=unknown-token
              fi
              ;;
            ('fi')
              if [[ $braces_stack == '?'* ]]; then
                braces_stack=${braces_stack:1}
              else
                style=unknown-token
              fi
              ;;
            ('!')
              if [[ $this_word != *':start_of_pipeline:'* ]]; then
                style=unknown-token
              fi
              ;;
          esac
          zshhl_add_region "$start_pos" "$end_pos" "$style"
          # the words that control the flow are followed by a command
          case $arg in
            ('{'|'('|'while'|'until'|'if'|'then'|'elif'|'else'|'do'|'time'|'coproc'|'!')
              next_word=':start::start_of_pipeline:' ;;
          esac
          continue ;;
        (function)
          zshhl_add_region "$start_pos" "$end_pos" function
          continue ;;
        (builtin)
          zshhl_add_region "$start_pos" "$end_pos" builtin
          # the '[' of the test builtin is closed by a ']'
          [[ $arg == '[' ]] && braces_stack='Q'"$braces_stack"
          continue ;;
        (command)
          zshhl_add_region "$start_pos" "$end_pos" command
          continue ;;
        (none)
          # it may be an assignment
          if zshhl_is_assignment "$arg"; then
            zshhl_add_region "$start_pos" "$end_pos" assign
            # the value of the assignment is highlighted as an argument
            if ((zshhl_assign_value < ${#arg})); then
              zshhl_highlight_argument "$text" \
                "$((start_pos + zshhl_assign_value))" "$end_pos" \
                "${arg:zshhl_assign_value}" 0 "$this_word" '' \
                $((has_end && end_pos>=${#text}))
            fi
            next_word+=':start:'
            continue
          fi
          # or a path
          local style_path
          if zshhl_check_path "$arg" 1 $((has_end && end_pos>=${#text})); then
            style_path=$REPLY
            zshhl_add_region "$start_pos" "$end_pos" "$style_path"
          else
            zshhl_add_region "$start_pos" "$end_pos" unknown-token
          fi
          continue ;;
      esac
    fi

    # -- an argument ----------------------------------------------------
    if [[ $arg == ']]' ]] && [[ $braces_stack == T* ]]; then
      # the ']]' that closes the '[[' of the test
      braces_stack=${braces_stack:1}
      zshhl_add_region "$start_pos" "$end_pos" reserved-word
      continue
    fi
    if [[ $arg == ']' ]] && [[ $braces_stack == Q* ]]; then
      # the ']' that closes the test builtin
      braces_stack=${braces_stack:1}
      zshhl_add_region "$start_pos" "$end_pos" builtin
      continue
    fi
    local last_arg=''
    ((i>0)) && last_arg=${zhl_tok_text[i-1]}
    zshhl_highlight_argument "$text" "$start_pos" "$end_pos" "$arg" \
      $((in_redirection)) "$this_word" "$last_arg" \
      $((has_end && end_pos>=${#text}))
  done
  zhl_tok_type=("${saved_tokens[@]:0:saved_n}")
  zhl_tok_beg=("${saved_tokens[@]:saved_n:saved_n}")
  zhl_tok_end=("${saved_tokens[@]:saved_n*2:saved_n}")
  zhl_tok_text=("${saved_tokens[@]:saved_n*3:saved_n}")
  return 0
}

# Highlight an alias: the alias itself is highlighted, and its expansion is
# processed with the regions suppressed, the way the plugin does.
function zshhl_highlight_alias {
  local name=$1 start_pos=$2 end_pos=$3 braces_stack=$4
  local saved_this=$5 saved_next=$6 saved_redir=$7
  if ! zshhl_alias_body "$name"; then
    zshhl_add_region "$start_pos" "$end_pos" alias
    return 0
  fi
  local body=$zshhl_alias_value
  # the expansion is processed, but its regions are not kept
  local -a saved_reg=("${zhl_reg_beg[@]}" "${zhl_reg_end[@]}" "${zhl_reg_style[@]}")
  local -i saved_count=${#zhl_reg_beg[@]}
  local -i saved_suppress=$zshhl_suppress
  zshhl_suppress=$((saved_suppress + 1))
  zshhl_alias_beg=$start_pos zshhl_alias_end=$end_pos
  zshhl_highlight_list "$body" 0 "$braces_stack" 0
  zshhl_suppress=$saved_suppress
  # the alias is unknown when the expansion contains an unknown token
  local alias_style=alias
  local -i j
  for ((j=saved_count;j<${#zhl_reg_beg[@]};j++)); do
    [[ ${zhl_reg_style[j]} == unknown-token ]] && alias_style=unknown-token
  done
  # the regions of the expansion are dropped
  zhl_reg_beg=("${saved_reg[@]:0:saved_count}")
  zhl_reg_end=("${saved_reg[@]:saved_count:saved_count}")
  zhl_reg_style=("${saved_reg[@]:saved_count*2:saved_count}")
  zshhl_add_region "$start_pos" "$end_pos" "$alias_style"
  return 0
}

# The name of the parameter of a word that is only a parameter expansion; the
# name is stored in zshhl_parameter_name.
zshhl_parameter_name=
function zshhl_is_name {
  local name=$1
  [[ -n $name ]] || return 1
  local -i i
  for ((i=0;i<${#name};i++)); do
    case ${name:i:1} in
      ([A-Za-z0-9_]) ;;
      (*) return 1 ;;
    esac
  done
  return 0
}
function zshhl_parameter_of {
  local arg=$1
  local -i len=${#arg}
  zshhl_parameter_name=
  ((len>=2)) || return 1
  [[ ${arg:0:1} == '$' ]] || return 1
  if [[ ${arg:1:1} == '{' ]]; then
    ((len>=4)) || return 1
    [[ ${arg:len-1:1} == '}' ]] || return 1
    local name=${arg:2:len-3}
    zshhl_is_name "$name" || return 1
    zshhl_parameter_name=$name
    return 0
  fi
  local name=${arg:1}
  zshhl_is_name "$name" || return 1
  zshhl_parameter_name=$name
  return 0
}

# The value of a parameter, without evaluating the value itself.
function zshhl_parameter_value {
  local name=$1
  local value=${!name}
  printf '%s' "$value"
}

# Is the shell told to treat an interactive comment as a comment?
function zshhl_interactive_comments {
  shopt -q interactive_comments
}

# Is the shell told to change the directory when a directory is the command?
function zshhl_autocd {
  shopt -q autocd
}

# Check if $1 is a path; when it is, the style is stored in $REPLY.
# $2 is non-zero when the word is in command position, $3 when the word ends
# the buffer (only then can it be the prefix of a path).
function zshhl_check_path {
  local path=$1
  local -i in_command_position=$2 is_last=$3
  REPLY=path
  [[ -n $path ]] || return 1
  # the tilde is expanded, like the plugin does
  local expanded=$path
  if [[ $expanded == '~' ]]; then
    expanded=$HOME
  elif [[ $expanded == '~/'* ]]; then
    expanded=$HOME/${expanded#\~/}
  fi
  if ((in_command_position)); then
    REPLY=arg0
    if [[ -x $expanded ]]; then
      if zshhl_autocd; then
        if [[ -d $expanded ]]; then
          REPLY=autodirectory
        fi
        return 0
      elif [[ ! -d $expanded ]]; then
        return 0
      fi
    fi
  else
    if [[ -e $expanded || -L $expanded ]]; then
      return 0
    fi
  fi
  # the parent directory has to exist for the path to exist
  local parent=${expanded%/*}
  [[ -z $parent ]] && parent=/
  [[ $parent == "$expanded" ]] && parent=.
  [[ -d $parent ]] || return 1
  # the word may be the prefix of an existing path, but only when it is the
  # last word of the buffer
  if ((is_last)); then
    if zshhl_is_path_prefix "$expanded"; then
      REPLY=path_prefix
      return 0
    fi
  fi
  return 1
}

# Highlight one argument: the word itself, and the quotes, expansions and
# globs inside it.
function zshhl_highlight_argument {
  local text=$1 start_pos=$2 end_pos=$3 arg=$4 in_redir=$5 this_word=$6 last_arg=$7 is_last=$8
  local base_style=default
  local -i path_eligible=1
  local -i len=${#arg}

  # the regions of the inner constructs are collected first
  local -a saved_pend=("${zhl_pend_beg[@]}" "${zhl_pend_end[@]}" "${zhl_pend_style[@]}")
  zhl_pend_beg=() zhl_pend_end=() zhl_pend_style=()

  # the target of a redirection that duplicates a file descriptor
  if ((in_redir)) && [[ $last_arg == *['<>']['&'] ]]; then
    case $arg in
      ([0-9]*) base_style=numeric-fd; path_eligible=0 ;;
      ('p'|'-') base_style=redirection; path_eligible=0 ;;
    esac
  fi

  local -i i=0
  if [[ $base_style == default ]]; then
    case ${arg:0:1} in
      ('%')
        [[ ${arg:1:1} == '?' ]] && ((i=2)) ;;
      ('-')
        if [[ ${arg:1:1} == '-' ]]; then
          base_style=double-hyphen-option
        else
          base_style=single-hyphen-option
        fi
        path_eligible=0 ;;
    esac
  fi

  # the scan of the special characters of the word
  while ((i<len)); do
    local c=${arg:i:1}
    case $c in
      ('\')
        ((i+=2)); continue ;;
      ("'")
        zshhl_hl_single_quote "$arg" $i "$start_pos"; i=$zshhl_next_i ;;
      ('"')
        zshhl_hl_double_quote "$arg" $i "$start_pos"; i=$zshhl_next_i ;;
      ('`')
        zshhl_hl_backtick "$arg" $i "$start_pos"; i=$zshhl_next_i ;;
      ('$')
        if [[ ${arg:i+1:1} != "'" ]]; then
          path_eligible=0
        fi
        if [[ ${arg:i+1:1} == "'" ]]; then
          zshhl_hl_dollar_quote "$arg" $i "$start_pos"; i=$zshhl_next_i
        elif [[ ${arg:i+1:1} == '(' ]]; then
          if [[ ${arg:i+2:1} == '(' ]]; then
            zshhl_hl_arithmetic "$arg" $i "$start_pos"; i=$zshhl_next_i
          else
            zshhl_hl_command_substitution "$arg" $i "$start_pos"; i=$zshhl_next_i
          fi
        else
          # the name of the parameter; the plugin only skips over the flags
          local -i j=$((i+1))
          while :; do
            case ${arg:j:1} in
              ('='|'~'|'#'|'+'|'^') ((j++)) ;;
              (*) break ;;
            esac
          done
          case ${arg:j:1} in
            ('*'|'@'|'#'|'?'|'$'|'!'|'-') i=$((j+1)) ;;
            (*) i=$((i+1)) ;;
          esac
        fi ;;
      ('<'|'>')
        if [[ ${arg:i+1:1} == '(' ]]; then
          zshhl_hl_process_substitution "$arg" $i "$start_pos"; i=$zshhl_next_i
        else
          ((i++))
        fi ;;
      ('*'|'?')
        zshhl_add_pending "$((start_pos + i))" "$((start_pos + i + 1))" globbing
        path_eligible=0
        ((i++)) ;;
      (*)
        ((i++)) ;;
    esac
  done

  # a path is underlined
  if ((path_eligible)); then
    local style_path
    if zshhl_check_path "$arg" 0 "$is_last"; then
      style_path=$REPLY
      base_style=$style_path
    fi
  fi

  # the region of the word itself, then the regions of its contents
  zshhl_add_region "$start_pos" "$end_pos" "$base_style"
  local -i j
  for ((j=0;j<${#zhl_pend_beg[@]};j++)); do
    zshhl_add_region "${zhl_pend_beg[j]}" "${zhl_pend_end[j]}" "${zhl_pend_style[j]}"
  done
  zhl_pend_beg=("${saved_pend[@]:0:${#saved_pend[@]}/3}")
  zhl_pend_end=("${saved_pend[@]:${#saved_pend[@]}/3:${#saved_pend[@]}/3}")
  zhl_pend_style=("${saved_pend[@]:${#saved_pend[@]}/3*2:${#saved_pend[@]}/3}")
  return 0
}

# Highlight a single-quoted string that starts at $2; the new index is printed.
function zshhl_hl_single_quote {
  local arg=$1 i=$2 start_pos=$3
  local -i len=${#arg}
  local -i j=$((i+1))
  while ((j<len)) && [[ ${arg:j:1} != "'" ]]; do ((j++)); done
  local style=single-quoted-argument
  if ((j>=len)); then
    style=single-quoted-argument-unclosed
    j=$((len-1))
  fi
  zshhl_add_pending "$((start_pos + i))" "$((start_pos + j + 1))" "$style"
  zshhl_next_i=$((j+1))
  return 0
}

# Highlight a double-quoted string that starts at $2; the new index is stored
# in zshhl_next_i.
function zshhl_hl_double_quote {
  local arg=$1 i=$2 start_pos=$3
  local -i len=${#arg}
  # the regions of the contents are collected apart: the region of the quoted
  # string comes first, and the regions of its contents after it
  local -a outer_pend=("${zhl_pend_beg[@]}" "${zhl_pend_end[@]}" "${zhl_pend_style[@]}")
  local -i outer_n=${#outer_pend[@]}/3
  zhl_pend_beg=() zhl_pend_end=() zhl_pend_style=()
  # the command substitutions break the quoted string into pieces
  local -a breaks=()
  local -i last_break=$((start_pos + i))
  local -i j=$((i+1))
  while ((j<len)); do
    local c=${arg:j:1}
    case $c in
      ('"') break ;;
      ('`')
        zshhl_hl_backtick "$arg" $j "$start_pos"
        ((j=zshhl_next_i)); continue ;;
      ('$')
        local -i k=$((j+1))
        if [[ ${arg:k:1} == '{' ]]; then
          local -i m=$((k+1))
          while [[ ${arg:m:1} == [A-Za-z0-9_] ]]; do ((m++)); done
          if [[ ${arg:m:1} == '}' ]]; then
            zshhl_add_pending "$((start_pos + j))" "$((start_pos + m + 1))" dollar-double-quoted-argument
            ((j=m+1)); continue
          fi
        elif [[ ${arg:k:1} == '$' || ${arg:k:1} == '#' || ${arg:k:1} == '*' || ${arg:k:1} == '@' || ${arg:k:1} == '?' || ${arg:k:1} == '-' ]]; then
          zshhl_add_pending "$((start_pos + j))" "$((start_pos + k + 1))" dollar-double-quoted-argument
          ((j=k+1)); continue
        elif [[ ${arg:k:1} == '(' ]]; then
          if [[ ${arg:k+1:1} == '(' ]]; then
            zshhl_hl_arithmetic "$arg" $j "$start_pos"
            ((j=zshhl_next_i)); continue
          fi
          # a command substitution splits the quoted string
          local -i sub_beg=$((start_pos + j))
          zshhl_hl_command_substitution_quoted "$arg" $j "$start_pos"
          local -i sub_end=$((start_pos + zshhl_next_i))
          breaks+=("$last_break" "$sub_beg")
          last_break=$sub_end
          ((j=zshhl_next_i)); continue
        else
          local -i m=$k
          while [[ ${arg:m:1} == [A-Za-z0-9_] ]]; do ((m++)); done
          if ((m>k)); then
            zshhl_add_pending "$((start_pos + j))" "$((start_pos + m))" dollar-double-quoted-argument
            ((j=m)); continue
          fi
          # it is not a parameter: the plugin just moves on
          ((j++)); continue
        fi ;;
      ('\')
        # the escaped character is coloured when it is special
        local e=${arg:j+1:1}
        case $e in
          ('`'|'"'|'$'|'\\')
            zshhl_add_pending "$((start_pos + j))" "$((start_pos + j + 2))" back-double-quoted-argument
            ((j+=2)); continue ;;
        esac
        ((j++)); continue ;;
      ('!')
        if [[ ${arg:j+1:1} != '=' && ${arg:j+1:1} != '(' && ${arg:j+1:1} != '{' && ${arg:j+1:1} != ' ' && ${arg:j+1:1} != $'\t' ]]; then
          zshhl_add_pending "$((start_pos + j))" "$((start_pos + j + 1))" history-expansion
        fi
        ((j++)); continue ;;
      (*) ((j++)); continue ;;
    esac
  done
  local style=double-quoted-argument
  if ((j>=len)); then
    style=double-quoted-argument-unclosed
    j=$((len-1))
  fi
  # the regions of the contents
  local -a inner_pend=("${zhl_pend_beg[@]}" "${zhl_pend_end[@]}" "${zhl_pend_style[@]}")
  local -i inner_n=${#inner_pend[@]}/3
  # the pending list of the caller is restored
  zhl_pend_beg=("${outer_pend[@]:0:outer_n}")
  zhl_pend_end=("${outer_pend[@]:outer_n:outer_n}")
  zhl_pend_style=("${outer_pend[@]:outer_n*2:outer_n}")
  # the quoted string is coloured where the command substitutions are not
  breaks+=("$last_break" "$((start_pos + j + 1))")
  local -i a
  for ((a=0;a<${#breaks[@]};a+=2)); do
    ((breaks[a] < breaks[a+1])) && zshhl_add_pending "${breaks[a]}" "${breaks[a+1]}" "$style"
  done
  # then the regions of the contents
  local -i k
  for ((k=0;k<inner_n;k++)); do
    zshhl_add_pending "${inner_pend[k]}" "${inner_pend[k+inner_n]}" "${inner_pend[k+inner_n*2]}"
  done
  zshhl_next_i=$((j+1))
  return 0
}

# Highlight a dollar-quoted string that starts at $2.
function zshhl_hl_dollar_quote {
  local arg=$1 i=$2 start_pos=$3
  local -i len=${#arg}
  local -i j=$((i+2))
  while ((j<len)) && [[ ${arg:j:1} != "'" ]]; do ((j++)); done
  local style=dollar-quoted-argument
  if ((j>=len)); then
    style=dollar-quoted-argument-unclosed
    j=$((len-1))
  fi
  zshhl_add_pending "$((start_pos + i))" "$((start_pos + j + 1))" "$style"
  zshhl_next_i=$((j+1))
  return 0
}

# Highlight an arithmetic expansion that starts at $2.
function zshhl_hl_arithmetic {
  local arg=$1 i=$2 start_pos=$3
  local -i len=${#arg}
  local -i j=$((i+3))
  while ((j<len)); do
    if [[ ${arg:j:2} == '))' ]]; then
      break
    fi
    ((j++))
  done
  zshhl_add_pending "$((start_pos + i))" "$((start_pos + j + 2))" arithmetic-expansion
  zshhl_next_i=$((j+2))
  return 0
}

# Highlight a command substitution that starts at $2.
function zshhl_hl_command_substitution {
  local arg=$1 i=$2 start_pos=$3
  zshhl_hl_command_substitution_impl "$arg" $i "$start_pos" unquoted
  return 0
}

function zshhl_hl_command_substitution_quoted {
  local arg=$1 i=$2 start_pos=$3
  zshhl_hl_command_substitution_impl "$arg" $i "$start_pos" quoted
  return 0
}

function zshhl_hl_command_substitution_impl {
  local arg=$1 i=$2 start_pos=$3 kind=$4
  local -i len=${#arg}
  # find the closing parenthesis
  local -i j=$((i+2))
  local -i depth=1
  while ((j<len)); do
    local c=${arg:j:1}
    case $c in
      ('\') ((j+=2)); continue ;;
      ("'")
        ((j++))
        while ((j<len)) && [[ ${arg:j:1} != "'" ]]; do ((j++)); done
        ((j++)); continue ;;
      ('"')
        ((j++))
        while ((j<len)); do
          case ${arg:j:1} in
            ('\') ((j+=2)); continue ;;
            ('"') break ;;
          esac
          ((j++))
        done
        ((j++)); continue ;;
      ('(') ((depth++)); ((j++)); continue ;;
      (')')
        ((depth--))
        if ((depth==0)); then break; fi
        ((j++)); continue ;;
    esac
    ((j++))
  done
  local -i inner_end=$j
  local closed=1
  if ((j>=len)); then
    closed=0
    inner_end=$len
  fi
  local inner=${arg:i+2:inner_end-i-2}
  zshhl_add_pending "$((start_pos + i))" "$((start_pos + inner_end + 1))" "command-substitution-$kind"
  zshhl_add_pending "$((start_pos + i))" "$((start_pos + i + 2))" "command-substitution-delimiter-$kind"
  # the contents of the substitution are highlighted on their own
  local -a saved_reg=("${zhl_reg_beg[@]}" "${zhl_reg_end[@]}" "${zhl_reg_style[@]}")
  local -i saved_count=${#zhl_reg_beg[@]}
  local -a saved_pend=("${zhl_pend_beg[@]}" "${zhl_pend_end[@]}" "${zhl_pend_style[@]}")
  zhl_pend_beg=() zhl_pend_end=() zhl_pend_style=()
  zshhl_highlight_list "$inner" "$((start_pos + i + 2))" 'S' 0
  local -i j2
  local -a inner_beg=() inner_last=() inner_style=()
  for ((j2=saved_count;j2<${#zhl_reg_beg[@]};j2++)); do
    inner_beg+=("${zhl_reg_beg[j2]}") inner_last+=("${zhl_reg_end[j2]}") inner_style+=("${zhl_reg_style[j2]}")
  done
  zhl_reg_beg=("${saved_reg[@]:0:saved_count}")
  zhl_reg_end=("${saved_reg[@]:saved_count:saved_count}")
  zhl_reg_style=("${saved_reg[@]:saved_count*2:saved_count}")
  zhl_pend_beg=("${saved_pend[@]:0:${#saved_pend[@]}/3}")
  zhl_pend_end=("${saved_pend[@]:${#saved_pend[@]}/3:${#saved_pend[@]}/3}")
  zhl_pend_style=("${saved_pend[@]:${#saved_pend[@]}/3*2:${#saved_pend[@]}/3}")
  for ((j2=0;j2<${#inner_beg[@]};j2++)); do
    zshhl_add_pending "${inner_beg[j2]}" "${inner_last[j2]}" "${inner_style[j2]}"
  done
  if ((closed)); then
    zshhl_add_pending "$((start_pos + inner_end))" "$((start_pos + inner_end + 1))" "command-substitution-delimiter-$kind"
    zshhl_next_i=$((inner_end+1))
  else
    zshhl_next_i=$((inner_end))
  fi
  return 0
}

# Highlight a process substitution that starts at $2.
function zshhl_hl_process_substitution {
  local arg=$1 i=$2 start_pos=$3
  local -i len=${#arg}
  local -i j=$((i+2))
  local -i depth=1
  while ((j<len)); do
    local c=${arg:j:1}
    case $c in
      ('\') ((j+=2)); continue ;;
      ("'")
        ((j++))
        while ((j<len)) && [[ ${arg:j:1} != "'" ]]; do ((j++)); done
        ((j++)); continue ;;
      ('"')
        ((j++))
        while ((j<len)); do
          case ${arg:j:1} in
            ('\') ((j+=2)); continue ;;
            ('"') break ;;
          esac
          ((j++))
        done
        ((j++)); continue ;;
      ('(') ((depth++)); ((j++)); continue ;;
      (')')
        ((depth--))
        if ((depth==0)); then break; fi
        ((j++)); continue ;;
    esac
    ((j++))
  done
  local -i inner_end=$j
  local closed=1
  if ((j>=len)); then
    closed=0
    inner_end=$len
  fi
  local inner=${arg:i+2:inner_end-i-2}
  zshhl_add_pending "$((start_pos + i))" "$((start_pos + inner_end + 1))" process-substitution
  zshhl_add_pending "$((start_pos + i))" "$((start_pos + i + 2))" process-substitution-delimiter
  local -a saved_reg=("${zhl_reg_beg[@]}" "${zhl_reg_end[@]}" "${zhl_reg_style[@]}")
  local -i saved_count=${#zhl_reg_beg[@]}
  local -a saved_pend=("${zhl_pend_beg[@]}" "${zhl_pend_end[@]}" "${zhl_pend_style[@]}")
  zhl_pend_beg=() zhl_pend_end=() zhl_pend_style=()
  zshhl_highlight_list "$inner" "$((start_pos + i + 2))" 'S' 0
  local -i j2
  local -a inner_beg=() inner_last=() inner_style=()
  for ((j2=saved_count;j2<${#zhl_reg_beg[@]};j2++)); do
    inner_beg+=("${zhl_reg_beg[j2]}") inner_last+=("${zhl_reg_end[j2]}") inner_style+=("${zhl_reg_style[j2]}")
  done
  zhl_reg_beg=("${saved_reg[@]:0:saved_count}")
  zhl_reg_end=("${saved_reg[@]:saved_count:saved_count}")
  zhl_reg_style=("${saved_reg[@]:saved_count*2:saved_count}")
  zhl_pend_beg=("${saved_pend[@]:0:${#saved_pend[@]}/3}")
  zhl_pend_end=("${saved_pend[@]:${#saved_pend[@]}/3:${#saved_pend[@]}/3}")
  zhl_pend_style=("${saved_pend[@]:${#saved_pend[@]}/3*2:${#saved_pend[@]}/3}")
  for ((j2=0;j2<${#inner_beg[@]};j2++)); do
    zshhl_add_pending "${inner_beg[j2]}" "${inner_last[j2]}" "${inner_style[j2]}"
  done
  if ((closed)); then
    zshhl_add_pending "$((start_pos + inner_end))" "$((start_pos + inner_end + 1))" process-substitution-delimiter
    zshhl_next_i=$((inner_end+1))
  else
    zshhl_next_i=$((inner_end))
  fi
  return 0
}

# Highlight a backquote substitution that starts at $2.
function zshhl_hl_backtick {
  local arg=$1 i=$2 start_pos=$3
  local -i len=${#arg}
  local -i j=$((i+1))
  while ((j<len)) && [[ ${arg:j:1} != '`' ]]; do
    [[ ${arg:j:1} == '\' ]] && ((j++))
    ((j++))
  done
  local style=back-quoted-argument
  local -i inner_end=$j
  local closed=1
  if ((j>=len)); then
    style=back-quoted-argument-unclosed
    inner_end=$len
    closed=0
  fi
  local inner=${arg:i+1:inner_end-i-1}
  zshhl_add_pending "$((start_pos + i))" "$((start_pos + inner_end + 1))" "$style"
  zshhl_add_pending "$((start_pos + i))" "$((start_pos + i + 1))" back-quoted-argument-delimiter
  local -a saved_reg=("${zhl_reg_beg[@]}" "${zhl_reg_end[@]}" "${zhl_reg_style[@]}")
  local -i saved_count=${#zhl_reg_beg[@]}
  local -a saved_pend=("${zhl_pend_beg[@]}" "${zhl_pend_end[@]}" "${zhl_pend_style[@]}")
  zhl_pend_beg=() zhl_pend_end=() zhl_pend_style=()
  zshhl_highlight_list "$inner" "$((start_pos + i + 1))" 'S' 0
  local -i j2
  local -a inner_beg=() inner_last=() inner_style=()
  for ((j2=saved_count;j2<${#zhl_reg_beg[@]};j2++)); do
    inner_beg+=("${zhl_reg_beg[j2]}") inner_last+=("${zhl_reg_end[j2]}") inner_style+=("${zhl_reg_style[j2]}")
  done
  zhl_reg_beg=("${saved_reg[@]:0:saved_count}")
  zhl_reg_end=("${saved_reg[@]:saved_count:saved_count}")
  zhl_reg_style=("${saved_reg[@]:saved_count*2:saved_count}")
  zhl_pend_beg=("${saved_pend[@]:0:${#saved_pend[@]}/3}")
  zhl_pend_end=("${saved_pend[@]:${#saved_pend[@]}/3:${#saved_pend[@]}/3}")
  zhl_pend_style=("${saved_pend[@]:${#saved_pend[@]}/3*2:${#saved_pend[@]}/3}")
  for ((j2=0;j2<${#inner_beg[@]};j2++)); do
    zshhl_add_pending "${inner_beg[j2]}" "${inner_last[j2]}" "${inner_style[j2]}"
  done
  if ((closed)); then
    zshhl_add_pending "$((start_pos + inner_end))" "$((start_pos + inner_end + 1))" back-quoted-argument-delimiter
    zshhl_next_i=$((inner_end+1))
  else
    zshhl_next_i=$((inner_end))
  fi
  return 0
}

# --------------------------------------------------------------- ble.sh ---

# The colour of every character of the buffer.
declare -ga _zshhl_table=()

function zshhl_update_table {
  local text=$1
  local -i len=${#text}
  local -i i

  # the colour of every style
  local -A style_g=()
  local style
  for style in "${!zshhl_face[@]}"; do
    # the colour functions of ble.sh return the value in the global ret
    ble/color/face2g "${zshhl_face[$style]}" && style_g[$style]=$ret
  done

  # the table keeps the position of every character of the buffer; it is
  # filled in place, because copying an array with holes would move the
  # colours to the wrong characters
  _zshhl_table=()
  local -i r
  for ((r=0;r<${#zhl_reg_beg[@]};r++)); do
    local style=${zhl_reg_style[r]}
    local value=${style_g[$style]}
    [[ $value ]] || continue
    local -i b=${zhl_reg_beg[r]} e=${zhl_reg_end[r]}
    ((b<0)) && b=0
    ((e>len)) && e=$len
    for ((i=b;i<e;i++)); do
      _zshhl_table[i]=$value
    done
  done
  return 0
}

function ble/highlight/layer:zshhl/update {
  local text=$1

  # The suggestion of the history is the part of the line that ble.sh marks:
  # it is not text that was typed.  In zsh it is not even part of the line,
  # and the plugin only paints the text that was typed; here the line holds
  # it, but it is painted with the face of the suggestion, so it must not
  # change how the text that was typed is classified.
  local typed=$text
  if [[ $_ble_edit_mark_active == auto_complete ]] &&
    ((_ble_edit_ind < ${#text})); then
    typed=${text:0:_ble_edit_ind}
  fi

  if [[ $typed != "$_zshhl_text" ]]; then
    _zshhl_text=$typed
    zshhl_highlight "$typed"
    zshhl_update_table "$typed"
    # The classification of a word can change while it is being typed: a
    # command that does not exist yet becomes one that exists, and the
    # suggestion of the history completes it.  So the colours of every
    # character are computed again, and not only those of the part that
    # changed.
    _zshhl_recolor=1
  fi

  local i iN=${#text}
  local umin=-1 umax=-1
  ((DMIN>=0)) && umin=DMIN umax=$DMAX
  if [[ ! $_zshhl_active ]]; then
    _zshhl_active=1
    umin=0 umax=$iN
  fi
  if ((_zshhl_recolor)); then
    _zshhl_recolor=
    umin=0 umax=$iN
  fi

  if ((DMIN>=0)); then
    ble/highlight/layer/update/shift _ble_highlight_layer_zshhl_buff
    if ((DMAX>0)); then
      local g sgr ch ret
      ble/highlight/layer:zshhl/getg "$DMAX"
      ble/color/g2sgr "$g"; sgr=$ret
      ch=${_ble_highlight_layer_plain_buff[DMAX]}
      _ble_highlight_layer_zshhl_buff[DMAX]=$sgr$ch
    fi
  fi

  local g gprev=0
  if ((umin>0)); then
    ble/highlight/layer:zshhl/getg "$((umin-1))"
    gprev=$g
  fi
  if ((umin>=0)); then
    for ((i=umin;i<=umax;i++)); do
      local ch=${_ble_highlight_layer_plain_buff[i]}
      ble/highlight/layer:zshhl/getg "$i"
      [[ $g ]] || g=0
      if ((gprev!=g)); then
        ble/color/g2sgr "$g"
        ch=$ret$ch
        ((gprev=g))
      fi
      _ble_highlight_layer_zshhl_buff[i]=$ch
    done
  fi
  PREV_UMIN=$umin PREV_UMAX=$umax
  PREV_BUFF=_ble_highlight_layer_zshhl_buff
  return 0
}

function ble/highlight/layer:zshhl/getg {
  local i=$1
  g=${_zshhl_table[i]}
  [[ $g ]] || g=0
  return 0
}

# ------------------------------------------------------------------ setup --

function zshhl_init {
  zshhl_init_faces
  _ble_highlight_layer_zshhl_VARNAMES=(_ble_highlight_layer_zshhl_buff)
  _ble_highlight_layer_zshhl_buff=()
  _zshhl_active=
  _zshhl_text=
  _zshhl_recolor=
  # insert the layer right after the syntax one
  local -a layers=()
  local layer
  for layer in "${_ble_highlight_layer__list[@]}"; do
    [[ $layer == zshhl ]] && continue
    layers+=("$layer")
    [[ $layer == syntax ]] && layers+=(zshhl)
  done
  [[ ${layers[*]} == *zshhl* ]] || layers+=(zshhl)
  _ble_highlight_layer__list=("${layers[@]}")
  return 0
}

# ------------------------------------------------------------ test mode ----

if [[ ${1-} == --regions ]]; then
  # bash turns the interactive comments on in the scripts; zsh does not
  shopt -u interactive_comments 2>/dev/null
  declare -A zshhl_face=()
  style=
  for style in "${!zshhl_palette[@]}"; do
    zshhl_face[$style]=$style
  done
  zshhl_highlight "${2-}"
  i=0
  for ((i=0;i<${#zhl_reg_beg[@]};i++)); do
    printf '%s %s %s\n' "${zhl_reg_beg[i]}" "${zhl_reg_end[i]}" "${zhl_reg_style[i]}"
  done
  exit 0
fi
