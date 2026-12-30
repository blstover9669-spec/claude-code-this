// The Worker, with a pretend PlayFab and a pretend GitHub (nothing goes to the
// internet):  node tools/test/worker.mjs [an ID a new stamp makes, to see whose it is]
import { webcrypto } from "node:crypto";
import { readFileSync } from "node:fs";
const here = new URL("..", import.meta.url).pathname;
const src = readFileSync(here + "cloudflare-worker.js", "utf8");
const mod = await import("data:text/javascript;base64," + Buffer.from(src + "\nexport { idOf, tied, solve, PIECES_NEW, PIECES_PICKLES, TIES, canon };").toString("base64"));
const W = mod.default, env = { PLAYFAB_SECRET: "x" };
const sha = async (t) => Buffer.from(await webcrypto.subtle.digest("SHA-256", new TextEncoder().encode(t))).toString("hex");
let kept = {};
let online = {}, github = 0, player = {}, tags = [], calls = [];
globalThis.fetch = async (url, o = {}) => {
  url = String(url);
  const ok = (d) => new Response(JSON.stringify(d), { status: 200 });
  if (url.startsWith("https://raw.githubusercontent.com/")) { github++; return ok({ v: 1, ties: online }); }
  const b = JSON.parse(o.body || "{}"), path = url.split(".com/")[1]; calls.push(path);
  if (path === "Server/AuthenticateSessionTicket") return ok({ data: { UserInfo: player } });
  if (path === "Server/SetTitleInternalData") { kept[b.Key] = b.Value; return ok({ data: {} }); }
  if (path === "Server/GetTitleInternalData") return ok({ data: { Data: Object.fromEntries(b.Keys.filter((k) => kept[k]).map((k) => [k, kept[k]])) } });
  if (path === "Server/GetPlayerTags") return ok({ data: { Tags: tags.map((t) => "title.191F6D." + t) } });
  if (path === "Server/AddPlayerTag") { tags.push(b.TagName); return ok({ data: {} }); }
  if (path === "Server/RemovePlayerTag") { tags = tags.filter((t) => t !== b.TagName); return ok({ data: {} }); }
  return ok({ data: { Data: {} } });
};
const post = async (path, body) => { const r = await W.fetch(new Request("https://w.dev" + path, { method: "POST", body: JSON.stringify(body) }), env); return { code: r.status, ...(await r.json()) }; };
const stamp = async () => {
  const k = await webcrypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]);
  const pem = "-----BEGIN PUBLIC KEY-----\n" + Buffer.from(await webcrypto.subtle.exportKey("spki", k.publicKey)).toString("base64").match(/.{1,64}/g).join("\n") + "\n-----END PUBLIC KEY-----\n";
  return { pem, id: await mod.idOf(pem), sign: async (p) => ({ p, s: Buffer.from(await webcrypto.subtle.sign("RSASSA-PKCS1-v1_5", k.privateKey, new TextEncoder().encode(mod.canon(p)))).toString("hex") }), pass: async (id, role) => { const p = { v: 1, id, role, at: Math.floor(Date.now() / 1000), by: pem }; return { p, s: Buffer.from(await webcrypto.subtle.sign("RSASSA-PKCS1-v1_5", k.privateKey, new TextEncoder().encode(mod.canon(p)))).toString("hex") }; } };
};
const no = [], is = (n, v) => { if (!v) no.push(n); all++; }; let all = 0;
const me = await stamp(), pic = await stamp(), kid = await stamp(), OWNER = mod.solve(mod.PIECES_NEW), PICKLES = mod.solve(mod.PIECES_PICKLES);
is("asks GitHub, once", github === 1);
// before it's tied: nobody
player = { PlayFabId: "AAAA1111", CustomIdInfo: { CustomId: me.id }, TitleInfo: { DisplayName: "ME" } };
is("not tied: not the owner", (await post("/players", { ticket: "t" })).code === 403);
is("not tied: its passes don't count", (await post("/role", { ticket: "t", pass: await me.pass(me.id, "OWNER") })).code === 403);
// tied on GitHub
online = { [await sha(me.id)]: "owner", [await sha(pic.id)]: "pickles" };
const later = Date.now() + 11 * 60 * 1000, now = Date.now; Date.now = () => later;
is("tied: the owner's ID", (await mod.tied(me.id)) === OWNER && (await mod.idOf(me.pem)) === OWNER);
is("tied: PICKLES' ID", (await mod.tied(pic.id)) === PICKLES);
is("others stay who they are", (await mod.tied(kid.id)) === kid.id);
is("tied: the SIGNED IN board", (await post("/players", { ticket: "t" })).ok === true);
is("tied: the OWNER tag", (await post("/role", { ticket: "t", pass: await me.pass(OWNER, "OWNER") })).tag === "OWNER" && tags.includes("OWNER"));
is("tied: bans", (await post("/ban", { ticket: "t", target: "BBBB2222", hours: 1 })).ok === true);
player = { PlayFabId: "BBBB2222", CustomIdInfo: { CustomId: kid.id }, TitleInfo: {} }; tags = [];
is("roles the owner's new stamp gives", (await post("/role", { ticket: "t", pass: await me.pass(kid.id, "MODERATOR") })).tag === "MODERATOR" && (await post("/role", { ticket: "t", pass: await me.pass(kid.id, "DEVELOPER") })).tag === "DEVELOPER");
is("PICKLES can't make DEVELOPERs", (await post("/role", { ticket: "t", pass: await pic.pass(kid.id, "DEVELOPER") })).code === 403);
player = { PlayFabId: "CCCC3333", CustomIdInfo: { CustomId: OWNER }, TitleInfo: {} };
is("only knowing the owner's ID: no", (await post("/players", { ticket: "t" })).code === 403 && (await post("/ban", { ticket: "t", target: "BBBB2222", hours: 1 })).code === 403);
player = { PlayFabId: "BBBB2222", CustomIdInfo: { CustomId: kid.id }, TitleInfo: {} };
is("someone else's stamp: no", (await post("/role", { ticket: "t", pass: await kid.pass(kid.id, "OWNER") })).code === 403 && (await post("/players", { ticket: "t" })).code === 403);
is("asks GitHub only now and then", github === 2);
const h = await (await W.fetch(new Request("https://w.dev/"), env)).json();
is("the front page", h.version === "4.4.0" && h.chatbot_key === false && h.key_works === true && !("catalog" in h) && !calls.some((c) => c.includes("Catalog")));
// --- GUS, the owner's own chatbot
const bot = async (path, body, headers = {}) => { const r = await W.fetch(new Request("https://w.dev/bot/" + path, { method: "POST", body, headers }), env); return { code: r.status, ...(await r.json()) }; };
const right = { Authorization: "Bearer gus-right" };
player = { PlayFabId: "AAAA1111", CustomIdInfo: { CustomId: me.id }, TitleInfo: {} };
is("bot: no key in Cloudflare yet", (await bot("check", "{}", right)).code === 503 && (await bot("way", "", { "X-Ticket": "t1" })).error === "NO KEY IN CLOUDFLARE");
env.CHATBOT_KEY = " gus-right\n";
is("bot: the PC asks if it's the same key", (await bot("check", "{}", right)).ok === true && (await bot("check", "{}", { Authorization: "Bearer gus-wrong" })).code === 401 && (await bot("check", "{}")).code === 401);
// (what way.py's way_of("gus-right") makes)
const WAY = "LFyT8okTl5k5Fqogv7iCkRp27sgnv+GnIByqx13x8+E=";
const w1 = await bot("way", "", { "X-Ticket": "t1" });
is("bot: the owner's game gets what the letters are locked with", w1.code === 200 && w1.way === WAY && !JSON.stringify(w1).includes("gus-right"));
player = { PlayFabId: "BBBB2222", CustomIdInfo: { CustomId: kid.id }, TitleInfo: {} };
const w2 = await bot("way", "", { "X-Ticket": "t2" }), w3 = await bot("way", "");
is("bot: nobody else", w2.error === "ONLY FOR THE OWNER" && !w2.way && w3.code === 403 && !w3.way);
player = { PlayFabId: "DDDD4444", CustomIdInfo: { CustomId: pic.id }, TitleInfo: {} };
is("bot: not PICKLES either", (await bot("way", "", { "X-Ticket": "t3" })).error === "ONLY FOR THE OWNER");
player = { PlayFabId: "CCCC3333", CustomIdInfo: { CustomId: OWNER }, TitleInfo: {} };
is("bot: not who only knows the ID", (await bot("way", "", { "X-Ticket": "t4" })).code === 403);
// (4.4.0) whoever the owner lets see him: a key of their own
const give = async (st, id, more = {}) => st.sign({ v: 1, id, role: "GUS", at: Math.floor(Date.now() / 1000), by: st.pem, ...more });
const friend = { PlayFabId: "BBBB2222", CustomIdInfo: { CustomId: kid.id }, TitleInfo: {} };
const wayFor = (pass) => bot("way", JSON.stringify({ pass }), { "X-Ticket": "t5" });
player = friend;
const f1 = await wayFor(await give(me, kid.id));
is("bot: a friend with the owner's stamp gets a key of their own", f1.code === 200 && f1.way && f1.way !== WAY && /^[0-9a-f]{16}$/.test(f1.mark) && f1.to === "7875c0c3cd5681c45521f1d9cb38f18d" && !JSON.stringify(f1).includes(WAY));
is("bot: the same one again", (await wayFor(await give(me, kid.id))).way === f1.way);
const no5 = [await give(kid, kid.id), await give(pic, kid.id), await give(me, pic.id), await give(me, kid.id, { off: true }), await give(me, kid.id, { at: 5 }), await me.pass(kid.id, "MODERATOR"), await me.pass(kid.id, "OWNER"), null, {}, { p: [] }, "x"];
const changed = await give(me, pic.id); changed.p.id = kid.id; no5.push(changed);
is("bot: no other stamp or pass will do", (await Promise.all(no5.map(wayFor))).every((r) => r.code === 403 && !r.way));
player = { ...friend, CustomIdInfo: { CustomId: pic.id } };
const f2 = await wayFor(await give(me, pic.id)), f3 = await wayFor(await give(me, PICKLES));
is("bot: PICKLES with it, by his old or his new ID", f2.code === 200 && f2.way === f3.way && f2.way !== f1.way && f2.mark !== f1.mark && f2.to === f1.to);
is("bot: the old game and the old GUS hear that they're old", (await bot("hello", "", { "X-Ticket": "t1" })).error === "THIS NEEDS BUILD 109 AND THE NEW GUS" && (await bot("online", "{}", right)).code === 410 && Object.keys(kept).every((k) => k !== "chatbot"));
is("no tunnel anywhere in it", !src.includes("trycloudflare"));
const h2 = await (await W.fetch(new Request("https://w.dev/"), env)).json();
is("the front page says there's a key, not which", h2.chatbot_key === true && !JSON.stringify(h2).includes("gus-"));
const list = JSON.parse(readFileSync(here + "ties.json", "utf8")).ties;
is("the same list as GitHub's", JSON.stringify(Object.keys(mod.TIES)) === JSON.stringify(Object.keys(list).filter((k) => k in mod.TIES)));
console.log(`WORKER ${all} checks; false: ${no.length} ${no.join(", ")}`);
// (that one with the real list, as it'll be on GitHub)
online = list; Date.now = () => later + 11 * 60 * 1000;
if (process.argv[2]) console.log("that stamp is:", { [OWNER]: "the owner's", [PICKLES]: "PICKLES'" }[await mod.tied(process.argv[2])] || "nobody special");
Date.now = now;
