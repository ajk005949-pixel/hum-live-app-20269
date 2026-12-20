import test from "node:test";
import assert from "node:assert/strict";
import {
  requestGuestSeat,
  decideGuestSeat,
  leaveGuestSeat,
} from "../src/guest-seat-service.js";

test("guest seat requests reject invalid room identifiers before Firestore access", async () => {
  await assert.rejects(
    requestGuestSeat({ uid: "guest-1", roomId: "../room", env: {}, accessToken: "token" }),
    /Invalid room ID/,
  );
  await assert.rejects(
    leaveGuestSeat({ uid: "guest-1", roomId: "", env: {}, accessToken: "token" }),
    /Invalid room ID/,
  );
});

test("host decision validates action and participant identifiers", async () => {
  await assert.rejects(
    decideGuestSeat({ uid: "host-1", roomId: "room-1", guestUid: "guest-1", decision: "maybe", env: {}, accessToken: "token" }),
    /Invalid guest decision/,
  );
  await assert.rejects(
    decideGuestSeat({ uid: "host-1", roomId: "room-1", guestUid: "", decision: "accept", env: {}, accessToken: "token" }),
    /Invalid guest decision/,
  );
});
