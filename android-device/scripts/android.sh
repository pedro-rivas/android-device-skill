#!/bin/bash
# Drives a physical Android device (or emulator) with adb. Usage: android.sh <command> [args]; see ../SKILL.md.
# Uses $ANDROID_SERIAL when several devices are attached.
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
ADB="$(command -v adb || true)"
if [ -z "$ADB" ]; then
  for p in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do
    if [ -n "$p" ] && [ -x "$p/platform-tools/adb" ]; then ADB="$p/platform-tools/adb"; break; fi
  done
fi
[ -n "$ADB" ] || { echo "adb not found: install Android SDK platform-tools or put adb on the PATH" >&2; exit 1; }

TMP="${TMPDIR:-/tmp}/android-device"
mkdir -p "$TMP"

die() { echo "$*" >&2; exit 1; }

# Writes the accessibility tree to $TMP/ui.xml (retries: the dump fails while the screen animates).
dump() {
  local i
  for i in 1 2 3; do
    if "$ADB" shell uiautomator dump /sdcard/android-device-ui.xml >/dev/null 2>&1; then
      "$ADB" exec-out cat /sdcard/android-device-ui.xml > "$TMP/ui.xml"
      return 0
    fi
    sleep 1
  done
  die "uiautomator dump failed (screen still animating, or a secure screen); try again or use 'shot'"
}

keycode() {
  case "$1" in
    home) echo 3 ;; back) echo 4 ;; recents|appswitch) echo 187 ;; enter) echo 66 ;; del|backspace) echo 67 ;;
    menu) echo 82 ;; power) echo 26 ;; wakeup) echo 224 ;; sleep) echo 223 ;; volup) echo 24 ;; voldown) echo 25 ;;
    tab) echo 61 ;; space) echo 62 ;; escape|esc) echo 111 ;; up) echo 19 ;; down) echo 20 ;; left) echo 21 ;; right) echo 22 ;;
    *) echo "$1" ;;
  esac
}

cmd="${1:-help}"
[ $# -gt 0 ] && shift

case "$cmd" in
  devices)
    "$ADB" devices -l | sed '1d;/^$/d'
    ;;
  info)
    echo "model: $("$ADB" shell getprop ro.product.model | tr -d '\r') (Android $("$ADB" shell getprop ro.build.version.release | tr -d '\r'))"
    "$ADB" shell wm size | tr -d '\r'
    "$ADB" shell wm density | tr -d '\r'
    "$ADB" shell dumpsys window | grep -m1 mCurrentFocus | sed 's/^ *//' | tr -d '\r'
    "$ADB" shell dumpsys power | grep -m1 'mWakefulness=' | sed 's/^ *//' | tr -d '\r'
    ;;
  shot)
    out="${1:-$TMP/shot-$(date +%H%M%S).png}"
    "$ADB" exec-out screencap -p > "$out"
    [ -s "$out" ] || die "screenshot is empty (secure screen?)"
    echo "$out"
    ;;
  elements)
    dump
    python3 -I "$DIR/ui.py" elements "$TMP/ui.xml" "${1:-}"
    ;;
  text)
    dump
    python3 -I "$DIR/ui.py" text "$TMP/ui.xml" "${1:-}"
    ;;
  tap)
    [ $# -ge 2 ] || die "usage: tap x y"
    "$ADB" shell input tap "$1" "$2"
    ;;
  tapel)
    [ $# -ge 1 ] || die "usage: tapel \"text\""
    dump
    xy="$(python3 -I "$DIR/ui.py" center "$TMP/ui.xml" "$1")" || die "no element matching '$1' (see: elements)"
    echo "tap $xy"
    # shellcheck disable=SC2086
    "$ADB" shell input tap $xy
    ;;
  longpress)
    [ $# -ge 2 ] || die "usage: longpress x y [ms]"
    "$ADB" shell input swipe "$1" "$2" "$1" "$2" "${3:-800}"
    ;;
  swipe)
    [ $# -ge 4 ] || die "usage: swipe x1 y1 x2 y2 [ms]"
    "$ADB" shell input swipe "$1" "$2" "$3" "$4" "${5:-300}"
    ;;
  key)
    [ $# -ge 1 ] || die "usage: key name|KEYCODE_x|number"
    "$ADB" shell input keyevent "$(keycode "$1")"
    ;;
  type)
    [ $# -ge 1 ] || die "usage: type \"text\" [keymap.json]"
    if [ -n "${2:-}" ]; then
      python3 -I "$DIR/keys.py" type "$2" "$1" "$ADB"
    else
      # input text: spaces must be %s, and shell metacharacters escaped.
      escaped="$(printf '%s' "$1" | sed -e 's/[\\()<>|;&*~"'"'"'`$]/\\&/g' -e 's/ /%s/g')"
      "$ADB" shell input text "$escaped"
    fi
    ;;
  keymap-grid)
    [ $# -ge 2 ] || die "usage: keymap-grid out.json \"keys:x1-x2@y\" \"key:x@y\" ..."
    python3 -I "$DIR/keys.py" grid "$@"
    ;;
  launch)
    [ $# -ge 1 ] || die "usage: launch package"
    "$ADB" shell monkey -p "$1" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || die "could not launch $1 (installed?)"
    ;;
  stop)
    [ $# -ge 1 ] || die "usage: stop package"
    "$ADB" shell am force-stop "$1"
    ;;
  front)
    "$ADB" shell dumpsys window | grep -m1 mCurrentFocus | sed 's/^ *//' | tr -d '\r'
    ;;
  install)
    [ $# -ge 1 ] || die "usage: install file.apk"
    "$ADB" install -r "$1"
    ;;
  reverse)
    [ $# -ge 1 ] || die "usage: reverse port [port...]"
    for p in "$@"; do "$ADB" reverse "tcp:$p" "tcp:$p" >/dev/null && echo "device localhost:$p -> this machine :$p"; done
    ;;
  logs)
    lines="${2:-200}"
    if [ -n "${1:-}" ]; then
      "$ADB" logcat -d -v time | grep -i -- "$1" | tail -n "$lines" || true
    else
      "$ADB" logcat -d -v time | tail -n "$lines"
    fi
    ;;
  logclear)
    "$ADB" logcat -c
    ;;
  wait-text)
    [ $# -ge 1 ] || die "usage: wait-text \"text\" [seconds]"
    end=$(( $(date +%s) + ${2:-20} ))
    while [ "$(date +%s)" -lt "$end" ]; do
      if "$ADB" shell uiautomator dump /sdcard/android-device-ui.xml >/dev/null 2>&1; then
        "$ADB" exec-out cat /sdcard/android-device-ui.xml > "$TMP/ui.xml"
        if python3 -I "$DIR/ui.py" center "$TMP/ui.xml" "$1" >/dev/null 2>&1; then echo "found: $1"; exit 0; fi
      fi
      sleep 1
    done
    die "timed out waiting for '$1'"
    ;;
  help|-h|--help)
    sed -n '/^## Commands/,/^## The loop/p' "$DIR/../SKILL.md"
    ;;
  *)
    die "unknown command: $cmd (run: $0 help)"
    ;;
esac
