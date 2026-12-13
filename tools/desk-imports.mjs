// Every Hoon import in the desk, and every import of a base-dev mark the install
// receives, must resolve to a file that is actually installed: a file in desk/,
// or a base-dev file named in desk/dep.txt. A deleted library that some mark
// still imports otherwise only fails when Clay builds the desk on commit.
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { join, relative } from "node:path";

function walk(dir, out = []) {
  for (const name of readdirSync(dir)) {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) walk(path, out);
    else out.push(path);
  }
  return out;
}

// Files the desk declares it takes from base-dev (desk/dep.txt: path lines).
export function declaredBaseFiles(deskDir) {
  const path = join(deskDir, "dep.txt");
  if (!existsSync(path)) return new Set();
  return new Set(
    readFileSync(path, "utf8")
      .split("\n")
      .map((line) => line.trim())
      .filter((line) => line && !"#<>".includes(line[0]) && line.includes("/")),
  );
}

// The files an import line names, as paths relative to the desk root.
export function importedFiles(line) {
  const match = line.match(/^(\/[-+=*])\s+(.*)$/);
  if (!match) return [];
  const rune = match[1];
  const body = match[2].replace(/::.*$/, "").trim();
  if (rune === "/=" || rune === "/*") {
    // /=  face  /path   or   /*  face  %mark  /path
    const path = body.split(/\s+/).find((word) => word.startsWith("/"));
    if (!path) return [];
    // /*  face  %png  /lib/web/tile/png  reads lib/web/tile.png
    const ref = path.slice(1);
    return [rune === "/*" ? ref.replace(/\/([^/]*)$/, ".$1") : ref];
  }
  const dir = rune === "/+" ? "lib" : "sur";
  return body
    .split(",")
    .map((word) => word.trim().replace(/^[^=]*=/, "").replace(/^[*]/, ""))
    .filter(Boolean)
    .map((name) => dir + "/" + name);
}

function hasHoon(installed, ref, named = false) {
  if (installed.has(ref + ".hoon")) return true;
  if (!named) return false;
  // Clay can split a /+ or /- name at a hyphen, e.g. language-server/complete.
  for (let i = ref.indexOf("-"); i !== -1; i = ref.indexOf("-", i + 1)) {
    if (installed.has(ref.slice(0, i) + "/" + ref.slice(i + 1) + ".hoon")) return true;
  }
  return false;
}

// problems: [{ file, line, import }] for imports with no installed file.
export function deskImportProblems(deskDir, installMarks = {}) {
  const files = walk(deskDir).map((path) => relative(deskDir, path).split("\\").join("/"));
  const installed = new Set(files);
  for (const path of declaredBaseFiles(deskDir)) installed.add(path);
  const problems = [];
  for (const file of files) {
    if (!file.endsWith(".hoon")) continue;
    let continuation = "";
    readFileSync(join(deskDir, file), "utf8").split("\n").forEach((text, index) => {
      const line = continuation + text;
      const named = /^\/[+-]\s/.test(line);
      continuation = named && line.split("::", 1)[0].trimEnd().endsWith(",") ? line.slice(0, 2) + " " : "";
      for (const ref of importedFiles(line)) {
        const found = line.startsWith("/*") ? installed.has(ref) : hasHoon(installed, ref, named);
        if (!found) problems.push({ file, line: index + 1, import: ref });
      }
    });
  }
  // Marks the install brings from base-dev (not in desk/) and the libraries
  // they import; those libraries have to come from the desk or dep.txt.
  for (const [mark, refs] of Object.entries(installMarks)) {
    for (const ref of refs) {
      if (!hasHoon(installed, ref)) problems.push({ file: mark + " (installed from base-dev)", line: 0, import: ref });
    }
  }
  return problems;
}
