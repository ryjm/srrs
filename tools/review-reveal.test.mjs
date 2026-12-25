// The review page keeps a revealed back open across a render only while
// the render shows the same card at the same revision, so a grade key never
// answers a face the learner has not flipped. A page htmx puts back from its
// history cache is a render too. This runs the shell script embedded in
// desk/app/seer/index.hoon and the vendored htmx in headless Chromium,
// against pages shaped like +review-card and +grade-form.
// It skips when no Chromium is found; set CHROME_PATH to choose one.
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync } from "node:fs";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { delimiter, join, resolve } from "node:path";
import test from "node:test";
import { setTimeout as sleep } from "node:timers/promises";

const desk = new URL("../desk/", import.meta.url);
const index = (await readFile(new URL("app/seer/index.hoon", desk), "utf8")).split("\n");
const literals = (tag) => index.flatMap((line, start) => {
  if (line.trim() !== `;${tag}:'''`) return [];
  const end = index.findIndex((row, at) => at > start && row.trim() === "'''");
  return index.slice(start + 1, end);
}).join("\n");
const shell = literals("script");
const styles = literals("style");
const htmx = await readFile(new URL("lib/web/htmx-min.js", desk), "utf8");

const ANSWER = "/apps/seer/actions/conditional-answer";
const HOME = "/apps/seer";
const REVIEW = "/apps/seer/review";
const INBOX = "/apps/seer/inbox";
const LIBRARY = "/apps/seer/stacks";
const SETTINGS = "/apps/seer/settings";
const STACK = "/apps/seer/stack/~zod/notes";
const BROWSE = "/apps/seer/clay-browse";
const CARD = "~nec|shared|card";
const reveal = (revision) => `reveal|${CARD}|${revision}`;
const CALL_MS = 10_000;

function review(revision) {
  const form = (grade) => `
    <form class="grade" method="post" action="${ANSWER}" hx-post="${ANSWER}"
      hx-target="#seer-app" hx-select="#seer-app" hx-swap="outerHTML show:top"
      hx-disabled-elt=".grade-row button" data-grade="${grade}">
      <input type="hidden" name="head-revision" value="${revision}">
      <input type="hidden" name="answer" value="${grade}">
      <button type="submit" class="grade-btn grade-${grade}">${grade}</button>
    </form>`;
  return revision === null
    ? `<section id="session" class="review-session" data-review="" data-remaining="0"
         hx-get="${REVIEW}" hx-trigger="every 500ms" hx-target="this" hx-select="#session"
         hx-select-oob="#review-count" hx-disinherit="hx-select-oob" hx-swap="outerHTML"
         hx-push-url="false" hx-indicator="this">
         <div class="review-done" hx-target="#seer-app" hx-select="#seer-app"
           hx-push-url="true" hx-swap="outerHTML show:top" hx-indicator="#request-status">
           <div data-fresh><a href="${LIBRARY}">Open library</a></div>
           <div data-complete hidden><a href="${LIBRARY}">Open library</a></div>
         </div>
       </section>
       <dialog data-key-help><form method="dialog"><button>Close</button></form></dialog>`
    : `<section id="session" class="review-session" data-review="" data-remaining="1">
        <div><article class="review-card" data-review-card="" tabindex="-1"
          data-key-item="review|${CARD}">
          <header class="review-top"><div class="review-origin">Notes</div></header>
          <div class="review-prompt">front</div>
          <details class="flip" data-persist="${reveal(revision)}">
            <summary class="flip-bar">Show answer</summary>
            <div class="review-answer">back</div>
            <div class="grade-row">${["again", "hard", "good", "easy"].map(form).join("")}</div>
          </details>
        </article></div>
      </section>`;
}

function fileForm() {
  return `<form data-context-form>
    <select name="kind" data-context-type>
      <option value="note">Note</option>
      <option value="file">File</option>
    </select>
    <input name="label">
    <div data-context-kind="note"><textarea name="content"></textarea></div>
    <div data-context-kind="file">
      <input type="file" data-context-file>
      <span data-context-file-status></span>
      <input type="hidden" name="locator" data-context-file-locator>
      <textarea hidden name="content" data-context-file-content></textarea>
    </div>
    <button data-context-submit>Attach</button>
  </form>`;
}

function stackCards() {
  return `<div class="item-list">
    <details class="item" open>
      <summary class="item-summary">First</summary>
      <form class="ai-form">
        <textarea id="first-prompt"></textarea>
        <button type="submit">Send request</button>
      </form>
    </details>
    <details class="item">
      <summary class="item-summary">Second</summary>
      <form class="ai-form"><textarea id="second-prompt"></textarea></form>
    </details>
  </div>`;
}

// A stack page shaped like +stack-page and +item-row inside the app shell:
// the title bar and tab bar a narrow window fixes in place, and the cards of
// one inspector group, each holding a nested disclosure and a form.
function stackPage(count) {
  const card = (n) => `<details class="item" name="inspector" data-persist="card|~zod|notes|c${n}">
    <summary class="item-summary"><span class="item-copy">
      <span class="item-title">Card ${n}</span><span class="item-snippet">back ${n}</span>
    </span></summary>
    <div class="item-detail">
      <div class="card-content"><div class="prompt">front ${n}</div><div class="answer">back ${n}</div></div>
      <div class="item-actions"><form class="inline" method="post" action="${HOME}/actions/raise-item"
        hx-post="${HOME}/actions/raise-item"><button type="submit">Review next</button></form></div>
      <details class="card-assistant" data-persist="assistant|~zod|notes|c${n}"><summary>Assistant</summary>
        <form class="ai-form" method="post" action="${HOME}/actions/ask-card" hx-post="${HOME}/actions/ask-card">
          <textarea name="question"></textarea><button type="submit">Send request</button>
        </form>
      </details>
    </div>
  </details>`;
  return `<style>${styles}</style><div class="app-shell">
    <aside class="sidebar"><a class="brand" href="${REVIEW}">Seer</a>
      <nav class="primary-nav"><a class="nav-link" href="${REVIEW}">Review</a></nav></aside>
    <div class="workspace"><div class="content"><div class="stack-layout"><div class="item-list">
      ${Array.from({ length: count }, (_, n) => card(n)).join("")}
    </div></div></div></div></div>`;
}

// The card ring as the page shows it: the selected cards, where focus is (a
// card's title for its summary, else the element inside that card), and the
// open cards.
const cardRing = (browser) => browser.run(`(() => {
  const title = (el) => el.closest(".item")?.querySelector(".item-title").textContent;
  const at = document.activeElement;
  return [
    Array.from(document.querySelectorAll("[data-vim-selected]"), title).join(),
    at.matches(".item-summary") ? title(at) : title(at) + " " + at.localName,
    Array.from(document.querySelectorAll(".item[open]"), title).join(),
  ];
})()`);

// Open the stack page with .count cards in a window of the given size; the
// ship logs every request that is not a GET in .writes.
async function stackRing(t, exe, count, width, height) {
  const server = await ship(null);
  t.after(server.close);
  server.render = () => stackPage(count);
  const browser = await tab(t, exe);
  await browser.send("Emulation.setDeviceMetricsOverride", { width, height, mobile: false, deviceScaleFactor: 1 });
  // scroll at once, so a card's place can be read right after a key
  await browser.send("Emulation.setEmulatedMedia", { features: [
    { name: "prefers-reduced-motion", value: "reduce" },
  ] });
  await browser.open(server.origin + STACK);
  const keys = async (...list) => {
    for (const key of list) await browser.press(key);
    return cardRing(browser);
  };
  // put focus inside the open card, as Tab does
  const enter = (selector) => browser.run(`document.querySelector(".item[open] ${selector}").focus(); true`);
  return { server, browser, keys, enter };
}

function clayPicker() {
  const names = ["needle", ...Array.from({ length: 100 }, (_, i) => `f${i}`)];
  const links = names.map(name =>
    `<li><a class="clay-file" data-locator="/~zod/base/${name}/txt">${name}</a></li>`);
  return `<div class="clay-picker">
    <form class="clay-search"><input name="q"></form>
    <ul class="clay-results">
      <li class="clay-results-meta">showing 101 of 101 matches</li>
      ${links.join("")}
    </ul>
  </div>`;
}

function emptyClayPicker() {
  return `<details class="context-add"><summary>Add source</summary>
    <div class="clay-picker" data-clay-picker>
      <form class="clay-search" hx-get="${BROWSE}" hx-target="#clay-results-box"
        hx-swap="innerHTML" hx-select="ul.clay-results" hx-trigger="submit, change from:find select">
        <select name="desk"><option selected>base</option></select>
        <input name="q">
      </form>
      <div id="clay-results-box"></div>
    </div>
  </details>`;
}

// The review is at /apps/seer and /apps/seer/review; the inbox has no card.
function page(path, revision, content, notice) {
  return `<!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">
    <script src="/htmx.js"></script>
    <script>${shell}</script></head>
    <body hx-boost="true" hx-target="#seer-app" hx-select="#seer-app"
      hx-swap="outerHTML show:top"><main id="seer-app">
      <nav><a href="${REVIEW}">Review</a> <a href="${INBOX}">Inbox</a></nav>
      <span id="review-count">1</span><span id="request-status"></span>
      ${notice ? `<div id="request-notice" class="flash" role="status"><p>${notice}</p>
        <a href="${HOME}/activity">View activity</a></div>` : `<div id="request-notice" role="alert"></div>`}
      ${content ?? (path === LIBRARY ? "<h1>Library</h1>" :
        path === INBOX ? "<section>Inbox</section>" : path === STACK ? fileForm() + stackCards()
        : path === `${STACK}?add` || path === "/apps/seer/actions/new-item" ? `
          <style>${styles}</style>
          <section style="min-height: 80vh">Stack</section>
          <details class="card-composer"><summary class="add-card-trigger">Add card</summary>
            <form class="card-form" data-slug="card" hx-post="/apps/seer/actions/new-item">
              <input type="hidden" name="operation-id" value="${notice ? "retry" : "initial"}">
              <textarea name="front" required></textarea><textarea name="back" required></textarea>
              <input name="title" required>
              <details class="address"><summary>ID <output data-address></output></summary>
                <input name="name" required>
              </details>
              <button type="submit">Add card</button>
            </form>
          </details>`
        : path === `${STACK}?pick` ? emptyClayPicker()
        : path === `${STACK}?desk=base` ? clayPicker() : review(revision))}
    </main></body></html>`;
}

// The ship: the review shows .revision; each grade POST is logged and
// answered with the next of .answers, a [status, revision] pair, and pushes
// the review URL, as +render-action-page does.
async function ship(revision) {
  const state = { revision, answers: [], posts: [], writes: [], assets: new Map() };
  const server = createServer((req, res) => {
    let body = "";
    req.on("data", (chunk) => { body += chunk; });
    req.on("end", () => {
      if (req.method !== "GET") state.writes.push(req.url);
      if (req.url === "/htmx.js") {
        res.writeHead(200, { "content-type": "text/javascript" });
        res.end(htmx);
        return;
      }
      if (req.url.startsWith(`${BROWSE}?`)) return state.browse(res);
      if (state.assets.has(req.url)) {
        res.writeHead(200, { "cache-control": "max-age=3600" });
        res.end(state.assets.get(req.url));
        return;
      }
      const headers = { "content-type": "text/html" };
      let status = 200;
      let notice;
      if (req.method === "POST" && req.url === "/apps/seer/actions/new-item") {
        state.created = Object.fromEntries(new URLSearchParams(body));
        notice = state.addNotice ?? "Card added.";
      }
      if (req.method === "POST" && req.url === ANSWER) {
        const fields = new URLSearchParams(body);
        state.posts.push([fields.get("head-revision"), fields.get("answer")]);
        [status, state.revision] = state.answers.shift();
        headers["hx-push-url"] = REVIEW;
      }
      res.writeHead(status, headers);
      res.end(status === 500 ? "internal diagnostic" : page(req.url, state.revision, state.render?.(req), notice));
    });
  });
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  state.origin = `http://127.0.0.1:${server.address().port}`;
  state.close = () => new Promise((done) => {
    server.closeAllConnections();
    server.close(done);
  });
  return state;
}

function chromium() {
  if (process.env.CHROME_PATH) return process.env.CHROME_PATH;
  const names = ["chromium", "chromium-browser", "google-chrome", "google-chrome-stable"];
  for (const dir of (process.env.PATH ?? "").split(delimiter)) {
    for (const name of names) {
      if (dir && existsSync(join(dir, name))) return join(dir, name);
    }
  }
  return null;
}

// One headless tab, driven over the DevTools protocol. It only loads the
// local pages above, so it runs without the sandbox, which hosts that
// restrict user namespaces cannot provide. Chromium loads a profile's
// cookies only once it holds their encryption key, which by default it asks
// the desktop keyring for (the Keychain on macOS); a keyring that is locked
// or never answers holds every http request, the first navigation included,
// so the profile keeps its key itself.
async function tab(t, exe) {
  // Chromium puts a Unix socket under TMPDIR. A long absolute name can
  // exceed the socket limit, so resolve "." inside the private profile.
  const profile = await mkdtemp(resolve(tmpdir(), "sr-"));
  let proc, exited, socket;
  let closed = false;
  t.after(async () => {
    socket?.close();
    if (!closed) proc?.kill();
    await exited;
    await rm(profile, { recursive: true, force: true, maxRetries: 10, retryDelay: 100 });
  });
  proc = spawn(exe.includes("/") ? resolve(exe) : exe, [
    "--headless=new", "--no-sandbox", "--remote-debugging-port=0", `--user-data-dir=${profile}`,
    "--no-first-run", "--no-default-browser-check", "--disable-gpu",
    "--password-store=basic", "--use-mock-keychain", "about:blank",
  ], { cwd: profile, env: { ...process.env, TMPDIR: "." }, stdio: ["ignore", "ignore", "pipe"] });
  let port = null;
  let stderr = "";
  proc.stderr.setEncoding("utf8").on("data", chunk => {
    if (!port) stderr = (stderr + chunk).slice(-4096);
  });
  proc.once("error", error => { stderr = error.message; });
  // close follows the last stderr chunk, including on a failed spawn.
  exited = new Promise(done => proc.once("close", () => {
    closed = true;
    done();
  }));
  for (let tries = 0; tries < 200 && !port && !closed; tries += 1) {
    port = await readFile(join(profile, "DevToolsActivePort"), "utf8")
      .then((text) => text.split("\n")[0], () => null);
    if (!port) await sleep(50);
  }
  if (!port) assert.fail(`Chromium did not open a DevTools port\n${stderr.trim()}`);
  const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
  socket = new WebSocket(targets.find((target) => target.type === "page").webSocketDebuggerUrl);
  await new Promise((done, fail) => { socket.onopen = done; socket.onerror = fail; });
  const pending = new Map();
  let next = 0;
  socket.onmessage = ({ data }) => {
    const message = JSON.parse(data);
    const call = pending.get(message.id);
    if (!call) return;
    pending.delete(message.id);
    if (message.error) call.fail(new Error(message.error.message));
    else call.done(message.result);
  };
  // a call Chromium does not answer fails the test and names the call
  const send = (method, params = {}) => new Promise((done, fail) => {
    next += 1;
    const id = next;
    const timer = setTimeout(() => {
      pending.delete(id);
      const error = new Error(`Chromium did not answer ${method} in ${CALL_MS} ms`);
      fail(Object.assign(error, { unanswered: true }));
    }, CALL_MS);
    const settle = (end) => (value) => { clearTimeout(timer); end(value); };
    pending.set(id, { done: settle(done), fail: settle(fail) });
    socket.send(JSON.stringify({ id, method, params }));
  });
  const run = async (expression) => {
    const { result, exceptionDetails } = await send("Runtime.evaluate", {
      expression, awaitPromise: true, returnByValue: true,
    });
    if (exceptionDetails) throw new Error(exceptionDetails.text);
    return result.value;
  };
  const frame = () => run("new Promise((done) => requestAnimationFrame(() => done(true)))");
  // wait until the page's counter .name passes .before
  const until = async (name, before, message) => {
    for (let tries = 0; tries < 200; tries += 1) {
      if (await run(`window.${name}`) > before) break;
      await sleep(25);
    }
    assert.ok(await run(`window.${name}`) > before, message);
  };
  return {
    run,
    send,
    async open(url) {
      await send("Page.navigate", { url });
      for (let tries = 0; tries < 200; tries += 1) {
        // a document still committing may refuse the call; one that never
        // answers fails
        const ready = await run(
          "document.readyState === 'complete' && typeof htmx === 'object'",
        ).catch((error) => { if (error.unanswered) throw error; return false; });
        if (ready) break;
        await sleep(25);
      }
      // count grade requests as htmx issues them, swaps as they settle,
      // toggles as the page sees them, and pages put back from history,
      // keeping the markup history had cached
      await run(`window.grades = 0; window.settled = 0; window.toggled = 0;
        window.restored = 0;
        document.addEventListener("htmx:beforeRequest", (e) => {
          if (e.detail.elt.hasAttribute("data-grade")) window.grades += 1;
        });
        document.addEventListener("htmx:afterSettle", () => { window.settled += 1; });
        document.addEventListener("toggle", () => { window.toggled += 1; }, true);
        document.addEventListener("htmx:historyRestore", (e) => {
          window.restored += 1;
          window.cached = e.detail.item ? e.detail.item.content : null;
        });
        true`);
    },
    async press(key) {
      const code = key.length > 1 ? key : key === " " ? "Space" : `Digit${key}`;
      const text = key === "Escape" ? "" : key === "Enter" ? "\r" : key;
      const keyCode = key === "Escape" ? 27 : text.charCodeAt(0);
      await send("Input.dispatchKeyEvent", {
        type: "keyDown", key, code, text, windowsVirtualKeyCode: keyCode,
      });
      await send("Input.dispatchKeyEvent", {
        type: "keyUp", key, code, windowsVirtualKeyCode: keyCode,
      });
    },
    // run .act, then wait for the swap it starts to settle
    async swap(act) {
      const before = await run("window.settled");
      if (act) await act();
      await until("settled", before, "the swap did not settle");
      await frame();
    },
    // open the back with space. the browser sends the toggle event the
    // page keeps the reveal by as a later task, so wait for it, as a
    // learner's next key would
    async flip() {
      const before = await run("window.toggled");
      await this.press(" ");
      await until("toggled", before, "the back did not open");
    },
    // click a link; htmx boosts it and pushes its URL
    follow(href) {
      return this.swap(() => run(`document.querySelector('a[href="${href}"]').click(); true`));
    },
    // render the review again, with a GET that leaves history alone
    refresh() {
      return this.swap(() => run(`htmx.ajax("GET", "${REVIEW}",
        { target: "#seer-app", select: "#seer-app", swap: "outerHTML" }).then(() => true)`));
    },
    // go back a page, and wait for htmx to put it back
    async back() {
      const before = await run("window.restored");
      await run("history.back(); true");
      await until("restored", before, "the page was not put back");
      await frame();
    },
    shown: () => run(`document.querySelector("[data-review] details.flip")
      ?.getAttribute("data-persist") ?? null`),
    revealed: () => run(`document.querySelector("[data-review] details.flip").open`),
    grades: () => run("window.grades"),
    cached: () => run("window.cached"),
  };
}

test("Chromium startup failures report stderr or the spawn error", async (t) => {
  const dir = await mkdtemp(join(tmpdir(), "seer-startup-"));
  t.after(() => rm(dir, { recursive: true, force: true }));
  const exe = join(dir, "browser");
  await writeFile(exe, `#!/bin/sh
printf %s "$(cd "$TMPDIR" && pwd)" > "$0.tmp"
echo "Socket path too long" >&2
exit 1
`, { mode: 0o755 });
  await t.test("a failed browser leaves no temporary directory", async (t) => {
    await assert.rejects(tab(t, exe), /did not open a DevTools port\nSocket path too long/);
  });
  const scratch = await readFile(`${exe}.tmp`, "utf8");
  assert.ok(scratch && !existsSync(scratch), "browser scratch directory was removed");
  await assert.rejects(tab(t, join(dir, "missing")), /ENOENT/);
});

function styledPage(content) {
  const html = `<!doctype html><html><head>
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <style>${styles}</style><script>${htmx}</script><script>${shell}</script>
    </head><body><main id="seer-app">${content}</main></body></html>`;
  return `data:text/html;base64,${Buffer.from(html).toString("base64")}`;
}

test("increased contrast gives panel dividers the same edge as inputs", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const browser = await tab(t, exe);
  await browser.open(styledPage('<div class="panel"><input></div>'));
  for (const value of ["light", "dark"]) {
    await browser.send("Emulation.setEmulatedMedia", { features: [
      { name: "prefers-color-scheme", value }, { name: "prefers-contrast", value: "more" },
    ] });
    const [line, edge] = await browser.run(`['.panel', 'input'].map(selector =>
      getComputedStyle(document.querySelector(selector)).borderTopColor)`);
    assert.equal(line, edge, value);
  }
});
test("a second tap on Show answer cannot grade, but a later tap or an immediate key can", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship("0v1");
  t.after(server.close);
  const browser = await tab(t, exe);
  server.render = () => `<style>${styles}</style>${review(server.revision)}`;
  for (const [width, height, mobile] of [[1440, 900, false], [390, 844, true]]) {
    await browser.send("Emulation.setDeviceMetricsOverride", { width, height, mobile, deviceScaleFactor: 1 });
    await browser.send("Emulation.setTouchEmulationEnabled", { enabled: mobile });
    await browser.send("Emulation.setEmulatedMedia", { features: [
      { name: "prefers-reduced-motion", value: mobile ? "reduce" : "no-preference" },
    ] });
    for (const keyboard of [false, true]) {
      server.revision = "0v1";
      server.answers.push([200, "0v2"]);
      await browser.open(server.origin + REVIEW);
      const point = await browser.run(`(() => {
        const r = document.querySelector(".flip-bar").getBoundingClientRect();
        return { x: r.left + r.width * 0.625, y: r.top + r.height / 2 };
      })()`);
      const tap = async (clickCount) => {
        if (mobile) {
          await browser.send("Input.dispatchTouchEvent", { type: "touchStart", touchPoints: [point] });
          await browser.send("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] });
        } else {
          for (const type of ["mousePressed", "mouseReleased"]) {
            await browser.send("Input.dispatchMouseEvent", { type, ...point, button: "left", clickCount });
          }
        }
      };
      const before = server.posts.length;
      await tap(1);
      assert.equal(await browser.revealed(), true);
      if (keyboard) {
        await browser.swap(() => browser.press("2"));
      } else {
        await sleep(60);
        await tap(2);
        await sleep(350);
        assert.equal(await browser.grades(), 0);
        assert.equal(await browser.revealed(), true);
        await browser.swap(() => tap(1));
      }
      assert.deepEqual(server.posts.slice(before), [["0v1", keyboard ? "hard" : "good"]]);
      assert.equal(await browser.revealed(), false);
    }
  }
});

test("revealing a long answer keeps the card and dock still on desktop and touch", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const browser = await tab(t, exe);
  for (const [width, height, mobile] of [[1440, 900, false], [390, 844, true]]) {
    await browser.send("Emulation.setDeviceMetricsOverride", { width, height, mobile, deviceScaleFactor: 1 });
    await browser.send("Emulation.setTouchEmulationEnabled", { enabled: mobile });
    await browser.open(styledPage(review("0v1").replace(">back<", `>${"long answer ".repeat(150)}<`)));
    const rects = () => browser.run(`['.review-card', '.flip[open] .grade-row, .flip:not([open]) .flip-bar']
      .map(s => document.querySelector(s).getBoundingClientRect().toJSON())`);
    const closed = await rects();
    await browser.flip();
    assert.deepEqual(await rects(), closed);
    assert.ok(await browser.run(`document.querySelector('.review-answer').scrollHeight >
      document.querySelector('.review-answer').clientHeight`));
    assert.ok(closed[1].bottom <= height);
    if (mobile) assert.equal(closed[1].height, 64);
    assert.equal(await browser.run(`getComputedStyle(document.querySelector('.review-answer')).transitionDuration`), "0s");
  }
});
test("stack names derive an editable address without overwriting a manual choice", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const browser = await tab(t, exe);
  await browser.open(styledPage(`<form data-slug="stack">
    <input name="title"><output data-address></output><input name="name"></form>`));
  const type = (field, text) => browser.run(`(() => {
    const form = document.querySelector("form");
    const input = form.elements.namedItem("${field}");
    input.value = ${JSON.stringify(text)};
    input.dispatchEvent(new Event("input", { bubbles: true }));
    return [form.elements.namedItem("name").value, form.querySelector("output").value];
  })()`);
  assert.deepEqual(await type("title", "Urbit basics!"), ["urbit-basics", "urbit-basics"]);
  assert.deepEqual(await type("title", "2 + 2"), ["stack-2-2", "stack-2-2"]);
  await type("name", "sums");
  assert.deepEqual(await type("title", "Arithmetic"), ["sums", "sums"]);
});
test("a keyboard save derives the card title and ID and leaves Front ready for another card", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${STACK}?add`);
  await browser.run(`document.querySelector("summary").click(); true`);
  await browser.run(`document.querySelector('[name="front"]').focus(); true`);
  for (const modifiers of [2, 4]) {
    await browser.send("Input.insertText", { text: "What is Nock?" });
    await browser.run(`document.querySelector('[name="back"]').focus(); true`);
    await browser.send("Input.insertText", { text: "A virtual machine" });
    await browser.swap(() => browser.send("Input.dispatchKeyEvent", {
      type: "keyDown", key: "Enter", code: "Enter", modifiers, windowsVirtualKeyCode: 13,
    }));
    assert.deepEqual(server.created, { front: "What is Nock?", back: "A virtual machine",
      title: "What is Nock?", name: "what-is-nock", "operation-id": modifiers === 2 ? "initial" : "retry" });
    assert.deepEqual(await browser.run(`[document.activeElement.name, document.activeElement.value,
      document.querySelector("details").open]`), ["front", "", true]);
  }
});
test("Activity groups adjacent receipts by local day, not UTC day", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const browser = await tab(t, exe);
  await browser.send("Emulation.setTimezoneOverride", { timezoneId: "America/Los_Angeles" });
  const row = (iso) => `<details class="activity-row"><summary>
    <time datetime="${iso}">${iso}</time></summary></details>`;
  await browser.open(styledPage(`<div class="activity-list">${row("2026-01-02T08:30:00Z")}
    ${row("2026-01-02T07:30:00Z")}${row("2026-01-01T23:00:00Z")}</div>`));
  const groups = await browser.run(`Array.from(document.querySelector('.activity-list').children,
    child => child.tagName === 'H3' ? child.textContent : 'row')`);
  const days = await browser.run(`['2026-01-02', '2026-01-01'].map(date =>
    new Intl.DateTimeFormat(undefined, {dateStyle: 'medium'}).format(new Date(date + 'T12:00:00')))`);
  assert.deepEqual(groups, [days[0], "row", days[1], "row", "row"]);
});

test("a refused mobile add keeps the notice and draft together and retries with the new operation", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  server.addNotice = "A card already uses this identifier in the stack. Open that card, or choose a different identifier for the new card.";
  const browser = await tab(t, exe);
  await browser.send("Emulation.setDeviceMetricsOverride", { width: 390, height: 844, mobile: true, deviceScaleFactor: 1 });
  await browser.send("Emulation.setTouchEmulationEnabled", { enabled: true });
  await browser.open(`${server.origin}${STACK}?add`);
  await browser.run(`document.querySelector(".add-card-trigger").click()`);
  const type = async (name, text) => {
    await browser.run(`document.querySelector('[name="${name}"]').select()`);
    await browser.send("Input.insertText", { text });
  };
  await type("front", "One?");
  await type("back", "A response worth keeping.");
  await type("title", "My title");
  await browser.run(`document.querySelector(".address").open = true`);
  await type("name", "one");
  const save = () => browser.swap(() => browser.run(`document.querySelector(".card-form button").click()`));
  await save();
  assert.deepEqual(server.created, { front: "One?", back: "A response worth keeping.",
    title: "My title", name: "one", "operation-id": "initial" });
  assert.deepEqual(await browser.run(`(() => {
    const notice = document.querySelector(".card-composer[open] #request-notice");
    const r = notice.getBoundingClientRect();
    return [notice.querySelector("p").innerText, r.top >= 0 && r.bottom <= innerHeight && r.height > 0,
      document.activeElement.name !== "front", document.querySelector("[data-address]").value,
      Object.fromEntries(new FormData(document.querySelector(".card-form")))];
  })()`), [server.addNotice, true, true, "one", { ...server.created, "operation-id": "retry" }]);
  server.addNotice = "Card added.";
  await type("front", "Revised?");
  await type("name", "two");
  await save();
  assert.deepEqual(server.created, { front: "Revised?", back: "A response worth keeping.",
    title: "My title", name: "two", "operation-id": "retry" });
  assert.deepEqual(await browser.run(`[document.activeElement.name, document.activeElement.value]`), ["front", ""]);
});

test("creation and subscription patterns reject malformed IDs in Chromium", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const browser = await tab(t, exe);
  // An invalid HTML pattern silently accepts every value. Exercise the
  // literal constraints in the form arms with the browser's own parser.
  const patterns = (arm) => {
    const from = index.findIndex(line => line.trim() === `++  ${arm}`);
    const to = index.findIndex((line, at) => at > from && line.trim().startsWith("++"));
    return index.slice(from, to).flatMap(line => {
      const attr = line.match(/\[%pattern (".*")\]/);
      return attr ? [JSON.parse(attr[1])] : [];
    });
  };
  const allowed = (pattern, values) => browser.run(`(() => {
    const input = document.createElement("input");
    input.pattern = ${JSON.stringify(pattern)};
    return ${JSON.stringify(values)}.filter(value => {
      input.value = value;
      return input.checkValidity();
    });
  })()`);
  const [ship, stack] = patterns("subscription-form");
  const [created] = patterns("new-stack-form");
  const [card] = patterns("add-card-form");
  for (const pattern of [created, card, stack]) {
    assert.deepEqual(await allowed(pattern, ["a", "a-2", "2a", "A", "a/b"]), ["a", "a-2"]);
  }
  assert.deepEqual(await allowed(ship, ["~zod", "~sampel-palnet", "zod", "~2"]), ["~zod", "~sampel-palnet"]);
});

test("an unconfirmed grade raises an alert without exposing the error response", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship("0v1");
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${REVIEW}`);
  await browser.flip();
  server.answers.push([500, "0v2"]);
  await browser.run(`new Promise(resolve => {
    document.addEventListener("htmx:afterRequest", () => resolve(true), { once: true });
    document.querySelector('[data-grade="hard"] button').click();
  })`);
  const alert = () => browser.run(`document.querySelector('[role="alert"]')?.innerText`);
  const warning = await alert();
  assert.ok(warning);
  assert.doesNotMatch(warning, /internal diagnostic/);
  assert.equal(await browser.revealed(), true);
  assert.deepEqual(server.posts, [["0v1", "hard"]]);
  server.answers.push([409, "0v2"]);
  await browser.swap(() => browser.press("2"));
  assert.equal(await browser.shown(), reveal("0v2"));
  assert.ok(!await alert());
});

test("a revision that comes back after a refused answer is closed", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship("0v1");
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${REVIEW}`);
  assert.equal(await browser.shown(), reveal("0v1"));
  await browser.press("3");
  assert.equal(await browser.grades(), 0);
  // flip and grade; the ship refuses it and shows the card at 0v2
  await browser.flip();
  assert.equal(await browser.revealed(), true);
  server.answers.push([409, "0v2"]);
  await browser.swap(() => browser.press("1"));
  assert.equal(await browser.shown(), reveal("0v2"));
  assert.equal(await browser.revealed(), false);
  await browser.press("3");
  assert.equal(await browser.grades(), 1);
  // flip and grade again; a stack renamed and renamed back returns 0v1
  await browser.flip();
  server.answers.push([409, "0v1"]);
  await browser.swap(() => browser.press("2"));
  assert.equal(await browser.shown(), reveal("0v1"));
  assert.equal(await browser.revealed(), false);
  await browser.press("3");
  assert.equal(await browser.grades(), 2);
  // only a new flip grades it
  await browser.flip();
  server.answers.push([200, null]);
  await browser.swap(() => browser.press("4"));
  assert.equal(await browser.grades(), 3);
  assert.deepEqual(server.posts, [["0v1", "again"], ["0v2", "hard"], ["0v1", "easy"]]);
});

test("Escape hides a keyboard reveal and disarms grading before and after a swap", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship("0v1");
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${REVIEW}`);
  for (const refresh of [false, true]) {
    await browser.flip();
    if (refresh) await browser.refresh();
    assert.equal(await browser.revealed(), true);
    await browser.press("Escape");
    assert.equal(await browser.revealed(), false);
    await browser.press("3");
    assert.equal(await browser.grades(), 0);
  }
});

test("the same card at the same revision stays revealed across a refresh", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship("0v1");
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${REVIEW}`);
  await browser.flip();
  await browser.refresh();
  assert.equal(await browser.shown(), reveal("0v1"));
  assert.equal(await browser.revealed(), true);
  server.answers.push([200, null]);
  await browser.swap(() => browser.press(" "));
  assert.equal(await browser.grades(), 1);
  assert.deepEqual(server.posts, [["0v1", "good"]]);
});

test("a back left open is closed when Back brings its page back", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship("0v1");
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${REVIEW}`);
  await browser.flip();
  assert.equal(await browser.revealed(), true);
  await browser.follow(INBOX);
  assert.equal(await browser.shown(), null);
  // htmx puts the review back from its history cache, back open
  await browser.back();
  assert.match(await browser.cached(), /<details class="flip"[^>]* open=""/);
  assert.equal(await browser.shown(), reveal("0v1"));
  assert.equal(await browser.revealed(), false);
  await browser.press("3");
  assert.equal(await browser.grades(), 0);
  // only a new flip grades it
  await browser.flip();
  server.answers.push([200, null]);
  await browser.swap(() => browser.press("3"));
  assert.equal(await browser.grades(), 1);
  assert.deepEqual(server.posts, [["0v1", "good"]]);
});

test("Open library replaces the app and pushes the URL from empty and finished reviews", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  const browser = await tab(t, exe);
  for (const block of ["fresh", "complete"]) {
    if (block === "complete") server.revision = "0v1";
    await browser.open(`${server.origin}${REVIEW}`);
    if (block === "complete") {
      await browser.flip();
      server.answers.push([200, null]);
      await browser.swap(() => browser.press("3"));
    }
    const link = `[data-${block}] a`;
    assert.ok(await browser.run(`document.querySelector("${link}").getClientRects().length`));
    await browser.swap(() => browser.run(`document.querySelector("${link}").click()`));
    assert.deepEqual(await browser.run(`[location.pathname, document.querySelector("h1")?.textContent,
      !!document.querySelector("#review-count")]`), [LIBRARY, "Library", true]);
  }
});

function pollRegion(id, path, body, waiting = true) {
  if (!waiting) return `<div class="poll-region" id="${id}">${body}</div>`;
  return `<div class="poll-region" id="${id}" hx-get="${path}" hx-trigger="every 250ms"
    hx-target="this" hx-select="#${id}" hx-select-oob="#review-count" hx-disinherit="hx-select-oob"
    hx-swap="outerHTML" hx-push-url="false" hx-indicator="this">
    <div hx-target="#seer-app" hx-select="#seer-app" hx-swap="outerHTML show:top"
      hx-indicator="#request-status">${body}</div></div>`;
}

test("sign-in and change polls advance after a click without losing the focused row", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  const browser = await tab(t, exe);
  for (const [path, id, key, start, result] of [
    [SETTINGS, "login-panel", "login|codex", "Sign in", "Open sign-in page"],
    [SETTINGS, "provider-codex", "login|codex", "Sign in", "Open sign-in page"],
    [INBOX, "change-0x4d1ad59d7e0f200fb6c82baa2df1699d", "change|update", "Prepare changes", "Ready to review"],
  ]) {
    let started = false;
    server.render = (req) => {
      const waiting = req.method === "POST";
      if (waiting) started = true;
      const action = path === SETTINGS ? "request-login" : "start-change";
      const body = !started ? `<form hx-post="${HOME}/actions/${action}" hx-swap="outerHTML">
        <button type="submit">${start}</button></form>` : waiting ? "Pending" : result;
      const row = `<article data-key-item="${key}" tabindex="-1">${body}</article>`;
      if (id !== "login-panel") return pollRegion(id, path, row, waiting);
      return `<section id="login-panel">${waiting ? `<span hidden hx-get="${path}" hx-trigger="every 250ms"
        hx-target="#login-panel" hx-select="#login-panel" hx-swap="outerHTML"></span>` : ""}${row}</section>`;
    };
    await browser.open(server.origin + path);
    const point = await browser.run(`(() => {
      const r = document.querySelector("button").getBoundingClientRect();
      return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
    })()`);
    await browser.swap(async () => {
      for (const type of ["mousePressed", "mouseReleased"]) {
        await browser.send("Input.dispatchMouseEvent", { type, ...point, button: "left", clickCount: 1 });
      }
    });
    const row = () => browser.run(`[document.activeElement.dataset.keyItem,
      document.querySelector("article").textContent]`);
    assert.deepEqual(await row(), [key, "Pending"]);
    await browser.swap();
    assert.deepEqual(await row(), [key, result]);
  }
});

test("polls protect active controls and unfocused drafts but not nested actions", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  const browser = await tab(t, exe);
  let polls = 0;
  server.render = req => {
    if (req.method === "POST") return "<h1>Saved</h1>";
    return pollRegion("change-1", INBOX, polls++ ? "Updated" : `
      <form hx-post="${HOME}/actions/request-change">
        <input><textarea></textarea><select><option>One</option></select>
        <div contenteditable></div><button>Save</button>
      </form>`);
  };
  await browser.open(server.origin + INBOX);
  for (const selector of ["input", "select", "[contenteditable]", "textarea", "button"]) {
    await browser.run(`document.querySelector("${selector}").focus(); true`);
    if (selector === "textarea") await browser.send("Input.insertText", { text: "draft" });
    await browser.run(`new Promise(resolve => document.addEventListener(
      "htmx:afterRequest", () => resolve(true), { once: true }))`);
    assert.equal(await browser.run(`document.activeElement.matches("${selector}")`), true);
  }
  assert.equal(await browser.run(`document.querySelector("textarea").value`), "draft");
  await browser.swap(() => browser.press("Enter"));
  assert.deepEqual(await browser.run(`[document.querySelector("h1").textContent,
    !!document.querySelector("#review-count")]`), ["Saved", true]);
});

test("question polls keep a reveal only for the same card and revision", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship("0v1");
  t.after(server.close);
  const browser = await tab(t, exe);
  const id = "questions-0x1fbda772a27b84488f0dae4f4e1ecde2";
  let next = "0v1";
  let card = CARD;
  let waiting = true;
  server.render = req => {
    if (req.method === "POST") return;
    const history = pollRegion(card === CARD ? id : "questions-other", REVIEW,
      waiting ? "Pending" : "Answered", waiting);
    return review(next).replaceAll(CARD, card).replace(">front<", `>front ${next}<`)
      .replace(">back<", `>back ${next}<`).replace("</article>",
        `</article><div class="assistant">${history}<textarea></textarea></div>`);
  };
  await browser.open(server.origin + REVIEW);
  await browser.flip();
  await browser.run(`document.querySelector("textarea").value = "follow-up"`);
  await browser.swap();
  assert.equal(await browser.revealed(), true);
  next = "0v2";
  waiting = false;
  await browser.swap();
  assert.deepEqual(await browser.run(`[".review-prompt", ".review-answer", ".poll-region"]
    .map(s => document.querySelector(s).textContent)`), ["front 0v2", "back 0v2", "Answered"]);
  assert.equal(await browser.run(`document.querySelector("textarea").value`), "follow-up");
  assert.equal(await browser.shown(), reveal(next));
  assert.equal(await browser.revealed(), false);
  await browser.press("3");
  assert.equal(await browser.grades(), 0);
  await browser.flip();
  server.answers.push([200, null]);
  await browser.swap(() => browser.press("3"));
  assert.deepEqual(server.posts, [["0v2", "good"]]);

  waiting = true;
  await browser.open(server.origin + REVIEW);
  await browser.flip();
  card = "~nec|shared|other";
  waiting = false;
  await browser.swap();
  assert.equal(await browser.shown(), `reveal|${card}|${next}`);
  assert.equal(await browser.revealed(), false);
});

test("a completed question updates the inspector without replacing its drafts", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  const browser = await tab(t, exe);
  let waiting = true;
  server.render = () => {
    const value = waiting ? "old" : "new";
    return `<details class="item" open><summary class="item-summary">
      <span class="item-copy">${value} title</span></summary>
      <div class="card-content">${value} front and back</div>
      ${pollRegion("questions-0x1234", STACK, value, waiting)}<textarea></textarea></details>`;
  };
  await browser.open(server.origin + STACK);
  await browser.run(`document.querySelector("textarea").focus()`);
  await browser.send("Input.insertText", { text: "draft" });
  waiting = false;
  await browser.swap();
  assert.deepEqual(await browser.run(`[document.querySelector(".item-copy").textContent,
    document.querySelector(".card-content").textContent, document.activeElement.value]`),
    ["new title", "new front and back", "draft"]);
});

test("review polls leave keyboard help open and resume swaps after close", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${REVIEW}`);
  await browser.press("?");
  const focused = () => browser.run(`document.activeElement.matches("dialog[open] button")`);
  assert.equal(await focused(), true);
  server.revision = "0v1";
  await browser.run(`new Promise(resolve => document.addEventListener(
    "htmx:afterRequest", () => resolve(true), { once: true }))`);
  assert.equal(await focused(), true);
  await browser.swap(() => browser.press("Enter"));
  assert.equal(await browser.shown(), reveal("0v1"));
});

test("a revision revealed before Back is closed when a 409 brings it back", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship("0v2");
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${HOME}`);
  assert.equal(await browser.shown(), reveal("0v2"));
  // by the Review link the ship shows 0v1; flip it, and a refresh at the
  // same revision keeps it open
  server.revision = "0v1";
  await browser.follow(REVIEW);
  assert.equal(await browser.shown(), reveal("0v1"));
  await browser.flip();
  await browser.refresh();
  assert.equal(await browser.revealed(), true);
  // Back puts 0v2 back from the history cache, closed
  await browser.back();
  assert.equal(await browser.shown(), reveal("0v2"));
  assert.equal(await browser.revealed(), false);
  // flip and grade it; the ship refuses it and shows 0v1
  await browser.flip();
  server.answers.push([409, "0v1"]);
  await browser.swap(() => browser.press("3"));
  assert.equal(await browser.shown(), reveal("0v1"));
  assert.equal(await browser.revealed(), false);
  await browser.press("3");
  assert.equal(await browser.grades(), 1);
  // only a new flip grades it
  await browser.flip();
  server.answers.push([200, null]);
  await browser.swap(() => browser.press("3"));
  assert.equal(await browser.grades(), 2);
  assert.deepEqual(server.posts, [["0v2", "good"], ["0v1", "good"]]);
});

test("Back to the same card at the same revision keeps it revealed", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship("0v1");
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${HOME}`);
  await browser.follow(REVIEW);
  await browser.flip();
  assert.equal(await browser.revealed(), true);
  // Back puts /apps/seer back from the history cache with the back closed,
  // but the card was on screen at that revision throughout
  await browser.back();
  assert.doesNotMatch(await browser.cached(), /<details class="flip"[^>]* open=""/);
  assert.equal(await browser.shown(), reveal("0v1"));
  assert.equal(await browser.revealed(), true);
  server.answers.push([200, null]);
  await browser.swap(() => browser.press("3"));
  assert.equal(await browser.grades(), 1);
  assert.deepEqual(server.posts, [["0v1", "good"]]);
});

test("Enter on a focused submit button submits instead of reentering the form", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${STACK}`);
  await browser.run(`const button = document.querySelector(".ai-form button");
    window.submits = 0;
    button.form.addEventListener("submit", event => {
      event.preventDefault();
      if (event.submitter === button) window.submits += 1;
    }, true);
    button.focus()`);
  await browser.press("Enter");
  assert.equal(await browser.run("window.submits"), 1);
});

test("the assistant shortcut follows the selected card past an open card", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${STACK}`);
  await browser.press("k");
  assert.equal(await browser.run("document.activeElement.textContent"), "Second");
  await browser.press("g");
  await browser.press("a");
  assert.equal(await browser.run("document.activeElement.id"), "second-prompt");
});

test("j and k ring the stack cards and wrap at both ends, and o, l and h act on the selected card", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const { server, browser, keys } = await stackRing(t, exe, 3, 1000, 800);
  assert.deepEqual(await keys("j"), ["Card 0", "Card 0", ""]);
  assert.deepEqual(await keys("k"), ["Card 2", "Card 2", ""]);
  assert.deepEqual(await keys("j"), ["Card 0", "Card 0", ""]);
  assert.deepEqual(await keys("j"), ["Card 1", "Card 1", ""]);
  // only the selected card draws the ring
  assert.deepEqual(await browser.run(`Array.from(document.querySelectorAll(".item-summary"),
    summary => getComputedStyle(summary).outlineStyle)`), ["none", "solid", "none"]);
  assert.deepEqual(await keys("o"), ["Card 1", "Card 1", "Card 1"]);
  assert.deepEqual(await keys("o"), ["Card 1", "Card 1", ""]);
  assert.deepEqual(await keys("l"), ["Card 1", "Card 1", "Card 1"]);
  assert.deepEqual(await keys("h"), ["Card 1", "Card 1", ""]);
  assert.deepEqual(server.writes, []);
});

test("on a wide window the inspector shows the card the ring selects", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const { server, keys, enter } = await stackRing(t, exe, 3, 1440, 900);
  assert.deepEqual(await keys("j"), ["Card 0", "Card 0", "Card 0"]);
  assert.deepEqual(await keys("j"), ["Card 1", "Card 1", "Card 1"]);
  assert.deepEqual(await keys("k", "k"), ["Card 2", "Card 2", "Card 2"]);
  // from the detail pane, Escape returns to the card's row in the list
  await enter(".card-assistant > summary");
  assert.deepEqual(await keys("Escape"), ["Card 2", "Card 2", "Card 2"]);
  assert.deepEqual(server.writes, []);
});

test("j, k and Escape start from the card that holds focus", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const { server, keys, enter } = await stackRing(t, exe, 4, 1000, 800);
  await keys("j", "j", "l");
  await enter(".card-assistant > summary");
  assert.deepEqual(await keys("j"), ["Card 2", "Card 2", "Card 1"]);
  await keys("l");
  await enter(".item-actions button");
  assert.deepEqual(await keys("k"), ["Card 1", "Card 1", "Card 2"]);
  // i enters the selected card's assistant; Escape comes back to the card
  assert.deepEqual(await keys("i"), ["Card 1", "Card 1 textarea", "Card 1"]);
  assert.deepEqual(await keys("Escape"), ["Card 1", "Card 1", "Card 1"]);
  await enter(".card-assistant > summary");
  assert.deepEqual(await keys("Escape"), ["Card 1", "Card 1", "Card 1"]);
  assert.deepEqual(await keys("j"), ["Card 2", "Card 2", "Card 1"]);
  assert.deepEqual(server.writes, []);
});

test("a swap keeps the cursor on its card, wherever in the card focus was", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const { server, browser, keys, enter } = await stackRing(t, exe, 4, 1000, 800);
  const refresh = () => browser.swap(() => browser.run(`htmx.ajax("GET", "${STACK}",
    { target: "#seer-app", select: "#seer-app", swap: "outerHTML" }).then(() => true)`));
  await keys("j", "j");
  await refresh();
  assert.deepEqual(await cardRing(browser), ["Card 1", "Card 1", ""]);
  // the page keeps a card open across a swap once it has seen the toggle
  const toggled = await browser.run("window.toggled");
  await keys("l");
  for (let tries = 0; tries < 200 && await browser.run("window.toggled") === toggled; tries += 1) await sleep(25);
  await enter(".card-assistant > summary");
  await refresh();
  assert.deepEqual(await cardRing(browser), ["Card 1", "Card 1 summary", "Card 1"]);
  assert.deepEqual(await keys("j"), ["Card 2", "Card 2", "Card 1"]);
  assert.deepEqual(server.writes, []);
});

test("the ring keeps the selected card clear of a narrow window's fixed bars", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const { browser, keys } = await stackRing(t, exe, 16, 600, 800);
  // the focused card, and whether it is below the title bar and above the tab bar
  const place = () => browser.run(`(() => {
    const box = (selector) => document.querySelector(selector).getBoundingClientRect();
    const card = document.activeElement.getBoundingClientRect();
    return [card.top >= box(".brand").bottom, card.bottom <= box(".primary-nav").top];
  })()`);
  // k wraps to the last card, below the fold; j wraps back to the first
  assert.deepEqual([await keys("k"), await place()], [["Card 15", "Card 15", ""], [true, true]]);
  assert.deepEqual([await keys("j"), await place()], [["Card 0", "Card 0", ""], [true, true]]);
});

test("clearing a local file discards its bytes and any pending read", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${STACK}`);
  const states = await browser.run(`(async () => {
    const form = document.querySelector("[data-context-form]");
    const kind = form.querySelector("[data-context-type]");
    kind.value = "file";
    kind.dispatchEvent(new Event("change", { bubbles: true }));
    const input = form.querySelector("[data-context-file]");
    const select = file => {
      const transfer = new DataTransfer();
      if (file) transfer.items.add(file);
      input.files = transfer.files;
      input.dispatchEvent(new Event("change", { bubbles: true }));
    };
    const values = () => {
      const data = new FormData(form);
      return [data.get("locator"), data.get("content"), form.querySelector("button").disabled];
    };
    let reading;
    const file = new File(["first"], "notes.txt");
    file.text = () => reading = File.prototype.text.call(file);
    select(file);
    await reading;
    const ready = values();
    select(null);
    const cleared = values();
    select(file);
    select(null);
    await reading;
    return [ready, cleared, values()];
  })()`);
  assert.deepEqual(states, [["notes.txt", "first", false], ["", "", true], ["", "", true]]);
});

test("Back restores source fields without a stale local file", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${STACK}`);
  const prepared = await browser.run(`(async () => {
    const kind = document.querySelector("[data-context-type]");
    kind.value = "file";
    kind.dispatchEvent(new Event("change", { bubbles: true }));
    const input = document.querySelector("[data-context-file]");
    const transfer = new DataTransfer();
    const file = new File(["draft"], "notes.txt");
    let reading;
    file.text = () => reading = File.prototype.text.call(file);
    transfer.items.add(file);
    input.files = transfer.files;
    input.dispatchEvent(new Event("change", { bubbles: true }));
    await reading;
    return new FormData(input.form).get("locator");
  })()`);
  assert.equal(prepared, "notes.txt");
  await browser.follow(INBOX);
  await browser.back();
  const restored = await browser.run(`(() => {
    const form = document.querySelector("[data-context-form]");
    const note = form.querySelector('[data-context-kind="note"] textarea');
    note.value = "new note";
    const data = new FormData(form);
    return [data.get("kind"), data.get("content"), data.get("locator"),
      form.querySelector("[data-context-file-status]").textContent];
  })()`);
  assert.deepEqual(restored, ["note", "new note", null, ""]);
});

function togglePicker(browser, event = "toggle", timeout = 0) {
  return browser.run(`new Promise(resolve => {
    htmx.config.timeout = ${timeout};
    document.addEventListener("${event}", () => resolve(true), { once: true, capture: true });
    document.querySelector("summary").click();
  })`);
}

test("the Clay picker retries blocked submissions but not pending or empty listings", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  let release;
  const pending = new Promise(resolve => { release = resolve; });
  server.browse = async res => {
    await pending;
    res.end('<ul class="clay-results"><li class="clay-results-meta">no files match</li></ul>');
  };
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${STACK}?pick`);
  await browser.run(`window.picker = document.querySelector(".clay-search");
    window.blocked = [];
    picker.elements.q.required = true;
    for (const event of ["invalid", "htmx:configRequest", "htmx:beforeRequest"]) {
      picker.addEventListener(event, e => {
        e.preventDefault();
        blocked.push(e.type);
      }, { capture: true, once: true });
    }
    true`);
  for (const event of ["invalid", "htmx:configRequest", "htmx:beforeRequest"]) {
    await togglePicker(browser);
    assert.equal(await browser.run("blocked.shift()"), event);
    await togglePicker(browser);
    if (event === "invalid") await browser.run("picker.elements.q.required = false");
  }
  await browser.run(`picker.reset();
    window.submits = 0;
    picker.addEventListener("submit", () => { submits += 1; }); true`);
  await togglePicker(browser, "htmx:beforeSend");
  await browser.run("picker.reset()");
  await togglePicker(browser);
  await togglePicker(browser);
  assert.equal(await browser.run("submits"), 1, "reset did not queue another request");
  await browser.swap(release);
  await togglePicker(browser);
  await togglePicker(browser);
  assert.equal(await browser.run(`document.querySelector("#clay-results-box").innerText`), "no files match");
  assert.equal(await browser.run("submits"), 1, "the empty listing is reused");
});

test("reopening the Clay picker retries until a listing arrives", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${STACK}?pick`);
  await browser.run(`window.requests = 0;
    document.addEventListener("htmx:beforeRequest", () => { window.requests += 1; }); true`);
  for (const [event, reply] of [
    ["htmx:responseError", res => res.writeHead(500).end()],
    ["htmx:sendError", res => res.destroy()],
    ["htmx:timeout", res => res.writeHead(200).flushHeaders()],
    ["htmx:afterRequest", res => res.writeHead(204).end()],
    ["htmx:afterSettle", res => res.writeHead(200, { "HX-Retarget": "#request-notice" }).end("No list")],
  ]) {
    server.browse = reply;
    await togglePicker(browser, event, event === "htmx:timeout" ? 100 : 0);
    await togglePicker(browser);
  }
  server.browse = res => res.end(clayPicker());
  await togglePicker(browser, "htmx:afterSettle");
  assert.equal(await browser.run(`document.querySelector("#clay-results-box a.clay-file").innerText`), "needle");
  await togglePicker(browser);
  await togglePicker(browser);
  assert.equal(await browser.run("window.requests"), 6, "the loaded listing is reused");
});

test("clearing a Clay filter restores all loaded rows and their summary", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${STACK}?desk=base`);
  const result = await browser.run(`(() => {
    const input = document.querySelector('.clay-search input');
    const meta = document.querySelector('.clay-results-meta');
    const visible = () => Array.from(document.querySelectorAll('li:not([hidden]) .clay-file'),
      link => link.textContent);
    const original = visible();
    const summary = meta.textContent;
    const search = value => {
      input.value = value;
      input.dispatchEvent(new Event("input", { bubbles: true }));
      return visible();
    };
    const hits = search("needle");
    const restored = search("");
    return [hits, restored.length, original.every((name, i) => name === restored[i]),
      meta.textContent === summary];
  })()`);
  assert.deepEqual(result, [["needle"], 101, true, true]);
});

test("RWKV loads newly pinned bytes at still-cached URLs in Chromium", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const server = await ship(null);
  t.after(server.close);
  const browser = await tab(t, exe);
  await browser.open(`${server.origin}${REVIEW}`);

  const hash = (text) => createHash("sha256").update(text).digest("hex");
  const manifest = JSON.stringify({
    engine: { url: "engine.wasm", sha256: hash("engine-v2") },
    weights: { url: "weights.bin", sha256: hash("weights-v2") },
  });
  // Prime the real browser cache, then replace all three files in place.
  for (const [path, next] of [
    ["/manifest.json", manifest], ["/engine.wasm", "engine-v2"], ["/weights.bin", "weights-v2"],
  ]) {
    server.assets.set(path, "v1");
    assert.equal(await browser.run(`fetch("${path}", {credentials:"omit"}).then(r => r.text())`), "v1");
    server.assets.set(path, next);
  }
  server.assets.set("/~/scry/seer/rwkv.json", JSON.stringify({
    enabled: true, artifact_url: "/manifest.json", artifact_hash: hash(manifest),
    head: 1, now_ms: 1000, idempotency_epoch: "~2026.9.2",
    revlog: [{ owner: "~zod", stack: "s1", item: "c1" }],
  }));
  server.assets.set("/apps/seer/actions/rwkv-predictions", JSON.stringify({
    status: "ok", action: "rwkv-predictions", operation_id: "rwkv-1-1000", idempotency_epoch: "~2026.9.2",
  }));
  const loader = await readFile(new URL("lib/web/rwkv-loader.js", desk), "utf8");
  const result = await browser.run(`(async () => {
    const module = { exports: {} };
    ${loader}
    let loaded = null;
    const body = await module.exports.run({
      base: location.href, fetch: window.fetch.bind(window),
      engine: (wasm, weights) => {
        const decoder = new TextDecoder();
        loaded = [decoder.decode(wasm), decoder.decode(weights)];
        return { predict: ({events}) => [{ ...events[0], r: 0.5 }] };
      },
    });
    return { loaded, artifact: new URLSearchParams(body).get("artifact") };
  })()`);
  assert.deepEqual(result, { loaded: ["engine-v2", "weights-v2"], artifact: hash(manifest) });
});

// A cloze card, shaped like +cloze-card: the ship sends the answer only when
// the reveal link is followed.
function cloze(revision, shown, history = "") {
  const bar = shown
    ? `<a class="flip-bar" href="${REVIEW}" hx-push-url="false">Hide answer</a>
       <div class="review-answer">back</div>
       <div class="grade-row">${review(revision).match(/<form class="grade"[^]*?<\/form>/g).join("")}</div>`
    : `<a class="flip-bar" href="${REVIEW}/reveal?head=${revision}" hx-push-url="false">Show answer</a>`;
  return `<style>${styles}</style>
    <section id="session" class="review-session" data-review="" data-remaining="1"><div>
      <article class="review-card" data-review-card="" tabindex="-1" data-key-item="review|${CARD}">
        <header class="review-top"><div class="review-origin">Notes</div></header>
        <div class="review-prompt">${shown ? "Paris" : "[...]"}</div>
        <div class="flip cloze" hx-history="false" data-persist="${reveal(revision)}"${shown ? ' data-shown=""' : ""}>${bar}</div>
      </article>${shown ? `<div class="assistant">${history}</div>` : ""}</div></section>`;
}

async function clozeReview(t, exe, history) {
  const server = await ship("0v1");
  t.after(server.close);
  server.render = (req) =>
    cloze(server.revision, req.url === `${REVIEW}/reveal?head=${server.revision}`, history?.());
  const browser = await tab(t, exe);
  const prompt = () => browser.run(`document.querySelector(".review-prompt").textContent`);
  return { server, browser, prompt };
}

test("keys reveal, hide and grade a cloze card, and nothing grades while it is masked", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const { server, browser, prompt } = await clozeReview(t, exe);
  await browser.open(server.origin + REVIEW);
  await browser.press("3");
  assert.equal(await browser.grades(), 0);
  await browser.swap(() => browser.press(" "));
  assert.equal(await prompt(), "Paris");
  assert.equal(await browser.run(`getComputedStyle(document.querySelector(".review-answer")).opacity`), "1");
  for (const [hide, show] of [["Escape", "l"], ["h", " "]]) {
    await browser.swap(() => browser.press(hide));
    assert.equal(await prompt(), "[...]");
    await browser.swap(() => browser.press(show));
    assert.equal(await prompt(), "Paris");
  }
  server.answers.push([200, "0v2"]);
  await browser.swap(() => browser.press(" "));
  assert.deepEqual(server.posts, [["0v1", "good"]]);
  assert.equal(await prompt(), "[...]");
  await browser.run(`document.querySelector(".flip-bar").focus(); true`);
  await browser.swap(() => browser.press(" "));
  assert.equal(await prompt(), "Paris");
});

test("a second tap on a cloze card's Show answer cannot grade, but a later tap can", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const { server, browser, prompt } = await clozeReview(t, exe);
  await browser.open(server.origin + REVIEW);
  const point = await browser.run(`(() => {
    const r = document.querySelector(".flip-bar").getBoundingClientRect();
    return { x: r.left + r.width * 0.625, y: r.top + r.height / 2 };
  })()`);
  const tap = async (clickCount) => {
    for (const type of ["mousePressed", "mouseReleased"]) {
      await browser.send("Input.dispatchMouseEvent", { type, ...point, button: "left", clickCount });
    }
  };
  await browser.swap(() => tap(1));
  assert.equal(await browser.run(`document.elementFromPoint(${point.x}, ${point.y}).closest(".grade")?.dataset.grade`),
    "good");
  await tap(2);
  await sleep(350);
  assert.equal(await browser.grades(), 0);
  assert.equal(await prompt(), "Paris");
  server.answers.push([200, "0v2"]);
  await browser.swap(() => tap(1));
  assert.deepEqual(server.posts, [["0v1", "good"]]);
});

test("a question poll keeps a cloze card revealed until the card changes", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const { server, browser, prompt } = await clozeReview(t, exe, () =>
    pollRegion("questions-0x1", `${REVIEW}/reveal?head=0v1`, "Pending", true));
  await browser.open(`${server.origin}${REVIEW}/reveal?head=0v1`);
  await browser.swap();
  assert.equal(await prompt(), "Paris");
  server.revision = "0v2";
  await browser.swap();
  assert.equal(await prompt(), "[...]");
  assert.equal(await browser.run(`document.querySelector(".assistant")`), null);
});

test("revealing a cloze card keeps the address and history, and Back masks it again", async (t) => {
  const exe = chromium();
  if (!exe) { t.skip("no Chromium found"); return; }
  const { server, browser, prompt } = await clozeReview(t, exe);
  await browser.open(server.origin + REVIEW);
  const length = await browser.run("history.length");
  for (const text of ["Paris", "[...]", "Paris"]) {
    await browser.swap(() => browser.run(`document.querySelector(".flip-bar").click(); true`));
    assert.equal(await prompt(), text);
    assert.deepEqual(await browser.run("[location.pathname, history.length]"), [REVIEW, length]);
  }
  await browser.follow(INBOX);
  await browser.back();
  assert.equal(await prompt(), "[...]");
  assert.equal(await browser.run(`document.querySelectorAll(".grade-row").length`), 0);
});
