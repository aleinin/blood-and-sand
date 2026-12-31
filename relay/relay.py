#!/usr/bin/env python3
"""Blood and Sand relay. Passes messages between a host and up to three friends who have the room code.

It stores nothing and knows nothing about the game. Python 3.9+, standard library only.
Frame: 4-byte big-endian length, then body. The first body each way is JSON. After that:
  client -> relay: 1 byte target (0 = everyone, 255 = keepalive) + payload
  relay -> client: 1 byte sender (0 = the relay itself, JSON payload) + payload
"""
import argparse
import asyncio
import json
import secrets
import struct
import time

LETTERS = "ABCDEFGHJKMNPQRSTUVWXYZ"
MAX_FRAME = 32 * 1024
MAX_BACKLOG = 512 * 1024
MAX_BYTES_PER_SECOND = 768 * 1024
MAX_ROOMS = 25
MAX_CONNECTIONS = 100
MAX_PER_ADDRESS = 12
MAX_PLAYERS = 4
MAX_BAD_CODES = 20  # per address per minute
IDLE_SECONDS = 30

rooms = {}
addresses = {}
bad_codes = {}
delay = 0.0


class Peer:
    def __init__(self, reader, writer):
        self.reader, self.writer = reader, writer
        self.id = 0
        self.room = None

    def send(self, body):
        if self.writer.is_closing():
            return
        if self.writer.transport.get_write_buffer_size() > MAX_BACKLOG:
            self.writer.transport.abort()  # too slow to keep up
            return
        self.writer.write(struct.pack(">I", len(body)) + body)

    def later(self, body):
        if delay:
            asyncio.get_running_loop().call_later(delay, self.send, body)
        else:
            self.send(body)

    def tell(self, **message):
        self.send(b"\0" + json.dumps(message).encode())

    async def read(self, limit=MAX_FRAME, timeout=IDLE_SECONDS):
        async def frame():
            size = struct.unpack(">I", await self.reader.readexactly(4))[0]
            if not 0 < size <= limit:
                raise ValueError("bad frame size")
            return await self.reader.readexactly(size)
        return await asyncio.wait_for(frame(), timeout)


class Room:
    def __init__(self, code):
        self.code = code
        self.peers = {}
        self.next_id = 1

    def add(self, peer):
        peer.id, peer.room = self.next_id, self
        self.next_id += 1
        self.peers[peer.id] = peer


def enter(peer, hello, address):
    """Returns an error message, or None once the peer is in a room."""
    if hello.get("op") == "host":
        if len(rooms) >= MAX_ROOMS:
            return "The server is full. Try again later."
        code = "".join(secrets.choice(LETTERS) for _ in range(5))
        while code in rooms:
            code = "".join(secrets.choice(LETTERS) for _ in range(5))
        rooms[code] = Room(code)
        rooms[code].add(peer)
        return None
    if hello.get("op") != "join":
        return "Unknown request."
    now = time.monotonic()
    tries = [t for t in bad_codes.get(address, []) if now - t < 60]
    if len(tries) >= MAX_BAD_CODES:
        return "Too many wrong codes. Wait a minute."
    room = rooms.get(str(hello.get("code", "")).upper()[:8])
    if room is None:
        bad_codes[address] = tries + [now]
        return "No game with that code."
    if len(room.peers) >= MAX_PLAYERS or room.next_id > 200:
        return "That game is full."
    room.add(peer)
    return None


async def serve(reader, writer):
    address = (writer.get_extra_info("peername") or ("?",))[0]
    peer = Peer(reader, writer)
    if sum(addresses.values()) >= MAX_CONNECTIONS or addresses.get(address, 0) >= MAX_PER_ADDRESS:
        writer.close()
        return
    addresses[address] = addresses.get(address, 0) + 1
    try:
        hello = json.loads(await peer.read(limit=1024, timeout=5))
        error = enter(peer, hello if isinstance(hello, dict) else {}, address)
        if error:
            peer.tell(error=error)
            await writer.drain()
            return
        room = peer.room
        peer.tell(code=room.code, id=peer.id)
        if peer.id != 1:
            room.peers[1].tell(joined=peer.id)
        second, used = int(time.monotonic()), 0
        while True:
            body = await peer.read()
            now = int(time.monotonic())
            if now != second:
                second, used = now, 0
            used += len(body)
            if used > MAX_BYTES_PER_SECOND:
                return
            target = body[0]
            if target == 255:
                continue
            message = bytes([peer.id]) + body[1:]
            if peer.id != 1:
                room.peers[1].later(message)
            elif target == 0:
                for other in list(room.peers.values()):
                    if other is not peer:
                        other.later(message)
            elif target in room.peers and target != 1:
                room.peers[target].later(message)
    except (asyncio.TimeoutError, asyncio.IncompleteReadError, ConnectionError, ValueError, KeyError, OSError):
        pass
    finally:
        addresses[address] -= 1
        if not addresses[address]:
            del addresses[address]
        leave(peer)
        writer.close()


def leave(peer):
    room = peer.room
    if room is None:
        return
    room.peers.pop(peer.id, None)
    if peer.id == 1:
        rooms.pop(room.code, None)
        for other in list(room.peers.values()):
            other.tell(closed="The host left the game.")
            other.writer.close()
    elif 1 in room.peers:
        room.peers[1].tell(left=peer.id)


async def tidy():
    while True:
        await asyncio.sleep(60)
        now = time.monotonic()
        for address in [a for a, t in bad_codes.items() if now - t[-1] > 60]:
            del bad_codes[address]


async def main():
    global delay
    options = argparse.ArgumentParser()
    options.add_argument("--port", type=int, default=7777)
    options.add_argument("--bind", default="0.0.0.0")
    options.add_argument("--delay-ms", type=float, default=0, help="testing only: added to every forwarded message")
    args = options.parse_args()
    delay = args.delay_ms / 1000
    server = await asyncio.start_server(serve, args.bind, args.port)
    print(f"relay listening on {args.bind}:{args.port}", flush=True)
    keep = asyncio.ensure_future(tidy())  # noqa: F841 (hold a reference)
    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        pass
