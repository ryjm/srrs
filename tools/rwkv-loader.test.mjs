import assert from "node:assert/strict";
import { createServer } from "node:http";
import { createRequire } from "node:module";
import test from "node:test";

const { run, scheduler, serveEngine, sha256Hex, workerEngine } =
  createRequire(import.meta.url)("../desk/lib/web/rwkv-loader.js");

const bytes = (text) => new TextEncoder().encode(text);
const engineBytes = bytes("engine");
const weightBytes = bytes("weights");

async function manifestBytes() {
  return bytes(JSON.stringify({
    engine: { url: "engine.wasm", sha256: await sha256Hex(engineBytes) },
    weights: { url: "weights.bin", sha256: await sha256Hex(weightBytes) },
  }));
}

function config(artifactHash) {
  return {
    enabled: true, target_ppm: 900000, max_daily: 200, min_daily: 0,
    artifact_url: "https://cdn.example/rwkv/manifest.json", artifact_hash: artifactHash,
    head: 3, fresh: false, idempotency_epoch: "~2026.9.2", now_ms: 1000,
    revlog: [
      { id: 1, owner: "~zod", stack: "s1", item: "0v5-q3les-klmn1", grade: "easy" },
      { id: 2, owner: "~zod", stack: "s1", item: "c1", grade: "again" },
      { id: 3, owner: "~zod", stack: "s1", item: "c1", grade: "good" },
    ],
  };
}

function stubFetch(files) {
  const posts = [];
  const requests = [];
  const fetch = async (url, init) => {
    requests.push({ url, init });
    if (init?.method === "POST") {
      posts.push({ url, body: init.body });
      const fields = new URLSearchParams(init.body);
      return Response.json({
        status: "ok", action: "rwkv-predictions",
        operation_id: fields.get("operation-id"), idempotency_epoch: fields.get("idempotency-epoch"),
      });
    }
    const body = files[url];
    if (body === undefined) return { ok: false, status: 404 };
    return {
      ok: true,
      json: async () => body,
      arrayBuffer: async () => body.buffer.slice(body.byteOffset, body.byteOffset + body.byteLength),
    };
  };
  return { fetch, posts, requests };
}

async function quiet(fn) {
  const warn = console.warn;
  const warnings = [];
  console.warn = (err) => warnings.push(String(err));
  try {
    return [await fn(), warnings];
  } finally {
    console.warn = warn;
  }
}

async function files(artifactHash) {
  return {
    "/~/scry/seer/rwkv.json": config(artifactHash),
    "https://cdn.example/rwkv/manifest.json": await manifestBytes(),
    "https://cdn.example/rwkv/engine.wasm": engineBytes,
    "https://cdn.example/rwkv/weights.bin": weightBytes,
  };
}

const scores = [
  { owner: "~zod", stack: "s1", item: "c1", r: 0.25 },
  { owner: "~zod", stack: "s1", item: "0v5-q3les-klmn1", r: 0.9123456 },
];

const stubEngine = async (engine, weights) => {
  assert.deepEqual(engine, engineBytes);
  assert.deepEqual(weights, weightBytes);
  return {
    predict: (input) => {
      assert.equal(input.events.length, 3);
      assert.equal(input.now_ms, 1000, "the engine queries at the ship's time");
      return scores;
    },
  };
};

const engineOf = (rows) => async () => ({ predict: () => rows });

test("manifest hash mismatch never pokes", async () => {
  const { fetch, posts } = stubFetch(await files("00".repeat(32)));
  const warn = console.warn;
  console.warn = () => {};
  try {
    const body = await run({ fetch, engine: stubEngine, base: "http://ship/" });
    assert.equal(body, null);
  } finally {
    console.warn = warn;
  }
  assert.deepEqual(posts, []);
});

for (const name of ["engine.wasm", "weights.bin"]) {
  test(`${name} bytes the manifest does not pin never reach the engine`, async () => {
    const served = await files(await sha256Hex(await manifestBytes()));
    served[`https://cdn.example/rwkv/${name}`] = bytes("tampered");
    const { fetch, posts } = stubFetch(served);
    let engineCalls = 0;
    const engine = async () => {
      engineCalls++;
      return { predict: () => [] };
    };
    const [body, warnings] = await quiet(() => run({ fetch, engine, base: "http://ship/" }));
    assert.equal(body, null);
    assert.equal(engineCalls, 0);
    assert.deepEqual(posts, []);
    assert.match(warnings[0], new RegExp(`hash mismatch for .*${name}`));
  });
}

test("verified artifact with stub engine pokes predictions", async () => {
  const hash = await sha256Hex(await manifestBytes());
  const { fetch, posts } = stubFetch(await files(hash));
  await run({ fetch, engine: stubEngine, base: "http://ship/" });
  assert.equal(posts.length, 1);
  assert.equal(posts[0].url, "/apps/seer/actions/rwkv-predictions");
  const fields = Object.fromEntries(new URLSearchParams(posts[0].body));
  assert.deepEqual({ ...fields, predictions: JSON.parse(fields.predictions) }, {
    "idempotency-epoch": "~2026.9.2",
    "operation-id": "rwkv-3-1000",
    head: "3",
    artifact: hash,
    predictions: [
      { owner: "~zod", stack: "s1", item: "c1", ppm: 250000 },
      { owner: "~zod", stack: "s1", item: "0v5-q3les-klmn1", ppm: 912346 },
    ],
  });
});

test("one invalid engine row rejects the whole batch", async () => {
  const [good, second] = scores;
  const bads = [
    { ...second, r: null }, { ...second, r: 1.25 }, { ...second, r: -0.1 }, { ...second, r: NaN },
    { ...second, item: "" }, { ...second, owner: "zod" }, null, good,
  ];
  for (const bad of bads) {
    const { fetch, posts } = stubFetch(await files(await sha256Hex(await manifestBytes())));
    const [body, warnings] = await quiet(() =>
      run({ fetch, engine: engineOf([good, bad]), base: "http://ship/" }));
    assert.equal(body, null, JSON.stringify(bad));
    assert.deepEqual(posts, [], JSON.stringify(bad));
    assert.match(warnings[0], /bad engine row 1/);
  }
});

test("only scores covering exactly the replay cards can be posted", async () => {
  const hash = await sha256Hex(await manifestBytes());
  const [first, second] = scores;
  for (const rows of [
    [], [first], [first, { ...second, stack: "other" }],
    [first, { ...second, owner: "~nec" }], [...scores, { ...first, item: "extra" }],
  ]) {
    const { fetch, posts } = stubFetch(await files(hash));
    const [body] = await quiet(() => run({ fetch, engine: engineOf(rows), base: "http://ship/" }));
    assert.equal(body, null, JSON.stringify(rows));
    assert.deepEqual(posts, []);
  }
});

test("a failed config fetch stops before any artifact fetch", async () => {
  const hash = await sha256Hex(await manifestBytes());
  const stub = stubFetch(await files(hash));
  const fetch = async (url, init) => url === "/~/scry/seer/rwkv.json"
    ? { ok: false, status: 503, json: async () => config(hash) }
    : stub.fetch(url, init);
  const [body, warnings] = await quiet(() =>
    run({ fetch, engine: stubEngine, base: "http://ship/" }));
  assert.equal(body, null);
  assert.deepEqual(stub.requests, []);
  assert.match(warnings[0], /config 503/);
});

test("a fresh config stops at the config read, needing no revlog", async () => {
  const hash = await sha256Hex(await manifestBytes());
  const stub = stubFetch(await files(hash));
  const fetch = async (url, init) => url === "/~/scry/seer/rwkv.json"
    ? { ok: true, json: async () => ({ ...config(hash), fresh: true, revlog: [] }) }
    : stub.fetch(url, init);
  let engineCalls = 0;
  const engine = async () => { engineCalls++; return { predict: () => [] }; };
  const [body, warnings] = await quiet(() => run({ fetch, engine, base: "http://ship/" }));
  assert.equal(body, null);
  assert.deepEqual(stub.requests, []);
  assert.equal(engineCalls, 0);
  assert.deepEqual(warnings, []);
});

const CONFIG = ["/~/scry/seer/rwkv.json", "same-origin", "error"];
const POST = ["/apps/seer/actions/rwkv-predictions", "same-origin", "error"];

// the request init of each fetch, POST bodies left out
const inits = (requests) => requests.map(({ url, init }) =>
  [url, init?.credentials, ...(init?.redirect ? [init.redirect] : [])]);

test("artifacts off the ship's store are fetched without cookies", async () => {
  const hash = await sha256Hex(await manifestBytes());
  const { fetch, requests } = stubFetch(await files(hash));
  await run({ fetch, engine: stubEngine, base: "http://ship/" });
  assert.deepEqual(inits(requests), [
    CONFIG,
    ["https://cdn.example/rwkv/manifest.json", "omit"],
    ["https://cdn.example/rwkv/engine.wasm", "omit"],
    ["https://cdn.example/rwkv/weights.bin", "omit"],
    POST,
  ]);
  // same-origin paths that are not the manifest's own store entry
  for (const artifactUrl of [
    "/rwkv/manifest.json",
    `/apps/seer/rwkv/${hash}/`,
    `/apps/seer/rwkv/${hash}?v=1`,
    `/apps/seer/rwkv/${"0".repeat(64)}`,
    `http://other.ship/apps/seer/rwkv/${hash}`,
  ]) {
    const stub = stubFetch({ "/~/scry/seer/rwkv.json": { ...config(hash), artifact_url: artifactUrl } });
    await quiet(() => run({ fetch: stub.fetch, engine: stubEngine, base: "http://ship/apps/seer/review" }));
    assert.deepEqual(inits(stub.requests).slice(1), [[new URL(artifactUrl, "http://ship/").href, "omit"]],
      artifactUrl);
  }
});

// The ship's artifact store as the ship answers it: a request without the
// owner's session cookie gets 403.
async function shipStore(manifest) {
  manifest ??= await manifestBytes();
  const hash = await sha256Hex(manifest);
  const blobs = {};
  for (const blob of [manifest, engineBytes, weightBytes]) {
    blobs[`http://ship/apps/seer/rwkv/${await sha256Hex(blob)}`] = blob;
  }
  const stub = stubFetch({
    "/~/scry/seer/rwkv.json": { ...config(hash), artifact_url: `/apps/seer/rwkv/${hash}` },
    ...blobs,
  });
  const fetch = async (url, init) => {
    if (url in blobs && (init?.credentials ?? "same-origin") === "omit") {
      stub.requests.push({ url, init });
      return { ok: false, status: 403 };
    }
    return stub.fetch(url, init);
  };
  return { ...stub, fetch, hash };
}

test("a manifest in the ship's store loads each file from the store by sha-256, with the cookie and no redirect", async () => {
  const ship = await shipStore();
  const [body, warnings] = await quiet(() =>
    run({ fetch: ship.fetch, engine: stubEngine, base: "http://ship/apps/seer/review" }));
  assert.deepEqual(warnings, []);
  assert.notEqual(body, null);
  assert.equal(ship.posts.length, 1);
  assert.deepEqual(inits(ship.requests), [
    CONFIG,
    [`http://ship/apps/seer/rwkv/${ship.hash}`, "same-origin", "error"],
    [`http://ship/apps/seer/rwkv/${await sha256Hex(engineBytes)}`, "same-origin", "error"],
    [`http://ship/apps/seer/rwkv/${await sha256Hex(weightBytes)}`, "same-origin", "error"],
    POST,
  ]);
});

test("only store manifests can omit string file URLs", async () => {
  for (const url of [["weights.bin"], undefined, null]) {
    const p = await page();
    const manifest = JSON.parse(new TextDecoder().decode(await manifestBytes()));
    manifest.weights.url = url;
    const blob = bytes(JSON.stringify(manifest));
    p.served["https://cdn.example/rwkv/manifest.json"] = blob;
    p.configure({ artifact_hash: await sha256Hex(blob) });
    assert.deepEqual((await p.run()).fetched, [CONFIG, CDN("manifest.json")]);

    const ship = await shipStore(blob);
    await run({ fetch: ship.fetch, engine: stubEngine, base: "http://ship/" });
    assert.equal(ship.posts.length, 1, "the store uses hashes, not URLs");
  }
});

test("a digest that is not 64 hex digits is never fetched", async () => {
  // in the config: nothing past the config read
  for (const artifactHash of ["../actions/rwkv-predictions", "ab".repeat(31), `${"ab".repeat(32)}/`, 7]) {
    const ship = await shipStore();
    const fetch = async (url, init) => url === "/~/scry/seer/rwkv.json"
      ? { ok: true, json: async () => ({ ...config(ship.hash), artifact_url: "/rwkv/m.json", artifact_hash: artifactHash }) }
      : ship.fetch(url, init);
    const [body, warnings] = await quiet(() =>
      run({ fetch, engine: stubEngine, base: "http://ship/apps/seer/review" }));
    assert.equal(body, null);
    assert.deepEqual(ship.requests, [], String(artifactHash));
    assert.match(warnings[0], /not a sha-256/);
  }
  // in a stored manifest: nothing past the manifest
  for (const sha256 of ["../../actions/rwkv-predictions", `..%2F${"0".repeat(58)}`, undefined]) {
    const ship = await shipStore(bytes(JSON.stringify({
      engine: { url: "engine.wasm", sha256 },
      weights: { url: "weights.bin", sha256: await sha256Hex(weightBytes) },
    })));
    const [body, warnings] = await quiet(() =>
      run({ fetch: ship.fetch, engine: stubEngine, base: "http://ship/apps/seer/review" }));
    assert.equal(body, null);
    assert.deepEqual(inits(ship.requests).map(([url]) => url), [
      "/~/scry/seer/rwkv.json", `http://ship/apps/seer/rwkv/${ship.hash}`,
    ], String(sha256));
    assert.match(warnings[0], /not a sha-256/);
  }
});

// Override the POST response or fail the first `failLoads` engine loads.
async function scheduled({ response, fields = {}, failLoads = 0 } = {}) {
  const hash = await sha256Hex(await manifestBytes());
  const served = await files(hash);
  served["/~/scry/seer/rwkv.json"] = { ...config(hash), ...fields };
  const stub = stubFetch(served);
  const did = { loads: 0, posts: 0, refreshes: 0 };
  const request = scheduler({
    fetch: async (url, init) => {
      if (init?.method === "POST") {
        did.posts++;
        if (response) return response;
      }
      return stub.fetch(url, init);
    },
    engine: async (engine, weights) => {
      did.loads++;
      if (did.loads <= failLoads) throw new Error("rwkv: engine rejected weights");
      return stubEngine(engine, weights);
    },
    base: "http://ship/",
    refresh: () => { did.refreshes++; },
  });
  return { request, did, requests: stub.requests };
}

async function checkRedirect(path, destination, content) {
  const stub = stubFetch(await files(await sha256Hex(await manifestBytes())));
  const paths = [];
  const server = createServer((req, res) => {
    paths.push(req.url);
    req.resume();
    if (req.url === destination) return res.end(content);
    res.writeHead(307, { Location: destination }).end();
  });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  try {
    const base = `http://127.0.0.1:${server.address().port}/`;
    const [body] = await quiet(() => run({
      base, engine: stubEngine,
      fetch: (url, init) => url === path
        ? fetch(new URL(url, base), init)
        : stub.fetch(url, init),
    }));
    assert.equal(stub.posts.length, 0);
    assert.deepEqual(paths, [path]);
    assert.equal(body, null);
  } finally {
    server.close();
  }
}

test("a config redirect cannot supply a replacement manifest pin", async () => {
  const replacement = config(await sha256Hex(await manifestBytes()));
  await checkRedirect("/~/scry/seer/rwkv.json", "/other.json", JSON.stringify(replacement));
});

test("a login redirect is not an accepted prediction batch", () =>
  checkRedirect("/apps/seer/actions/rwkv-predictions", "/login", "Sign in"));

test("a run the ship refuses refreshes nothing", async () => {
  for (const status of [400, 409]) {
    const page = await scheduled({ response: new Response(null, { status }) });
    const [, warnings] = await quiet(() => page.request({ isConnected: true }));
    assert.deepEqual(page.did, { loads: 1, posts: 1, refreshes: 0 }, String(status));
    assert.match(warnings[0], new RegExp(`poke ${status}`));
  }
});

test("only a matching HTTP 200 prediction receipt refreshes the review", async () => {
  const receipt = {
    status: "ok", action: "rwkv-predictions", operation_id: "rwkv-3-1000", idempotency_epoch: "~2026.9.2",
  };
  for (const [reason, response] of [
    ["HTML error page", new Response("<html>Invalid form</html>")],
    ["accepted for processing", Response.json(receipt, { status: 202 })],
    ["no content", new Response(null, { status: 204 })],
    ["refused", Response.json({ ...receipt, status: "conflict" })],
    ["different action", Response.json({ ...receipt, action: "answer" })],
    ["different operation", Response.json({ ...receipt, operation_id: "rwkv-2-900" })],
    ["different epoch", Response.json({ ...receipt, idempotency_epoch: "~2026.9.1" })],
  ]) {
    const page = await scheduled({ response });
    await quiet(() => page.request({ isConnected: true }));
    assert.deepEqual(page.did, { loads: 1, posts: 1, refreshes: 0 }, reason);
  }
  const page = await scheduled({ response: Response.json(receipt) });
  await page.request({ isConnected: true });
  assert.equal(page.did.refreshes, 1);
});

test("fresh predictions load nothing, post nothing and refresh nothing", async () => {
  const page = await scheduled({ fields: { fresh: true } });
  await page.request({ isConnected: true });
  assert.deepEqual(inits(page.requests), [CONFIG]);
  assert.deepEqual(page.did, { loads: 0, posts: 0, refreshes: 0 });
});

test("a failed run leaves the page free: the next request runs and refreshes once", async () => {
  const page = await scheduled({ failLoads: 1 });
  const [, warnings] = await quiet(() => page.request({ isConnected: true }));
  assert.match(warnings[0], /engine rejected weights/);
  assert.deepEqual(page.did, { loads: 1, posts: 0, refreshes: 0 });
  await page.request({ isConnected: true });
  assert.deepEqual(page.did, { loads: 2, posts: 1, refreshes: 1 });
});

// Holds the first weights fetch until release(); atWeights settles when a
// run is parked there.
async function heldRun(now = Date.now) {
  const hash = await sha256Hex(await manifestBytes());
  const served = await files(hash);
  const stub = stubFetch(served);
  let release;
  let parked;
  const gate = new Promise((resolve) => { release = resolve; });
  const atWeights = new Promise((resolve) => { parked = resolve; });
  let held = false;
  const fetch = async (url, init) => {
    if (url.endsWith("/weights.bin") && !held) {
      held = true;
      parked();
      await gate;
    }
    return stub.fetch(url, init);
  };
  const refreshes = [];
  const request = scheduler({
    fetch, engine: stubEngine, base: "http://ship/", now,
    refresh: () => refreshes.push(true),
  });
  const setHead = (head) => { served["/~/scry/seer/rwkv.json"] = { ...config(hash), head }; };
  return { request, release, atWeights, posts: stub.posts, refreshes, setHead };
}

const postedHeads = (posts) => posts.map((p) => new URLSearchParams(p.body).get("head"));

test("a run that outlives its review view posts but does not refresh", async () => {
  const held = await heldRun();
  const view = { isConnected: true };
  const done = held.request(view);
  await held.atWeights;
  view.isConnected = false;
  held.release();
  await done;
  assert.deepEqual(postedHeads(held.posts), ["3"]);
  assert.deepEqual(held.refreshes, []);
});

// A review view as the page has it, with `remaining` cards left.
const reviewView = (remaining) => ({
  isConnected: true,
  getAttribute: (name) => (name === "data-remaining" ? String(remaining) : null),
});

// A page whose scheduler runs on a stub clock against the stubbed ship;
// configure() sets config fields over the default config and `fields`.
async function clocked(fields) {
  const hash = await sha256Hex(await manifestBytes());
  const served = await files(hash);
  const configure = (more) => {
    served["/~/scry/seer/rwkv.json"] = { ...config(hash), ...fields, ...more };
  };
  configure({});
  const stub = stubFetch(served);
  const clock = { now: 0 };
  const request = scheduler({
    fetch: stub.fetch, engine: stubEngine, base: "http://ship/", refresh: () => {},
    now: () => clock.now,
  });
  const reads = () => stub.requests.filter(({ url }) => url === "/~/scry/seer/rwkv.json").length;
  return { request, clock, configure, reads, posts: stub.posts };
}

test("an idle empty review reads the config once a minute, not on every poll", async () => {
  const page = await clocked({ fresh: true });
  for (page.clock.now = 0; page.clock.now < 600_000; page.clock.now += 5_000) {
    await page.request(reviewView(0));
  }
  assert.equal(page.reads(), 10, "120 polls over 10 minutes");
});

test("empty polls during a slow prediction move the refresh without queuing another run", async () => {
  let now = 0;
  const held = await heldRun(() => now);
  let view = reviewView(0);
  const done = held.request(view);
  await held.atWeights;
  for (now = 5_000; now <= 20_000; now += 5_000) {
    view.isConnected = false;
    view = reviewView(0);
    held.request(view);
  }
  held.release();
  await done;
  assert.deepEqual(postedHeads(held.posts), ["3"]);
  assert.deepEqual(held.refreshes, [true]);
});

test("a queued final answer starts its own quiet minute", async () => {
  let now = 0;
  const held = await heldRun(() => now);
  const done = held.request(reviewView(1));
  await held.atWeights;
  held.setHead(4);
  now = 20_000;
  held.request(reviewView(0));
  now = 40_000;
  held.release();
  await done;
  now = 65_000;
  await held.request(reviewView(0));
  assert.deepEqual(postedHeads(held.posts), ["3", "4"]);
});

test("the first empty review after an answer here runs at once", async () => {
  const page = await clocked({});
  await page.request(reviewView(1));
  page.clock.now = 3_000;
  page.configure({ head: 4 });
  await page.request(reviewView(0));
  assert.deepEqual(postedHeads(page.posts), ["3", "4"]);
});

test("a review with cards left runs on every request", async () => {
  const page = await clocked({ fresh: true });
  for (page.clock.now = 0; page.clock.now < 5_000; page.clock.now += 1_000) {
    await page.request(reviewView(3));
  }
  assert.equal(page.reads(), 5);
});

test("an empty review starts a new quiet minute after the clock moves back", async () => {
  const page = await clocked({ fresh: true });
  page.clock.now = 3_600_000;
  await page.request(reviewView(0));
  page.configure({ head: 4, fresh: false });
  page.clock.now = 5_000;
  await page.request(reviewView(0));
  assert.deepEqual(postedHeads(page.posts), ["4"]);
  page.clock.now = 60_000;
  await page.request(reviewView(0));
  assert.equal(page.reads(), 2);
  page.clock.now = 65_000;
  await page.request(reviewView(0));
  assert.equal(page.reads(), 3);
});

test("an idle empty review notices an answer made elsewhere within a minute", async () => {
  const page = await clocked({ fresh: true });
  await page.request(reviewView(0));
  page.configure({ head: 4, fresh: false });
  for (page.clock.now = 5_000; page.clock.now < 60_000; page.clock.now += 5_000) {
    await page.request(reviewView(0));
  }
  assert.deepEqual(page.posts, [], "polls in the quiet minute read nothing");
  page.clock.now = 60_000;
  await page.request(reviewView(0));
  assert.deepEqual(postedHeads(page.posts), ["4"]);
});

test("requests during a run coalesce into one rerun at the latest head", async () => {
  const held = await heldRun();
  const views = [{ isConnected: true }, { isConnected: true }, { isConnected: true }];
  const done = held.request(views[0]);
  await held.atWeights;
  held.setHead(4);
  views[0].isConnected = false;
  held.request(views[1]);
  views[1].isConnected = false;
  held.request(views[2]);
  held.release();
  await done;
  assert.deepEqual(postedHeads(held.posts), ["3", "4"]);
  assert.deepEqual(held.refreshes, [true]);
});

// An engine factory that records each engine it loads: the bytes it got,
// the inputs it predicted, and how often it was closed. The first `fail`
// predicts throw.
function engines(fail = 0) {
  const loaded = [];
  const load = async (engine, weights) => {
    const made = {
      bytes: [engine, weights], inputs: [], closed: 0,
      predict: (input) => {
        made.inputs.push(input);
        if (fail > 0) {
          fail--;
          throw new Error("rwkv: engine predict failed");
        }
        return scores;
      },
      close: () => { made.closed++; },
    };
    loaded.push(made);
    return made;
  };
  return { load, loaded };
}

// The configured artifact, the ship's config read and its POSTs, and one
// page's runs: run() sends what each run fetched, as [url, credentials].
async function page({ fail } = {}) {
  const hash = await sha256Hex(await manifestBytes());
  const served = await files(hash);
  const stub = stubFetch(served);
  const { load, loaded } = engines(fail);
  const kept = {};
  const deps = { fetch: stub.fetch, engine: load, base: "http://ship/" };
  return {
    hash, served, loaded, kept, posts: stub.posts,
    configure: (fields) => { served["/~/scry/seer/rwkv.json"] = { ...config(hash), ...fields }; },
    run: async () => {
      stub.requests.length = 0;
      const [body, warnings] = await quiet(() => run(deps, kept));
      return { body, warnings, fetched: inits(stub.requests) };
    },
  };
}

const CDN = (path) => [`https://cdn.example/rwkv/${path}`, "omit"];

test("a page loads the engine once; later runs fetch only the config", async () => {
  const p = await page();
  assert.deepEqual((await p.run()).fetched,
    [CONFIG, CDN("manifest.json"), CDN("engine.wasm"), CDN("weights.bin"), POST]);
  p.configure({ head: 4, now_ms: 2000 });
  assert.deepEqual((await p.run()).fetched, [CONFIG, POST]);
  assert.equal(p.loaded.length, 1);
  assert.deepEqual(p.loaded[0].inputs.map((input) => input.now_ms), [1000, 2000]);
  assert.equal(p.loaded[0].closed, 0);
  assert.deepEqual(postedHeads(p.posts), ["3", "4"]);
});

test("a new artifact hash is checked, and keeps the engine while its manifest names the same files", async () => {
  const p = await page();
  await p.run();
  const otherWeights = bytes("other weights");
  const named = async (weights) => ({
    engine: { url: "engine.wasm", sha256: await sha256Hex(engineBytes) },
    weights: { url: "weights.bin", sha256: await sha256Hex(weights) },
  });
  // other bytes than the first manifest's, naming the same files
  const sameFiles = bytes(JSON.stringify(await named(weightBytes), null, 1));
  const otherFiles = bytes(JSON.stringify(await named(otherWeights)));
  p.served["https://cdn.example/v2/manifest.json"] = sameFiles;
  p.served["https://cdn.example/v3/manifest.json"] = otherFiles;
  p.served["https://cdn.example/v3/engine.wasm"] = engineBytes;
  p.served["https://cdn.example/v3/weights.bin"] = otherWeights;
  const at = async (dir, manifest) => {
    p.configure({ artifact_url: `https://cdn.example/${dir}/manifest.json`, artifact_hash: await sha256Hex(manifest) });
    const { body, fetched } = await p.run();
    assert.notEqual(body, null, dir);
    return fetched.slice(1, -1).map(([url]) => url);
  };
  assert.deepEqual(await at("v2", sameFiles), ["https://cdn.example/v2/manifest.json"]);
  assert.equal(p.loaded.length, 1);
  assert.deepEqual(await at("v3", otherFiles), ["manifest.json", "engine.wasm", "weights.bin"]
    .map((name) => `https://cdn.example/v3/${name}`));
  assert.equal(p.loaded.length, 2);
  assert.deepEqual(p.loaded[1].bytes, [engineBytes, otherWeights]);
  assert.deepEqual(p.loaded.map((engine) => engine.closed), [1, 0]);
});

test("a configured manifest that fails its check posts nothing, whatever engine the page holds", async () => {
  const p = await page();
  await p.run();
  p.configure({ head: 4, artifact_hash: "00".repeat(32) });
  const { body, warnings } = await p.run();
  assert.equal(body, null);
  assert.match(warnings[0], /hash mismatch for .*manifest\.json/);
  assert.equal(p.loaded[0].inputs.length, 1, "the kept engine did not predict");
  assert.deepEqual(postedHeads(p.posts), ["3"]);
});

test("a failed predict ends the engine; the next run loads one from checked files", async () => {
  const p = await page({ fail: 1 });
  const failed = await p.run();
  assert.equal(failed.body, null);
  assert.match(failed.warnings[0], /predict failed/);
  assert.equal(p.loaded[0].closed, 1);
  assert.deepEqual((await p.run()).fetched,
    [CONFIG, CDN("manifest.json"), CDN("engine.wasm"), CDN("weights.bin"), POST]);
  assert.equal(p.loaded.length, 2);
  assert.deepEqual(postedHeads(p.posts), ["3"]);
});

test("invalid rows end the worker before the next review", async () => {
  const { fetch, posts } = stubFetch(await files(await sha256Hex(await manifestBytes())));
  const { load, loaded } = engines();
  const kept = {};
  const engine = async (...args) => {
    const instance = await load(...args);
    if (loaded.length === 1) instance.predict = () => [scores[0], scores[0]];
    return instance;
  };
  const review = () => run({ fetch, engine, base: "http://ship/" }, kept);
  const [body] = await quiet(review);
  assert.equal(body, null);
  assert.equal(posts.length, 0);
  assert.equal(loaded[0].closed, 1);
  await review();
  assert.deepEqual(postedHeads(posts), ["3"]);
});

test("a config with RWKV off ends the kept engine", async () => {
  const p = await page();
  await p.run();
  p.configure({ enabled: false });
  assert.equal((await p.run()).body, null);
  assert.equal(p.loaded[0].closed, 1);
  p.configure({ head: 4 });
  assert.notEqual((await p.run()).body, null);
  assert.equal(p.loaded.length, 2);
});

test("a run with nowhere to keep its engine ends it", async () => {
  const { fetch, posts } = stubFetch(await files(await sha256Hex(await manifestBytes())));
  const { load, loaded } = engines();
  assert.notEqual(await run({ fetch, engine: load, base: "http://ship/" }), null);
  assert.equal(posts.length, 1);
  assert.equal(loaded[0].closed, 1);
});

test("a page's scheduled runs share one engine", async () => {
  const hash = await sha256Hex(await manifestBytes());
  const served = await files(hash);
  const { load, loaded } = engines();
  const request = scheduler({
    fetch: stubFetch(served).fetch, engine: load, base: "http://ship/", refresh: () => {},
  });
  await request({ isConnected: true });
  served["/~/scry/seer/rwkv.json"] = { ...config(hash), head: 4 };
  await request({ isConnected: true });
  assert.equal(loaded.length, 1);
  assert.equal(loaded[0].inputs.length, 2);
});

// A worker that answers each message with reply(message) a task later; an
// Error reply fires the worker's error event instead.
function fakeWorker(reply) {
  const worker = {
    posted: [], terminated: 0,
    postMessage(message) {
      worker.posted.push(Object.keys(message));
      setTimeout(() => {
        const data = reply(message);
        if (data instanceof Error) worker.onerror({ message: data.message });
        else worker.onmessage({ data });
      });
    },
    terminate() { worker.terminated++; },
  };
  return worker;
}

test("the worker engine loads once, then serves each predict until the worker fails", async () => {
  let worker;
  const engine = await workerEngine(() => {
    worker = fakeWorker((message) => message.input === undefined ? { loaded: true }
      : message.input.fail ? new Error("out of memory") : { rows: [message.input.n] });
    return worker;
  })(engineBytes, weightBytes);
  assert.deepEqual(await engine.predict({ n: 1 }), [1]);
  assert.deepEqual(await engine.predict({ n: 2 }), [2]);
  assert.deepEqual(worker.posted, [["engine", "weights"], ["input"], ["input"]]);
  await assert.rejects(engine.predict({ fail: true }), /engine worker: out of memory/);
  assert.equal(worker.terminated, 1);
  await assert.rejects(engine.predict({ n: 3 }), /engine worker: out of memory/);
  assert.equal(worker.posted.length, 4, "an ended worker gets no message");
});

for (const receiver of ["page", "worker"]) {
  test(`a messageerror on the ${receiver} rejects the load and ends the worker`, async () => {
    let terminated = 0;
    const scope = { postMessage: (data) => worker.onmessage({ data }) };
    serveEngine(scope);
    const worker = {
      postMessage() {
        const target = receiver === "page" ? worker : scope;
        queueMicrotask(() => target.onmessageerror?.({}));
      },
      terminate() { terminated++; },
    };
    const load = workerEngine(() => worker)(engineBytes, weightBytes);
    // The delivery error and promise reactions run before the next turn.
    // Without an error handler the loader waits forever for a message.
    const outcome = await Promise.race([
      load.then(() => "loaded", () => "rejected"),
      new Promise((resolve) => setImmediate(resolve, "pending")),
    ]);
    assert.equal(outcome, "rejected");
    assert.equal(terminated, 1);
  });
}

test("a worker load requires a positive acknowledgement", async () => {
  for (const reply of [{ loaded: false }, { rows: scores }, null]) {
    const worker = fakeWorker(() => reply);
    await assert.rejects(workerEngine(() => worker)(engineBytes, weightBytes));
    assert.equal(worker.terminated, 1);
  }
});

test("a null worker reply rejects the pending prediction", async () => {
  const worker = fakeWorker((message) => message.engine ? { loaded: true } : null);
  const engine = await workerEngine(() => worker)(engineBytes, weightBytes);
  try {
    await assert.rejects(engine.predict({}));
  } finally {
    engine.close();
  }
});

test("a worker that cannot load the engine is ended", async () => {
  let worker;
  const load = workerEngine(() => {
    worker = fakeWorker(() => ({ error: "rwkv: engine rejected weights" }));
    return worker;
  });
  await assert.rejects(load(engineBytes, weightBytes), /engine rejected weights/);
  assert.equal(worker.terminated, 1);
});
