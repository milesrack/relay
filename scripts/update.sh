#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { printf '%s\n' "$*" >&2; exit 1; }

apps=()
for directory in "${1:-$HOME/Applications}" "${2:-/Applications}"; do
  candidate="$directory/Relay.app"
  [[ ! -e "$candidate" && ! -L "$candidate" ]] || apps+=("$candidate")
done
case ${#apps[@]} in
  0) fail "Relay is not installed. Run make install." ;;
  1) app="${apps[0]}" ;;
  *) fail "Found two Relay installs. Move one aside, then try again." ;;
esac

[[ -d "$app" && ! -L "$app" ]] || fail "Unexpected app at $app"
bundle_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")"
[[ "$bundle_id" == local.miles.Relay ]] || fail "Unexpected app at $app"

require_quit() {
  local status
  if pgrep -x -u "$(id -u)" Relay >/dev/null; then
    fail "Quit Relay from the menu bar, then try again."
  else
    status=$?
  fi
  [[ "$status" == 1 ]] || fail "Couldn't check whether Relay is running."
}
require_quit

# Preserve a developer signature when present; public source installs are ad hoc.
signature="$(codesign -dv --verbose=4 "$app" 2>&1)"
identity="$(sed -n 's/^Authority=//p' <<< "$signature" | sed -n '1p')"
requirement=""
if [[ -n "$identity" ]]; then
  requirement="$(codesign -dr - "$app" 2>&1 | sed -n 's/^designated => //p')"
  [[ -n "$requirement" ]] || fail "Couldn't read the installed app's signing requirement."
elif [[ "$signature" != *Signature=adhoc* ]]; then
  fail "Couldn't identify the installed app's signing identity."
fi

parent="$(dirname "$app")"
stage="$(mktemp -d "$parent/.relay-update.XXXXXXXX")"
cleanup() {
  if [[ -d "$stage/previous" && ! -e "$app" ]]; then
    if ! mv "$stage/previous" "$app"; then
      printf 'Restore the previous copy from %s\n' "$stage/previous" >&2
      return 1
    fi
  fi
  rm -rf "$stage"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

RELAY_OUTPUT_APP="$stage/new.app" CODE_SIGN_IDENTITY="${identity:--}" ./scripts/build.sh release
codesign --verify --strict "$stage/new.app"
if [[ -n "$requirement" ]]; then
  codesign --verify -R "=$requirement" "$stage/new.app"
fi

require_quit
mv "$app" "$stage/previous"
mv "$stage/new.app" "$app"
printf 'Updated %s\n' "$app"
