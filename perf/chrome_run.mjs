// Drives one run of perf/live_dashboard_perf.dart in a real Chrome over CDP
// (#2145): moves the window onto the main display, sizes the page to
// 1280 x 860, reloads it, and writes every PERF_RESULT line to <outFile> until
// PERF_DONE. Node 22, no packages.
//
//   open -na "Google Chrome" --args --remote-debugging-port=9333 \
//     --user-data-dir=/tmp/perf-chrome http://localhost:61673/
//   node perf/chrome_run.mjs 9333 /tmp/perf-round1.txt
//
// Keep the window in view while it runs: Chrome slows the frames of a window
// that is covered.
import { writeFileSync, appendFileSync } from 'node:fs';
const [port, out] = process.argv.slice(2);
const list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
const page = list.find((t) => t.type === 'page' && t.url.includes('61673'));
if (!page) { console.error('no perf page target'); process.exit(2); }
const ws = new WebSocket(page.webSocketDebuggerUrl);
await new Promise((r) => ws.addEventListener('open', r, { once: true }));
let id = 0; const pending = new Map();
const send = (method, params = {}) => new Promise((res) => { const i = ++id; pending.set(i, res); ws.send(JSON.stringify({ id: i, method, params })); });
let done;
// Runtime.enable replays the page's earlier console messages, including the
// previous run's PERF_DONE; only messages after this run's reload count.
let since = Infinity;
const finished = new Promise((r) => (done = r));
writeFileSync(out, '');
ws.addEventListener('message', (ev) => {
  const m = JSON.parse(ev.data);
  if (m.id && pending.has(m.id)) { pending.get(m.id)(m.result ?? m.error); pending.delete(m.id); return; }
  if (m.method === 'Runtime.consoleAPICalled' && m.params.timestamp >= since) {
    const text = m.params.args.map((a) => a.value ?? a.description ?? '').join(' ');
    if (text.startsWith('PERF_RESULT') || text.startsWith('PERF_DONE')) { appendFileSync(out, text + '\n'); console.log(text.slice(0, 160)); }
    if (text.startsWith('PERF_DONE')) done();
  }
});
await send('Runtime.enable');
const evalJs = async (e) => (await send('Runtime.evaluate', { expression: e, returnByValue: true })).result.value;
const { windowId } = await send('Browser.getWindowForTarget', { targetId: page.id });
// Onto the main display (origin 0,0), the one #148 measured on.
await send('Browser.setWindowBounds', { windowId, bounds: { left: 40, top: 40 } });
await new Promise((r) => setTimeout(r, 800));
for (let k = 0; k < 4; k++) {
  const [w, h] = await evalJs('[innerWidth, innerHeight]');
  if (w === 1280 && h === 860) break;
  const { bounds } = await send('Browser.getWindowBounds', { windowId });
  await send('Browser.setWindowBounds', { windowId, bounds: { width: bounds.width + 1280 - w, height: bounds.height + 860 - h } });
  await new Promise((r) => setTimeout(r, 500));
}
console.log('viewport', JSON.stringify(await evalJs('[innerWidth, innerHeight, devicePixelRatio]')));
since = Date.now();
await send('Page.reload', { ignoreCache: true });
const timeout = setTimeout(() => { console.error('timed out'); process.exit(3); }, 8 * 60 * 1000);
await finished; clearTimeout(timeout); ws.close(); process.exit(0);
