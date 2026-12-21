import {
  createFirestoreDocument,
  getFirestoreDocument,
} from "./firestore-admin.js";

export const APPROVED_DISCOVER_GAMES = Object.freeze([
  { id: "hum_game_pubg_mobile", gameId: "pubg_mobile", gameName: "PUBG Mobile" },
  { id: "hum_game_free_fire", gameId: "free_fire", gameName: "Free Fire" },
  { id: "hum_game_roblox", gameId: "roblox", gameName: "Roblox" },
  { id: "hum_game_ludo_star", gameId: "ludo_star", gameName: "Ludo STAR" },
  { id: "hum_game_yalla_ludo", gameId: "yalla_ludo", gameName: "Yalla Ludo" },
  { id: "hum_game_8_ball_pool", gameId: "8_ball_pool", gameName: "8 Ball Pool" },
]);

function matchesApprovedGame(document, game) {
  const fields = document?.fields || {};
  return fields.category?.stringValue === "gaming" &&
    fields.mediaType?.stringValue === "game" &&
    fields.gameId?.stringValue === game.gameId &&
    fields.gameName?.stringValue === game.gameName &&
    fields.isPublished?.booleanValue === true;
}

/**
 * Seed only the six owner-approved catalog entries.
 * Stable document IDs and create-only writes make repeat runs idempotent.
 * Existing records are never overwritten; mismatches stop for manual review.
 */
export async function seedApprovedDiscoverGames({
  env,
  accessToken,
  now = () => new Date().toISOString(),
  getDocument = getFirestoreDocument,
  createDocument = createFirestoreDocument,
}) {
  if (!env?.FIREBASE_PROJECT_ID || typeof accessToken !== "string" || !accessToken) {
    throw new TypeError("A configured Firebase project and admin access token are required.");
  }

  const seeded = [];
  const alreadyPresent = [];
  for (const game of APPROVED_DISCOVER_GAMES) {
    const path = `discover_posts/${game.id}`;
    let existing = null;
    try {
      existing = await getDocument(env, accessToken, path);
    } catch (error) {
      if (error.status !== 404) throw error;
    }

    if (existing) {
      if (!matchesApprovedGame(existing, game)) {
        const error = new Error(`Existing Discover game record requires review: ${game.id}`);
        error.status = 409;
        throw error;
      }
      alreadyPresent.push(game.gameName);
      continue;
    }

    const timestamp = now();
    const fields = {
      category: { stringValue: "gaming" },
      mediaType: { stringValue: "game" },
      gameId: { stringValue: game.gameId },
      gameName: { stringValue: game.gameName },
      creatorName: { stringValue: "HUM LIVE Games" },
      caption: { stringValue: "Explore game content and clips from the HUM LIVE community." },
      isPublished: { booleanValue: true },
      gameTrendingScore: { integerValue: "0" },
      createdAt: { timestampValue: timestamp },
      updatedAt: { timestampValue: timestamp },
    };

    try {
      await createDocument(env, accessToken, "discover_posts", game.id, fields);
      seeded.push(game.gameName);
    } catch (error) {
      // A concurrent run may have created the same stable document.
      if (error.status !== 409) throw error;
      const racedDocument = await getDocument(env, accessToken, path);
      if (!matchesApprovedGame(racedDocument, game)) throw error;
      alreadyPresent.push(game.gameName);
    }
  }

  return {
    seeded,
    alreadyPresent,
    total: APPROVED_DISCOVER_GAMES.length,
  };
}
