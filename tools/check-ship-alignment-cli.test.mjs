import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { copyFileSync, mkdtempSync, realpathSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";

test("the canary reports missing configuration from a path with URL special characters", (t) => {
  const dir = mkdtempSync(join(realpathSync(tmpdir()), "seer #100% "));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const script = "check-ship-alignment.mjs";
  for (const file of [script, "seer-tool-contract.json"]) {
    copyFileSync(new URL(file, import.meta.url), join(dir, file));
  }
  const result = spawnSync(process.execPath, [join(dir, script)], {
    env: { HOME: dir, USERPROFILE: dir }, encoding: "utf8",
  });
  assert.equal(result.status, 2, result.stderr);
  assert.match(result.stderr, /SEER_MCP_URL/);
});
