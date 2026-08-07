#!/usr/bin/env bash
set -u -o pipefail

if [[ $# -ne 2 ]]; then
  printf '%s\n' 'usage: build-lobster-plugin-package.sh <openclaw-dist> <output-dir>' >&2
  exit 2
fi
dist="$(realpath "$1")"
output="$(realpath -m "$2")"
[[ -f "$dist/extensions/lobster/index.js" ]] || { printf '%s\n' 'LOBSTER_PACKAGE_BLOCKED: built plugin missing' >&2; exit 2; }
[[ ! -e "$output" ]] || { printf '%s\n' 'LOBSTER_PACKAGE_BLOCKED: output already exists' >&2; exit 2; }
mkdir -p "$(dirname "$output")"
mkdir -p "$output"

node - "$dist" "$output" <<'NODE'
const fs = require("fs");
const path = require("path");
const { createRequire } = require("module");

const dist = path.resolve(process.argv[2]);
const output = path.resolve(process.argv[3]);
const sourceEntry = path.join(dist, "extensions/lobster/index.js");
const sourceRoot = path.dirname(dist);
const sourceRequire = createRequire(sourceEntry);
const moduleRoots = [
  path.join(sourceRoot, "node_modules"),
  process.env.OPENCLAW_NODE_MODULES,
  ...(process.env.NODE_PATH || "").split(path.delimiter),
].filter(Boolean);
const relativeImport = /(?:from\s*|import\s*|export\s+[^'"\n]*?from\s*)(['"])([^'"\n]+)\1/g;
const relativeFiles = new Set();
const packageNames = new Set();
const queue = [sourceEntry];
const packageQueue = [];
// npm-run-path declares unicorn-magic through package exports; keep this
// explicit because some pnpm layouts do not expose that package metadata to
// createRequire resolution.
packageQueue.push("unicorn-magic");
packageQueue.push("@clawdbot/lobster");

for (const metadata of ["package.json", "openclaw.plugin.json", "index.d.ts", "runtime-api.js", "runtime-api.d.ts"]) {
  const source = path.join(dist, "extensions/lobster", metadata);
  if (fs.existsSync(source)) fs.copyFileSync(source, path.join(output, metadata));
}

function packageName(spec) {
  if (spec.startsWith("node:") || spec.startsWith(".")) return null;
  return spec.startsWith("@") ? spec.split("/").slice(0, 2).join("/") : spec.split("/")[0];
}

while (queue.length) {
  const file = queue.shift();
  if (relativeFiles.has(file) || !fs.existsSync(file)) continue;
  relativeFiles.add(file);
  const source = fs.readFileSync(file, "utf8");
  for (const match of source.matchAll(relativeImport)) {
    const spec = match[2];
    if (spec.startsWith(".")) {
      let dep = path.resolve(path.dirname(file), spec);
      if (!path.extname(dep)) dep += ".js";
      if (dep.startsWith(dist + path.sep)) queue.push(dep);
    } else {
      const name = packageName(spec);
      if (name && !packageNames.has(name)) packageQueue.push(name);
    }
  }
}

function copyTree(src, dst) {
  fs.mkdirSync(path.dirname(dst), { recursive: true });
  fs.cpSync(src, dst, { recursive: true });
}

for (const file of relativeFiles) {
  const rel = path.relative(dist, file);
  copyTree(file, path.join(output, "vendor", rel));
}
for (const file of fs.readdirSync(path.join(output, "vendor"))) {
  const candidate = path.join(output, "vendor", file);
  if (!fs.statSync(candidate).isFile() || !candidate.endsWith(".js")) continue;
  const source = fs.readFileSync(candidate, "utf8");
  if (source.includes("@openclaw/fs-safe/temp")) {
    fs.writeFileSync(candidate, source.replaceAll("@openclaw/fs-safe/temp", "./fs-safe-temp-shim.cjs"));
  }
}
fs.writeFileSync(path.join(output, "vendor", "fs-safe-temp-shim.cjs"), `const fs = require("fs");\nconst os = require("os");\nconst path = require("path");\nexports.resolveSecureTempRoot = (options = {}) => {\n  const preferred = options.preferredDir || path.join(os.tmpdir(), "openclaw");\n  try { fs.mkdirSync(preferred, { recursive: true, mode: 0o700 }); return preferred; }\n  catch { return fs.mkdtempSync(path.join(os.tmpdir(), options.fallbackPrefix || "openclaw-")); }\n};\n`);

const packageRoot = path.join(output, "node_modules");
while (packageQueue.length) {
  const name = packageQueue.shift();
  if (packageNames.has(name)) continue;
  let packageJson;
  try {
    try {
      packageJson = sourceRequire.resolve(`${name}/package.json`);
    } catch {
      for (const moduleRoot of moduleRoots) {
        const directPackageJson = path.join(moduleRoot, name, "package.json");
        if (fs.existsSync(directPackageJson)) {
          packageJson = directPackageJson;
          break;
        }
      }
      let resolved = packageJson ? null : sourceRequire.resolve(name);
      if (!resolved) {
        // Package exports may intentionally deny require.resolve while the
        // package is still present in the source installation.
        resolved = path.join(moduleRoots[0], name);
      }
      while (resolved !== path.dirname(resolved)) {
        const candidate = path.join(resolved, "package.json");
        if (fs.existsSync(candidate)) {
          packageJson = candidate;
          break;
        }
        resolved = path.dirname(resolved);
      }
      if (!packageJson) throw new Error(`package metadata unavailable: ${name}`);
    }
  } catch {
    continue;
  }
  packageNames.add(name);
  const srcPackage = path.dirname(packageJson);
  const dstPackage = path.join(packageRoot, name);
  copyTree(srcPackage, dstPackage);
  try {
    const manifest = JSON.parse(fs.readFileSync(packageJson, "utf8"));
    for (const group of [manifest.dependencies, manifest.optionalDependencies, manifest.peerDependencies]) {
      for (const dependency of Object.keys(group || {})) {
        if (!packageNames.has(dependency)) packageQueue.push(dependency);
      }
    }
  } catch {}
  const files = [];
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const file = path.join(dir, entry.name);
      if (entry.isDirectory() && entry.name !== "node_modules") walk(file);
      else if (entry.isFile() && /\.(?:js|mjs|cjs)$/.test(entry.name)) files.push(file);
    }
  };
  walk(dstPackage);
  for (const file of files) {
    const source = fs.readFileSync(file, "utf8");
    for (const match of source.matchAll(relativeImport)) {
      const dep = packageName(match[2]);
      if (dep && !packageNames.has(dep)) packageQueue.push(dep);
    }
  }
}

const entry = path.join(output, "index.js");
fs.copyFileSync(path.join(dist, "extensions/lobster/index.js"), entry);
let entrySource = fs.readFileSync(entry, "utf8");
entrySource = entrySource.replace(/from\s+(["'])\.\.\/\.\.\/([^"']+)\1/g, 'from $1./vendor/$2$1');
entrySource = entrySource.replace(/import\s+(["'])\.\.\/\.\.\/([^"']+)\1/g, 'import $1./vendor/$2$1');
fs.writeFileSync(entry, entrySource);
console.log(`LOBSTER_PACKAGE_FILES relative=${relativeFiles.size} packages=${packageNames.size}`);
NODE

printf '%s\n' 'LOBSTER_PACKAGE_PASS'
