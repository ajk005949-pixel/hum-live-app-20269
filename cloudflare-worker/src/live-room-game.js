import { DurableObject } from "cloudflare:workers";

const GAME_IDS = new Set([
  "ludo",
  "carrom",
  "chess",
  "8_ball_pool",
  "dominoes",
  "snake",
]);

const json = (data, status = 200) => new Response(JSON.stringify(data), {
  status,
  headers: { "content-type": "application/json; charset=utf-8" },
});

/**
 * One strongly-consistent game lobby per live room.
 * The Worker verifies Firebase identity and live-room membership before
 * forwarding a WebSocket upgrade to this object.
 */
export class LiveRoomGame extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.ctx.blockConcurrencyWhile(async () => {
      this.ctx.storage.sql.exec(`
        CREATE TABLE IF NOT EXISTS game_session (
          room_id TEXT PRIMARY KEY,
          game_id TEXT NOT NULL,
          status TEXT NOT NULL,
          host_uid TEXT NOT NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        )
      `);
      this.ctx.storage.sql.exec(`
        CREATE TABLE IF NOT EXISTS game_players (
          uid TEXT PRIMARY KEY,
          display_name TEXT NOT NULL,
          joined_at INTEGER NOT NULL
        )
      `);
    });
  }

  async fetch(request) {
    if (request.headers.get("Upgrade")?.toLowerCase() !== "websocket") {
      return json({ error: "WebSocket upgrade required." }, 426);
    }
    const uid = request.headers.get("x-hum-uid") || "";
    const hostUid = request.headers.get("x-hum-host-uid") || "";
    const isHost = request.headers.get("x-hum-is-host") === "true";
    const roomId = request.headers.get("x-hum-room-id") || "";
    if (!uid || !roomId || (isHost && uid !== hostUid)) {
      return json({ error: "Live room identity is invalid." }, 403);
    }

    const pair = new WebSocketPair();
    const client = pair[0];
    const server = pair[1];
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ uid, hostUid, isHost, roomId });
    await this.#addPlayer(uid);
    server.send(JSON.stringify({ type: "snapshot", ...this.#snapshot() }));
    this.#broadcast({ type: "players", players: this.#players() });
    return new Response(null, { status: 101, webSocket: client });
  }

  async webSocketMessage(socket, rawMessage) {
    const identity = socket.deserializeAttachment() || {};
    let message;
    try {
      message = JSON.parse(String(rawMessage));
    } catch {
      socket.send(JSON.stringify({ type: "error", message: "Invalid message." }));
      return;
    }

    if (message.type === "start") {
      if (!identity.isHost || identity.uid !== identity.hostUid) {
        socket.send(JSON.stringify({ type: "error", message: "Only the live host can choose a game." }));
        return;
      }
      if (!GAME_IDS.has(message.gameId)) {
        socket.send(JSON.stringify({ type: "error", message: "Unsupported game." }));
        return;
      }
      const now = Date.now();
      this.ctx.storage.sql.exec(
        `INSERT INTO game_session (room_id, game_id, status, host_uid, created_at, updated_at)
         VALUES (?, ?, 'lobby', ?, ?, ?)
         ON CONFLICT(room_id) DO UPDATE SET
           game_id = excluded.game_id,
           status = 'lobby',
           host_uid = excluded.host_uid,
           created_at = excluded.created_at,
           updated_at = excluded.updated_at`,
        identity.roomId, message.gameId, identity.uid, now, now,
      );
      this.#broadcast({ type: "session", session: this.#snapshot() });
      return;
    }

    if (message.type === "leave") {
      this.ctx.storage.sql.exec("DELETE FROM game_players WHERE uid = ?", identity.uid);
      this.#broadcast({ type: "players", players: this.#players() });
      return;
    }

    socket.send(JSON.stringify({ type: "error", message: "Unsupported lobby action." }));
  }

  async webSocketClose(socket) {
    const identity = socket.deserializeAttachment() || {};
    if (identity.uid) {
      this.ctx.storage.sql.exec("DELETE FROM game_players WHERE uid = ?", identity.uid);
      this.#broadcast({ type: "players", players: this.#players() });
    }
  }

  async #addPlayer(uid) {
    const now = Date.now();
    this.ctx.storage.sql.exec(
      `INSERT INTO game_players (uid, display_name, joined_at)
       VALUES (?, ?, ?)
       ON CONFLICT(uid) DO UPDATE SET joined_at = excluded.joined_at`,
      uid, "Live participant", now,
    );
  }

  #players() {
    return this.ctx.storage.sql.exec(
      "SELECT uid, display_name AS displayName FROM game_players ORDER BY joined_at",
    ).toArray();
  }

  #snapshot() {
    const row = this.ctx.storage.sql.exec(
      "SELECT game_id AS gameId, status, host_uid AS hostUid, created_at AS createdAt FROM game_session LIMIT 1",
    ).toArray()[0] || null;
    return { session: row, players: this.#players() };
  }

  #broadcast(message) {
    const payload = JSON.stringify(message);
    for (const socket of this.ctx.getWebSockets()) {
      try { socket.send(payload); } catch { /* closed socket is removed by runtime */ }
    }
  }
}
