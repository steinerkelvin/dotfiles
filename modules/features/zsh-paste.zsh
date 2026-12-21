# Helpers for commands pasted from somewhere that hard-wrapped them (a chat
# rendered in a terminal, an email, a PDF).

# 1. Mark real newlines. zsh draws a line that soft-wrapped at the terminal
#    width and a line after a real newline the same way; this paints the last
#    character before each real newline so the two can be told apart. Needs
#    zsh 5.9 (`memo=` tags its own region_highlight entries) and zsh/pcre (\X
#    matches a whole displayed character, including combining marks). Load it
#    after any syntax-highlighting plugin, or that plugin's colors win.
autoload -Uz is-at-least add-zle-hook-widget
if is-at-least 5.9 && zmodload zsh/pcre 2>/dev/null; then
  _nl_mark() {
    emulate -L zsh
    setopt rematchpcre

    local line MATCH MBEGIN MEND
    local -a marks match mbegin mend
    integer i=0

    # Drop the marks from the previous redraw; skip the copy when there are none.
    (( ${region_highlight[(I)* memo=nlmark]} )) &&
      region_highlight=("${(@)region_highlight:#* memo=nlmark}")
    [[ $BUFFER == *$'\n'* ]] || return 0
    # This runs on every redraw; a huge paste is not worth the latency.
    (( ${#BUFFER} > 20000 )) && return 0

    for line in "${(@f)${BUFFER%$'\n'*}}"; do
      # 2>/dev/null: on invalid UTF-8 the pcre module prints an error.
      if { [[ $line =~ '\X$' ]] } 2>/dev/null; then
        marks+=("$((i+${#line}-${#MATCH})) $((i+${#line})) fg=black,bg=yellow memo=nlmark")
      elif [[ -n $line ]]; then
        # \X fails on a line with invalid UTF-8; mark its last character.
        marks+=("$((i+${#line}-1)) $((i+${#line})) fg=black,bg=yellow memo=nlmark")
      fi
      (( i += ${#line} + 1 ))
    done

    region_highlight+=("${marks[@]}")
  }
  add-zle-hook-widget line-pre-redraw _nl_mark
  # Pasted text is shown in reverse video until the next key, which would
  # hide the marks right when they matter.
  zle_highlight+=(paste:none)
fi

# 2. Undo word-wrap: Ctrl-X j in insert mode, gJ in vi normal mode. A wrapper
#    only breaks a line when the next word does not fit, so a break is taken
#    as a wrap when the next line's first word would not have fit (width = the
#    longest line), and joined with one space; other breaks are real and stay.
#    Guesses wrong when nothing was wrapped and the longest line is not the
#    last one, and it cannot tell a wrap from a newline inside a quoted
#    string: read the result, and undo with `u` / Ctrl-_ if it is wrong.
#    Buffers with a heredoc are left alone, since joining would eat its body
#    and terminator.
: ${NLJOIN_MIN_WIDTH:=40}   # below this width, nothing is treated as wrapped
: ${NLJOIN_SLACK:=2}        # tolerance for a margin lost when selecting

# Sets REPLY to the unwrapped text. Returns 0 if something was joined, 1 if
# not (REPLY is then the input unchanged), 2 if the input has a heredoc.
_nl_unwrap() {
  emulate -L zsh
  setopt extendedglob
  REPLY=$1
  [[ $1 == *'<<'* ]] && return 2
  local -a lines=("${(@f)1}") out
  local l cur next word
  integer w=0 len i joined=0
  # Widths are display columns, measured without trailing whitespace. A tab
  # counts as one column, so tab-indented text is measured too narrow.
  for l in "${lines[@]}"; do
    l=${l%%[[:space:]]##}
    (( ${(m)#l} > w )) && w=${(m)#l}
  done
  (( w < NLJOIN_MIN_WIDTH )) && return 1
  cur=${lines[1]}
  l=${cur%%[[:space:]]##}; len=${(m)#l}
  for (( i = 2; i <= ${#lines}; i++ )); do
    next=${lines[i]##[[:space:]]##}
    word=${next%%[[:space:]]*}
    if [[ -n $next ]] && (( len > 0 && len + 1 + ${(m)#word} + NLJOIN_SLACK > w )); then
      # Only the two edges that meet are trimmed; kept lines stay as pasted.
      cur="${cur%%[[:space:]]##} $next"; joined=1
    else
      out+=("$cur"); cur=${lines[i]}
    fi
    l=${lines[i]%%[[:space:]]##}; len=${(m)#l}
  done
  out+=("$cur")
  (( joined )) || return 1
  REPLY=${(F)out}
}

_nl_unwrap_widget() {
  local REPLY
  _nl_unwrap "$BUFFER"
  case $? in
    0)
      # Without this, undo would also take back the paste itself.
      zle split-undo
      BUFFER=$REPLY; CURSOR=${#BUFFER} ;;
    2) zle -M "heredoc in the buffer: not unwrapping" ;;
    *) zle -M "no wrapped lines found" ;;
  esac
}
zle -N _nl_unwrap_widget
bindkey -M emacs '^Xj' _nl_unwrap_widget
bindkey -M viins '^Xj' _nl_unwrap_widget
bindkey -M vicmd 'gJ' _nl_unwrap_widget
