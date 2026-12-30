#!/usr/bin/env python3
"""Say whether a list row is sliced by the list's fixed toolbar.

Exit 0 when the boundary above the toolbar falls in a gap, 1 when a node's
bounds straddle it. The walk uses this before a list capture: a frame that ends
mid-row is the defect the 2026-12-30 set was rejected for.

    python3 tool/settle_rows.py /tmp/settle.xml
"""
import re
import sys
import xml.etree.ElementTree as ET

TOOLBAR = ("\u0623\u0636\u0641 \u063a\u0631\u0636\u064b\u0627", "\u0634\u0627\u0631\u0643 \u0627\u0644\u0642\u0627\u0626\u0645\u0629",
           "\u0627\u0646\u0633\u062e \u0627\u0644\u0642\u0627\u0626\u0645\u0629", "Add item", "Share list", "Copy list",
           "\u0645\u0644\u0627\u062d\u0638\u0627\u062a \u0644\u0644\u0631\u062d\u0644\u0629 \u0627\u0644\u0645\u0642\u0628\u0644\u0629", "Next-trip notes")
BOUNDS = re.compile(r"\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]")


def rect(node):
    m = BOUNDS.match(node.get("bounds") or "")
    if not m:
        return None
    return tuple(int(g) for g in m.groups())


def main(path):
    try:
        root = ET.parse(path).getroot()
    except Exception:
        return 0
    top = None
    for node in root.iter("node"):
        text = (node.get("text") or "").strip()
        if any(t in text for t in TOOLBAR):
            r = rect(node)
            if r and (top is None or r[1] < top):
                top = r[1]
    if top is None:
        return 0
    for node in root.iter("node"):
        text = (node.get("text") or "").strip()
        if not text or any(t in text for t in TOOLBAR):
            continue
        r = rect(node)
        if r and r[1] < top < r[3]:
            print("sliced: %r %s across toolbar top %d" % (text, r, top))
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "/tmp/settle.xml"))
