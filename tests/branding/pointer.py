"""Moves the pointer in a 1920x1080 virtual machine, and clicks if asked. Usage: pointer.py qmp-socket x y [click]"""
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


def axis(name, value, size):  # the middle of the pixel, so rounding never lands on its neighbour
    return {"type": "abs", "data": {"axis": name, "value": round((int(value) + 0.5) * 32767 / size)}}


do("qmp_capabilities")
do("input-send-event", events=[axis("x", sys.argv[2], 1920), axis("y", sys.argv[3], 1080)])
if "click" in sys.argv:
    for down in (True, False):
        time.sleep(0.15)
        do("input-send-event", events=[{"type": "btn", "data": {"button": "left", "down": down}}])
time.sleep(0.1)
