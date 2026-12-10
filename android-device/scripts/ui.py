"""Reads a `uiautomator dump` XML file.

ui.py elements <file> [filter]  -> one line per labelled element, with its tap center
ui.py text <file> [filter]      -> the full text of matching elements
ui.py center <file> <query>     -> "x y" of the first match (exit 1 if none)
"""
import re
import sys
import xml.etree.ElementTree as ET

BOUNDS = re.compile(r"\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]")


def nodes(path):
    for node in ET.parse(path).iter("node"):
        m = BOUNDS.match(node.get("bounds", ""))
        if not m:
            continue
        x1, y1, x2, y2 = map(int, m.groups())
        if x2 <= x1 or y2 <= y1:
            continue
        yield {
            "text": node.get("text", ""),
            "desc": node.get("content-desc", ""),
            "id": node.get("resource-id", "").split(":id/")[-1],
            "cls": node.get("class", "").split(".")[-1],
            "clickable": node.get("clickable") == "true",
            "focused": node.get("focused") == "true",
            "center": ((x1 + x2) // 2, (y1 + y2) // 2),
        }


def matches(n, query):
    q = query.lower()
    return not q or q in n["text"].lower() or q in n["desc"].lower() or q in n["id"].lower()


def short(s, limit=80):
    s = s.replace("\n", "\\n")
    return s if len(s) <= limit else s[: limit - 1] + "…"


def main():
    mode, path = sys.argv[1], sys.argv[2]
    query = sys.argv[3] if len(sys.argv) > 3 else ""
    all_nodes = list(nodes(path))
    if mode == "elements":
        for n in all_nodes:
            if not (n["text"] or n["desc"] or (n["id"] and n["clickable"])):
                continue
            if not matches(n, query):
                continue
            parts = [n["cls"]]
            if n["text"]:
                parts.append('"%s"' % short(n["text"]))
            if n["desc"]:
                parts.append("desc=%s" % short(n["desc"], 40))
            if n["id"]:
                parts.append("id=%s" % n["id"])
            if n["focused"]:
                parts.append("[focused]")
            parts.append("@ %d,%d" % n["center"])
            print(" ".join(parts))
    elif mode == "text":
        for n in all_nodes:
            if (n["text"] or n["desc"]) and matches(n, query):
                print(n["text"] or n["desc"])
    elif mode == "center":
        # Prefer an exact label, then a clickable match, then any match.
        q = query.lower()
        found = [n for n in all_nodes if matches(n, query)]
        exact = [n for n in found if q in (n["text"].lower().strip(), n["desc"].lower().strip(), n["id"].lower())]
        pick = (exact or [n for n in found if n["clickable"]] or found or [None])[0]
        if pick is None:
            sys.exit(1)
        print("%d %d" % pick["center"])
    else:
        sys.exit("unknown mode: " + mode)


if __name__ == "__main__":
    main()
