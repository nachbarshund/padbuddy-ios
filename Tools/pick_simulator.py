"""Prints the id of a simulator with the newest system, for example: python3 Tools/pick_simulator.py iOS 'iPhone 17'"""
import json
import re
import subprocess
import sys

system, name = sys.argv[1:]
listed = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))["devices"]
found = [
    ([int(part) for part in re.findall(r"\d+", runtime.rsplit(".", 1)[-1])], device["udid"])
    for runtime, devices in listed.items() if f".{system}-" in runtime
    for device in devices if device["name"].startswith(name)
]
if not found:
    sys.exit(f"No {system} simulator called {name}")
print(max(found)[1])
