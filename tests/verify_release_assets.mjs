import { createHash } from 'node:crypto';
import { readFileSync, readdirSync } from 'node:fs';
import { dirname, join, relative, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = dirname(dirname(fileURLToPath(import.meta.url)));
const manifest = JSON.parse(readFileSync(join(root, 'tests/release_assets_0536.json'), 'utf8'));
const found = new Set();
function walk(dir) {
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const path = join(dir, entry.name);
    const name = relative(root, path).split(sep).join('/');
    if (name === 'assets/source' || entry.name.endsWith('.import')) continue;
    if (entry.isDirectory()) walk(path);
    else if (entry.isFile()) found.add(name);
    else throw new Error(`Unexpected asset entry: ${name}`);
  }
}
walk(join(root, 'assets'));
const expected = new Set(Object.keys(manifest.files));
const missing = [...expected].filter(name => !found.has(name));
const unexpected = [...found].filter(name => !expected.has(name));
if (missing.length || unexpected.length) throw new Error(`Asset scope mismatch: ${JSON.stringify({missing, unexpected})}`);
for (const name of expected) {
  const actual = createHash('sha256').update(readFileSync(join(root, name))).digest('hex');
  if (actual !== manifest.files[name]) throw new Error(`SHA-256 mismatch: ${name}`);
}
console.log(`Verified ${expected.size} exact runtime assets for ${manifest.version}.`);
