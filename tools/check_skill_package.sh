#!/usr/bin/env bash
# Local validation of the mooncakes skill package (skills/moonbaby) against
# the registry's constraints. Never publishes anything.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

SKILL_DIR="$root/skills/moonbaby" node - <<'JS'
const fs = require("node:fs");
const path = require("node:path");

const dir = process.env.SKILL_DIR;
const fail = (msg) => {
  console.error(`check_skill_package: FAIL: ${msg}`);
  process.exit(1);
};

if (!fs.existsSync(dir) || !fs.statSync(dir).isDirectory()) {
  fail(`missing skill directory: ${dir}`);
}

// The registry archive rejects symlinks and device files.
for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
  const p = path.join(dir, entry.name);
  const lst = fs.lstatSync(p);
  if (lst.isSymbolicLink()) fail(`symlinks are not allowed: ${entry.name}`);
  if (!lst.isFile() && !lst.isDirectory()) fail(`unsupported entry type: ${entry.name}`);
  if (lst.isDirectory()) fail(`nested directories are not expected in the skill: ${entry.name}`);
}

const skillFile = path.join(dir, "SKILL.md");
if (!fs.existsSync(skillFile)) fail("missing SKILL.md");
const stat = fs.statSync(skillFile);
if (stat.size > 256 * 1024) fail(`SKILL.md is ${stat.size} bytes (> 262144)`);

const text = fs.readFileSync(skillFile, "utf8");
const lines = text.split("\n");
if (lines[0].trim() !== "---") fail("SKILL.md must start with a --- frontmatter fence");
let end = -1;
for (let i = 1; i < lines.length; i++) {
  if (lines[i].trim() === "---") { end = i; break; }
}
if (end < 0) fail("unterminated frontmatter");

const keys = new Map();
for (let i = 1; i < end; i++) {
  const line = lines[i];
  if (line.trim() === "") continue;
  if (/^\s/.test(line)) fail(`frontmatter must be a single flat YAML mapping (line ${i + 1})`);
  const m = line.match(/^([A-Za-z0-9_-]+):[ \t]*(.*)$/);
  if (!m) fail(`frontmatter line ${i + 1} is not a key: value pair`);
  if (keys.has(m[1])) fail(`duplicate frontmatter key: ${m[1]}`);
  keys.set(m[1], m[2]);
}

let name = (keys.get("name") ?? "").trim();
if ((name.startsWith('"') && name.endsWith('"')) || (name.startsWith("'") && name.endsWith("'"))) {
  name = name.slice(1, -1);
}
if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(name) || name.length > 64) {
  fail(`invalid skill name: ${JSON.stringify(name)}`);
}

let description = (keys.get("description") ?? "").trim();
if ((description.startsWith('"') && description.endsWith('"')) || (description.startsWith("'") && description.endsWith("'"))) {
  description = description.slice(1, -1);
  if (description.startsWith('"') === false) {
    description = description.replace(/\\"/g, '"');
  }
}
if (description.length === 0) fail("description is empty");
if (description.length > 1024) fail(`description is ${description.length} chars (> 1024)`);

console.log(`check_skill_package: OK (name=${name}, description=${description.length} chars, SKILL.md=${stat.size} bytes)`);
JS
