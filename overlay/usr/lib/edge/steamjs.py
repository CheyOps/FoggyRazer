"""Run JavaScript in Game Mode's Steam (it listens on 127.0.0.1:8080 only)."""
import base64, json, os, socket, struct, urllib.request

def run(js, title="SharedJSContext"):
    tabs = json.load(urllib.request.urlopen("http://127.0.0.1:8080/json", timeout=3))
    url = next(t["webSocketDebuggerUrl"] for t in tabs if t["title"] == title)
    with socket.create_connection(("127.0.0.1", 8080), 3) as s:
        s.sendall((f"GET /{url.split('/', 3)[3]} HTTP/1.1\r\nHost: 127.0.0.1:8080\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                   f"Sec-WebSocket-Key: {base64.b64encode(os.urandom(16)).decode()}\r\nSec-WebSocket-Version: 13\r\n\r\n").encode())
        f = s.makefile("rb")
        while f.readline().strip():
            pass
        p = json.dumps({"id": 1, "method": "Runtime.evaluate",
                        "params": {"expression": js, "returnByValue": True, "awaitPromise": True}}).encode()
        k = os.urandom(4)
        n = struct.pack(">BBH", 0x81, 0xfe, len(p)) if len(p) < 65536 else struct.pack(">BBQ", 0x81, 0xff, len(p))
        s.sendall(n + k + bytes(c ^ k[i % 4] for i, c in enumerate(p)))
        n = f.read(2)[1] & 127
        n = struct.unpack(">H", f.read(2))[0] if n == 126 else struct.unpack(">Q", f.read(8))[0] if n == 127 else n
        return json.loads(f.read(n))["result"]["result"].get("value")

if __name__ == "__main__":
    import sys
    print(run(sys.stdin.read()))
