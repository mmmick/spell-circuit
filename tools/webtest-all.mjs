// Independent parts run together. Frame timing runs alone so the others cannot skew it.
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const script = fileURLToPath(new URL('webtest.mjs', import.meta.url));
const run = (part, i) => new Promise((done) => {
  const p = spawn(process.execPath, [script, part], { env: { ...process.env, PORT: String(8071 + i) } });
  let out = '';
  p.stdout.on('data', (d) => (out += d));
  p.stderr.on('data', (d) => (out += d));
  p.on('close', (code) => { console.log(`--- ${part}\n${out}`); done(code); });
});
const codes = await Promise.all(['shimmer', 'join', 'room', 'dungeon'].map(run));
codes.push(await run('perf', 4));
process.exit(codes.some(Boolean) ? 1 : 0);
