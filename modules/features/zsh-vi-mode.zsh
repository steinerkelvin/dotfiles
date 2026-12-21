# Vi keys on the command line: Esc enters normal mode, where the usual vi
# motions and operators work; the prompt shows the mode (starship flips its
# character on keymap changes). Shell integrations that bind history search
# (atuin, fzf) already bind it in the vi keymaps too.
bindkey -v

# How long zsh waits after Esc to see whether it starts a longer sequence (an
# arrow key, Alt-x), in hundredths of a second. The default 40 makes Esc feel
# laggy; the bytes of a single key arrive together, so 10 is plenty. Chords
# whose first key is unbound on its own (Ctrl-X ...) wait without a limit.
KEYTIMEOUT=10

# Insert mode drops these emacs-keymap habits unless they are bound again.
bindkey -M viins '^A' beginning-of-line
bindkey -M viins '^E' end-of-line
# The vi versions refuse to delete text typed before insert mode was entered.
bindkey -M viins '^W' backward-kill-word
bindkey -M viins '^H' backward-delete-char
bindkey -M viins '^U' backward-kill-line
bindkey -M viins '^_' undo

# fzf's shell integration binds Alt-C (sent as Esc c) in insert mode, so a
# quick Esc followed by `cw` would open its directory picker instead of
# changing a word. Drop that binding here; this must run after fzf's init.
bindkey -M viins -r '^[c' 2>/dev/null

# Open the current command in $EDITOR, from either mode.
autoload -Uz edit-command-line
zle -N edit-command-line
bindkey -M viins '^X^E' edit-command-line
bindkey -M vicmd '^X^E' edit-command-line
