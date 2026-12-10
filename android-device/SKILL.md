---
name: android-device
description: Control a PHYSICAL Android phone or tablet connected to this Mac by USB (or adb over Wi-Fi) — screenshots, taps, swipes, typing on the real on-screen keyboard, hardware keys, opening and killing apps, installing builds, reading on-screen text and app logs — with adb. Use this whenever the user wants to see, drive, test or check something on their real Android device ("my phone", "my Samsung", "my Pixel", "on the device", "test it on my android", "take a screenshot of my phone"), including manual QA of their own app. Also works on a running emulator. Not for iPhones (use iphone-device) or the iOS Simulator.
---

# Android device control

Drive a real Android device with `adb`, one shell command per action, then look at the result: a screenshot, the on-screen elements, or the app's logs. Nothing is installed on the device except the app under test.

All commands go through one script:

```bash
AND=~/.claude/skills/android-device/scripts/android.sh
```

## Requirements

- `adb` on the PATH (Android SDK platform-tools; `$ANDROID_HOME/platform-tools/adb` also works).
- The device: Developer options and **USB debugging** on, connected, unlocked, and "Allow USB debugging" accepted for this computer.
- With more than one device attached (a phone and an emulator), choose one: `export ANDROID_SERIAL=<serial from 'devices'>`. Every command uses it.

## Start of every session

```bash
$AND devices          # lists devices; pick a serial if there are several
export ANDROID_SERIAL=<serial>
$AND info             # model, screen size in pixels, density, the app in front, screen awake?
```

If the screen is off or locked, ask the user to unlock it. Never type a PIN, pattern or password yourself.

## Commands

| Command | What it does |
|---|---|
| `devices` | Attached devices, with model names. |
| `info` | Model, Android version, screen size (px), density, the window in front, wakefulness. |
| `shot [file]` | Screenshot (PNG). Prints the path; read that image. Its pixels are tap coordinates, but the image you see may be shown scaled: the Read tool says by how much. |
| `elements [filter]` | On-screen elements from the accessibility tree: text / description / resource-id, and the tap center, e.g. `Button "Send" id=send_button @ 540,2100`. Case-insensitive filter. Cheaper and more exact than reading pixels. |
| `text [filter]` | The full text of matching elements (an editor's whole content, a label), untruncated. |
| `tap x y` | Tap at pixel coordinates. |
| `tapel "text"` | Find an element by text/description/id (first match) and tap its center. |
| `longpress x y [ms]` | Long press (default 800 ms). |
| `swipe x1 y1 x2 y2 [ms]` | Swipe; under ~150 ms it flings, over ~400 ms it drags without momentum. |
| `key name` | Hardware/system key: `home`, `back`, `recents`, `enter`, `del`, `menu` (dev menu in React Native debug builds), `power`, `wakeup`, `volup`, `voldown`, `tab`, or any `KEYCODE_*` / number. |
| `type "text" [keymap.json]` | With a keymap: taps the on-screen keyboard's keys one by one (see Typing). Without: `adb input text` (fast, but bypasses the keyboard). |
| `keymap-grid out.json ROW...` | Writes a keymap from a few measured points (see Typing). |
| `launch package` | Opens the app's launcher activity. |
| `stop package` | Force-stops the app (what the system does when it ends an app in the background). |
| `front` | The package/activity in front. |
| `install file.apk` | Installs or replaces the app (`-r`), keeping its data. |
| `reverse port [port...]` | `adb reverse tcp:P tcp:P`, so the device reaches a dev server on this Mac at `localhost:P` (Metro 8081, Vite, etc.). |
| `logs [tag-or-pattern] [lines]` | Recent logcat lines, filtered (e.g. `ReactNativeJS`, `AndroidRuntime`). |
| `logclear` | Clears logcat, so the next `logs` shows only what happens after. |
| `wait-text "text" [seconds]` | Waits until an element with that text is on screen (default 20 s); exits non-zero on timeout. |

## The loop

1. Look: `elements` (or `shot` when layout or visuals matter).
2. Act: `tapel`, `tap`, `swipe`, `type`, `key`.
3. Wait for the screen to settle (`wait-text`, or a short `sleep`), then look again before the next action. Coordinates from an old screenshot go stale once the screen scrolls or the keyboard opens.

Batch predictable steps into one shell command (`$AND tap ...; sleep 1; $AND type ...; $AND key home`) to save round trips, then check the outcome once at the end.

## Typing

There are two ways to type, and they don't behave the same:

- **`input text`** (`type` with no keymap) sends key events straight to the app. It skips the keyboard: no composing text, autocapitalisation, autocorrect or suggestions. It's fine for filling a field. It's wrong for testing an editor, where bugs often come from the keyboard's composing/replace behaviour, and its timing differs from a real user's.
- **Tapping the on-screen keys** (`type` with a keymap) goes through the real keyboard like a person. Use this to test editors and text input, and whenever the user asks for "the real keyboard".

Keyboards don't expose their keys in the accessibility tree, so key positions come from a screenshot, once per device + keyboard + layout:

1. Focus a text field so the keyboard is up, then `shot` and read it.
2. For each letter row, note its y and the x of its first and last key (in device pixels, so scale up if the image was shown scaled). Note the space bar, Backspace and Enter centers.
3. Write the keymap. Keys in a row are spaced evenly between the first and last:
   ```bash
   $AND keymap-grid ~/.claude/skills/android-device/keymaps/<model>-<layout>.json \
     "qwertyuiop:68-1012@1655" "asdfghjkl:66-907@1805" "zxcvbnm:224-855@1955" \
     "space:585@2105" "<:994@1955" "|:986@2105"
   ```
   `<` is Backspace and `|` is Enter in the text you pass to `type`. Add a digits row (`"1234567890:68-1012@1515"`) if the keyboard shows one.
4. Check it: `type "test"` into a field, then `text` or `shot`. Fix any row that misses.

Keymaps are saved under `keymaps/` in this skill, so later sessions on the same device reuse them. Take a fresh screenshot first if the keyboard looks different (another layout or language, a number row toggled, a floating or one-handed mode).

Uppercase and symbols need the shift / symbols keys. Tap them with `tap` before the character, or leave autocapitalisation to do it.

## Apps and builds

- **Install a fresh build:** `$AND install path/to/app.apk`. If the device shows an antivirus or "scan app" prompt afterwards, take a screenshot and ask the user before dismissing it.
- **Simulate the system killing a backgrounded app:** `key home`, wait, then `stop package`. Killing an app while it's still in front isn't something a user can do; swiping it away from Recents puts it in the background first.
- **Debug builds with a dev server:** run `reverse 8081` (or the server's port) after each USB reconnect. A debug client can keep running an old JS bundle. Reload before trusting a test: `key menu` opens the React Native / Expo dev menu, then `tapel "Reload"`.
- **Logs:** `logclear`, do the action, then `logs <tag>`. Add a temporary `console.log`/`Log.d` with a unique tag when you need to see a code path run, and remove it afterwards.

## Good practice

- Before each tap, make sure you know what's on screen: a tap that lands somewhere unexpected (a popup, the keyboard covering a button, a scrolled list) can change the user's data.
- Typing only works if a field has focus and the keyboard is up. Check with `shot` before typing a long string, or the keys land on whatever is underneath.
- Test data goes into the user's real app and account. Use recognisable test words, say what you changed, and offer to clean up.
- Ask before uninstalling, clearing app data (`pm clear`), changing device settings, or doing anything outside the app under test. Never enter passwords, PINs, payment or personal details. Leave sign-ins and approval dialogs to the user.
- `adb` commands are not sandboxed by the device: a wrong `shell` command can delete files. Keep to the commands above unless the task needs more.

## Troubleshooting

- `no devices` or `unauthorized`: reconnect the cable, unlock the device, accept the USB-debugging prompt, then `adb kill-server; adb start-server`.
- `more than one device`: set `ANDROID_SERIAL`.
- `uiautomator dump` fails with "could not get idle state" while an animation or video plays: wait and retry, or use `shot`.
- Taps do nothing: the screen may be locked or another window is in front (check `front`). Some screens (banking, DRM video) block screenshots and input injection.
