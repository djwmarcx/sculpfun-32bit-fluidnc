#!/usr/bin/env python3
"""Save the settings of a GRBL / Grbl_ESP32 controller to text files.

Only read-only queries are sent. Close LightBurn (or anything else using the port) first.

Usage: python3 grbl-capture-settings.py <port> <output-dir> [baud]
Needs pyserial (pip install pyserial).
"""
import os
import sys
import time

import serial

QUERIES = [
    ("info.txt", "$I"),
    ("esp800-firmware.txt", "[ESP800]"),
    ("settings-numeric.txt", "$$"),
    ("settings-named.txt", "$S"),
    ("settings-esp400.json", "[ESP400]"),
    ("offsets.txt", "$#"),
    ("startup-lines.txt", "$N"),
    ("parser-state.txt", "$G"),
]


def read_reply(ser, timeout):
    """Read until a line that is 'ok' or starts with 'error', or until the line goes quiet."""
    buf = b""
    end = time.time() + timeout
    while time.time() < end:
        chunk = ser.read(4096)
        if chunk:
            buf += chunk
            end = max(end, time.time() + 1.0)
            text = buf.decode(errors="replace")
            last = text.rstrip().splitlines()[-1] if text.strip() else ""
            if buf.endswith(b"\n") and (last.strip().endswith("ok") or last.startswith("error")):
                break
    return buf.decode(errors="replace")


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    port, outdir = sys.argv[1], sys.argv[2]
    baud = int(sys.argv[3]) if len(sys.argv) > 3 else 115200
    os.makedirs(outdir, exist_ok=True)

    ser = serial.Serial(port, baud, timeout=0.2)
    time.sleep(2.5)  # opening the port may reset the ESP32; let it boot
    ser.read(65536)

    ser.write(b"?")
    time.sleep(0.5)
    status = [line for line in ser.read(4096).decode(errors="replace").splitlines() if line.startswith("<")]
    print("state:", status[0] if status else "no status reply")

    for filename, cmd in QUERIES:
        ser.reset_input_buffer()
        ser.write(cmd.encode() + b"\n")
        reply = read_reply(ser, 6)
        lines = [line for line in reply.splitlines() if line.strip() and not line.startswith("<")]
        with open(os.path.join(outdir, filename), "w") as f:
            f.write("\n".join(lines) + "\n")
        print(f"{cmd:<9} -> {filename}: {len(lines)} lines")
    ser.close()


if __name__ == "__main__":
    main()
