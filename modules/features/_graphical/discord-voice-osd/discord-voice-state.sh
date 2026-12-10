# Print Discord's voice state (muted, deafened, idle, speaking, none), one
# line per change, by watching Equibop's tray icon.
#
# Equibop has no query for self-mute, but in a call it swaps its tray icon to
# match Discord's own MediaEngineStore state (src/renderer/patches/tray.ts).
# The icon is a StatusNotifierItem on the session bus, so hash its pixmap and
# look the hash up below. Anything unknown (not in a call, Equibop not
# running, icons changed by an Equibop update) reads as "none".
#
# Hashes are the first 16 hex chars of sha256 over `busctl get-property`'s
# text output, recorded 2026-12-10 against Equibop's bundled tray icons.

item=org.equicord.equibop.StatusNotifierItem

current() {
  local hash
  hash=$(busctl --user get-property "$item" /StatusNotifierItem \
    org.kde.StatusNotifierItem IconPixmap 2>/dev/null | sha256sum | cut -c1-16) ||
    true # Equibop not running: hash of empty output, falls through to none
  case "$hash" in
    b1cab8f5c2006e60) echo muted ;;
    eba7d0036d00fb93) echo deafened ;;
    47edbd7410717344) echo idle ;;
    8446fba6cdad3b4d) echo speaking ;;
    *) echo none ;;
  esac
}

last=""
emit() {
  local state
  state=$(current)
  if [ "$state" != "$last" ]; then
    echo "$state"
    last=$state
  fi
}

emit
# Re-read on any tray icon signal (NewIcon, PropertiesChanged) and when the
# bus name changes owner (Equibop restarted), plus every 5 s as a backstop
# in case a signal is missed.
dbus-monitor --session \
  "type='signal',interface='org.kde.StatusNotifierItem'" \
  "type='signal',path='/StatusNotifierItem',interface='org.freedesktop.DBus.Properties'" \
  "type='signal',interface='org.freedesktop.DBus',member='NameOwnerChanged',arg0='$item'" |
  while true; do
    if read -r -t 5 line; then
      case "$line" in signal*) emit ;; esac
    else
      # read status >128 is a timeout; anything else means dbus-monitor died.
      [ $? -gt 128 ] || exit 1
      emit
    fi
  done
