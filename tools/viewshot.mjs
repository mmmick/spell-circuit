// Saves pictures of every screen, using fake data in a real window.
// node tools/viewshot.mjs [output folder] [--only=screens|sizes|real|dungeon]
// "real" and "dungeon" play the actual session with input events instead of fake data, and check the result.
import { spawnSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, readdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const args = process.argv.slice(2);
const out = resolve(args.find((a) => !a.startsWith('--')) ?? join(root, 'dist-test/view'));
const work = process.env.VIEWSHOT_WORK ?? join(tmpdir(), 'spell-circuit-viewshot');
const godot = process.env.GODOT ?? 'godot';

// A private copy, so the project's import cache is never shared with another running Godot.
mkdirSync(work, { recursive: true });
mkdirSync(out, { recursive: true });
for (const f of readdirSync(work)) if (f !== '.godot') rmSync(join(work, f), { recursive: true, force: true });
cpSync(join(root, 'game'), work, { recursive: true, filter: (f) => !/[\\/]\.godot$/.test(f) });
cpSync(join(root, 'tools/viewshot/shoot.gd'), join(work, 'shoot.gd'));
const mock = join(root, 'tools/viewshot/mock_session.gd');
if (existsSync(mock)) cpSync(mock, join(work, 'view/mock_session.gd'));

const run = (a, ms) => {
  const r = spawnSync(godot, a, { encoding: 'utf8', timeout: ms });
  const text = (r.stdout ?? '') + (r.stderr ?? '');
  console.log(text.split('\n').filter((l) => /error|warning|stress|shimmer|PASS|FAIL|at: |res:\/\//i.test(l) && !/Missing .uid|editor_file_system/.test(l)).slice(0, 60).join('\n'));
  return r.status;
};
if (!args.includes('--no-import')) run(['--headless', '--path', work, '--import'], 90000);
const only = args.filter((a) => a.startsWith('--only='));
process.exit(run(['--path', work, '--script', 'res://shoot.gd', '--', ...(only.includes('--only=real') || only.includes('--only=dungeon') ? [] : ['--mock']), '--out=' + out, ...only], 90000) ?? 1);
