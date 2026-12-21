// RWKV loader for the %seer review page. See RWKV.md for the manifest
// format and the engine ABI. Any failure logs and leaves SM-2 in charge.
(function () {
  "use strict";

  var CONFIG_URL = "/~/scry/seer/rwkv.json";
  var POKE_URL = "/apps/seer/actions/rwkv-predictions";
  // this script; as a Web Worker it runs the engine (serveEngine)
  var LOADER_URL = "/apps/seer/rwkv-loader.js";
  // the ship's artifact store; each file is at its sha-256
  var STORE_PATH = "/apps/seer/rwkv/";
  // how long an idle empty review goes between runs (see scheduler)
  var QUIET_MS = 60000;

  async function sha256Hex(bytes) {
    var digest = await crypto.subtle.digest("SHA-256", bytes);
    return Array.from(new Uint8Array(digest), function (b) {
      return b.toString(16).padStart(2, "0");
    }).join("");
  }

  // a sha-256 as the config and manifests give it, checked before it goes
  // into any URL; lowercase, as the store path and sha256Hex spell it
  function digest(hex) {
    if (typeof hex !== "string" || !/^[0-9a-fA-F]{64}$/.test(hex)) {
      throw new Error("rwkv: not a sha-256: " + JSON.stringify(hex));
    }
    return hex.toLowerCase();
  }

  // inStore: url is the ship's store entry for hex on this page's origin.
  // Only that request carries the session cookie, which the store needs,
  // and it may not redirect; every other host or path gets no cookies.
  // Outside the store, a new pin can reuse a still-cached URL.
  async function fetchVerified(fetchFn, url, hex, inStore) {
    var res = await fetchFn(url, inStore
      ? { credentials: "same-origin", redirect: "error" }
      : { credentials: "omit", cache: "no-cache" });
    if (!res.ok) throw new Error("rwkv: fetch " + url + " " + res.status);
    var bytes = new Uint8Array(await res.arrayBuffer());
    var got = await sha256Hex(bytes);
    if (got !== hex) {
      throw new Error("rwkv: hash mismatch for " + url);
    }
    return bytes;
  }

  function cardKey(row) {
    return JSON.stringify([row.owner, row.stack, row.item]);
  }

  // One score per distinct card, regardless of answer count or row order.
  function pokeBody(config, rows, operationId) {
    if (!Array.isArray(rows)) throw new Error("rwkv: engine output is not a list");
    var missing = new Set();
    config.revlog.forEach(function (event) { missing.add(cardKey(event)); });
    var predictions = rows.map(function (row, i) {
      var ok = row !== null && typeof row === "object" &&
        typeof row.owner === "string" && row.owner.charAt(0) === "~" &&
        typeof row.stack === "string" && row.stack !== "" &&
        typeof row.item === "string" && row.item !== "" &&
        typeof row.r === "number" && row.r >= 0 && row.r <= 1;
      if (!ok || !missing.delete(cardKey(row))) {
        throw new Error("rwkv: bad engine row " + i + ": " + JSON.stringify(row));
      }
      return {
        owner: row.owner, stack: row.stack, item: row.item,
        ppm: Math.round(row.r * 1e6),
      };
    });
    if (missing.size) throw new Error("rwkv: engine omitted " + missing.size + " cards");
    return new URLSearchParams({
      "idempotency-epoch": config.idempotency_epoch,
      "operation-id": operationId,
      head: String(config.head),
      artifact: config.artifact_hash,
      predictions: JSON.stringify(predictions),
    }).toString();
  }

  async function wasmEngine(engineBytes, weightBytes) {
    var mod = await WebAssembly.instantiate(engineBytes, {});
    var x = mod.instance.exports;
    var enc = new TextEncoder();
    // each buffer goes to exactly one load_weights or predict call, with the
    // same length, which frees it (RWKV.md, "Engine ABI")
    function put(bytes) {
      var ptr = x.alloc(bytes.length);
      if (ptr === 0) throw new Error("rwkv: engine cannot allocate " + bytes.length + " bytes");
      new Uint8Array(x.memory.buffer, ptr, bytes.length).set(bytes);
      return ptr;
    }
    if (x.load_weights(put(weightBytes), weightBytes.length) !== 0) {
      throw new Error("rwkv: engine rejected weights");
    }
    return {
      predict: function (input) {
        var bytes = enc.encode(JSON.stringify(input));
        var out = x.predict(put(bytes), bytes.length);
        if (out === 0) throw new Error("rwkv: engine predict failed");
        var text = new TextDecoder().decode(
          new Uint8Array(x.memory.buffer, out, x.output_len()),
        );
        return JSON.parse(text);
      },
    };
  }

  // The engine in a Web Worker, so a long replay never blocks the page.
  // makeWorker() returns a worker running serveEngine. It takes ownership
  // of the verified file buffers and keeps the engine and last replay
  // until close().
  // One request is in flight at a time.
  function workerEngine(makeWorker) {
    return function (engineBytes, weightBytes) {
      var worker = makeWorker();
      var waiting = null;
      var ended = null;
      function settle(data) {
        var answer = waiting;
        waiting = null;
        if (answer) answer(data);
      }
      function end(why) {
        if (!ended) {
          ended = why;
          worker.terminate();
        }
        settle({ error: ended });
      }
      async function ask(message, transfer) {
        if (ended) throw new Error(ended);
        var data = await new Promise(function (resolve) {
          waiting = resolve;
          worker.postMessage(message, transfer);
        });
        if (data && data.error) throw new Error(data.error);
        if (!data || (message.engine ? data.loaded !== true : data.rows === undefined)) {
          throw new Error("rwkv: invalid worker reply");
        }
        return data.rows;
      }
      worker.onmessage = function (e) { settle(e.data); };
      worker.onerror = function (e) { end("rwkv: engine worker: " + (e && e.message)); };
      worker.onmessageerror = function () { end("rwkv: cannot decode worker reply"); };
      var engine = {
        predict: function (input) {
          return ask({ input: input });
        },
        close: function () { end("rwkv: engine closed"); },
      };
      return ask(
        { engine: engineBytes, weights: weightBytes },
        [engineBytes.buffer, weightBytes.buffer],
      ).then(
        function () { return engine; },
        function (err) { engine.close(); throw err; },
      );
    };
  }

  // The worker side of workerEngine; scope is the worker's global. The
  // first message loads the engine, and each later one is a predict.
  function serveEngine(scope) {
    var engine = null;
    scope.onmessageerror = function () {
      scope.postMessage({ error: "rwkv: cannot decode worker request" });
    };
    scope.onmessage = async function (e) {
      try {
        if (engine === null) {
          engine = await wasmEngine(e.data.engine, e.data.weights);
          scope.postMessage({ loaded: true });
        } else {
          scope.postMessage({ rows: engine.predict(e.data.input) });
        }
      } catch (err) {
        scope.postMessage({ error: String((err && err.message) || err) });
      }
    };
  }

  // Ends the engine kept holds, if any, so that the next run loads one.
  function release(kept) {
    var engine = kept.engine;
    kept.engine = kept.manifest = kept.files = null;
    if (engine && engine.close) engine.close();
  }

  // The engine for config's artifact. kept holds the engine an earlier run
  // loaded, with the sha-256 of the manifest it was checked against and of
  // its two files. While that manifest is the configured one, the engine
  // serves with no fetch; a new manifest that names the same files keeps
  // it too. Otherwise the files are fetched, checked, and loaded afresh.
  async function engineFor(deps, config, kept) {
    var manifestHash = digest(config.artifact_hash);
    if (kept.engine && kept.manifest === manifestHash) return kept.engine;
    // this page's store entry for a checked sha-256
    var storeUrl = function (hex) { return new URL(STORE_PATH + hex, deps.base).href; };
    var fetchFile = function (url, hex) {
      return fetchVerified(deps.fetch, url, hex, url === storeUrl(hex));
    };
    var base = new URL(config.artifact_url, deps.base);
    // a manifest in the ship's store names its files by sha-256 there
    var onShip = base.href === storeUrl(manifestHash);
    var manifest = JSON.parse(new TextDecoder().decode(
      await fetchFile(base.href, manifestHash),
    ));
    var files = [manifest.engine, manifest.weights].map(function (file) {
      var hex = digest(file.sha256);
      if (!onShip && typeof file.url !== "string") throw new Error("rwkv: missing or invalid file URL");
      return { hex: hex, url: onShip ? storeUrl(hex) : new URL(file.url, base).href };
    });
    var key = files[0].hex + " " + files[1].hex;
    if (!kept.engine || kept.files !== key) {
      var engineBytes = await fetchFile(files[0].url, files[0].hex);
      var weightBytes = await fetchFile(files[1].url, files[1].hex);
      release(kept);
      kept.engine = await deps.engine(engineBytes, weightBytes);
      kept.files = key;
    }
    kept.manifest = manifestHash;
    return kept.engine;
  }

  // deps: {fetch, engine, base}. kept: where a page keeps its engine from
  // run to run (see engineFor); a run without it ends the engine it loads.
  // Returns the poke body sent, or null.
  async function run(deps, kept) {
    var held = kept || {};
    try {
      var configRes = await deps.fetch(CONFIG_URL, { credentials: "same-origin", redirect: "error" });
      if (!configRes.ok) throw new Error("rwkv: config " + configRes.status);
      var config = await configRes.json();
      if (!config.enabled || !config.artifact_url || !config.artifact_hash) {
        release(held);
        return null;
      }
      if (config.head === null || config.fresh) return null;
      var engine = await engineFor(deps, config, held);
      var operationId = "rwkv-" + config.head + "-" + config.now_ms;
      var body;
      try {
        // the ship's clock, the one its revlog uses: a browser clock behind
        // the newest answer would query before the history it replays
        var rows = await engine.predict({ now_ms: config.now_ms, events: config.revlog });
        body = pokeBody(config, rows, operationId);
      } catch (err) {
        // the engine may be broken; the next run loads a new one
        release(held);
        throw err;
      }
      var res = await deps.fetch(POKE_URL, {
        method: "POST",
        credentials: "same-origin",
        redirect: "error",
        headers: { "content-type": "application/x-www-form-urlencoded" },
        body: body,
      });
      if (res.status !== 200) throw new Error("rwkv: poke " + res.status);
      var receipt = await res.json();
      if (!receipt || receipt.status !== "ok" || receipt.action !== "rwkv-predictions" ||
          receipt.operation_id !== operationId || receipt.idempotency_epoch !== config.idempotency_epoch) {
        throw new Error("rwkv: invalid prediction receipt");
      }
      return body;
    } catch (err) {
      console.warn(err);
      return null;
    } finally {
      if (!kept) release(held);
    }
  }

  // One run at a time per page. A request that arrives during a run waits,
  // replacing any earlier waiting request; when the run ends, one more run
  // serves it against the latest config and head. The page refreshes only
  // if some run was accepted and the latest requesting review view is
  // still in the document. The runs share one kept engine (see engineFor).
  // deps: run's deps plus refresh().
  function scheduler(deps) {
    var busy = null;
    var latest = null;
    var rerun = false;
    var kept = {};
    async function loop() {
      var accepted = false;
      do {
        rerun = false;
        lastStart = clock();
        if (await run(deps, kept)) accepted = true;
      } while (rerun);
      var view = latest;
      latest = null;
      busy = null;
      if (accepted && view.isConnected) deps.refresh();
    }
    // The review with nothing left to review polls every few seconds, and
    // each poll asks for a run, which reads the whole revlog. A request
    // from such a view that follows another from one is skipped while it
    // comes less than QUIET_MS after the last run started: an answer made
    // elsewhere, or predictions aging out, shows up that much later. The
    // first empty view after a review on this page always runs. deps.now
    // is the clock, for tests; Date.now otherwise.
    var clock = deps.now || Date.now;
    var polling = false;
    var lastStart = 0;
    return function request(view) {
      var empty = typeof view.getAttribute === "function" &&
        view.getAttribute("data-remaining") === "0";
      var poll = empty && polling;
      polling = empty;
      var quiet = false;
      if (poll) {
        // A backwards clock correction must not extend the quiet minute.
        var elapsed = clock() - lastStart;
        quiet = elapsed >= 0 && elapsed < QUIET_MS;
      }
      if (busy) {
        // A quiet poll still replaces the view that needs the refresh.
        latest = view;
        if (!quiet) rerun = true;
        return busy;
      }
      if (quiet) return Promise.resolve();
      latest = view;
      busy = loop();
      return busy;
    };
  }

  if (typeof WorkerGlobalScope !== "undefined" && self instanceof WorkerGlobalScope) {
    serveEngine(self);
    return;
  }
  if (typeof module === "object" && module.exports) {
    module.exports = {
      sha256Hex: sha256Hex, run: run, scheduler: scheduler,
      wasmEngine: wasmEngine, workerEngine: workerEngine, serveEngine: serveEngine,
    };
    return;
  }
  // htmx re-runs this script each time it swaps in a review view
  if (!window.seerRwkvRequest) {
    window.seerRwkvRequest = scheduler({
      fetch: window.fetch.bind(window),
      engine: workerEngine(function () { return new Worker(LOADER_URL); }),
      base: location.href,
      refresh: function () {
        if (!window.htmx) return;
        htmx.ajax("GET", "/apps/seer/review", {
          target: "#seer-app", select: "#seer-app", swap: "outerHTML",
        });
      },
    });
  }
  var script = document.currentScript;
  var view = script && script.closest("[data-review]");
  if (view) window.seerRwkvRequest(view);
})();
