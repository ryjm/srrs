// The desk must carry every file its marks and agents import.
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { deskImportProblems, importedFiles } from "./desk-imports.mjs";

const root = fileURLToPath(new URL("..", import.meta.url));
const deskDir = join(root, "desk");
const installMarks = JSON.parse(
  readFileSync(join(root, "tools", "fixtures", "install-mark-imports.json"), "utf8"),
);

test("every desk import and every installed base-dev mark import resolves to an installed file", () => {
  assert.deepEqual(deskImportProblems(deskDir, installMarks), []);
});

test("import lines name the files Clay will look for", () => {
  assert.deepEqual(importedFiles("/+  *server, reader=seer-read, default-agent"), [
    "lib/server",
    "lib/seer-read",
    "lib/default-agent",
  ]);
  assert.deepEqual(importedFiles("/-  *seer, mcp"), ["sur/seer", "sur/mcp"]);
  assert.deepEqual(importedFiles("/=  info-mark  /mar/seer/info"), ["mar/seer/info"]);
  assert.deepEqual(importedFiles("/*  tile  %png  /lib/web/seer-tile/png"), ["lib/web/seer-tile.png"]);
  assert.deepEqual(importedFiles("/?  310"), []);
  assert.deepEqual(importedFiles("=/  x  y"), []);
});

test("continued imports check each dependency and resolve hyphenated names in subdirectories", () => {
  const dir = mkdtempSync(join(tmpdir(), "desk-imports-"));
  try {
    writeFileSync(join(dir, "dep.txt"), "lib/verb.hoon\nlib/language-server/complete.hoon\nsur/a.hoon\n");
    writeFileSync(join(dir, "app.hoon"), [
      "/+  verb,",
      "    auto=language-server-complete,",
      "    shoe",
      "/-  a,",
      "    *missing",
      "/=  direct  /lib/language-server-complete",
    ].join("\n"));
    assert.deepEqual(deskImportProblems(dir), [
      { file: "app.hoon", line: 3, import: "lib/shoe" },
      { file: "app.hoon", line: 5, import: "sur/missing" },
      { file: "app.hoon", line: 6, import: "lib/language-server-complete" },
    ]);
    writeFileSync(join(dir, "dep.txt"), "lib/verb.hoon\nsur/a.hoon\n");
    assert.deepEqual(deskImportProblems(dir)[0], {
      file: "app.hoon", line: 2, import: "lib/language-server-complete",
    });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("direct Hoon, raw asset and mark imports require the right file extensions", () => {
  const dir = mkdtempSync(join(tmpdir(), "desk-imports-"));
  try {
    const deps = join(dir, "dep.txt");
    const marks = { "mar/umd.hoon": ["lib/cram"] };
    writeFileSync(join(dir, "app.hoon"), "/=  parser  /lib/parser\n/*  tile  %png  /lib/tile/png\n");
    writeFileSync(deps, "lib/parser\nlib/tile.png.hoon\nlib/cram\n");
    assert.deepEqual(deskImportProblems(dir, marks), [
      { file: "app.hoon", line: 1, import: "lib/parser" },
      { file: "app.hoon", line: 2, import: "lib/tile.png" },
      { file: "mar/umd.hoon (installed from base-dev)", line: 0, import: "lib/cram" },
    ]);
    writeFileSync(deps, "lib/parser.hoon\nlib/tile.png\nlib/cram.hoon\n");
    assert.deepEqual(deskImportProblems(dir, marks), []);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a deleted library that a mark imports is reported", () => {
  const dir = mkdtempSync(join(tmpdir(), "desk-imports-"));
  try {
    const put = (path, text) => {
      mkdirSync(dirname(join(dir, path)), { recursive: true });
      writeFileSync(join(dir, path), text);
    };
    put("lib/a.hoon", "/-  b\n|%\n--\n");
    put("sur/b.hoon", "|%\n--\n");
    put("mar/x.hoon", "/+  a, missing\n|_  *\n--\n");
    assert.deepEqual(deskImportProblems(dir), [{ file: "mar/x.hoon", line: 1, import: "lib/missing" }]);
    assert.deepEqual(deskImportProblems(dir, { "mar/umd.hoon": ["lib/a", "lib/cram"] }).slice(1), [
      { file: "mar/umd.hoon (installed from base-dev)", line: 0, import: "lib/cram" },
    ]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
