// Shroom Scramble's Cloudflare Worker. It talks to PlayFab for the game using
// PlayFab's secret key, which stays here (the Worker's secret PLAYFAB_SECRET)
// and is never in the game.
//
//   GET  /       Checks the key works. It also saves this Worker's address in
//                PlayFab's Title Data ("worker_url"), so the game knows where
//                to find it: open it once after every Deploy. And it turns on
//                PlayFab's item catalog and player inventories (Economy v2)
//                if they're off (PlayFab's website has no switch for it here).
//   POST /role   {ticket, pass}: puts a player's role on their PlayFab account
//                as a tag (OWNER, CO-OWNER, MODERATOR or CUSTOM-NAME), but only
//                if the role's stamp checks out, the same check the game does
//                (stamped by the owner, or by an OWNER the owner made, for that
//                player's ID). pass null: no role, so role tags come off.
//   POST /candy  {ticket, value}: the candy cane leaderboard. Saves this
//                player's candy canes (with their PlayFab name), then sends
//                back the top 10 of everyone. No value: just the top 10.
//                Kept in PlayFab's Title Internal Data ("candy_leaderboard",
//                the best 100).

const TITLE = "1A8E9A";
const API = `https://${TITLE}.playfabapi.com/`;
const ROLES = ["OWNER", "CO-OWNER", "MODERATOR"];
const ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ";
const LB_KEY = "candy_leaderboard";
const LB_KEEP = 100;
// the owner's ID, in pieces like the game has it
const PIECES = ["A18", "J16", "D12", "Y19", "U8", "H7", "H20", "Y4", "815", "Q1",
  "K10", "N6", "617", "G9", "214", "T3", "T2", "N13", "45", "911"];
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
};

function ownerId(env) {
  if (env.TEST_OWNER_ID) return env.TEST_OWNER_ID; // (only the self-test sets this)
  const spots = [];
  for (const p of PIECES) spots[parseInt(p.slice(1), 10) - 1] = p[0];
  return spots.join("");
}

function secret(env) {
  return String(env.PLAYFAB_SECRET || env.shroomBans || "").trim();
}

function json(o, status = 200) {
  return new Response(JSON.stringify(o), { status, headers: { "Content-Type": "application/json", ...CORS } });
}

// One call to PlayFab's server API.
async function pf(env, path, body) {
  const r = await fetch(API + path, {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-SecretKey": secret(env) },
    body: JSON.stringify(body),
  });
  const j = await r.json().catch(() => ({}));
  return { ok: r.ok, data: j.data || {}, error: j.errorMessage || j.error || "HTTP " + r.status };
}

// Turns on PlayFab's item catalog (and with it, player inventories), keeping
// the rest of its settings; adds a "cosmetic" content type if there's none.
// Catalog settings take the game's own (title) token, made from the secret key.
async function catalogOn(env) {
  const t = await fetch(API + "Authentication/GetEntityToken", {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-SecretKey": secret(env) },
    body: "{}",
  });
  const tj = await t.json().catch(() => ({}));
  const token = tj.data && tj.data.EntityToken;
  if (!t.ok || !token) return { on: false, problem: tj.errorMessage || tj.error || "no title token" };
  const call = async (path, body) => {
    const r = await fetch(API + path, {
      method: "POST",
      headers: { "Content-Type": "application/json", "X-EntityToken": token },
      body: JSON.stringify(body),
    });
    const j = await r.json().catch(() => ({}));
    return { ok: r.ok, data: j.data || {}, error: j.errorMessage || j.error || "HTTP " + r.status };
  };
  const got = await call("Catalog/GetCatalogConfig", {});
  if (!got.ok) return { on: false, problem: got.error };
  const config = got.data.Config || {};
  const types = (config.Catalog && config.Catalog.ContentTypes) || [];
  if (config.IsCatalogEnabled && types.length) return { on: true };
  config.IsCatalogEnabled = true;
  config.Catalog = { ...(config.Catalog || {}), ContentTypes: types.length ? types : ["cosmetic"] };
  const put = await call("Catalog/UpdateCatalogConfig", { Config: config });
  return put.ok ? { on: true } : { on: false, problem: put.error };
}

// ------------------------------------------------- the game's stamps
// The exact text the game stamps: keys in order, no spaces.
function norm(v) {
  if (Array.isArray(v)) return v.map(norm);
  if (v && typeof v === "object") {
    const o = {};
    for (const k of Object.keys(v).sort()) o[k] = norm(v[k]);
    return o;
  }
  return v;
}
const canon = (d) => JSON.stringify(norm(d));

// The player ID that goes with a stamp's public half.
async function idOf(pem) {
  const h = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(String(pem).trim())));
  let out = "";
  let acc = 0;
  let bits = 0;
  for (const b of h) {
    acc = ((acc << 8) | b) & 0xffff;
    bits += 8;
    while (bits >= 5 && out.length < 20) {
      bits -= 5;
      out += ALPHABET[(acc >> bits) & 31];
    }
    if (out.length >= 20) break;
  }
  return out;
}

// Was this text stamped by the stamp whose public half is pem? (RSA, SHA-256)
async function verify(pem, text, sigHex) {
  try {
    const b64 = String(pem).replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
    const der = Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
    const key = await crypto.subtle.importKey("spki", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
    const hex = String(sigHex);
    if (!/^([0-9a-f]{2})+$/i.test(hex)) return false;
    const sig = new Uint8Array(hex.match(/../g).map((x) => parseInt(x, 16)));
    return await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, sig, new TextEncoder().encode(text));
  } catch (e) {
    return false;
  }
}

// A role pass, checked like the game checks it: its body, or null.
async function checkPass(env, pk, holder) {
  if (!pk || typeof pk.p !== "object" || pk.p === null || Array.isArray(pk.p)) return null;
  const body = pk.p;
  if (!holder || String(body.id || "") !== holder) return null;
  const by = String(body.by || "");
  if ((await idOf(by)) !== ownerId(env) && !(await giverOk(env, body.proof, by))) return null;
  if (!(await verify(by, canon(body), String(pk.s || "")))) return null;
  const role = String(body.role || "");
  if (!ROLES.includes(role) && role !== "CUSTOM") return null;
  return body;
}

// The giver's own OWNER pass, stamped by the owner (not passed on again)?
async function giverOk(env, proof, by) {
  if (!proof || typeof proof.p !== "object" || proof.p === null) return false;
  if ("proof" in proof.p || proof.p.role !== "OWNER") return false;
  return (await checkPass(env, proof, await idOf(by))) !== null;
}

function clean(n) {
  let out = "";
  for (const ch of String(n || "").toUpperCase().slice(0, 14)) out += /[A-Z0-9]/.test(ch) ? ch : "_";
  return out;
}

// ------------------------------------------------------- the calls
async function health(request, env) {
  let works = false;
  let catalog = { on: false };
  if (secret(env)) {
    const r = await pf(env, "Server/SetTitleData", { Key: "worker_url", Value: new URL(request.url).origin });
    works = r.ok;
    if (works) catalog = await catalogOn(env);
  }
  const out = { worker: "shroom-scramble", key_works: works, game_knows_this_worker: works, catalog: catalog.on ? "on" : "off" };
  if (catalog.problem) out.catalog_problem = catalog.problem;
  return json(out);
}

// Who's asking (their PlayFab sign-in), or null.
async function signedIn(env, ticket) {
  const auth = await pf(env, "Server/AuthenticateSessionTicket", { SessionTicket: String(ticket || "") });
  const user = auth.data.UserInfo;
  if (!auth.ok || !user || auth.data.IsSessionTicketExpired) return null;
  return {
    pfid: user.PlayFabId,
    gameId: (user.CustomIdInfo && user.CustomIdInfo.CustomId) || "",
    name: (user.TitleInfo && user.TitleInfo.DisplayName) || "",
  };
}

async function role(request, env) {
  const b = await request.json().catch(() => ({}));
  const who = await signedIn(env, b.ticket);
  if (!who) return json({ ok: false, problem: "not signed in" }, 401);
  const pfid = who.pfid;
  const gameId = who.gameId;
  let tag = "";
  if (b.pass) {
    const body = await checkPass(env, b.pass, gameId);
    if (!body) return json({ ok: false, problem: "that role's stamp doesn't check out" }, 403);
    tag = body.role === "CUSTOM" ? "CUSTOM-" + clean(body.name) : body.role;
  }
  // only that role's tag on them ("title.1A8E9A.MODERATOR" -> "MODERATOR")
  const cur = await pf(env, "Server/GetPlayerTags", { PlayFabId: pfid });
  if (!cur.ok) return json({ ok: false, problem: cur.error }, 502);
  const have = (cur.data.Tags || []).map((t) => String(t).split(".").slice(2).join("."));
  for (const t of have) {
    if ((ROLES.includes(t) || t.startsWith("CUSTOM-")) && t !== tag) {
      await pf(env, "Server/RemovePlayerTag", { PlayFabId: pfid, TagName: t });
    }
  }
  if (tag && !have.includes(tag)) {
    const add = await pf(env, "Server/AddPlayerTag", { PlayFabId: pfid, TagName: tag });
    if (!add.ok) return json({ ok: false, problem: add.error }, 502);
  }
  return json({ ok: true, tag });
}

// The candy cane leaderboard: save their candy canes, send back the top 10.
async function candy(request, env) {
  const b = await request.json().catch(() => ({}));
  const who = await signedIn(env, b.ticket);
  if (!who) return json({ ok: false, problem: "not signed in" }, 401);
  const got = await pf(env, "Server/GetTitleInternalData", { Keys: [LB_KEY] });
  if (!got.ok) return json({ ok: false, problem: got.error }, 502);
  let board = {};
  try {
    board = JSON.parse((got.data.Data || {})[LB_KEY] || "{}") || {};
  } catch (e) {
    board = {};
  }
  const best = (o) => Object.entries(o).sort((x, y) => y[1][1] - x[1][1]);
  if (b.value !== undefined && b.value !== null) {
    const v = Math.max(0, Math.min(1e9, Math.floor(Number(b.value) || 0)));
    board[who.pfid] = [who.name || "?", v];
    board = Object.fromEntries(best(board).slice(0, LB_KEEP));
    const put = await pf(env, "Server/SetTitleInternalData", { Key: LB_KEY, Value: JSON.stringify(board) });
    if (!put.ok) return json({ ok: false, problem: put.error }, 502);
  }
  const top = best(board).slice(0, 10).map(([id, e]) => ({ name: e[0], value: e[1], me: id === who.pfid }));
  return json({ ok: true, top });
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") return new Response(null, { headers: CORS });
    const path = new URL(request.url).pathname;
    try {
      if (request.method === "POST" && path === "/role") return await role(request, env);
      if (request.method === "POST" && path === "/candy") return await candy(request, env);
      if (request.method === "GET" && path === "/") return await health(request, env);
      return json({ ok: false, problem: "nothing here" }, 404);
    } catch (e) {
      return json({ ok: false, problem: "worker error" }, 500);
    }
  },
};
