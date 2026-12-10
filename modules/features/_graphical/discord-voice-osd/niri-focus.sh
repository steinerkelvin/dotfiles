# Print "<app_id> <output>" of niri's focused window, one line per change.
# Empty fields print as "-". Re-reads on each focus or window event from
# niri's event stream.

last=""
emit() {
  local app output line
  app=$(niri msg -j focused-window 2>/dev/null | jq -r '.app_id // "-"') || app="-"
  output=$(niri msg -j focused-output 2>/dev/null | jq -r '.name // "-"') || output="-"
  line="${app:--} ${output:--}"
  if [ "$line" != "$last" ]; then
    echo "$line"
    last=$line
  fi
}

emit
niri msg -j event-stream | while read -r event; do
  case "$event" in
    *WindowFocusChanged* | *WindowOpenedOrChanged* | *WindowClosed* | *WorkspaceActivated*) emit ;;
  esac
done
