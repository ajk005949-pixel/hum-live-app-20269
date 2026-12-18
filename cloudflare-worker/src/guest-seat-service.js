import {
  abortFirestoreTransaction,
  batchGetFirestoreDocuments,
  beginFirestoreTransaction,
  commitFirestoreTransaction,
  getFirestoreAccessToken,
} from "./firestore-admin.js";

function docName(projectId, collection, id) {
  if (!/^[A-Za-z0-9_-]{1,150}$/.test(id)) throw new TypeError("Invalid document ID.");
  return `projects/${projectId}/databases/(default)/documents/${collection}/${id}`;
}
function decode(v) {
  if (!v || typeof v !== "object") return null;
  if ("stringValue" in v) return v.stringValue;
  if ("booleanValue" in v) return v.booleanValue;
  if ("integerValue" in v) return Number(v.integerValue);
  if ("timestampValue" in v) return v.timestampValue;
  if ("nullValue" in v) return null;
  if ("mapValue" in v) return Object.fromEntries(Object.entries(v.mapValue.fields || {}).map(([k,x])=>[k,decode(x)]));
  if ("arrayValue" in v) return (v.arrayValue.values || []).map(decode);
  return null;
}
function decodeDoc(d) {
  return d ? Object.fromEntries(Object.entries(d.fields || {}).map(([k,v])=>[k,decode(v)])) : null;
}
function encode(v) {
  if (v === null || v === undefined) return {nullValue:null};
  if (typeof v === "string") return {stringValue:v};
  if (typeof v === "boolean") return {booleanValue:v};
  if (typeof v === "number" && Number.isSafeInteger(v)) return {integerValue:String(v)};
  if (Array.isArray(v)) return {arrayValue:{values:v.map(encode)}};
  if (typeof v === "object") return {mapValue:{fields:Object.fromEntries(Object.entries(v).map(([k,x])=>[k,encode(x)]))}};
  throw new TypeError("Unsupported Firestore value.");
}
function fields(v) { return Object.fromEntries(Object.entries(v).map(([k,x])=>[k,encode(x)])); }
function mapDocs(rows) {
  const m=new Map();
  for (const row of rows) {
    if (row?.found?.name) m.set(row.found.name,row.found);
    else if (row?.missing) m.set(row.missing,null);
  }
  return m;
}
async function read(env, token, names, transaction) {
  const url=`https://firestore.googleapis.com/v1/projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents:batchGet`;
  const response=await fetch(url,{method:"POST",headers:{authorization:`Bearer ${token}`,"content-type":"application/json"},body:JSON.stringify({documents:names,transaction})});
  if(!response.ok) { const e=new Error("Firestore read failed."); e.status=response.status; throw e; }
  const raw=await response.text();
  return mapDocs(raw.trim()?raw.split("\n").filter(Boolean).map(x=>JSON.parse(x)):[]);
}
function writeUpdate(name, value, exists, mask) {
  return {update:{name,fields:fields(value)},updateMask:{fieldPaths:mask || Object.keys(value)},currentDocument:{exists}};
}
function writeCreate(name,value) {
  return {update:{name,fields:fields(value)},currentDocument:{exists:false}};
}
async function hash(s) {
  const b=await crypto.subtle.digest("SHA-256",new TextEncoder().encode(s));
  return Array.from(new Uint8Array(b),x=>x.toString(16).padStart(2,"0")).join("");
}
function validUid(v,label) {
  if(typeof v!=="string" || !/^[A-Za-z0-9_-]{1,128}$/.test(v)) throw new TypeError(`${label} is invalid.`);
  return v;
}
async function transact(env, fn) {
  const token=await getFirestoreAccessToken(env);
  const started=await beginFirestoreTransaction(env,token);
  if(!started?.transaction) throw new Error("Could not start Firestore transaction.");
  try {
    const result=await fn(token,started.transaction);
    return result;
  } catch(e) {
    await abortFirestoreTransaction(env,token,started.transaction).catch(()=>{});
    throw e;
  }
}
export async function inviteGuestToSeat({hostUid,roomId,guestUid,seatNumber,env}) {
  const host=validUid(hostUid,"hostUid"), guest=validUid(guestUid,"guestUid"), room=validUid(roomId,"roomId");
  if(host===guest) throw Object.assign(new Error("Host cannot invite themselves."),{status:400});
  if(!Number.isInteger(seatNumber)||seatNumber<1||seatNumber>6) throw new TypeError("seatNumber must be from 1 to 6.");
  if(!env.FIREBASE_SERVICE_ACCOUNT_JSON) throw new Error("Guest seat backend is not configured.");
  const inviteId=await hash(`${room}:${guest}:${seatNumber}`);
  const roomPath=docName(env.FIREBASE_PROJECT_ID,"live_rooms",room);
  const invitePath=docName(env.FIREBASE_PROJECT_ID,"live_room_invitations",inviteId);
  return transact(env,async(token,tx)=>{
    const docs=await read(env,token,[roomPath,invitePath],tx);
    const roomDoc=docs.get(roomPath), existing=docs.get(invitePath);
    if(!roomDoc) throw Object.assign(new Error("Room not found."),{status:404});
    const data=decodeDoc(roomDoc), seats=data.seats||{};
    if(data.status!=="live"||data.hostUid!==host) throw Object.assign(new Error("Only the active room host can invite guests."),{status:403});
    const seat=seats[`seat${seatNumber}`];
    if(!seat || seat.uid) throw Object.assign(new Error("That guest seat is occupied or unavailable."),{status:409});
    if(existing && decodeDoc(existing).status==="pending") throw Object.assign(new Error("An invitation is already pending for this guest and seat."),{status:409});
    const now=new Date().toISOString();
    const invitation={roomId:room,hostUid:host,guestUid:guest,seatNumber,status:"pending",createdAt:now};
    const writes=[existing
      ? writeUpdate(invitePath,invitation,true)
      : writeCreate(invitePath,invitation)];
    await commitFirestoreTransaction(env,token,tx,writes);
    return {ok:true,invitationId:inviteId,status:"pending",seatNumber};
  });
}
export async function respondToGuestInvitation({guestUid,roomId,invitationId,accept,env}) {
  const guest=validUid(guestUid,"guestUid"), room=validUid(roomId,"roomId"), invite=validUid(invitationId,"invitationId");
  if(typeof accept!=="boolean") throw new TypeError("accept must be true or false.");
  if(!env.FIREBASE_SERVICE_ACCOUNT_JSON) throw new Error("Guest seat backend is not configured.");
  const roomPath=docName(env.FIREBASE_PROJECT_ID,"live_rooms",room);
  const invitePath=docName(env.FIREBASE_PROJECT_ID,"live_room_invitations",invite);
  const userPath=docName(env.FIREBASE_PROJECT_ID,"users",guest);
  return transact(env,async(token,tx)=>{
    const docs=await read(env,token,[roomPath,invitePath,userPath],tx);
    const roomDoc=docs.get(roomPath), inviteDoc=docs.get(invitePath);
    if(!roomDoc||!inviteDoc) throw Object.assign(new Error("Invitation or room not found."),{status:404});
    const r=decodeDoc(roomDoc), inv=decodeDoc(inviteDoc);
    if(inv.roomId!==room||inv.guestUid!==guest||inv.status!=="pending") throw Object.assign(new Error("Invitation is not valid or is no longer pending."),{status:403});
    if(r.status!=="live") throw Object.assign(new Error("Live room has ended."),{status:409});
    const now=new Date().toISOString();
    if(!accept) {
      await commitFirestoreTransaction(env,token,tx,[writeUpdate(invitePath,{...inv,status:"declined",respondedAt:now},true)]);
      return {ok:true,status:"declined"};
    }
    const seats={...(r.seats||{})}, key=`seat${inv.seatNumber}`, seat=seats[key];
    if(!seat || seat.uid) throw Object.assign(new Error("This seat has already been taken."),{status:409});
    if(Object.values(seats).some((current)=>current && current.uid===guest)) {
      throw Object.assign(new Error("You already occupy a guest seat in this room."),{status:409});
    }
    const user=decodeDoc(docs.get(userPath))||{};
    seats[key]={uid:guest,name:String(user.name||user.displayName||"HUM LIVE Guest").slice(0,80)};
    await commitFirestoreTransaction(env,token,tx,[
      writeUpdate(roomPath,{seats},true,["seats"]),
      writeUpdate(invitePath,{...inv,status:"accepted",respondedAt:now},true),
    ]);
    return {ok:true,status:"accepted",seatNumber:inv.seatNumber};
  });
}
export async function removeGuestFromSeat({hostUid,roomId,seatNumber,env}) {
  const host=validUid(hostUid,"hostUid"), room=validUid(roomId,"roomId");
  if(!Number.isInteger(seatNumber)||seatNumber<1||seatNumber>6) throw new TypeError("seatNumber must be from 1 to 6.");
  const roomPath=docName(env.FIREBASE_PROJECT_ID,"live_rooms",room);
  return transact(env,async(token,tx)=>{
    const docs=await read(env,token,[roomPath],tx), doc=docs.get(roomPath);
    if(!doc) throw Object.assign(new Error("Room not found."),{status:404});
    const data=decodeDoc(doc);
    if(data.hostUid!==host) throw Object.assign(new Error("Only the host can remove guests."),{status:403});
    const seats={...(data.seats||{})}, key=`seat${seatNumber}`;
    if(!seats[key]) throw new TypeError("Seat does not exist.");
    seats[key]={uid:null,name:null};
    await commitFirestoreTransaction(env,token,tx,[writeUpdate(roomPath,{seats},true,["seats"])]);
    return {ok:true,seatNumber,cleared:true};
  });
}


export async function listGuestInvitations({ guestUid, roomId, env }) {
  const guest = validUid(guestUid, "guestUid");
  const room = validUid(roomId, "roomId");
  if (!env.FIREBASE_SERVICE_ACCOUNT_JSON) throw new Error("Guest seat backend is not configured.");
  const token = await getFirestoreAccessToken(env);
  const url = `https://firestore.googleapis.com/v1/projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents:runQuery`;
  const body = {
    structuredQuery: {
      from: [{ collectionId: "live_room_invitations" }],
      where: {
        compositeFilter: {
          op: "AND",
          filters: [
            { fieldFilter: { field: { fieldPath: "guestUid" }, op: "EQUAL", value: { stringValue: guest } } },
            { fieldFilter: { field: { fieldPath: "roomId" }, op: "EQUAL", value: { stringValue: room } } },
            { fieldFilter: { field: { fieldPath: "status" }, op: "EQUAL", value: { stringValue: "pending" } } },
          ],
        },
      },
      limit: 20,
    },
  };
  const response = await fetch(url, {
    method: "POST",
    headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!response.ok) {
    const error = new Error("Could not load guest invitations.");
    error.status = response.status;
    throw error;
  }
  const rows = await response.json();
  return (Array.isArray(rows) ? rows : [])
    .filter((row) => row.document?.name)
    .map((row) => ({
      id: row.document.name.split("/").pop(),
      ...decodeDoc(row.document),
    }));
}


export async function leaveGuestSeat({ guestUid, roomId, env }) {
  const guest = validUid(guestUid, "guestUid");
  const room = validUid(roomId, "roomId");
  const roomPath = docName(env.FIREBASE_PROJECT_ID, "live_rooms", room);
  return transact(env, async (token, tx) => {
    const docs = await read(env, token, [roomPath], tx);
    const document = docs.get(roomPath);
    if (!document) return { ok: true, cleared: false };
    const data = decodeDoc(document);
    const seats = { ...(data.seats || {}) };
    let clearedSeat = null;
    for (let i = 1; i <= 6; i++) {
      const key = `seat${i}`;
      if (seats[key]?.uid === guest) {
        seats[key] = { uid: null, name: null };
        clearedSeat = i;
        break;
      }
    }
    if (clearedSeat === null) return { ok: true, cleared: false };
    await commitFirestoreTransaction(env, token, tx, [
      writeUpdate(roomPath, { seats }, true, ["seats"]),
    ]);
    return { ok: true, cleared: true, seatNumber: clearedSeat };
  });
}
