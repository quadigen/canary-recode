                                                                       
                                                                                                     
                                                                         
                                                                           
import { spawn } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const [chromium, url, out, width, height, seconds] = process.argv.slice(2);
                                                                      
const scale = Number(process.env.KINEMIUM_SHOT_SCALE || 1);
const profile = mkdtempSync(join(tmpdir(), "kinemium-shot-"));
const browser = spawn(chromium, [
                                                                              
                                                      
  "--headless=new", `--use-angle=${process.env.KINEMIUM_SHOT_ANGLE || "swiftshader"}`, "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist",
  `--user-data-dir=${profile}`, "--remote-debugging-port=0", `--window-size=${width},${height}`,
  `--force-device-scale-factor=${scale}`, "about:blank",
], { stdio: ["ignore", "ignore", "pipe"] });

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const fail = message => { console.error(message); browser.kill("SIGKILL"); rmSync(profile, { recursive: true, force: true }); process.exit(1); };
setTimeout(() => fail("timed out"), 240000).unref();

let port;
let stderr = "";
browser.stderr.on("data", chunk => {
  stderr += chunk;
  const match = /DevTools listening on ws:\/\/[^:]+:(\d+)\//.exec(stderr);
  if (match) port ??= match[1];
});
while (!port) await sleep(50);
const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
const socket = new WebSocket(targets.find(t => t.type === "page").webSocketDebuggerUrl);
await new Promise(resolve => socket.addEventListener("open", resolve));
let nextId = 1;
const pending = new Map();
socket.addEventListener("message", event => {
  const message = JSON.parse(event.data);
  if (message.id && pending.has(message.id)) { pending.get(message.id)(message); pending.delete(message.id); return; }
  if (message.method === "Runtime.consoleAPICalled") {
    console.log(`[${message.params.type}] ${message.params.args.map(a => a.value ?? a.description ?? "").join(" ")}`);
  } else if (message.method === "Runtime.exceptionThrown") {
    console.log(`[exception] ${message.params.exceptionDetails.exception?.description ?? message.params.exceptionDetails.text}`);
  }
});
const send = (method, params = {}) => new Promise(resolve => {
  const id = nextId++;
  pending.set(id, resolve);
  socket.send(JSON.stringify({ id, method, params }));
});
await send("Runtime.enable");
await send("Page.enable");
await send("Emulation.setDeviceMetricsOverride", { width: Number(width), height: Number(height), deviceScaleFactor: scale, mobile: false });
await send("Page.navigate", { url });
const evaluate = async expression => (await send("Runtime.evaluate", { expression, returnByValue: true })).result?.result?.value;
for (let i = 0; ; i++) {
  if (await evaluate(`document.documentElement.dataset.engineReady === "true" || document.documentElement.dataset.engineError === "true"`)) break;
  if (i > 1200) fail("the engine did not start");
  await sleep(100);
}
await sleep(Number(seconds) * 1000);
                                                                            
                                                                  
if (process.env.KINEMIUM_SHOT_PROFILE) {
  const framesBefore = await evaluate("window.__kinemiumStats.frameCalls || 0");
  await send("Profiler.enable");
  await send("Profiler.setSamplingInterval", { interval: 200 });
  await send("Profiler.start");
  const profileSeconds = Number(process.env.KINEMIUM_SHOT_PROFILE);
  await sleep(profileSeconds * 1000);
  const { profile } = (await send("Profiler.stop")).result;
  const framesAfter = await evaluate("window.__kinemiumStats.frameCalls || 0");
  console.log(`[profile] ${((framesAfter - framesBefore) / profileSeconds).toFixed(1)} frames per second`);
  const self = new Map();
  const byId = new Map(profile.nodes.map(node => [node.id, node]));
  const counts = new Map();
  for (const sample of profile.samples) counts.set(sample, (counts.get(sample) || 0) + 1);
  let total = 0;
  for (const [id, count] of counts) {
    const frame = byId.get(id).callFrame;
    const key = `${frame.functionName || "(anonymous)"} ${frame.url.split("/").pop()}:${frame.lineNumber + 1}`;
    self.set(key, (self.get(key) || 0) + count);
    total += count;
  }
  for (const [key, count] of [...self].sort((a, b) => b[1] - a[1]).slice(0, 40))
    console.log(`[profile] ${(100 * count / total).toFixed(1).padStart(5)}%  ${key}`);
}
                                                                                                
if (process.env.KINEMIUM_SHOT_EVAL) console.log(`[eval] ${JSON.stringify(await evaluate(process.env.KINEMIUM_SHOT_EVAL))}`);
const shot = await send("Page.captureScreenshot", { format: "png" });
writeFileSync(out, Buffer.from(shot.result.data, "base64"));
console.log(`[stats] ${JSON.stringify(await evaluate("window.__kinemiumStats"))}`);
socket.close();
browser.kill("SIGKILL");
rmSync(profile, { recursive: true, force: true });
process.exit(0);
