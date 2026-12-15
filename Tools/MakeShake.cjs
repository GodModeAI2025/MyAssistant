#!/usr/bin/env node
'use strict';

// From the project root, with Playwright available on NODE_PATH:
// node Lumi/Tools/MakeShake.cjs
// Set CHROMIUM_EXECUTABLE_PATH to override the local headless browser.
const fs = require('node:fs/promises');
const path = require('node:path');
const os = require('node:os');
const { pathToFileURL } = require('node:url');
const { chromium } = require('playwright');

const source = path.resolve(__dirname, '../../output');
const destination = path.resolve(__dirname, '../Resources/Shake');
const fps = 12;
const seconds = 19.2;
const count = Math.ceil(fps * seconds);
const samples = 5; // Keep the original secondary spring motion at 60 Hz.

async function browserOptions() {
  if (process.env.CHROMIUM_EXECUTABLE_PATH) {
    return { executablePath: process.env.CHROMIUM_EXECUTABLE_PATH };
  }
  if (process.platform !== 'darwin') return {};
  const cache = process.env.PLAYWRIGHT_BROWSERS_PATH ||
    path.join(os.homedir(), 'Library/Caches/ms-playwright');
  const arch = process.arch === 'arm64' ? 'arm64' : 'x64';
  const shells = (await fs.readdir(cache).catch(() => []))
    .filter(name => /^chromium_headless_shell-\d+$/.test(name))
    .sort((a, b) => b.localeCompare(a, 'en', { numeric: true }));
  for (const dir of shells) {
    const executablePath = path.join(cache, dir, 'chrome-headless-shell-mac-' + arch,
      'chrome-headless-shell');
    if (await fs.access(executablePath).then(() => true, () => false)) return { executablePath };
  }
  return {};
}

async function extract(browser, species, filename) {
  const page = await browser.newPage({ reducedMotion: 'no-preference' });
  const errors = [];
  page.on('pageerror', e => errors.push(e.message));
  // The initializer applies to the main document and every new srcdoc frame.
  await page.addInitScript(() => {
    window.sampleClock = 0;
    performance.now = () => window.sampleClock;
    window.requestAnimationFrame = () => 0;
  });
  try {
    await page.goto(pathToFileURL(path.join(source, filename)).href);
    if (species === 'squirrel') {
      await page.evaluate(() => switchTo(2));
      await page.waitForFunction(() => {
        const view = document.querySelector('iframe').contentWindow;
        return typeof view.atTime === 'function' && typeof view.draw === 'function';
      }, null, { polling: 25 });
    }
    const scene = species === 'bird' ? page.mainFrame() :
      await (await page.$('iframe')).contentFrame();
    const audio = await scene.evaluate(async seconds => {
      await sheets[0].decode();
      if (canvas.width !== 844 || canvas.height !== 1028 ||
          total !== seconds || !audioSrc.startsWith('data:audio/mpeg;base64,')) {
        throw new Error('Unexpected shake canvas, duration or soundtrack');
      }
      // Discard the idle pose painted by the original onload callback.
      reduced = false;
      variant = stamp = tuft = spring = lastTwist = lag = 0;
      phase = 'playing';
      const dest = document.createElement('canvas');
      dest.width = 380;
      dest.height = 463;
      const pen = dest.getContext('2d', { alpha: false });
      pen.imageSmoothingEnabled = true;
      pen.imageSmoothingQuality = 'high';
      window.capture = t => {
        window.sampleClock = 1000 * t;
        atTime(t);
        draw(window.sampleClock);
      };
      window.jpeg = () => {
        pen.fillStyle = '#000';
        pen.fillRect(0, 0, dest.width, dest.height);
        pen.drawImage(canvas, 0, 0, dest.width, dest.height);
        return dest.toDataURL('image/jpeg', 0.89).split(',')[1];
      };
      return audioSrc.split(',')[1];
    }, seconds);
    const folder = path.join(destination, species);
    await fs.mkdir(folder, { recursive: true });
    await fs.writeFile(path.join(folder, 'shake.mp3'), Buffer.from(audio, 'base64'));
    for (let i = 0; i < count; ++i) {
      const encoded = await scene.evaluate(({ i, fps, samples }) => {
        // Integer ticks avoid accumulating drift across the four scenes.
        for (let k = Math.max(0, (i - 1) * samples + 1); k <= i * samples; ++k) {
          window.capture(k / (fps * samples));
        }
        return window.jpeg();
      }, { i, fps, samples });
      if (errors.length) throw new Error(errors.join('\n'));
      await fs.writeFile(path.join(folder, String(i).padStart(3, '0') + '.jpg'),
        Buffer.from(encoded, 'base64'));
    }
    console.log(species, count, 'frames @', fps, 'fps + shake.mp3');
  } finally {
    await page.close();
  }
}

(async () => {
  const browser = await chromium.launch(await browserOptions());
  try {
    await extract(browser, 'bird', 'Lumi-Schuetteln.html');
    await extract(browser, 'squirrel', 'Lumi-Eichhoernchen.html');
  } finally {
    await browser.close();
  }
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
