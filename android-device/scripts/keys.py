"""On-screen keyboard keymaps.

keys.py grid out.json SPEC...       -> writes a keymap. SPEC is "keys:x1-x2@y" (keys spaced evenly from x1 to x2)
                                       or "key:x@y" (one key). The key "space" means " "; "<" is Backspace, "|" Enter.
keys.py type keymap.json TEXT ADB   -> taps each character's key, in order.
"""
import json
import re
import subprocess
import sys

ROW = re.compile(r"^(.+):(\d+)-(\d+)@(\d+)$")
ONE = re.compile(r"^(.+):(\d+)@(\d+)$")


def grid(out, specs):
    keymap = {}
    for spec in specs:
        m = ROW.match(spec)
        if m:
            keys, x1, x2, y = m.group(1), int(m.group(2)), int(m.group(3)), int(m.group(4))
            step = (x2 - x1) / (len(keys) - 1) if len(keys) > 1 else 0
            for i, k in enumerate(keys):
                keymap[k] = [round(x1 + i * step), y]
            continue
        m = ONE.match(spec)
        if m:
            key = " " if m.group(1) == "space" else m.group(1)
            keymap[key] = [int(m.group(2)), int(m.group(3))]
            continue
        sys.exit("bad spec: %r (use keys:x1-x2@y or key:x@y)" % spec)
    with open(out, "w") as f:
        json.dump(keymap, f, indent=1, sort_keys=True)
    print("%d keys -> %s" % (len(keymap), out))


def type_text(path, text, adb):
    with open(path) as f:
        keymap = json.load(f)
    missing = sorted({c for c in text if c not in keymap and c.lower() not in keymap})
    if missing:
        sys.exit("keys missing from %s: %s" % (path, "".join(missing)))
    for c in text:
        x, y = keymap.get(c) or keymap[c.lower()]
        subprocess.run([adb, "shell", "input", "tap", str(x), str(y)], check=True)


def main():
    mode = sys.argv[1]
    if mode == "grid":
        grid(sys.argv[2], sys.argv[3:])
    elif mode == "type":
        type_text(sys.argv[2], sys.argv[3], sys.argv[4])
    else:
        sys.exit("unknown mode: " + mode)


if __name__ == "__main__":
    main()
