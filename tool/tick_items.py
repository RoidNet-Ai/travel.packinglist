#!/usr/bin/env python3
"""Print the centres of up to N unticked checkboxes in the list area.

The walk used to tap fixed rows to tick items off, which lands on the right
boxes only on the device those numbers came from: on 2026-12-21 every ticked
frame came back showing "0 of 36 checked" and the two frames were duplicates of
the unticked list. The boxes are found in the dump instead.

    python3 tool/tick_items.py <ui.xml> <height> <count>
"""
import re
import sys


def main():
    path, height, count = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    try:
        xml = open(path, encoding="utf-8", errors="ignore").read()
    except OSError:
        return
    boxes = []
    for m in re.finditer(r"<node[^>]*>", xml):
        tag = m.group(0)
        if 'checkable="true"' not in tag:
            continue
        if 'checked="true"' in tag:
            continue
        b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
        if not b:
            continue
        x0, y0, x1, y1 = map(int, b.groups())
        if y0 < height * 0.30 or x0 > x1:
            continue
        boxes.append(((y0 + y1) // 2, (x0 + x1) // 2))
    boxes.sort()
    for y, x in boxes[:count]:
        print(f"{x},{y}")


if __name__ == "__main__":
    main()
