# Emacs keys on the command line. This has to be explicit: with no keymap
# chosen, zsh picks vi mode when $EDITOR or $VISUAL contains "vi" (nvim does).
bindkey -e

# Open the current command in $EDITOR.
autoload -Uz edit-command-line
zle -N edit-command-line
bindkey -M emacs '^X^E' edit-command-line
