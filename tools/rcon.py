"""Send console commands to a Minecraft server over RCON.

Usage: python tools/rcon.py [--host 127.0.0.1] [--port 35565] [--password <p>] <command...>
The password defaults to $RCON_PASSWORD, or cs452 if that is not set (same as run/common.sh).
Example: python tools/rcon.py --port 35565 mspt
"""
import argparse
import os
import re
import socket
import struct

LOGIN, COMMAND = 3, 2


class Rcon:
    def __init__(self, host="127.0.0.1", port=35565, password="cs452", timeout=5.0):
        self.sock = socket.create_connection((host, port), timeout=timeout)
        self._next_id = 0
        if self._request(LOGIN, password)[0] == -1:
            raise PermissionError("RCON login failed (wrong password?)")

    def _request(self, kind, body):
        self._next_id += 1
        data = struct.pack("<ii", self._next_id, kind) + body.encode() + b"\x00\x00"
        self.sock.sendall(struct.pack("<i", len(data)) + data)
        size = struct.unpack("<i", self._read(4))[0]
        req_id, _ = struct.unpack("<ii", self._read(8))
        return req_id, self._read(size - 8)[:-2].decode("utf-8", "replace")

    def _read(self, n):
        buf = b""
        while len(buf) < n:
            chunk = self.sock.recv(n - len(buf))
            if not chunk:
                raise ConnectionError("RCON connection closed")
            buf += chunk
        return buf

    def command(self, cmd):
        """Runs a command; returns its output with Minecraft colour codes removed."""
        return re.sub("§.", "", self._request(COMMAND, cmd)[1])

    def close(self):
        self.sock.close()


if __name__ == "__main__":
    import sys
    sys.stdout.reconfigure(encoding="utf-8")  # Windows consoles default to cp1252
    ap = argparse.ArgumentParser()
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=35565)
    ap.add_argument("--password", default=os.environ.get("RCON_PASSWORD") or "cs452")
    ap.add_argument("command", nargs="+")
    a = ap.parse_args()
    r = Rcon(a.host, a.port, a.password)
    print(r.command(" ".join(a.command)))
    r.close()
