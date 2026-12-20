// The page shell is Hoon text, and the compiler bails with %over when one
// ;script:''' literal grows too far: a literal of 45,366 characters built and
// one of about 45,389 did not. The cap sits below the proven size. Put new
// page script in its own ;script:''' literal instead of growing the largest.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";

const MAX_LITERAL_CHARS = 45_150;

const lines = readFileSync(new URL("../desk/app/seer/index.hoon", import.meta.url), "utf8").split("\n");

function literals() {
  const found = [];
  for (let at = 0; at < lines.length; at += 1) {
    if (!lines[at].trim().endsWith(":'''")) continue;
    const end = lines.findIndex((row, next) => next > at && row.trim() === "'''");
    assert.ok(end > at, "unterminated literal at line " + (at + 1));
    found.push({
      line: at + 1,
      chars: lines.slice(at + 1, end).reduce((sum, row) => sum + row.length + 1, 0),
    });
    at = end;
  }
  return found;
}

test("no page literal in app/seer/index.hoon grows past the compile ceiling", () => {
  const all = literals();
  assert.ok(all.length >= 5, "found the page's script and style literals");
  for (const { line, chars } of all) {
    assert.ok(
      chars <= MAX_LITERAL_CHARS,
      "the literal at line " + line + " has " + chars + " characters, over " + MAX_LITERAL_CHARS +
        ": move new text into its own literal",
    );
  }
});
