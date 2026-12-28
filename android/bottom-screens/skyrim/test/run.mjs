// Headless check: testhost.exe (plugin link) <-> PcHost (the app's link) <-> the page in Chrome.
import { spawn } from 'node:child_process';
import { copyFileSync, mkdirSync, readFileSync, writeFileSync, cpSync } from 'node:fs';
const S = process.argv[2], PORT = 47920, DEBUG = 47921;
const wait = (ms) => new Promise((done) => setTimeout(done, ms));
cpSync(S + '/web/packages/skyrim-web-monitor/page', S + '/test/page', { recursive: true });
const html = readFileSync(S + '/test/page/index.html', 'utf8').replace('<script src="./bridge.js"></script>',
  `<script>window.SkyrimDS={send(l){const x=new XMLHttpRequest();x.open('POST','/send',false);x.send(l);return x.responseText==='true'}}</script>
<script src="./bridge.js"></script><script>new EventSource('/events').onmessage=(e)=>{const d=e.data;
if(d.startsWith('status '))skyrimds.status(d.slice(7));else skyrimds.line(d.slice(5))}</script>`);
writeFileSync(S + '/test/page/index.html', html);
const kids = [], logs = {};
const run = (name, file, args) => {
  const kid = spawn(file, args, { windowsHide: true });
  logs[name] = '';
  kid.stdout.on('data', (d) => (logs[name] += d)); kid.stderr.on('data', (d) => (logs[name] += d));
  kids.push(kid); return kid;
};
run('host', 'G:/Projects/Programs/Toolchains/jdk-17/bin/java.exe', ['-cp', S + '/test/classes', 'kathaus.skyrimds.PcHost', S + '/test/game', S + '/test/page', String(PORT)]);
await wait(1200);
run('chrome', 'C:/Program Files/Google/Chrome/Application/chrome.exe', ['--headless=new', '--disable-gpu', '--no-first-run', `--remote-debugging-port=${DEBUG}`,
  `--user-data-dir=${S}/test/chrome`, '--window-size=1240,1080', `http://127.0.0.1:${PORT}/index.html`]);
let target;
for (let i = 0; i < 40 && !target; i++) { await wait(250); target = await fetch(`http://127.0.0.1:${DEBUG}/json`).then((r) => r.json()).then((l) => l.find((t) => t.type === 'page')).catch(() => null); }
const socket = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((ok) => (socket.onopen = ok));
let next = 0; const waiting = new Map(), errors = [];
socket.onmessage = (e) => { const m = JSON.parse(e.data); if (m.id) { waiting.get(m.id)(m.result); waiting.delete(m.id); }
  else if (m.method === 'Runtime.exceptionThrown') errors.push(m.params.exceptionDetails.exception?.description?.slice(0, 200)); };
const cdp = (method, params = {}) => new Promise((ok) => { waiting.set(++next, ok); socket.send(JSON.stringify({ id: next, method, params })); });
const js = async (expression) => (await cdp('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true })).result?.value;
await cdp('Runtime.enable');
const scale = Number(process.argv[2] || 1.6);
await cdp('Emulation.setDeviceMetricsOverride', { width: Math.round(1240 / scale), height: Math.round(1080 / scale), deviceScaleFactor: scale, mobile: true });
const shot = async (name) => writeFileSync(`${S}/test/${name}.png`, Buffer.from((await cdp('Page.captureScreenshot', { format: 'png' })).data, 'base64'));
const text = () => js('document.body.innerText.replace(/\\s+/g," ").slice(0,420)');
const click = (selector) => js(`(()=>{const e=${selector};if(!e)return 'missing';e.click();return 'ok'})()`);
await wait(2500); await shot('0-waiting'); console.log('waiting:', await text());
const game = run('game', S + '/test/game/testhost.exe', ['24']);
await wait(4500);
await shot('1-stats'); console.log('stats:', await text());
console.log('tabs:', await js('[...document.querySelectorAll("[role=tab]")].map(e=>e.getAttribute("aria-label")).join(", ")'));
console.log('inventory tab', await click('[...document.querySelectorAll("[role=tab]")].find(e=>e.getAttribute("aria-label")==="Inventory")')); await wait(1200);
await shot('2-weapons'); console.log('weapons:', await text());
console.log('subtabs:', await js('[...document.querySelectorAll("[role=tab]")].map(e=>e.getAttribute("aria-label")).join(", ")'));
const pick = `[...document.querySelectorAll(".list > *")].find(e=>e.innerText.includes("Long Bow"))`;
console.log('pick bow', await click(pick)); await wait(300); console.log('equip', await click('document.querySelector(".inventory-toolbar button")')); await wait(800);
await click(`[...document.querySelectorAll(".list > *")].find(e=>e.innerText.includes("Iron Sword"))`); await wait(300);
await click('document.querySelector(".inventory-toolbar button")'); await wait(700); await shot('3-hand'); console.log('hand:', await text());
console.log('left hand', await js('(()=>{const b=[...document.querySelectorAll("button")].filter(e=>e.offsetParent&&/hand|btn|option/i.test(e.className+e.parentElement.className)&&e.closest("[class*=picker],[class*=modal]"));b[0]?.click();return b.map(e=>e.className).join("|")})()')); await wait(1500); console.log('after left:', (await text()).slice(0,160)); await shot('3b-left');
for (const tab of ['Apparel', 'Potions', 'Books', 'Misc']) { await click(`[...document.querySelectorAll("[role=tab]")].find(e=>e.getAttribute("aria-label")==="${tab}")`); await wait(700); await shot('4-' + tab.toLowerCase()); console.log(tab + ':', (await text()).slice(0, 200), '| toolbar buttons', await js('document.querySelectorAll(".inventory-toolbar button").length')); }
await click('document.querySelector(".settings-button")'); await wait(700); await shot('6-settings'); console.log('settings:', await text()); await js('location.reload()'); await wait(2500); console.log('reload:', (await text()).slice(0,100));
console.log('rate:', await fetch(`http://127.0.0.1:${PORT}/seen`).then((r) => r.text()));
game.kill(); await wait(8000); await shot('5-lost'); console.log('after the game is gone:', await text());
run('game2', S + '/test/game/testhost.exe', ['8']); await wait(5000); console.log('second start:', (await text()).slice(0, 160));
console.log('page errors:', errors); console.log(logs.host.trim()); console.log('game:', logs.game.trim());
kids.forEach((k) => k.kill()); process.exit(0);
