// Every Hoon import in the desk, and every import of a base-dev mark the install
// receives, must resolve to a file that is actually installed: a file in desk/,
// or a base-dev file named in desk/dep.txt. A deleted library that some mark
// still imports otherwise only fails when Clay builds the desk on commit.
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { join, relative } from "node:path";

const IMPORT_RUNES = new Set(["/+", "/-", "/=", "/*"]);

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
  if (!match || !IMPORT_RUNES.has(match[1])) return [];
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

function present(installed, ref) {
  return installed.has(ref) || installed.has(ref + ".hoon");
}

// problems: [{ file, line, import }] for imports with no installed file.
export function deskImportProblems(deskDir, installMarks = {}) {
  const installed = new Set(
    walk(deskDir).map((path) => relative(deskDir, path).split("\\").join("/")),
  );
  for (const path of declaredBaseFiles(deskDir)) installed.add(path);
  const problems = [];
  for (const path of walk(deskDir)) {
    if (!path.endsWith(".hoon")) continue;
    const file = relative(deskDir, path).split("\\").join("/");
    readFileSync(path, "utf8").split("\n").forEach((text, index) => {
      for (const ref of importedFiles(text)) {
        if (!present(installed, ref)) problems.push({ file, line: index + 1, import: ref });
      }
    });
  }
  // Marks the install brings from base-dev (not in desk/) and the libraries
  // they import; those libraries have to come from the desk or dep.txt.
  for (const [mark, refs] of Object.entries(installMarks)) {
    for (const ref of refs) {
      if (!present(installed, ref)) problems.push({ file: mark + " (installed from base-dev)", line: 0, import: ref });
    }
  }
  return problems;
}
