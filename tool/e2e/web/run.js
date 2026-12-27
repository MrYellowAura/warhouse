'use strict';
// End-to-end tests of the web build. Started by run.sh, which explains how.
const assert = require('node:assert/strict');
const path = require('node:path');
const { App, launch, playUntilHand, sleep } = require('./app.js');

const url = process.env.APP_URL;
const shots = process.env.SHOTS;
const PHONE = { width: 390, height: 844 };
const SIDEWAYS = { width: 844, height: 390 };
const DESKTOP = { width: 1440, height: 900 };
const PUBLIC_BROKER = 'wss://0.peerjs.com/peerjs';

/** Opens the app as [name], and fails later if anything went wrong in it. */
async function open(test, name, shape, address = url) {
  const app = await App.open(test.browser, name, address, {
    ...shape,
    shots: shots && path.join(shots, test.name),
  });
  test.apps.push(app);
  return app;
}

async function useBroker(app, address) {
  await app.tap('Settings');
  await app.type(address, /server/i);
  await app.shot('settings');
  await app.tap('Back');
}

/** Opens a room and returns its code once friends can join. */
async function hostRoom(app) {
  await app.tap(/^Multiplayer/);
  await app.tap(/^Host a game/);
  await app.tap('Open the room');
  const code = (await app.waitFor(/^Room code( \w){6}$/)).label
    .replace('Room code', '')
    .replaceAll(' ', '');
  await app.waitFor('Friends can join from anywhere', { seconds: 30 });
  await app.shot('lobby');
  return code;
}

async function joinWithCode(app, code) {
  await app.tap(/^Multiplayer/);
  await app.type(code);
  await app.tap('Join');
}

/** A host and a guest at the same table. */
async function startGame(test, { broker } = {}) {
  const host = await open(test, 'host', DESKTOP);
  const guest = await open(test, 'guest', PHONE);
  if (broker) {
    await useBroker(host, broker);
    await useBroker(guest, broker);
  }
  const code = await hostRoom(host);
  await joinWithCode(guest, code);
  await guest.waitFor('Waiting for the host to start the game.', { seconds: 40 });
  await guest.shot('lobby');
  await host.waitFor(/^Players \(2 of/);
  await host.tap('Start game');
  await host.seat();
  await guest.seat();
  return { host, guest, code };
}

/** Cards on [app]'s screen that belong to somebody else. */
async function foreignCards(app) {
  return (await app.nodes()).filter(
    (n) => / chips/.test(n.label) && !/^You,/.test(n.label) && / of (spades|hearts|diamonds|clubs)/.test(n.label),
  );
}

async function fullRing(test, name, shape) {
  const app = await open(test, name, shape);
  await app.shot('home');
  await app.tap(/^Single player/);
  await app.shot('setup');
  await app.tap(/^Full ring/);
  await app.tap('Deal me in');
  await app.waitFor(/^(Check|Call|Fold)/, { role: 'button', seconds: 60 });
  await app.shot('first-turn');
  await playUntilHand([app], 3);
  await app.shot('hand-3');
}

const tests = {
  /** Hands against bots on a phone, back to the menu, and on with the game. */
  async single(test) {
    const app = await open(test, 'single', PHONE);
    await app.shot('home');
    await app.tap(/^Single player/);
    await app.shot('setup');
    await app.tap(/^Casual/);
    await app.tap('Fast');
    await app.tap('Deal me in');
    await app.waitFor(/^(Check|Call|Fold)/, { role: 'button', seconds: 60 });
    const { chips, cards } = await app.seat();
    assert.ok(chips <= 2000 && chips > 0);
    assert.match(cards, /of/);
    await app.shot('first-turn');
    const turns = await playUntilHand([app], 6);
    assert.ok(turns >= 3, `only ${turns} turns in 5 hands`);
    await app.shot('hand-6');

    // The game has no clock, so it waits here for as long as it takes.
    await app.waitFor(/^(Check|Call|Fold)/, { role: 'button', seconds: 60 });
    const before = await app.seat();
    const hand = await app.handNumber();
    await app.tap('Menu');
    await app.shot('menu');
    await app.tap('Leave the table');
    await app.shot('leaving');
    await app.tap('Leave');
    await app.waitFor(/^Single player/);
    await app.shot('home-again');
    await app.tap(`Continue cash game, hand ${hand}`);
    assert.deepEqual(await app.seat(), before);
    await app.shot('continued');

    // Closing the page is no different.
    await app.reload();
    await app.tap(`Continue cash game, hand ${hand}`);
    assert.deepEqual(await app.seat(), before);
    await playUntilHand([app], hand + 1);
  },

  /** The same with nine players, sideways and on a large screen. */
  sideways: (test) => fullRing(test, 'sideways', SIDEWAYS),
  desktop: (test) => fullRing(test, 'desktop', DESKTOP),

  /** Two browsers with nothing in common but a room code. */
  async online(test) {
    const { host, guest } = await startGame(test);
    const end = Date.now() + 240000;
    let checked = 0;
    while (Math.min(await host.handNumber(), await guest.handNumber()) < 5) {
      assert.ok(Date.now() < end, 'five hands take less than four minutes');
      for (const app of [host, guest]) {
        // While anybody still has a decision, no other cards are open.
        const deciding = await app.find('Fold', { role: 'button' });
        const foreign = await foreignCards(app);
        if (deciding && (await app.find('Fold', { role: 'button' }))) {
          assert.deepEqual(foreign, [], `${app.name} sees other cards`);
          checked++;
        }
        await app.playTurn();
      }
    }
    assert.ok(checked > 5, `looked for open cards only ${checked} times`);
    await host.shot('hand-5');
    await guest.shot('hand-5');

    await host.tap('Menu');
    await host.tap('Leave the table');
    await host.tap('End game');
    await guest.waitFor(/The game has ended\s+The host closed the game\./);
    await guest.shot('ended');
    await guest.tap('Back to menu');
    await guest.waitFor(/^Multiplayer/);
  },

  /** A guest whose page is reloaded in the middle of a hand. */
  async reload(test) {
    const { host, guest, code } = await startGame(test);
    await playUntilHand([host, guest], 2);
    // Everybody waits for the guest, whose hand has to survive.
    while (!(await guest.find('Fold', { role: 'button' }))) {
      await host.playTurn();
      await sleep(150);
    }
    const before = await guest.seat();
    const hand = await guest.handNumber();
    await guest.reload();
    await host.waitFor(/Offline/);
    await host.shot('guest-offline');
    await joinWithCode(guest, code);
    const after = await guest.seat();
    await guest.shot('after-reload');
    assert.equal(await guest.handNumber(), hand);
    assert.deepEqual([after.chips, after.cards], [before.chips, before.cards]);
    assert.equal(await host.find(/Offline/), undefined);
    await playUntilHand([host, guest], hand + 2);
  },

  /** The link the host shares opens the game with the code filled in. */
  async link(test) {
    const host = await open(test, 'host', DESKTOP);
    const { origin } = new URL(url);
    await host.page
      .browserContext()
      // This refuses everything it does not name, plain writing included.
      .overridePermissions(origin, ['clipboard-read', 'clipboard-sanitized-write']);
    const code = await hostRoom(host);
    await host.tap('Share link');
    await sleep(500);
    await host.shot('shared');
    const link = await host.page.evaluate(() => navigator.clipboard.readText());
    assert.equal(link, `${origin}/?join=${code}`);

    const guest = await open(test, 'guest', PHONE, link);
    await guest.shot('invited');
    // Flutter tells the page what is in a field once it has the focus.
    const { x, y } = await guest.waitFor(/Room code/, { role: 'field' });
    await guest.page.mouse.click(x, y);
    await sleep(500);
    const field = await guest.find(/Room code/, { role: 'field' });
    assert.equal(field.value, code);
    await guest.tap('Join');
    await guest.waitFor('Waiting for the host to start the game.', { seconds: 40 });
    await host.waitFor(/^Players \(2 of/);
  },

  /** Once through the broker everybody uses unless they run their own. */
  async public(test) {
    const { host, guest } = await startGame(test, { broker: PUBLIC_BROKER });
    await playUntilHand([host, guest], 3);
  },
};

/** Runs one test and reports on it. */
async function run(name) {
  const test = { name, browser: await launch(), apps: [] };
  const start = Date.now();
  const lines = [];
  try {
    await tests[name](test);
    for (const app of test.apps) {
      assert.deepEqual(app.problems, [], `${app.name} reported problems`);
    }
  } catch (e) {
    for (const app of test.apps) {
      await app.shot('failed').catch(() => {});
      if (app.problems.length > 0) lines.push(app.name, ...app.problems);
    }
    lines.push(e.stack);
  }
  await test.browser.close();
  const seconds = ((Date.now() - start) / 1000).toFixed(0);
  const verdict = lines.length > 0 ? 'FAIL' : 'pass';
  console.log([`${verdict}  ${name}  ${seconds} s`, ...lines].join('\n'));
  return lines.length === 0;
}

async function main() {
  const names = process.argv.slice(2);
  const unknown = names.filter((n) => !tests[n]);
  if (unknown.length > 0) {
    throw new Error(`no such test: ${unknown}. There are: ${Object.keys(tests).join(' ')}`);
  }
  // Every test has a browser of its own, so they can share the time.
  const queue = names.length > 0 ? names : Object.keys(tests);
  const jobs = Number(process.env.JOBS ?? 3);
  let failed = 0;
  const worker = async () => {
    while (queue.length > 0) {
      if (!(await run(queue.shift()))) failed++;
    }
  };
  await Promise.all(Array.from({ length: jobs }, worker));
  process.exitCode = failed > 0 ? 1 : 0;
}

main();
