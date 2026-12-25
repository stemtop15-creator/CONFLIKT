// CONFLICT relay server: lets players on different networks play together.
// The host's game still runs the match; this server only forwards packets
// between the host and its friends inside a room identified by a short code.
//
// Control messages are JSON text frames; game data are binary frames:
//   [int32 LE peer id][uint8 channel][uint8 mode][payload...]
// Client -> server: id = target peer.  Server -> client: id = sender peer.
"use strict";
const http = require("http");
const { WebSocketServer } = require("ws");

const PORT = process.env.PORT || 8090;
const MAX_PLAYERS = 10;
const MAX_ROOMS = 500;
const CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const rooms = new Map(); // code -> room

function roomList() {
  const out = [];
  for (const r of rooms.values()) {
    if (!r.public) continue;
    out.push({ code: r.code, name: r.name, players: r.clients.size + 1, max: MAX_PLAYERS,
               mode: r.info.mode || "", map: r.info.map || "", state: r.info.state || "lobby", ver: r.ver });
  }
  return out.slice(0, 50);
}

const server = http.createServer((req, res) => {
  res.setHeader("Access-Control-Allow-Origin", "*");
  if (req.url.startsWith("/rooms")) {
    res.setHeader("Content-Type", "application/json");
    res.end(JSON.stringify({ rooms: roomList() }));
    return;
  }
  res.setHeader("Content-Type", "text/plain");
  res.end(`CONFLICT relay OK. Rooms: ${rooms.size}\n`);
});

const wss = new WebSocketServer({ server, maxPayload: 8 * 1024 * 1024 });

function send(ws, obj) {
  if (ws.readyState === 1) ws.send(JSON.stringify(obj));
}

function newCode() {
  for (let tries = 0; tries < 100; tries++) {
    let c = "";
    for (let i = 0; i < 5; i++) c += CODE_CHARS[Math.floor(Math.random() * CODE_CHARS.length)];
    if (!rooms.has(c)) return c;
  }
  return null;
}

function closeRoom(room, reason) {
  rooms.delete(room.code);
  for (const [, c] of room.clients) {
    send(c, { op: "peer_disconnected", id: 1, reason });
    c.room = null;
    c.close(4000, "host left");
  }
  room.clients.clear();
}

wss.on("connection", (ws) => {
  ws.isAlive = true;
  ws.room = null;
  ws.pid = 0;
  ws.on("pong", () => { ws.isAlive = true; });

  ws.on("message", (data, isBinary) => {
    // One bad message must never take down every room.
    try {
      if (isBinary) {
        const room = ws.room;
        if (!room || data.length < 6) return;
        if (ws.pid === 1) {
          const target = data.readInt32LE(0);
          data.writeInt32LE(1, 0);
          if (target > 1) {
            const c = room.clients.get(target);
            if (c && c.readyState === 1) c.send(data, { binary: true });
          } else {
            for (const [id, c] of room.clients) {
              if (target < 0 && id === -target) continue;
              if (c.readyState === 1) c.send(data, { binary: true });
            }
          }
        } else {
          data.writeInt32LE(ws.pid, 0);
          if (room.host.readyState === 1) room.host.send(data, { binary: true });
        }
        return;
      }
      let msg;
      try { msg = JSON.parse(data.toString()); } catch (e) { return; }
      if (!msg || typeof msg !== "object") return; // "null", numbers and strings are not messages
      switch (msg.op) {
        case "list":
          send(ws, { op: "rooms", rooms: roomList() });
          break;
        case "host": {
          if (ws.room) return send(ws, { op: "error", msg: "Already in a room." });
          if (rooms.size >= MAX_ROOMS) return send(ws, { op: "error", msg: "Server is full, try again later." });
          const code = newCode();
          if (!code) return send(ws, { op: "error", msg: "Server is busy, try again." });
          const room = { code, host: ws, clients: new Map(), nextId: 2, name: String(msg.name || "Player").slice(0, 16),
                         info: msg.info || {}, ver: String(msg.ver || ""), public: msg.public !== false };
          rooms.set(code, room);
          ws.room = room;
          ws.pid = 1;
          send(ws, { op: "hosted", code, id: 1 });
          break;
        }
        case "join": {
          if (ws.room) return send(ws, { op: "error", msg: "Already in a room." });
          const code = String(msg.code || "").trim().toUpperCase();
          const room = rooms.get(code);
          if (!room) return send(ws, { op: "error", msg: "Room not found. Check the code." });
          if (room.ver && msg.ver && room.ver !== String(msg.ver))
            return send(ws, { op: "error", msg: "Different game version. Both players need the latest version." });
          if (room.clients.size + 1 >= MAX_PLAYERS) return send(ws, { op: "error", msg: "Room is full." });
          if ((room.info.state || "lobby") !== "lobby") return send(ws, { op: "error", msg: "The match has already started. Wait for it to end." });
          const id = room.nextId++;
          room.clients.set(id, ws);
          ws.room = room;
          ws.pid = id;
          send(ws, { op: "joined", code, id });
          send(room.host, { op: "peer_connected", id });
          break;
        }
        case "update":
          if (ws.room && ws.pid === 1) {
            ws.room.info = msg.info || {};
            if (typeof msg.public === "boolean") ws.room.public = msg.public;
            if (msg.name) ws.room.name = String(msg.name).slice(0, 16);
          }
          break;
        case "kick":
          if (ws.room && ws.pid === 1) {
            const c = ws.room.clients.get(Number(msg.id));
            if (c) c.close(4001, "kicked");
          }
          break;
        case "ping":
          send(ws, { op: "pong", t: msg.t });
          break;
      }
    
    } catch (e) {
      console.error("bad message:", e.message);
    }
  });

  ws.on("close", () => {
    const room = ws.room;
    if (!room) return;
    if (ws.pid === 1) {
      closeRoom(room, "The host closed the game.");
    } else {
      room.clients.delete(ws.pid);
      send(room.host, { op: "peer_disconnected", id: ws.pid });
    }
    ws.room = null;
  });
  ws.on("error", () => {});
});

// Drop dead connections.
setInterval(() => {
  for (const ws of wss.clients) {
    if (!ws.isAlive) { ws.terminate(); continue; }
    ws.isAlive = false;
    ws.ping();
  }
}, 20000);

server.listen(PORT, () => console.log(`CONFLICT relay listening on ${PORT}`));
