import test from "node:test";
import assert from "node:assert/strict";
import {
  APPROVED_DISCOVER_GAMES,
  seedApprovedDiscoverGames,
} from "../src/discover-game-seed-service.js";

const env = { FIREBASE_PROJECT_ID: "hum-live-test" };
const missing = () => Object.assign(new Error("missing"), { status: 404 });

test("seeds exactly six approved game catalog records with Discover-compatible fields", async () => {
  const stored = new Map();
  const result = await seedApprovedDiscoverGames({
    env,
    accessToken: "admin-token",
    now: () => "2026-12-21T05:00:00.000Z",
    getDocument: async (_env, _token, path) => {
      if (!stored.has(path)) throw missing();
      return stored.get(path);
    },
    createDocument: async (_env, _token, collection, id, fields) => {
      assert.equal(collection, "discover_posts");
      stored.set(`${collection}/${id}`, { fields });
    },
  });

  assert.deepEqual(APPROVED_DISCOVER_GAMES.map(game => game.gameName), [
    "Ludo", "Carrom", "Chess", "8 Ball Pool", "Dominoes", "Snake",
  ]);
  assert.equal(APPROVED_DISCOVER_GAMES.length, 6);
  assert.equal(result.total, 6);
  assert.equal(result.seeded.length, 6);
  assert.deepEqual(result.alreadyPresent, []);
  for (const game of APPROVED_DISCOVER_GAMES) {
    const fields = stored.get(`discover_posts/${game.id}`).fields;
    assert.equal(fields.category.stringValue, "gaming");
    assert.equal(fields.mediaType.stringValue, "game");
    assert.equal(fields.gameId.stringValue, game.gameId);
    assert.equal(fields.gameName.stringValue, game.gameName);
    assert.equal(fields.isPublished.booleanValue, true);
    assert.equal(fields.gameTrendingScore.integerValue, "0");
    assert.equal(fields.createdAt.timestampValue, "2026-12-21T05:00:00.000Z");
    assert.equal("gameCoverUrl" in fields, false);
    assert.equal("thumbnailUrl" in fields, false);
  }
});

test("repeat seed is idempotent and does not overwrite existing documents", async () => {
  const stored = new Map();
  let writes = 0;
  const getDocument = async (_env, _token, path) => {
    if (!stored.has(path)) throw missing();
    return stored.get(path);
  };
  const createDocument = async (_env, _token, collection, id, fields) => {
    writes += 1;
    stored.set(`${collection}/${id}`, { fields });
  };
  const options = { env, accessToken: "admin-token", getDocument, createDocument };
  const first = await seedApprovedDiscoverGames(options);
  const second = await seedApprovedDiscoverGames(options);
  assert.equal(first.seeded.length, 6);
  assert.equal(second.seeded.length, 0);
  assert.equal(second.alreadyPresent.length, 6);
  assert.equal(writes, 6);
});

test("does not overwrite a conflicting existing game record", async () => {
  const conflict = {
    fields: {
      category: { stringValue: "hot" },
      mediaType: { stringValue: "video" },
      gameId: { stringValue: "wrong" },
      gameName: { stringValue: "Wrong record" },
      isPublished: { booleanValue: true },
    },
  };
  await assert.rejects(
    seedApprovedDiscoverGames({
      env,
      accessToken: "admin-token",
      getDocument: async () => conflict,
      createDocument: async () => assert.fail("must not write"),
    }),
    error => error.status === 409 && /requires review/.test(error.message),
  );
});

test("requires configured project and privileged token", async () => {
  await assert.rejects(
    seedApprovedDiscoverGames({ env, accessToken: "" }),
    /admin access token/,
  );
});
