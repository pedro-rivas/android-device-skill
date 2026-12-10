# android-device — a Claude Code skill for controlling a real Android phone

Lets Claude Code drive a **physical Android phone or tablet** plugged into your Mac: screenshots, taps, swipes, typing on the real on-screen keyboard, hardware keys, opening and killing apps, installing builds, reading on-screen text and app logs. It also works with a running emulator.

It's plain [`adb`](https://developer.android.com/tools/adb): nothing is installed on the device except the app you're testing.

For iPhones, see the companion skill [iphone-device-skill](https://github.com/pedro-rivas/iphone-device-skill).

## Install

```bash
git clone https://github.com/pedro-rivas/android-device-skill.git
cp -R android-device-skill/android-device ~/.claude/skills/
```

Claude Code picks it up automatically. Ask things like *"take a screenshot of my phone"*, *"open my app on my Samsung and test the login screen"*, or *"type a paragraph in the editor with the real keyboard and check it saved"*.

## Requirements

- **adb** (Android SDK platform-tools) on the PATH, or in `$ANDROID_HOME/platform-tools`
- **Python 3** (for reading the screen's elements and typing through keymaps)
- An Android device connected by USB (or adb over Wi-Fi), unlocked, with:
  - **Developer options → USB debugging** on
  - *Allow USB debugging* accepted for this computer

With several devices attached (a phone and an emulator), pick one with `export ANDROID_SERIAL=<serial>`.

## Commands

```bash
AND=~/.claude/skills/android-device/scripts/android.sh
```

| Command | What it does |
|---|---|
| `devices`, `info` | Attached devices; model, screen size, the app in front |
| `shot` | Screenshot |
| `elements [filter]` / `text [filter]` | On-screen elements with tap centers / their full text |
| `tap` / `tapel "text"` / `longpress` / `swipe` | Touch gestures (`tapel` finds an element by text and taps it) |
| `key home\|back\|recents\|enter\|menu\|…` | System keys |
| `type "text" [keymap.json]` | Types by tapping the keyboard's keys, or with `adb input text` |
| `keymap-grid` | Saves a keyboard's key positions from a few measured points |
| `launch`, `stop`, `front`, `install` | Apps |
| `reverse port` | Lets the device reach a dev server on your Mac (Metro, Vite…) |
| `logs [filter]`, `logclear`, `wait-text` | Logs and waiting |

```bash
$AND launch com.android.settings && $AND wait-text "Network" && $AND tapel "Network" && $AND shot
```

## Typing with the real keyboard

`adb input text` skips the keyboard (no autocorrect, autocapitalisation or composing text), which hides bugs in text editors. With a keymap, `type` taps the on-screen keys one by one like a person. Keyboards don't expose their keys to accessibility, so you measure a keyboard once from a screenshot:

```bash
$AND keymap-grid ~/.claude/skills/android-device/keymaps/my-phone.json \
  "qwertyuiop:68-1012@1655" "asdfghjkl:66-907@1805" "zxcvbnm:224-855@1955" \
  "space:585@2105" "<:994@1955" "|:986@2105"
$AND type "hello world" ~/.claude/skills/android-device/keymaps/my-phone.json
```

Each row is `keys:firstX-lastX@y`, with keys spaced evenly between the first and last. `<` is Backspace and `|` is Enter. Claude does the measuring itself: see [`android-device/SKILL.md`](android-device/SKILL.md). `keymaps/` includes an example for a Galaxy S23 with the Samsung keyboard (Español layout, number row on).

## Limitations

- Uppercase letters and symbols need the shift / symbols keys tapped first (or the keyboard's autocapitalisation).
- `elements` uses `uiautomator dump`, which fails while the screen animates (it retries) and sees nothing on secure screens (banking apps, DRM video).
- The device must be unlocked; the skill never types PINs or passwords.
- Tested on a Galaxy S23 (Android 16) with adb 1.0.41.
