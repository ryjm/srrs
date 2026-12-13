import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");
const rows = read("README.md").split("\n").filter((line) => line.startsWith("|"))
  .map((line) => line.split("|").slice(1, -1).map((cell) => cell.trim()));
const mcp = read("desk/lib/seer-mcp.hoon");
const app = read("desk/app/seer.hoon");

function limits(source, pattern) {
  const match = source.match(pattern);
  assert.ok(match, `cannot find Hoon limit: ${pattern}`);
  return match.slice(1).map((value) => Number(value.replaceAll(".", "")));
}

function check(label, expected) {
  const row = rows.find(([name]) => name === label);
  assert.ok(row, `README is missing ${label}: expected ${expected.join(", ")}`);
  assert.deepEqual(row.slice(1).map((cell) => Number(cell.replaceAll(",", ""))), expected, label);
}

test("README distinguishes indexed pages from learning lookup", () => {
  const library = read("desk/lib/seer.hoon");
  // Packet mutations also take max_bytes but have a different budget.
  const inspection = mcp.match(/^\+\+\s+inspection-path\b.*?(?=^\+\+)/ms)?.[0];
  assert.ok(inspection, "missing +inspection-path");
  check("`seer/lookup-learning`: `limit`", limits(inspection, /decimal-arg args 'limit' ([\d.]+) ([\d.]+)/));
  check("Indexed pages: `limit`", [
    ...limits(mcp, /read-number-arg args 'limit' ([\d.]+)/),
    ...limits(library, /lte limit\.query ([\d.]+)/),
  ]);
  const bytes = limits(inspection, /decimal-arg args 'max_bytes' ([\d.]+) ([\d.]+)/);
  assert.deepEqual(bytes, [
    ...limits(mcp, /read-number-arg args 'max_bytes' ([\d.]+)/),
    ...limits(library, /lte max-bytes\.query ([\d.]+)/),
  ]);
  check("Both: `max_bytes`", bytes);
});

test("README distinguishes web source admission from redirect and response limits", () => {
  const net = read("desk/lib/seer-net.hoon");
  const locator = limits(app, /gth \(met 3 locator\.act\) ([\d.]+)/);
  assert.deepEqual(limits(mcp, /text-arg args 'locator' ([\d.]+)/), locator);
  check("Initial URL (`locator`)", locator);
  check("Redirect target", limits(net, /gth \(met 3 url\) ([\d.]+)/));
  check("Response body", limits(app, /\+\+\s+response-cap\b[^+]*?=\(%context kind\)\s+([\d.]+)/));
});
