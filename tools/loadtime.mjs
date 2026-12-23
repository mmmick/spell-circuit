// Measures time from navigation to the running game, first visit and cached visit.
import { chromium } from 'playwright-core';
import { server, port } from './serve.mjs';

const b = await chromium.launch({ channel: 'chrome', headless: true, args: ['--use-angle=d3d11', '--enable-gpu', '--ignore-gpu-blocklist'] });
const page = await b.newPage({ viewport: { width: 1280, height: 720 } });
for (const visit of ['first', 'second']) {
  await page.goto(`http://localhost:${port}/`, { waitUntil: 'commit' });
  await page.waitForFunction(() => window.SCNet?.stats, null, { timeout: 40000 });
  console.log(visit, await page.evaluate(() => ({
    readyMs: Math.round(performance.now()),
    files: performance.getEntriesByType('resource').filter((r) => /wasm|pck|net\.js|index\.js/.test(r.name))
      .map((r) => `${r.name.split('/').pop()} ${Math.round(r.startTime)}-${Math.round(r.responseEnd)}`),
  })));
}
await b.close();
server.close();
