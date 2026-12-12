// Every path +on-watch in desk/app/seer.hoon serves has a stated policy
// below, and a path that is not public refuses other watchers in its own
// case. A new path fails here until someone decides who may watch it.
// Plain Node, no dependencies.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const app = await readFile(new URL("../desk/app/seer.hoon", import.meta.url), "utf8");

// owner: only this ship (`?>` on `our.bol`); eyre: only Eyre carrying the
// request (`?>` on `from-eyre`); public: any ship
const POLICY = {
  "[%seertile *]": "owner",
  "[%seer-primary *]": "owner",
  "[%http-response @ ~]": "eyre",
  "[%stack @ ~]": "public",
  "[%shared-context ~]": "public",
  "[%shared-context %file @ *]": "public",
};
// owner paths that still take any watcher on this branch; the guard is in
// srrs-r1/seer-primary-owner-only. Drop them from here once it is merged.
const UNGUARDED = new Set(["[%seertile *]", "[%seer-primary *]"]);

// the cases of +on-watch's `?+  path`: [pattern, handler text]
function watchCases(source) {
  const lines = source.split("\n");
  const arm = lines.findIndex((line) => line.trim() === "++  on-watch");
  assert.notEqual(arm, -1, "no +on-watch arm");
  const open = lines.findIndex((line, at) => at > arm && line.trim().startsWith("?+  path"));
  assert.notEqual(open, -1, "no ?+  path in +on-watch");
  const indent = lines[open].search(/\S/);
  const cases = [];
  for (let at = open + 1; at < lines.length; at += 1) {
    const line = lines[at];
    const text = line.trim();
    if (text === "==" && line.search(/\S/) === indent) break;
    if (text.startsWith("::") || text === "") continue;
    if (text.startsWith("[")) {
      let depth = 0;
      let end = 0;
      for (; end < text.length; end += 1) {
        if (text[end] === "[") depth += 1;
        if (text[end] === "]") depth -= 1;
        if (depth === 0) break;
      }
      cases.push([text.slice(0, end + 1), text.slice(end + 1).trim()]);
    } else {
      assert.ok(cases.length, `unexpected line before the first case: ${text}`);
      cases[cases.length - 1][1] += ` ${text}`;
    }
  }
  return cases;
}

test("every watch path has a policy, and every policy a path", () => {
  const patterns = watchCases(app).map(([pattern]) => pattern);
  assert.deepEqual([...patterns].sort(), Object.keys(POLICY).sort());
});

test("a watch path that is not public refuses other watchers", () => {
  for (const [pattern, handler] of watchCases(app)) {
    const policy = POLICY[pattern];
    // a path with no policy fails the test above
    if (!policy || policy === "public" || UNGUARDED.has(pattern)) continue;
    const guard = policy === "owner" ? /\?>\s*\(\s*=\(our\.bol src\.bol\)/ : /\?>\s*\(\s*\(from-eyre /;
    assert.match(handler, guard, `${pattern} (${policy}) has no guard: ${handler}`);
  }
});
