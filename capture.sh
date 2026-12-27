#!/usr/bin/env bash
set -euo pipefail

: "${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR to the evidence output directory}"
/usr/bin/time -p mkdir -p "$CAPTURE_DIR"

/usr/bin/time -p node <<'NODE'
const { createRequire } = require('node:module');
const { mkdirSync } = require('node:fs');
const { join } = require('node:path');
const runtime = join(process.env.HOME, '.local/share/omgithub-playwright');
const runtimeRequire = createRequire(join(runtime, 'package.json'));
const { chromium } = runtimeRequire('playwright');
const config = runtimeRequire(join(runtime, process.platform === 'darwin' ? 'metal.json' : 'linux.json'));
const url = process.env.CAPTURE_URL;
const output = process.env.CAPTURE_DIR;
mkdirSync(output, { recursive: true });
const temporary = error => Object.assign(error, { exitCode: 75 });
let browser;
(async () => {
  try {
    if (process.platform === 'linux') {
      const { readFileSync } = require('node:fs');
      process.env.DISPLAY ||= ':' + readFileSync(join(runtime, 'display'), 'utf8').trim();
    }
    browser = await chromium.launch({ ...config.browser.launchOptions, timeout: 30000 }).catch(temporary);
    for (const [name, width, height] of [['desktop', 1280, 900], ['mobile', 390, 844]]) {
      const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1, isMobile: name === 'mobile', hasTouch: name === 'mobile' }).catch(temporary);
      page.setDefaultTimeout(30000);
      const pageErrors = [];
      page.on('pageerror', error => pageErrors.push(error.message));
      let response;
      try {
        response = await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 45000 });
      } catch (error) {
        await page.close().catch(() => {});
        throw temporary(error);
      }
      if (!response || !response.ok()) {
        const status = response?.status();
        await page.close().catch(() => {});
        if (!status || [408, 429, 500, 502, 503, 504].includes(status)) throw temporary(new Error(`Temporary navigation failure: HTTP ${status || 'unavailable'} for ${url}`));
        throw new Error(`Preview returned HTTP ${status} for ${url}`);
      }
      try {
        // Wait for the app shell and the Three.js canvas; this prevents blank-page evidence.
        await page.locator('#cover').waitFor({ state: 'visible', timeout: 45000 });
        await page.locator('#game canvas').waitFor({ state: 'visible', timeout: 45000 });
        await page.waitForFunction(() => {
          const canvas = document.querySelector('#game canvas');
          return canvas && canvas.getBoundingClientRect().width > 0 && canvas.getBoundingClientRect().height > 0 && canvas.width > 0 && canvas.height > 0;
        }, { timeout: 45000 });
        await page.waitForTimeout(1200);
        if (pageErrors.length) throw new Error(`Application rendering error: ${pageErrors.join('; ')}`);
        await page.screenshot({ path: join(output, `final-${name}.png`), timeout: 30000 });
        console.log(`Saved ${name} evidence at ${join(output, `final-${name}.png`)}`);
      } catch (error) {
        await page.close().catch(() => {});
        if (error.name === 'TimeoutError' && !pageErrors.length) throw new Error(`Rendering defect: app shell or 3D canvas did not render for ${name}: ${error.message}`);
        throw error;
      }
      await page.close();
    }
  } catch (error) {
    console.error(error);
    process.exitCode = error.exitCode || 1;
  } finally {
    if (browser) await browser.close().catch(error => { console.error(error); process.exitCode ||= 75; });
  }
})();
NODE
