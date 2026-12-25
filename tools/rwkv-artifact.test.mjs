// The real artifact through the loader. tools/verify-rwkv builds the
// artifact into rwkv-engine/dist (or RWKV_ARTIFACT_DIR) with native-r.json,
// the native engine's output on the fixture, and runs these tests. Only
// fetch and the ship are stubbed. Missing files fail the suite; with
// RWKV_ARTIFACT_OPTIONAL=1 they skip it instead, for a local run that
// has not built them.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { createRequire } from "node:module";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { Worker } from "node:worker_threads";

const require = createRequire(import.meta.url);
const loaderPath = fileURLToPath(new URL("../desk/lib/web/rwkv-loader.js", import.meta.url));
const { run, sha256Hex, wasmEngine, workerEngine } = require(loaderPath);

// A Node worker thread behind the Web Worker interface workerEngine uses,
// running the loader's own worker side.
function nodeWorker() {
  const thread = new Worker(`
    const { parentPort } = require("node:worker_threads");
    const scope = { postMessage: (message) => parentPort.postMessage(message) };
    parentPort.on("message", (data) => scope.onmessage({ data }));
    require(${JSON.stringify(loaderPath)}).serveEngine(scope);
  `, { eval: true });
  const worker = {
    postMessage: thread.postMessage.bind(thread),
    terminate: () => thread.terminate(),
  };
  thread.on("message", (data) => worker.onmessage({ data }));
  thread.on("error", (error) => worker.onerror(error));
  return worker;
}

const dir = process.env.RWKV_ARTIFACT_DIR ??
  fileURLToPath(new URL("../rwkv-engine/dist/", import.meta.url));
const fixtures = new URL("../rwkv-engine/tests/fixtures/", import.meta.url);
const missing = ["manifest.json", "engine.wasm", "weights.bin", "native-r.json"]
  .filter((name) => !existsSync(join(dir, name)));
const skip = process.env.RWKV_ARTIFACT_OPTIONAL === "1" && missing.length > 0 &&
  `RWKV_ARTIFACT_OPTIONAL=1 and ${missing.join(", ")} missing from ${dir}`;

test("real artifact: the built artifact and native output are present", { skip }, () => {
  assert.deepEqual(missing, [], `missing from ${dir}: run tools/verify-rwkv`);
});

const read = (name) => new Uint8Array(readFileSync(join(dir, name)));
const { now_ms, events } = JSON.parse(readFileSync(new URL("revlog.json", fixtures)));
const fork = JSON.parse(readFileSync(new URL("reference-r.json", fixtures))).cards;
const key = (row) => JSON.stringify([row.owner, row.stack, row.item]);
const cards = new Set(events.map(key));

function maxDiff(rows, reference) {
  const byKey = new Map(reference.map((row) => [key(row), row.r]));
  assert.equal(byKey.size, reference.length, "duplicate reference card");
  assert.equal(rows.length, byKey.size);
  let max = 0;
  for (const row of rows) {
    const card = key(row);
    const expected = byKey.get(card);
    assert.ok(byKey.delete(card), `duplicate or unexpected card ${card}`);
    assert.ok(Number.isFinite(row.r) && Number.isFinite(expected), `invalid score for ${card}`);
    max = Math.max(max, Math.abs(row.r - expected));
  }
  return max;
}

test("parity requires one numeric score per card on both sides", () => {
  const [a, b] = fork;
  assert.equal(maxDiff([b, a], [a, b]), 0);
  assert.throws(() => maxDiff([a, a], [a, b]), assert.AssertionError);
  assert.throws(() => maxDiff([a, b], [a, a, b]), assert.AssertionError);
  assert.throws(() => maxDiff([{ ...a, r: null }], [{ ...a, r: 0 }]), assert.AssertionError);
  assert.throws(() => maxDiff([{ ...a, r: 0 }], [{ ...a, r: null }]), assert.AssertionError);
});

test("real artifact: weights.bin and engine.wasm are the pinned files, and the manifest names them", { skip }, async () => {
  const build = readFileSync(new URL("build-rwkv-artifact", import.meta.url), "utf8");
  const weights = build.match(/^WEIGHTS_SHA256=([0-9a-f]{64})$/m)?.[1];
  const engine = readFileSync(new URL("../rwkv-engine/engine.wasm.sha256", import.meta.url), "utf8").trim();
  assert.match(weights, /^[0-9a-f]{64}$/);
  assert.equal(await sha256Hex(read("weights.bin")), weights, "weights.bin is the upstream file the build pins");
  assert.equal(await sha256Hex(read("engine.wasm")), engine, "engine.wasm is the build rwkv-engine/engine.wasm.sha256 pins");
  assert.deepEqual(JSON.parse(new TextDecoder().decode(read("manifest.json"))), {
    engine: { url: "engine.wasm", sha256: engine },
    weights: { url: "weights.bin", sha256: weights },
  });
  for (const name of ["LICENSE", "NOTICE", "WEIGHTS-NOTICE.md"]) {
    assert.deepEqual(read(name), new Uint8Array(readFileSync(new URL(`../rwkv-engine/${name}`, import.meta.url))),
      `${name} must accompany this build unchanged`);
  }
  const source = spawnSync("tar", ["-xOf", join(dir, "rwkv-engine-source.tar"), "rwkv-engine/engine.wasm.sha256"],
    { encoding: "utf8" });
  assert.equal(source.status, 0, source.stderr);
  assert.equal(source.stdout.trim(), engine, "the distributed source must pin the published engine");
});

test("parity refuses a work directory that aliases its golden fixtures", { skip }, (t) => {
  const root = mkdtempSync(join(tmpdir(), "rwkv parity "));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const engine = join(root, "rwkv-engine");
  const work = join(engine, "tests/fixtures");
  mkdirSync(work, { recursive: true });
  mkdirSync(join(engine, "parity"));
  symlinkSync(new URL(".", import.meta.url), join(root, "tools"));
  symlinkSync(work, join(root, "output"));
  const script = join(engine, "parity/run.sh");
  copyFileSync(new URL("../rwkv-engine/parity/run.sh", import.meta.url), script);
  copyFileSync(new URL("../rwkv-engine/parity/reference.rs", import.meta.url), join(engine, "parity/reference.rs"));
  const golden = join(work, "reference-r.json");
  writeFileSync(golden, "original");
  // Run through the reference deletion, then fail the fork build offline.
  const run = (output) => spawnSync("bash", ["-c", `
    git() { mkdir -p "$PARITY_DIR/anki/rslib/src/bin"; }
    cargo() { [[ "$*" == *"--example plan"* ]]; }
    export -f git cargo
    bash "$1"
  `, "parity", script], { env: {
    PATH: process.env.PATH, PROTOC: "protoc", PARITY_DIR: output,
    RWKV_WEIGHTS: resolve(dir, "weights.bin"),
  } });
  for (const path of [join(root, "output"), `${work}/new/..`]) {
    const result = run(path);
    assert.equal(readFileSync(golden, "utf8"), "original");
    assert.equal(result.status, 2, result.stderr.toString());
  }

  const scratch = join(root, "scratch");
  mkdirSync(scratch);
  for (const file of ["plan.json", "reference-r.json.part"]) {
    symlinkSync(golden, join(scratch, file));
  }
  const failed = run(scratch);
  assert.equal(failed.status, 1, failed.stderr.toString());
  assert.equal(readFileSync(golden, "utf8"), "original");
});

async function quiet(fn) {
  const warn = console.warn;
  console.warn = () => {};
  try {
    return await fn();
  } finally {
    console.warn = warn;
  }
}

// The ship's scry serving `revlog`, and the real artifact in the ship's
// store, which answers a request without the owner's cookie with 403.
async function stubShip(revlog, head, shipNow) {
  const manifestBytes = read("manifest.json");
  const artifactHash = await sha256Hex(manifestBytes);
  const store = {};
  for (const name of ["manifest.json", "engine.wasm", "weights.bin"]) {
    const blob = read(name);
    store[`https://ship.example/apps/seer/rwkv/${await sha256Hex(blob)}`] = blob;
  }
  const files = {
    "/~/scry/seer/rwkv.json": {
      enabled: true, target_ppm: 900000, max_daily: 200, min_daily: 0,
      artifact_url: `/apps/seer/rwkv/${artifactHash}`, artifact_hash: artifactHash,
      head, fresh: false, idempotency_epoch: "~2026.9.2", now_ms: shipNow, revlog,
    },
    ...store,
  };
  const posts = [];
  const gets = [];
  const fetch = async (url, init) => {
    if (init?.method === "POST") {
      posts.push({ url, init });
      return Response.json({
        status: "ok", action: "rwkv-predictions",
        operation_id: `rwkv-${head}-${shipNow}`, idempotency_epoch: "~2026.9.2",
      });
    }
    gets.push([url, init?.credentials]);
    if (url in store && (init?.credentials ?? "same-origin") === "omit") return { ok: false, status: 403 };
    const body = files[url];
    if (body === undefined) return { ok: false, status: 404 };
    return {
      ok: true,
      json: async () => body,
      arrayBuffer: async () => body.buffer.slice(body.byteOffset, body.byteOffset + body.byteLength),
    };
  };
  return { fetch, posts, gets, store, artifactHash };
}

test("real artifact: verified, predicted, and poked as RWKV.md says", { skip }, async () => {
  const head = events.at(-1).id;
  const { fetch, posts, gets, store, artifactHash } = await stubShip(events, head, now_ms);
  const body = await run({ fetch, engine: wasmEngine, base: "https://ship.example/apps/seer/review" });
  assert.notEqual(body, null, "the run verified every hash and posted");
  assert.deepEqual(gets, [
    ["/~/scry/seer/rwkv.json", "same-origin"],
    ...Object.keys(store).map((url) => [url, "same-origin"]),
  ], "manifest, engine and weights from the ship's store, with the cookie");
  assert.equal(posts.length, 1);
  assert.equal(posts[0].url, "/apps/seer/actions/rwkv-predictions");
  assert.equal(posts[0].init.credentials, "same-origin");
  assert.equal(posts[0].init.headers["content-type"], "application/x-www-form-urlencoded");

  const fields = Object.fromEntries(new URLSearchParams(posts[0].init.body));
  assert.deepEqual(Object.keys(fields).sort(),
    ["artifact", "head", "idempotency-epoch", "operation-id", "predictions"]);
  assert.equal(fields.artifact, artifactHash);
  assert.equal(fields.head, String(head));
  assert.equal(fields["idempotency-epoch"], "~2026.9.2");
  assert.equal(fields["operation-id"], `rwkv-${head}-${now_ms}`);
  const predictions = JSON.parse(fields.predictions);
  assert.deepEqual(new Set(predictions.map(key)), cards);
  for (const p of predictions) {
    assert.deepEqual(Object.keys(p).sort(), ["item", "owner", "ppm", "stack"]);
    assert.ok(Number.isInteger(p.ppm) && p.ppm >= 0 && p.ppm <= 1e6, JSON.stringify(p));
  }
  const ppmDiff = maxDiff(predictions.map((p) => ({ ...p, r: p.ppm / 1e6 })), fork);
  assert.ok(ppmDiff <= 1e-4 + 5e-7, `posted ppm vs fork: ${ppmDiff}`);
});

// Same day: A, then B, answered; A deleted, recreated under its name and
// answered; then C. withRetired is the scry before it kept only live card
// incarnations; live is what it sends now.
const T = Date.UTC(2026, 6, 1, 9, 0);
const MINUTE = 60_000;
const learn = (id, item, grade, at) =>
  ({ id, owner: "~zod", stack: "s1", item, grade, kind: "learn", shown_at: at - 5_000, answered_at: at });
const withRetired = [
  learn(0, "a", "good", T), learn(1, "b", "easy", T + MINUTE),
  learn(2, "a", "again", T + 3 * MINUTE), learn(3, "c", "hard", T + 4 * MINUTE),
];
const live = withRetired.slice(1);

test("real artifact: a recreated card is a new card, not the old one", { skip }, async () => {
  const engine = await wasmEngine(read("engine.wasm"), read("weights.bin"));
  const at = { now_ms: T + 10 * MINUTE };
  assert.throws(() => engine.predict({ ...at, events: withRetired }), /predict failed/);
  const { fetch, posts } = await stubShip(withRetired, 3, at.now_ms);
  const body = await quiet(() =>
    run({ fetch, engine: wasmEngine, base: "https://ship.example/" }));
  assert.equal(body, null);
  assert.equal(posts.length, 0, "a retired incarnation in the input posts nothing");

  const rows = engine.predict({ ...at, events: live });
  assert.equal(new Set(rows.map((row) => row.r)).size, 3, JSON.stringify(rows));
  assert.deepEqual(engine.predict({ ...at, events: [] }), [], "recreated, not yet answered: no score");
});

test("real artifact: a query before the newest answer gets no scores", { skip }, async () => {
  const engine = await wasmEngine(read("engine.wasm"), read("weights.bin"));
  const early = events.at(-1).answered_at - 48 * 3_600_000;
  assert.throws(() => engine.predict({ now_ms: early, events }), /predict failed/);
  const { fetch, posts } = await stubShip(events, events.at(-1).id, early);
  assert.equal(await quiet(() => run({ fetch, engine: wasmEngine, base: "https://ship.example/" })), null);
  assert.equal(posts.length, 0);
});

test("parity resolves caller-relative paths even when the directory contains a backslash", { skip }, (t) => {
  const cwd = mkdtempSync(join(tmpdir(), "parity\\paths "));
  t.after(() => rmSync(cwd, { recursive: true, force: true }));
  copyFileSync(join(dir, "weights.bin"), join(cwd, "model weights"));
  const script = fileURLToPath(new URL("../rwkv-engine/parity/run.sh", import.meta.url));
  // Pass the plan through the fork directory and stop before golden comparison.
  const result = spawnSync("bash", ["-c", `
    export caller=$PWD
    git() { mkdir -p "$caller/work dir/anki/rslib/src/bin"; }
    cargo() {
      if [[ $1 == test ]]; then
        cmp "$RWKV_WEIGHTS" "$caller/model weights"
        cmp "$RWKV_REFERENCE" "$caller/work dir/plan.json"
        exit 42
      fi
      if [[ $* == *"--example plan"* ]]; then echo plan; return; fi
      while [[ $1 != -- ]]; do shift; done
      cmp "$2" "$caller/model weights"
      cat "$3"
    }
    export -f git cargo
    bash "$1"
  `, "parity", script], {
    cwd, env: { PATH: process.env.PATH, PROTOC: "protoc", PARITY_DIR: "work dir", RWKV_WEIGHTS: "model weights" },
  });
  assert.equal(result.status, 42, result.stderr.toString());
});

// The engine's own scores on the fixtures, from the pinned build. An engine
// change that moves any score, however little, fails here until the golden
// is rewritten: RWKV_GOLDEN=write rewrites it from the built artifact.
test("real artifact: wasm scores on the fixtures are the committed golden, bit for bit", { skip }, async () => {
  const engine = await wasmEngine(read("engine.wasm"), read("weights.bin"));
  const cases = JSON.parse(readFileSync(new URL("cases.json", fixtures)));
  const scores = {
    "revlog.json": engine.predict({ now_ms, events }),
    "cases.json": cases.map(({ name, input }) => ({ name, rows: engine.predict(input) })),
  };
  const golden = new URL("wasm-r.json", fixtures);
  if (process.env.RWKV_GOLDEN === "write") writeFileSync(golden, `${JSON.stringify(scores, null, 1)}\n`);
  assert.deepEqual(scores, JSON.parse(readFileSync(golden)));
});

test("real artifact: the ABI refuses negative lengths and null pointers", { skip }, async () => {
  const { instance } = await WebAssembly.instantiate(read("engine.wasm"), {});
  const x = instance.exports;
  const put = (bytes) => {
    const ptr = x.alloc(bytes.length);
    new Uint8Array(x.memory.buffer, ptr, bytes.length).set(bytes);
    return ptr;
  };
  assert.equal(x.alloc(-1), 0, "alloc refuses a negative length");
  assert.notEqual(x.load_weights(0, 4), 0, "load_weights refuses a null pointer");
  assert.notEqual(x.load_weights(x.alloc(4), -1), 0, "load_weights refuses a negative length");
  const weights = read("weights.bin");
  assert.equal(x.load_weights(put(weights), weights.length), 0);
  const input = new TextEncoder().encode(JSON.stringify({ now_ms, events }));
  assert.equal(x.predict(0, input.length), 0, "predict refuses a null pointer");
  assert.equal(x.predict(x.alloc(4), -1), 0, "predict refuses a negative length");
  assert.notEqual(x.predict(put(input), input.length), 0, "the instance still predicts");
  assert.equal(JSON.parse(new TextDecoder().decode(
    new Uint8Array(x.memory.buffer, x.predict(put(input), input.length), x.output_len()),
  )).length, cards.size);
});

// The features a module was compiled for, from its target_features custom
// section: a count, then per feature a prefix byte ("+" for used) and a
// length-prefixed name.
function targetFeatures(bytes) {
  const [section] = WebAssembly.Module.customSections(new WebAssembly.Module(bytes), "target_features");
  const data = new Uint8Array(section ?? new ArrayBuffer(0));
  let at = 0;
  const uleb = () => {
    let value = 0;
    for (let shift = 0; ; shift += 7) {
      const byte = data[at++];
      value |= (byte & 0x7f) << shift;
      if (byte < 0x80) return value;
    }
  };
  const features = [];
  for (let count = data.length ? uleb() : 0; count > 0; count--) {
    const prefix = String.fromCharCode(data[at++]);
    const length = uleb();
    features.push(prefix + new TextDecoder().decode(data.subarray(at, at + length)));
    at += length;
  }
  return features;
}

test("real artifact: engine.wasm is compiled for WebAssembly SIMD", { skip }, () => {
  const features = targetFeatures(read("engine.wasm"));
  assert.ok(features.includes("+simd128"), features.join(" "));
});

test("real artifact: wasm R equals the native engine and the fork", { skip }, async () => {
  const engine = await wasmEngine(read("engine.wasm"), read("weights.bin"));
  const rows = engine.predict({ now_ms, events });
  for (const row of rows) assert.ok(row.r >= 0 && row.r <= 1, JSON.stringify(row));
  const native = JSON.parse(readFileSync(join(dir, "native-r.json")));
  const vsNative = maxDiff(rows, native);
  const vsFork = maxDiff(rows, fork);
  console.log(`max |wasm - native| R = ${vsNative}; max |wasm - fork| R = ${vsFork}; ${rows.length} cards`);
  assert.ok(vsNative <= 1e-6, `wasm vs native: ${vsNative}`);
  assert.ok(vsFork <= 1e-4, `wasm vs fork: ${vsFork}`);
});

test("real artifact: an engine kept across reviews predicts what a fresh one does", { skip }, async () => {
  const load = () => wasmEngine(read("engine.wasm"), read("weights.bin"));
  const kept = await load();
  const first = key(events[0]);
  const compare = async (input) => {
    const rows = kept.predict(input);
    assert.deepEqual(rows, (await load()).predict(input), `${input.events.length} answers at ${input.now_ms}`);
    return rows;
  };
  for (const n of [events.length - 3, events.length - 2]) {
    await compare({ now_ms, events: events.slice(0, n) });
  }
  const early = { now_ms: events.at(-1).answered_at - 1, events };
  assert.throws(() => kept.predict(early), /predict failed/, "reject a query before the new answer");
  const resumed = await compare({ now_ms, events });
  assert.ok(maxDiff(resumed, fork) <= 1e-4, "scores after rejection must match the fork");
  await compare({ now_ms: now_ms + 15 * MINUTE, events });
  const remaining = await compare({ now_ms, events: events.filter((event) => key(event) !== first) });
  assert.deepEqual(new Set(remaining.map(key)), new Set([...cards].filter((card) => card !== first)));
});

test("real artifact: the worker engine posts what the page-thread engine would", { skip }, async () => {
  const head = events.at(-1).id;
  const bodies = [];
  for (const engine of [wasmEngine, workerEngine(nodeWorker)]) {
    const { fetch } = await stubShip(events, head, now_ms);
    bodies.push(await run({ fetch, engine, base: "https://ship.example/" }));
  }
  assert.notEqual(bodies[1], null);
  assert.equal(bodies[1], bodies[0], "same head, artifact and scores");
});

test("real artifact: one worker serves a page's reviews, each posting what a fresh engine would", { skip }, async () => {
  let workers = 0;
  const engine = workerEngine(() => {
    workers++;
    return nodeWorker();
  });
  const kept = {};
  try {
    for (const n of [events.length - 2, events.length - 1, events.length]) {
      const revlog = events.slice(0, n);
      const at = revlog.at(-1).answered_at + MINUTE;
      const page = await stubShip(revlog, revlog.at(-1).id, at);
      const body = await run({ fetch: page.fetch, engine, base: "https://ship.example/" }, kept);
      const fresh = await stubShip(revlog, revlog.at(-1).id, at);
      assert.notEqual(body, null, `${n} answers`);
      assert.equal(body, await run({ fetch: fresh.fetch, engine: wasmEngine, base: "https://ship.example/" }),
        `${n} answers`);
      if (n > events.length - 2) {
        assert.deepEqual(page.gets, [["/~/scry/seer/rwkv.json", "same-origin"]], "a later run fetches only the config");
      }
    }
    assert.equal(workers, 1);
  } finally {
    kept.engine?.close();
  }
});

// 4,096 answers over 256 cards, one learning start each, a day apart.
function largeRevlog() {
  const grades = ["again", "hard", "good", "easy"];
  const DAY = 86_400_000;
  const log = [];
  for (let i = 0; i < 4096; i++) {
    const card = i % 256;
    const round = Math.floor(i / 256);
    const at = T + round * DAY + card * 60_000;
    log.push({
      id: i, owner: "~zod", stack: `s${card % 4}`, item: `c${card}`,
      grade: grades[(i * 7) % 4], kind: round === 0 ? "learn" : "review",
      shown_at: at - 8_000, answered_at: at,
    });
  }
  return { now_ms: T + 16 * DAY, events: log };
}

test("real artifact: a long replay in the worker leaves the page thread free", { skip }, async () => {
  const input = largeRevlog();
  const engineBytes = read("engine.wasm");
  const weightBytes = read("weights.bin");
  const inline = await wasmEngine(engineBytes, weightBytes);
  const started = performance.now();
  const expected = inline.predict(input);
  const blocked = performance.now() - started;

  const engine = await workerEngine(nodeWorker)(engineBytes, weightBytes);
  let ticks = 0;
  let longest = 0;
  let last = performance.now();
  let done = false;
  const tick = () => {
    const now = performance.now();
    longest = Math.max(longest, now - last);
    last = now;
    ticks++;
    if (!done) setTimeout(tick, 0);
  };
  setTimeout(tick, 0);
  const rows = await engine.predict(input).finally(() => {
    done = true;
    engine.close();
  });
  console.log(`page thread: ${blocked.toFixed(0)} ms blocked inline; ` +
    `${ticks} timer ticks, longest gap ${longest.toFixed(1)} ms with the worker`);
  assert.deepEqual(rows, expected);
  assert.deepEqual([engineBytes.byteLength, weightBytes.byteLength], [0, 0],
    "loading transfers both file buffers off the page thread");
  assert.ok(ticks > 10, `timers ran ${ticks} times during the worker's replay`);
  assert.ok(longest < blocked / 2, `longest gap ${longest} ms against ${blocked} ms inline`);
});
