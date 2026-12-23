import { execFileSync } from 'node:child_process';
import { copyFileSync, writeFileSync, mkdirSync, rmSync, readdirSync, readFileSync, existsSync } from 'node:fs';
import { gzipSync } from 'node:zlib';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

process.chdir(fileURLToPath(new URL('..', import.meta.url)));
rmSync('dist', { recursive: true, force: true });
mkdirSync('dist');
const godot = process.env.GODOT ?? 'godot';
execFileSync(godot, ['--headless', '--path', 'game', '--import'], { stdio: 'inherit' });
execFileSync(godot, ['--headless', '--path', 'game', '--export-release', 'Web', '../dist/index.html'], { stdio: 'inherit' });
await build({ entryPoints: ['web/net.js'], bundle: true, minify: true, format: 'iife', target: 'es2022', outfile: 'dist/net.js' });
for (const f of ['index.html', 'index.wasm', 'index.pck', 'net.js']) if (!existsSync('dist/' + f)) throw new Error('missing dist/' + f);
copyFileSync('web/THIRD_PARTY.txt', 'dist/THIRD_PARTY.txt');
writeFileSync('dist/.nojekyll', '');

let raw = 0, zip = 0;
for (const f of readdirSync('dist')) {
  const b = readFileSync('dist/' + f), z = gzipSync(b).length;
  raw += b.length; zip += z;
  console.log(f.padEnd(34), (b.length / 1e6).toFixed(2), 'MB ', (z / 1e6).toFixed(2), 'MB gzip');
}
console.log('total'.padEnd(34), (raw / 1e6).toFixed(2), 'MB ', (zip / 1e6).toFixed(2), 'MB gzip');
