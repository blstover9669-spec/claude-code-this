// The Worker, with a pretend PlayFab and a pretend GitHub (nothing goes to the
// internet):  node tools/test/worker.mjs [an ID a new stamp makes, to see whose it is]
import { webcrypto } from "node:crypto";
import { readFileSync } from "node:fs";
const here = new URL("..", import.meta.url).pathname;
const src = readFileSync(here + "cloudflare-worker.js", "utf8");
const mod = await import("data:text/javascript;base64," + Buffer.from(src + "\nexport { idOf, tied, solve, PIECES_NEW, PIECES_PICKLES, TIES, canon };").toString("base64"));
const W = mod.default, env = { PLAYFAB_SECRET: "x" };
const sha = async (t) => Buffer.from(await webcrypto.subtle.digest("SHA-256", new TextEncoder().encode(t))).toString("hex");
// GUS's PC, behind its tunnel: off, on, or slow
let pc = "off", heard = [], kept = {};
const gus = (url, o) => {
  if (pc === "off" || !url.startsWith("https://moss-rain-hat.trycloudflare.com/")) return new Response("<html>Error 1033</html>", { status: 530, headers: { "Content-Type": "text/html" } });
  if (o.headers.Authorization !== "Bearer gus-right") return new Response(JSON.stringify({ error: "WRONG KEY" }), { status: 401, headers: { "Content-Type": "application/json" } });
  heard.push([url.split(".com")[1], o.body.byteLength, o.headers["Content-Type"]]);
  return new Response(JSON.stringify({ heard: "Hi, how are you?", say: "Spore-tacular!" }), { status: 200, headers: { "Content-Type": "application/json" } });
};
let online = {}, github = 0, player = {}, tags = [], calls = [];
globalThis.fetch = async (url, o = {}) => {
  url = String(url);
  const ok = (d) => new Response(JSON.stringify(d), { status: 200 });
  if (url.startsWith("https://raw.githubusercontent.com/")) { github++; return ok({ v: 1, ties: online }); }
  if (url.includes("trycloudflare.com")) return gus(url, o);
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
  return { pem, id: await mod.idOf(pem), pass: async (id, role) => { const p = { v: 1, id, role, at: Math.floor(Date.now() / 1000), by: pem }; return { p, s: Buffer.from(await webcrypto.subtle.sign("RSASSA-PKCS1-v1_5", k.privateKey, new TextEncoder().encode(mod.canon(p)))).toString("hex") }; } };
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
is("the front page", h.version === "4.2.0" && h.chatbot_key === false && h.key_works === true && !("catalog" in h) && !calls.some((c) => c.includes("Catalog")));
// --- GUS, the owner's own chatbot
const bot = async (path, body, headers = {}) => { const r = await W.fetch(new Request("https://w.dev/bot/" + path, { method: "POST", body, headers }), env); return { code: r.status, ...(await r.json()) }; };
const right = { Authorization: "Bearer gus-right" }, sound = new Uint8Array(32000), url = "https://moss-rain-hat.trycloudflare.com";
player = { PlayFabId: "AAAA1111", CustomIdInfo: { CustomId: me.id }, TitleInfo: {} };
is("bot: no key in Cloudflare yet", (await bot("online", JSON.stringify({ url }), right)).code === 503 && (await bot("talk", sound, { "X-Ticket": "t1" })).error === "NO KEY IN CLOUDFLARE");
env.CHATBOT_KEY = " gus-right\n";
is("bot: a wrong key", (await bot("online", JSON.stringify({ url }), { Authorization: "Bearer gus-wrong" })).code === 401 && (await bot("online", JSON.stringify({ url }))).code === 401 && !kept.chatbot);
is("bot: only a tunnel's address", (await bot("online", JSON.stringify({ url: "https://evil.example.com" }), right)).code === 400 && (await bot("online", JSON.stringify({ url: url + ".evil.com" }), right)).code === 400 && !kept.chatbot);
is("bot: nobody's home", (await bot("talk", sound, { "X-Ticket": "t1" })).error === "THE PC IS OFF");
is("bot: online", (await bot("online", JSON.stringify({ url }), right)).ok === true && JSON.parse(kept.chatbot).url === url);
is("bot: the PC went off", (await bot("hello", "", { "X-Ticket": "t1" })).code === 503);
pc = "on";
const said = await bot("talk", sound, { "X-Ticket": "t1", "Content-Type": "application/octet-stream" });
is("bot: the owner talks to him", said.code === 200 && said.heard === "Hi, how are you?" && said.say === "Spore-tacular!" && heard.length === 1 && heard[0][0] === "/talk" && heard[0][1] === 32000);
is("bot: too long", (await bot("talk", new Uint8Array(800000), { "X-Ticket": "t1" })).code === 413);
player = { PlayFabId: "BBBB2222", CustomIdInfo: { CustomId: kid.id }, TitleInfo: {} };
is("bot: nobody else", (await bot("talk", sound, { "X-Ticket": "t2" })).error === "ONLY FOR THE OWNER" && (await bot("hello", "")).code === 403);
player = { PlayFabId: "DDDD4444", CustomIdInfo: { CustomId: pic.id }, TitleInfo: {} };
is("bot: not PICKLES either", (await bot("talk", sound, { "X-Ticket": "t3" })).error === "ONLY FOR THE OWNER");
player = { PlayFabId: "CCCC3333", CustomIdInfo: { CustomId: OWNER }, TitleInfo: {} };
is("bot: not who only knows the ID", (await bot("talk", sound, { "X-Ticket": "t4" })).code === 403 && heard.length === 1);
is("bot: good night", (await bot("offline", "{}", right)).ok === true && (await bot("hello", "", { "X-Ticket": "t1" })).error === "THE PC IS OFF");
const h2 = await (await W.fetch(new Request("https://w.dev/"), env)).json();
is("the front page says there's a key, not which", h2.chatbot_key === true && !JSON.stringify(h2).includes("gus-"));
const list = JSON.parse(readFileSync(here + "ties.json", "utf8")).ties;
is("the same list as GitHub's", JSON.stringify(Object.keys(mod.TIES)) === JSON.stringify(Object.keys(list).filter((k) => k in mod.TIES)));
console.log(`WORKER ${all} checks; false: ${no.length} ${no.join(", ")}`);
if (process.argv[2]) console.log("that stamp is:", { [OWNER]: "the owner's", [PICKLES]: "PICKLES'" }[await mod.tied(process.argv[2])] || "nobody special");
Date.now = now;
