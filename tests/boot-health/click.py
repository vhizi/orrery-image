"""Clicks once in a virtual machine that's 1280x800. Usage: click.py qmp-socket x y"""
import json, socket, sys, time

s = socket.socket(socket.AF_UNIX)
s.connect(sys.argv[1])
f = s.makefile("rw")
f.readline()


def do(command, **arguments):
    f.write(json.dumps({"execute": command, "arguments": arguments}) + "\n")
    f.flush()
    while "return" not in (answer := json.loads(f.readline())):
        if "error" in answer:
            sys.exit(str(answer))


def move(axis, value, size):
    return {"type": "abs", "data": {"axis": axis, "value": int(value) * 32767 // size}}


def button(down):
    return {"type": "btn", "data": {"button": "left", "down": down}}


do("qmp_capabilities")
do("input-send-event", events=[move("x", sys.argv[2], 1280), move("y", sys.argv[3], 800)])
time.sleep(0.2)
do("input-send-event", events=[button(True)])
time.sleep(0.1)
do("input-send-event", events=[button(False)])
time.sleep(0.3)
