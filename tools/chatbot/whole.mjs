// The whole way to GUS on this computer, without the internet: the Worker's real
// code, a pretend PlayFab, and a pretend Cloudflare tunnel (its address leads to
// the PC program, gus.py, on 127.0.0.1).   node whole.mjs PORT GUS_PORT KEY OWNERS_ID
import { createServer } from "node:http";
import { readFileSync } from "node:fs";
const [port, gusPort, key, ownersId] = process.argv.slice(2);
const src = readFileSync(new URL("../cloudflare-worker.js", import.meta.url), "utf8");
const W = (await import("data:text/javascript;base64," + Buffer.from(src).toString("base64"))).default;
const env = { PLAYFAB_SECRET: "x", CHATBOT_KEY: key, TEST_OWNER_ID: ownersId };
const kept = {}, real = globalThis.fetch;
globalThis.fetch = async (url, o = {}) => {
  url = String(url);
  const ok = (d) => new Response(JSON.stringify({ data: d }), { status: 200 });
  if (url.startsWith("https://raw.githubusercontent.com/")) return new Response("{}", { status: 200 });
  if (url.includes(".trycloudflare.com")) {
    try {
      return await real(url.replace(/^https:\/\/[^/]+/, "http://127.0.0.1:" + gusPort), o);
    } catch (e) {
      return new Response("<html>Error 1033</html>", { status: 530, headers: { "Content-Type": "text/html" } });
    }
  }
  const b = JSON.parse(o.body || "{}"), path = url.split(".com/")[1];
  if (path === "Server/AuthenticateSessionTicket") return ok(b.SessionTicket === "OWNERS-TICKET" ? { UserInfo: { PlayFabId: "A1", CustomIdInfo: { CustomId: ownersId } } } : b.SessionTicket === "KIDS-TICKET" ? { UserInfo: { PlayFabId: "B2", CustomIdInfo: { CustomId: "KKKKKKKKKKKKKKKKKKKK" } } } : {});
  if (path === "Server/SetTitleInternalData") { kept[b.Key] = b.Value; return ok({}); }
  if (path === "Server/GetTitleInternalData") return ok({ Data: Object.fromEntries(b.Keys.filter((k) => kept[k]).map((k) => [k, kept[k]])) });
  return ok({});
};
createServer(async (q, r) => {
  const parts = [];
  for await (const p of q) parts.push(p);
  const a = await W.fetch(new Request("http://127.0.0.1" + q.url, { method: q.method, headers: q.headers, body: q.method === "POST" ? Buffer.concat(parts) : undefined }), env);
  const b = Buffer.from(await a.arrayBuffer());
  r.writeHead(a.status, { "Content-Type": a.headers.get("Content-Type") || "text/plain", "Content-Length": b.length });
  r.end(b);
  console.log(q.method, q.url, a.status, b.length);
}).listen(Number(port), "127.0.0.1", () => console.log("worker on", port));
