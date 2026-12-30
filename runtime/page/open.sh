# Opens the address $0 for a person: as a window of its own when there is a
# browser that can do that, and otherwise in the browser that opens links.
# BROWSER can name another one: a command, with its options if need be, or on a
# Mac also an app.
exec > /dev/null 2>&1 < /dev/null
if [ -n "$BROWSER" ]; then
  if command -v "$BROWSER"; then
    exec "$BROWSER" "$0"
  fi
  if [ -d "/Applications/$BROWSER.app" ]; then
    exec open -a "$BROWSER" "$0"
  fi
  exec $BROWSER "$0"
fi
if [ "$(uname)" = Darwin ]; then
  for one in "Google Chrome" "Microsoft Edge" "Brave Browser" Chromium; do
    if [ -d "/Applications/$one.app" ]; then
      exec open -na "$one" --args --app="$0"
    fi
  done
  exec open "$0"
fi
if [ -z "$DISPLAY$WAYLAND_DISPLAY$WSL_DISTRO_NAME" ]; then
  exit
fi
for one in google-chrome google-chrome-stable chromium chromium-browser \
  microsoft-edge microsoft-edge-stable brave-browser; do
  if command -v $one; then
    exec $one --app="$0"
  fi
done
for one in xdg-open wslview; do
  if command -v $one; then
    exec $one "$0"
  fi
done
