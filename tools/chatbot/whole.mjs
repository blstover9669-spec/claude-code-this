// The Worker for whole.sh: its real code, with a pretend PlayFab. In Cloudflare's
// own engine when miniflare is there (MF=folder it's installed in), else in Node.
//   node whole.mjs PORT KEY OWNERS_ID
import { createServer } from "node:http";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
const [port, key, ownersId] = process.argv.slice(2);
const src = readFileSync(new URL("../cloudflare-worker.js", import.meta.url), "utf8");
const env = { PLAYFAB_SECRET: "x", CHATBOT_KEY: key, TEST_OWNER_ID: ownersId };
// PlayFab, and the list on GitHub
const pretend = async (url, body) => {
  const ok = (d) => JSON.stringify({ data: d });
  if (url.startsWith("https://raw.githubusercontent.com/")) return "{}";
  const b = JSON.parse(body || "{}"), path = url.split(".com/")[1];
  if (path === "Server/AuthenticateSessionTicket") return ok(b.SessionTicket === "OWNERS-TICKET" ? { UserInfo: { PlayFabId: "A1", CustomIdInfo: { CustomId: ownersId } } } : b.SessionTicket === "KIDS-TICKET" ? { UserInfo: { PlayFabId: "B2", CustomIdInfo: { CustomId: "KKKKKKKKKKKKKKKKKKKK" } } } : {});
  return ok({});
};
if (process.env.MF) {
  const { Miniflare, Response } = createRequire(process.env.MF + "/")("miniflare");
  const mf = new Miniflare({ modules: true, script: src, compatibilityDate: "2025-12-01", bindings: env, port: Number(port), host: "127.0.0.1",
    outboundService: async (q) => new Response(await pretend(q.url, await q.text()), { headers: { "Content-Type": "application/json" } }) });
  await mf.ready;
  console.log("the Worker, in Cloudflare's own engine, on", port);
} else {
  const W = (await import("data:text/javascript;base64," + Buffer.from(src).toString("base64"))).default;
  globalThis.fetch = async (url, o = {}) => new Response(await pretend(String(url), o.body));
  createServer(async (q, r) => {
    const parts = [];
    for await (const p of q) parts.push(p);
    const a = await W.fetch(new Request("http://127.0.0.1" + q.url, { method: q.method, headers: q.headers, body: q.method === "POST" ? Buffer.concat(parts) : undefined }), env);
    const b = Buffer.from(await a.arrayBuffer());
    r.writeHead(a.status, { "Content-Type": a.headers.get("Content-Type") || "text/plain", "Content-Length": b.length });
    r.end(b);
  }).listen(Number(port), "127.0.0.1", () => console.log("the Worker, in Node, on", port));
}
