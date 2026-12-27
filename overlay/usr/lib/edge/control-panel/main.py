"""Foggy Cliff Control in Game Mode's quick menu: passes requests on to /usr/lib/edge/control."""
import asyncio, json

async def ask(q):
    try:
        r, w = await asyncio.open_unix_connection("/run/edge-control.sock")
        try:
            w.write((json.dumps(q) + "\n").encode()); await w.drain()
            return json.loads(await asyncio.wait_for(r.readline(), 45))
        finally:
            w.close()
    except (OSError, ValueError, asyncio.TimeoutError) as e:
        return {"ok": False, "error": f"the settings service does not answer ({e})"}

class Plugin:
    async def get(self):
        return await ask({"op": "get"})

    async def set(self, key, value):
        return await ask({"op": "set", "key": key, "value": value})
