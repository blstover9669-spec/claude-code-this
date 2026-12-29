// Shroom Scramble's Cloudflare Worker. It talks to PlayFab for the game using
// PlayFab's secret key, which stays here (the Worker's secret PLAYFAB_SECRET)
// and is never in the game.
//
//   GET  /       Checks the key works. It also saves this Worker's address in
//                PlayFab's Title Data ("worker_url"), so the game knows where
//                to find it: open it once after every Deploy.
//   POST /role   {ticket, pass}: puts a player's role on their PlayFab account
//                as a tag (OWNER, CO-OWNER, MODERATOR or CUSTOM-NAME), but only
//                if the role's stamp checks out, the same check the game does
//                (stamped by the owner, or by an OWNER the owner made, for that
//                player's ID). pass null: no role, so role tags come off.
//                (V2.6.1: the owner's new headset counts as the owner too.
//                V2.8.0: PICKLES is an owner too. V2.9.0: DEVELOPER and
//                CO-DEVELOPER count only when the developer stamped them;
//                JUNIOR-DEVELOPER, V2.8.0's name for CO-DEVELOPER, too.)
//   POST /candy  {ticket, value, color}: the candy cane leaderboard. Saves this
//                player's candy canes (with their PlayFab name), then sends
//                back the top 10 of everyone. No value: just the top 10.
//                Kept in PlayFab's Title Internal Data ("candy_leaderboard",
//                the best 100). It also writes them on the list of players
//                ("player_roster": name, color, first sign-in, ban), which
//                every game since V1.3.1 calls after signing in.
//   POST /players {ticket, pass?}: that list, for the owner only (the owner's
//                SIGNED IN board in the mod vents): every player, even
//                offline. (V2.9.0: and DEVELOPERs and CO-DEVELOPERs, whose
//                pass, stamped by the developer, comes along.)
//   POST /ban    {ticket, pass?, target, hours | unban}: the owner bans a
//                player's PlayFab account for that many hours (from the game's
//                BAN menu: typed like 7d or 2h 30m), or lifts it (UNBAN). A
//                banned player's game can't sign in, and closes. (3.0.0: only
//                the owner bans; the owner, DEVELOPERs and CO-DEVELOPERs
//                UNBAN, which lifts the game's own ban too: see /myban.)
//   POST /myban  {ticket, until, at}: (3.0.0) a player's game tells its own
//                ban (the owner's BAN from a name tag, kept in their game;
//                until 0: none). It goes on the list, so the SIGNED IN board
//                shows it with UNBAN, and back comes when the owner or a
//                DEVELOPER last pressed UNBAN for them ("unbanned"): a ban
//                made before that is gone in their game too.
//   GUS, the owner's own chatbot (4.2.0; the Worker's secret CHATBOT_KEY, which
//   GUS.cmd on the owner's PC makes with /key):
//   POST /bot/online {url}, /bot/offline: his PC says where he is (the address
//                of its Cloudflare tunnel). Only with the key.
//   POST /bot/hello, /bot/talk: from the game in the Testing place, with the
//                sign-in ticket in X-Ticket: for the owner only. What was said
//                goes on to the PC (with the key), and his answer back. Nothing
//                of it is kept here.
//
// 3.0.0 (the game's build 77): every role stamped before ROLES_RESET_AT
// stopped counting, and PICKLES wasn't an owner. 3.0.1 (build 80): PICKLES
// is an owner again (the SIGNED IN board, UNBAN), but only the owner's own
// headsets ban. 3.0.2 (build 81): PICKLES bans too.

// (4.0.0, for patch 2) the new PlayFab: everything starts empty in it. Builds up
// to 104 use the old one, so their leaderboard and role tags are off now.
const TITLE = "191F6D";
const API = `https://${TITLE}.playfabapi.com/`;
const ROLES = ["OWNER", "CO-OWNER", "MODERATOR", "DEVELOPER", "CO-DEVELOPER", "JUNIOR-DEVELOPER"];
// (3.0.0) the roles reset: passes stamped before this (seconds, internet
// time) don't count, whoever stamped them (the same as the game)
const ROLES_RESET_AT = 1797632880;
// (V2.9.0) the roles only the developer gives
const DEV_ROLES = ["DEVELOPER", "CO-DEVELOPER", "JUNIOR-DEVELOPER"];
const ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ";
const LB_KEY = "candy_leaderboard";
const LB_KEEP = 100;
const ROSTER_KEY = "player_roster";
const ROSTER_KEEP = 2000;
// the owner's IDs, in pieces like the game has them: the owner's first
// headset's, and (since V2.5.3) the owner's new one's. Both are the owner.
const PIECES = ["A18", "J16", "D12", "Y19", "U8", "H7", "H20", "Y4", "815", "Q1",
  "K10", "N6", "617", "G9", "214", "T3", "T2", "N13", "45", "911"];
const PIECES_NEW = ["Z15", "Z13", "R7", "Z5", "R1", "K19", "M3", "P17", "B6", "C14",
  "410", "28", "S18", "N11", "G20", "M2", "E9", "X16", "612", "S4"];
// (V2.8.0; out in 3.0.0, back in 3.0.1) PICKLES is an owner too: his ID, in
// pieces the same way
const PIECES_PICKLES = ["K12", "C19", "615", "N1", "716", "L6", "Z13", "A3", "24", "910",
  "H20", "317", "N5", "C2", "M14", "L18", "X8", "X7", "P11", "J9"];
// (4.1.0, the game's build 106) Patch 2 couldn't be installed over the old
// game, so the owners' headsets made new stamps. Whose a new stamp is, by the
// fingerprint of the ID it makes by itself (nobody can read an ID out of it):
// this one, and the ones in the game's own list on GitHub, so this code doesn't
// have to be pasted again for the next owner.
const TIES = { "918aefd345f6f9d34017f540c8436a890c2d13946bed09a0711356cd6411de52": "owner" };
const TIES_URL = "https://raw.githubusercontent.com/blstover9669-spec/claude-code-this/claude/wonderful-brahmagupta-z9wixs/tools/ties.json";
const TIES_EVERY = 10 * 60 * 1000;
let moreTies = {};
let tiesAt = 0;
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
};

function solve(pieces) {
  const spots = [];
  for (const p of pieces) spots[parseInt(p.slice(1), 10) - 1] = p[0];
  return spots.join("");
}

// Is this player ID an owner's? (either of the owner's headsets, or PICKLES)
function isOwner(env, id) {
  return isMainOwner(env, id) || String(id || "") === solve(PIECES_PICKLES);
}

// (3.0.1) The owner's own headsets (not PICKLES): only they ban.
function isMainOwner(env, id) {
  const ids = [solve(PIECES), solve(PIECES_NEW)];
  if (env.TEST_OWNER_ID) ids.push(env.TEST_OWNER_ID); // (only the self-test sets this)
  return ids.includes(String(id || ""));
}

// (V2.8.0) The developer: the owner's own headset (the only one who gives
// DEVELOPER and CO-DEVELOPER).
function isDeveloper(env, id) {
  const ids = [solve(PIECES_NEW)];
  if (env.TEST_OWNER_ID) ids.push(env.TEST_OWNER_ID); // (only the self-test sets this)
  return ids.includes(String(id || ""));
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

// An ID a stamp makes by itself -> the player's ID: the same, or the owner's
// (or PICKLES') if it's one of their new stamps.
async function tied(id) {
  const me = String(id || "");
  if (!me) return "";
  const mark = [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(me)))].map((b) => b.toString(16).padStart(2, "0")).join("");
  if (!(mark in TIES) && Date.now() - tiesAt > TIES_EVERY) {
    tiesAt = Date.now();
    try {
      const r = await fetch(TIES_URL);
      const j = r.ok ? await r.json() : {};
      if (j.ties && typeof j.ties === "object") moreTies = j.ties;
    } catch (e) {
      // (no list right now: the ones from before stay)
    }
  }
  const whose = TIES[mark] || moreTies[mark] || "";
  return whose === "owner" ? solve(PIECES_NEW) : whose === "pickles" ? solve(PIECES_PICKLES) : me;
}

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
  return tied(out);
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
  // (3.0.0) the roles reset: stamped before it, it doesn't count
  if (!(Number(body.at) >= ROLES_RESET_AT)) return null;
  const by = String(body.by || "");
  if (!isOwner(env, await idOf(by)) && !(await giverOk(env, body.proof, by))) return null;
  if (!(await verify(by, canon(body), String(pk.s || "")))) return null;
  const role = String(body.role || "");
  if (!ROLES.includes(role) && role !== "CUSTOM") return null;
  // (V2.9.0) DEVELOPER and CO-DEVELOPER: only from the developer's own stamp
  if (DEV_ROLES.includes(role) && !isDeveloper(env, await idOf(by))) return null;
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
  if (secret(env)) {
    const r = await pf(env, "Server/SetTitleData", { Key: "worker_url", Value: new URL(request.url).origin });
    works = r.ok;
  }
  return json({ worker: "shroom-scramble", version: "4.2.0", key_works: works, game_knows_this_worker: works, chatbot_key: String(env.CHATBOT_KEY || "").trim() !== "" });
}

// Who's asking (their PlayFab sign-in), or null.
async function signedIn(env, ticket) {
  const auth = await pf(env, "Server/AuthenticateSessionTicket", { SessionTicket: String(ticket || "") });
  const user = auth.data.UserInfo;
  if (!auth.ok || !user || auth.data.IsSessionTicketExpired) return null;
  const ti = user.TitleInfo || {};
  const custom = (user.CustomIdInfo && user.CustomIdInfo.CustomId) || "";
  let gameId = await tied(custom);
  // (4.1.1) signed in with an owner's ID itself, not with what one of their
  // stamps makes: that's just someone who has seen the ID, so nobody special
  if (gameId === custom && isOwner({}, custom)) gameId = "";
  return {
    pfid: user.PlayFabId,
    gameId,
    name: ti.DisplayName || "",
    first: ti.FirstLogin || ti.Created || user.Created || "",
  };
}

// ------------------------------------------------- the list of players
async function readRoster(env) {
  const got = await pf(env, "Server/GetTitleInternalData", { Keys: [ROSTER_KEY] });
  if (!got.ok) return null;
  try {
    const r = JSON.parse((got.data.Data || {})[ROSTER_KEY] || "{}");
    return r && typeof r === "object" && !Array.isArray(r) ? r : {};
  } catch (e) {
    return {};
  }
}

async function saveRoster(env, roster) {
  const ids = Object.keys(roster);
  if (ids.length > ROSTER_KEEP) {
    // (only the newest ones, if it ever gets that long)
    ids.sort((a, b) => String(roster[b].f || "").localeCompare(String(roster[a].f || "")));
    for (const id of ids.slice(ROSTER_KEEP)) delete roster[id];
  }
  return pf(env, "Server/SetTitleInternalData", { Key: ROSTER_KEY, Value: JSON.stringify(roster) });
}

// Write a signed-in player on the list: name, color (newer games say it),
// when they first signed in, and when they were last seen.
async function remember(env, who, color) {
  const roster = await readRoster(env);
  if (!roster) return;
  const e = roster[who.pfid] || {};
  e.n = who.name || e.n || "?";
  const c = Number(color);
  if (color !== undefined && color !== null && Number.isInteger(c) && c >= 0 && c < 32) e.c = c;
  e.f = e.f || who.first || new Date().toISOString();
  e.l = Math.floor(Date.now() / 1000);
  roster[who.pfid] = e;
  await saveRoster(env, roster);
}

// The owner's game? (their own ID, signed in on PlayFab)
// The owner's calls (the SIGNED IN board): the owner, or (V2.9.0) a
// DEVELOPER or CO-DEVELOPER whose pass the developer stamped.
async function owner(env, ticket, pass) {
  const who = await signedIn(env, ticket);
  if (!who) return { problem: json({ ok: false, problem: "not signed in" }, 401) };
  if (isOwner(env, who.gameId)) return { who, isOwner: true, mainOwner: isMainOwner(env, who.gameId) };
  if (pass) {
    const body = await checkPass(env, pass, who.gameId);
    if (body && DEV_ROLES.includes(String(body.role || ""))) return { who, isOwner: false };
  }
  return { problem: json({ ok: false, problem: "only the owner" }, 403) };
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
  // only that role's tag on them ("title.191F6D.MODERATOR" -> "MODERATOR")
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
  await remember(env, who, b.color);
  return json({ ok: true, top });
}

// The owner's SIGNED IN board: everyone on the list, newest first.
async function players(request, env) {
  const b = await request.json().catch(() => ({}));
  const o = await owner(env, b.ticket, b.pass);
  if (o.problem) return o.problem;
  const roster = await readRoster(env);
  if (!roster) return json({ ok: false, problem: "couldn't read the list" }, 502);
  const now = Math.floor(Date.now() / 1000);
  const list = Object.entries(roster).map(([id, e]) => {
    let until = Number(e.b) || 0;
    // (3.0.0) the game's own ban, as their game told it (not lifted since)
    const own = Number(e.s) || 0;
    const ownBanned = own > now && !lifted(e);
    if (ownBanned && until !== -1 && own > until) until = own;
    return { id, name: String(e.n || "?"), color: Number.isInteger(e.c) ? e.c : -1, first: String(e.f || ""),
      banned: until === -1 || until > now || ownBanned, until, me: id === o.who.pfid };
  });
  list.sort((x, y) => y.first.localeCompare(x.first));
  return json({ ok: true, players: list.slice(0, 500) });
}

// (3.0.0) Did the owner or a DEVELOPER press UNBAN for them after their
// game's own ban was made?
function lifted(e) {
  const u = Number(e.u) || 0;
  return u > 0 && u >= (Number(e.sa) || 0);
}

// The owner bans (for some hours, or 0: until UNBAN) or unbans a player.
// (3.0.0: only the owner bans; the owner, DEVELOPERs and CO-DEVELOPERs unban,
// themselves too.)
async function ban(request, env) {
  const b = await request.json().catch(() => ({}));
  const o = await owner(env, b.ticket, b.pass);
  if (o.problem) return o.problem;
  const target = String(b.target || "");
  if (!/^[0-9A-F]{8,20}$/.test(target)) return json({ ok: false, problem: "no such player" }, 400);
  if (!b.unban) {
    if (!o.isOwner) return json({ ok: false, problem: "only the owner bans" }, 403);
    if (target === o.who.pfid) return json({ ok: false, problem: "not yourself" }, 400);
  }
  let until = 0;
  if (b.unban) {
    const r = await pf(env, "Server/RevokeAllBansForUser", { PlayFabId: target });
    if (!r.ok) return json({ ok: false, problem: r.error }, 502);
  } else {
    const hours = Math.max(0, Math.min(24 * 365 * 100, Math.floor(Number(b.hours) || 0)));
    const one = { PlayFabId: target, Reason: "Banned by the owner" };
    if (hours > 0) one.DurationInHours = hours;
    const r = await pf(env, "Server/BanUsers", { Bans: [one] });
    if (!r.ok) return json({ ok: false, problem: r.error }, 502);
    until = hours > 0 ? Math.floor(Date.now() / 1000) + hours * 3600 : -1;
  }
  const roster = await readRoster(env);
  if (roster && roster[target]) {
    const e = roster[target];
    if (until) e.b = until;
    else delete e.b;
    if (b.unban) {
      // (3.0.0) and the game's own ban: lifted now (their game hears it)
      e.u = Math.floor(Date.now() / 1000);
      delete e.s;
      delete e.sa;
    }
    await saveRoster(env, roster);
  }
  return json({ ok: true, until });
}

// (3.0.0) A player's game tells its own ban (until 0: none): on the list for
// the SIGNED IN board; back comes when it was last lifted.
async function myban(request, env) {
  const b = await request.json().catch(() => ({}));
  const who = await signedIn(env, b.ticket);
  if (!who) return json({ ok: false, problem: "not signed in" }, 401);
  const roster = await readRoster(env);
  if (!roster) return json({ ok: false, problem: "couldn't read the list" }, 502);
  const e = roster[who.pfid] || { n: who.name || "?", f: who.first || new Date().toISOString() };
  const now = Math.floor(Date.now() / 1000);
  const until = Math.max(0, Math.floor(Number(b.until) || 0));
  const at = Math.max(0, Math.floor(Number(b.at) || 0));
  const had = JSON.stringify([e.s, e.sa]);
  if (until > now && !(Number(e.u) >= at && Number(e.u) > 0)) {
    e.s = until;
    e.sa = at;
  } else {
    delete e.s;
    delete e.sa;
  }
  if (!roster[who.pfid] || JSON.stringify([e.s, e.sa]) !== had) {
    roster[who.pfid] = e;
    await saveRoster(env, roster);
  }
  return json({ ok: true, unbanned: Number(e.u) || 0 });
}

// ------------------------------------------------- GUS, the owner's chatbot
const BOT_KEY = "chatbot";
const BOT_MOST = 700000;
let bot = { url: "", at: 0 };
const known = new Map(); // sign-ins checked in the last minutes: ticket -> until

async function mark(text) {
  return [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)))].map((b) => b.toString(16).padStart(2, "0")).join("");
}

const botNo = (error, status) => json({ ok: false, error }, status);

async function botOnline(request, env, on) {
  const key = String(env.CHATBOT_KEY || "").trim();
  if (!key) return botNo("NO KEY IN CLOUDFLARE", 503);
  const got = (request.headers.get("Authorization") || "").replace(/^Bearer /, "").trim();
  if ((await mark(got)) !== (await mark(key))) return botNo("WRONG KEY", 401);
  let url = "";
  if (on) {
    url = String((await request.json()).url || "");
    if (!/^https:\/\/[a-z0-9-]+\.trycloudflare\.com$/.test(url)) return botNo("NOT A TUNNEL", 400);
  }
  const saved = await pf(env, "Server/SetTitleInternalData", { Key: BOT_KEY, Value: JSON.stringify({ url, at: Math.floor(Date.now() / 1000) }) });
  bot = { url, at: Date.now() };
  return saved.ok ? json({ ok: true }) : botNo("PLAYFAB SAID NO", 502);
}

async function botUrl(env, again) {
  if (!again && bot.url && Date.now() - bot.at < 60000) return bot.url;
  const got = await pf(env, "Server/GetTitleInternalData", { Keys: [BOT_KEY] });
  try {
    bot = { url: String(JSON.parse((got.data.Data || {})[BOT_KEY] || "{}").url || ""), at: Date.now() };
  } catch (e) {
    bot = { url: "", at: Date.now() };
  }
  return bot.url;
}

async function botAsk(request, env, path) {
  const key = String(env.CHATBOT_KEY || "").trim();
  if (!key) return botNo("NO KEY IN CLOUDFLARE", 503);
  const ticket = request.headers.get("X-Ticket") || "";
  const m = await mark(ticket);
  if (!(known.get(m) > Date.now())) {
    const who = ticket ? await signedIn(env, ticket) : null;
    if (!who) return botNo("NOT SIGNED IN", 403);
    if (!isMainOwner(env, who.gameId)) return botNo("ONLY FOR THE OWNER", 403);
    if (known.size > 50) known.clear();
    known.set(m, Date.now() + 5 * 60 * 1000);
  }
  const body = await request.arrayBuffer();
  if (body.byteLength > BOT_MOST) return botNo("THAT WAS TOO LONG", 413);
  for (const again of [false, true]) {
    const url = await botUrl(env, again);
    if (!url) return botNo("THE PC IS OFF", 503);
    try {
      const r = await fetch(url + path, { method: "POST", body, signal: AbortSignal.timeout(28000),
        headers: { Authorization: "Bearer " + key, "Content-Type": request.headers.get("Content-Type") || "application/octet-stream" } });
      // (when the PC is off, Cloudflare answers for it, with a page)
      if ((r.headers.get("Content-Type") || "").includes("json")) return new Response(await r.arrayBuffer(), { status: r.status, headers: { ...CORS, "Content-Type": "application/json" } });
    } catch (e) {
      if (e && e.name === "TimeoutError") return botNo("GUS TAKES TOO LONG", 504);
    }
  }
  return botNo("THE PC IS OFF", 503);
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") return new Response(null, { headers: CORS });
    const path = new URL(request.url).pathname;
    try {
      if (request.method === "POST" && path === "/role") return await role(request, env);
      if (request.method === "POST" && path === "/candy") return await candy(request, env);
      if (request.method === "POST" && path === "/players") return await players(request, env);
      if (request.method === "POST" && path === "/ban") return await ban(request, env);
      if (request.method === "POST" && path === "/myban") return await myban(request, env);
      if (request.method === "POST" && path === "/bot/online") return await botOnline(request, env, true);
      if (request.method === "POST" && path === "/bot/offline") return await botOnline(request, env, false);
      if (request.method === "POST" && path === "/bot/hello") return await botAsk(request, env, "/hello");
      if (request.method === "POST" && path === "/bot/talk") return await botAsk(request, env, "/talk");
      if (request.method === "GET" && path === "/") return await health(request, env);
      return json({ ok: false, problem: "nothing here" }, 404);
    } catch (e) {
      return json({ ok: false, problem: "worker error" }, 500);
    }
  },
};
