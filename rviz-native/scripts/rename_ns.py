#!/usr/bin/env python3
"""Write a copy of an RViz config with the robot namespace replaced.

Usage: rename_ns.py SOURCE.rviz OUTPUT.rviz ROBOT_NAME
Only /<namespace>/<something> is renamed. Single-part topics such as
/initialpose or /plan_traj are global and stay as they are.
"""
import re
import sys

# Namespaces that belong to other nodes, not to the robot
KEEP = {"PL", "VM", "move_base_simple"}

# "Topic:" also matches "Marker Topic:", "Image Topic:" and "Update Topic:"
PATTERN = re.compile(r"((?:Topic|Robot Description):[ \t]+/)([^/\s]+)(?=/)")


def main():
    source, output, robot = sys.argv[1:4]
    with open(source, encoding="utf-8") as f:
        content = f.read()

    def replace(m):
        return m.group(0) if m.group(2) in KEEP else m.group(1) + robot

    with open(output, "w", encoding="utf-8") as f:
        f.write(PATTERN.sub(replace, content))


if __name__ == "__main__":
    main()
