'use strict';
// Drives the real web build in Chrome the way a player does.
//
// Flutter paints on a canvas, so the page has no elements to look for. With
// its accessibility tree switched on there is one node for everything a screen
// reader would speak, in the right place on the screen. Taps are real mouse
// events at those places.
const fs = require('node:fs');
const path = require('node:path');
const puppeteer = require('puppeteer-core');

/** Chrome's own remarks about drawing without a graphics card. */
const CHROME_NOISE = [
  /Automatic fallback to software WebGL/,
  /GL Driver Message .* GPU stall due to ReadPixels/,
];

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function launch() {
  return puppeteer.launch({
    executablePath: process.env.CHROME ?? '/usr/bin/google-chrome',
    headless: true,
    args: [
      '--no-first-run',
      // Two players share one browser here, and only one can be in front.
      '--disable-background-timer-throttling',
      '--disable-backgrounding-occluded-windows',
      '--disable-renderer-backgrounding',
    ],
  });
}

/** One player: a page in a browser context of its own, with its own storage. */
class App {
  constructor(name, page, shots) {
    this.name = name;
    this.page = page;
    this.shots = shots;
    /** Everything the console and the network complained about. */
    this.problems = [];
    this.shotCount = 0;
  }

  static async open(browser, name, url, { width, height, shots }) {
    const context = await browser.createBrowserContext();
    const page = await context.newPage();
    await page.setViewport({ width, height });
    const app = new App(name, page, shots);
    page.on('console', (m) => {
      if (CHROME_NOISE.some((noise) => noise.test(m.text()))) return;
      if (['error', 'warn', 'assert'].includes(m.type())) {
        app.problems.push(`console ${m.type()}: ${m.text()}`);
      }
    });
    page.on('pageerror', (e) => app.problems.push(`uncaught: ${e.message}`));
    page.on('requestfailed', (r) => {
      app.problems.push(`failed: ${r.url()} ${r.failure()?.errorText}`);
    });
    page.on('response', (r) => {
      if (r.status() >= 400) app.problems.push(`${r.status()}: ${r.url()}`);
    });
    await app.load(() => page.goto(url));
    return app;
  }

  async reload() {
    await this.load(() => this.page.reload());
  }

  async load(navigate) {
    await navigate();
    const placeholder = 'flt-semantics-placeholder';
    await this.page.waitForSelector(placeholder, { timeout: 60000 });
    await this.page.$eval(placeholder, (e) => e.click());
    await this.waitFor(/./, { what: 'the first screen' });
  }

  /**
   * What is on the screen: label, role, state and centre of every node. Most
   * are <flt-semantics>, but headings are real <h2> elements.
   */
  async nodes() {
    return this.page.evaluate(() =>
      [...document.querySelectorAll('[id^="flt-semantic-node-"]')].flatMap((e) => {
        const field = e.querySelector(':scope > input, :scope > textarea');
        const own = [...e.childNodes]
          .filter((n) => n.nodeType === 3 || n.nodeName === 'SPAN')
          .map((n) => n.textContent)
          .join('');
        const label =
          e.getAttribute('aria-label') ||
          field?.getAttribute('aria-label') ||
          own;
        const box = e.getBoundingClientRect();
        if (!label && !field) return [];
        return [
          {
            label: label.trim(),
            value: field?.value,
            role: field ? 'field' : (e.getAttribute('role') ?? 'text'),
            enabled: e.getAttribute('aria-disabled') !== 'true',
            x: box.x + box.width / 2,
            y: box.y + box.height / 2,
          },
        ];
      }),
    );
  }

  /** The first node with [label], text or pattern, or undefined. */
  async find(label, { role, enabled } = {}) {
    const matches = (text) =>
      label instanceof RegExp ? label.test(text) : text === label;
    return (await this.nodes()).find(
      (n) =>
        matches(n.label) &&
        (role === undefined || n.role === role) &&
        (enabled === undefined || n.enabled === enabled),
    );
  }

  async waitFor(label, { seconds = 20, what = label, ...filter } = {}) {
    const end = Date.now() + seconds * 1000;
    while (Date.now() < end) {
      const node = await this.find(label, filter);
      if (node) return node;
      await sleep(100);
    }
    await this.shot('stuck');
    const seen = (await this.nodes()).map((n) => `  ${n.role}: ${n.label}`);
    throw new Error(
      `${this.name} waited ${seconds} s for ${what}. On the screen:\n${seen.join('\n')}`,
    );
  }

  async tap(label, options) {
    const node = await this.waitFor(label, {
      role: 'button',
      enabled: true,
      ...options,
    });
    const { height } = this.page.viewport();
    if (node.y < 0 || node.y > height) {
      await this.page.mouse.move(this.page.viewport().width / 2, height / 2);
      await this.page.mouse.wheel({ deltaY: node.y - height / 2 });
      await sleep(400);
      return this.tap(label, options);
    }
    await this.page.mouse.click(node.x, node.y);
    await sleep(450);
    return node;
  }

  /**
   * Has the page note every text that matches [pattern], and when it came and
   * went. Nothing is missed, however busy the computer is.
   */
  async record(pattern) {
    await this.page.evaluate((source) => {
      const wanted = new RegExp(source);
      window.seenTexts = [];
      let now;
      new MutationObserver(() => {
        const text = [...document.querySelectorAll('[id^="flt-semantic-node-"]')]
          .map((e) => {
            const own = [...e.childNodes].filter((n) => n.nodeType === 3 || n.nodeName === 'SPAN');
            return (e.getAttribute('aria-label') || own.map((n) => n.textContent).join('')).trim();
          })
          .find((t) => wanted.test(t));
        if (text === now?.text) return;
        if (now) now.ms = Math.round(performance.now() - now.at);
        now = text && { text, at: performance.now() };
        if (now) window.seenTexts.push(now);
      }).observe(document.body, { subtree: true, childList: true, characterData: true, attributes: true });
    }, pattern.source);
  }

  /** What [record] has noted so far. */
  async recorded() {
    return this.page.evaluate(() => window.seenTexts);
  }

  /** Writes [text] into the only text field, or the one called [label]. */
  async type(text, label = /.*/) {
    const field = await this.waitFor(label, { role: 'field' });
    await this.page.mouse.click(field.x, field.y, { count: 3 });
    await sleep(200);
    await this.page.keyboard.type(text, { delay: 30 });
    await sleep(200);
  }

  async shot(title) {
    if (!this.shots) return;
    fs.mkdirSync(this.shots, { recursive: true });
    const number = String(++this.shotCount).padStart(2, '0');
    const file = `${this.name}-${number}-${title.replace(/\W+/g, '-')}.png`;
    await this.page.screenshot({ path: path.join(this.shots, file) });
  }

  // At the table ------------------------------------------------------------

  /** The hero's seat as a screen reader hears it. */
  async seat() {
    const node = await this.waitFor(/^You, [\d,.KMB]+ chips/);
    const chips = Number(node.label.match(/^You, ([\d,]+)/)[1].replace(/,/g, ''));
    const cards = node.label.match(/\w+ of \w+ and \w+ of \w+/)?.[0];
    return { chips, cards, label: node.label };
  }

  /** Does what is asked of the hero, if anything: checks, calls, buys in. */
  async playTurn() {
    for (const label of [/^All-in$/, /^Buy in for/, /^Check$/, /^Call [\d,]/, /^Call all-in/]) {
      const button = await this.find(label, { role: 'button', enabled: true });
      if (!button) continue;
      await this.page.mouse.click(button.x, button.y);
      await sleep(450);
      return true;
    }
    return false;
  }

  async handNumber() {
    const info = await this.find(/^Blinds .*Hand \d+/);
    return info ? Number(info.label.match(/Hand (\d+)/)[1]) : 0;
  }
}

/** Lets [apps] play until everyone has seen hand [hand]. */
async function playUntilHand(apps, hand, seconds = 240) {
  const end = Date.now() + seconds * 1000;
  let turns = 0;
  while (Date.now() < end) {
    const hands = [];
    for (const app of apps) {
      if (await app.playTurn()) turns++;
      hands.push(await app.handNumber());
    }
    if (hands.every((h) => h >= hand)) return turns;
    await sleep(150);
  }
  for (const app of apps) await app.shot('too-slow');
  throw new Error(`hand ${hand} was not reached in ${seconds} s`);
}

module.exports = { App, launch, playUntilHand, sleep };
