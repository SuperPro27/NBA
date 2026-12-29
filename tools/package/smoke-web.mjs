import { createHash } from 'node:crypto';
import { execFileSync, spawn } from 'node:child_process';
import { copyFileSync, createReadStream, mkdirSync, mkdtempSync, realpathSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';
import { pathToFileURL } from 'node:url';

const browsers = {
  chrome: 'C:/Program Files/Google/Chrome/Application/chrome.exe',
  edge: 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
};

function connect(browser, onEvent) {
  const pending = new Map();
  let commandId = 0;
  let remainder = '';
  let disconnected;
  const input = browser.stdio[3];
  const output = browser.stdio[4];
  function disconnect(error) {
    disconnected = error;
    for (const { reject } of pending.values()) {
      reject(error);
    }
    pending.clear();
  }
  browser.on('error', disconnect);
  browser.on('exit', (code) => disconnect(new Error('Browser exited with code ' + code)));
  input.on('error', disconnect);
  output.setEncoding('utf8');
  output.on('data', (value) => {
    const messages = (remainder + value).split('\0');
    remainder = messages.pop();
    for (const message of messages) {
      const response = JSON.parse(message);
      const command = pending.get(response.id);
      if (!command) {
        onEvent(response.method, response.params);
        continue;
      }
      pending.delete(response.id);
      if (response.error) {
        command.reject(new Error(command.method + ': ' + response.error.message));
      } else {
        command.resolve(response.result);
      }
    }
  });
  return (method, params = {}, sessionId) => {
    if (disconnected) {
      return Promise.reject(disconnected);
    }
    const id = ++commandId;
    return new Promise((resolveCommand, reject) => {
      const timeout = setTimeout(() => {
        pending.delete(id);
        reject(new Error('Browser command timed out: ' + method));
      }, 12_000);
      pending.set(id, {
        method,
        resolve(value) {
          clearTimeout(timeout);
          resolveCommand(value);
        },
        reject(error) {
          clearTimeout(timeout);
          reject(error);
        },
      });
      input.write(JSON.stringify({ id, method, params, sessionId }) + '\0');
    });
  };
}

function probeAudioWorklets() {
  globalThis.ccgSmokeWorklets = [];
  const prototype = globalThis.AudioWorklet?.prototype;
  if (!prototype || typeof prototype.addModule !== 'function') {
    return;
  }
  const nativeAddModule = prototype.addModule;
  prototype.addModule = function (url, options) {
    const entry = { protocol: new URL(url, document.baseURI).protocol, loaded: false };
    globalThis.ccgSmokeWorklets.push(entry);
    return nativeAddModule.call(this, url, options).then(() => {
      entry.loaded = true;
    });
  };
}

function probeAudioSignal() {
  const report = { measuredFrames: 0, signalFrames: 0, peakAmplitude: 0 };
  globalThis.ccgSmokeAudioSignal = report;
  if (typeof AudioNode !== 'function') {
    return;
  }
  const monitored = new WeakSet();
  const probes = [];
  const nativeConnect = AudioNode.prototype.connect;
  AudioNode.prototype.connect = function (destination, ...ports) {
    const result = nativeConnect.call(this, destination, ...ports);
    if (destination === this.context.destination && !monitored.has(this)) {
      monitored.add(this);
      const analyser = this.context.createAnalyser();
      analyser.fftSize = 1024;
      nativeConnect.call(this, analyser, ports[0] ?? 0, 0);
      probes.push({ analyser, samples: new Float32Array(analyser.fftSize) });
    }
    return result;
  };
  setInterval(() => {
    for (const { analyser, samples } of probes) {
      if (analyser.context.state !== 'running') {
        continue;
      }
      analyser.getFloatTimeDomainData(samples);
      let peak = 0;
      for (const sample of samples) {
        peak = Math.max(peak, Math.abs(sample));
      }
      report.measuredFrames++;
      report.signalFrames += Number(peak >= 0.001);
      report.peakAmplitude = Math.max(report.peakAmplitude, peak);
    }
  }, 120);
}

async function readPeakRendererMemory(send) {
  const { processInfo } = await send('SystemInfo.getProcessInfo');
  const pids = processInfo.filter(({ type, id }) => type === 'renderer' && Number.isSafeInteger(id))
    .map(({ id }) => id);
  if (!pids.length) {
    return null;
  }
  const command = '$items = Get-Process -Id ' + pids.join(',') +
    ' -ErrorAction SilentlyContinue | Select-Object Id,PeakWorkingSet64; ' +
    'ConvertTo-Json -InputObject @($items) -Compress';
  const result = execFileSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command', command], {
    encoding: 'utf8', timeout: 8000, windowsHide: true,
  });
  const measured = JSON.parse(result).filter(({ PeakWorkingSet64 }) => Number.isSafeInteger(PeakWorkingSet64));
  return measured.length ? Math.max(...measured.map(({ PeakWorkingSet64 }) => PeakWorkingSet64)) : null;
}

function pageStatus() {
  const canvas = document.getElementById('canvas');
  const status = document.getElementById('status');
  return {
    location: location.href,
    title: document.title,
    canvas: canvas ? { width: canvas.width, height: canvas.height } : null,
    ready: !!canvas && !status,
    notice: document.getElementById('status-notice')?.textContent || '',
    worklets: globalThis.ccgSmokeWorklets || [],
    audioSignal: globalThis.ccgSmokeAudioSignal,
  };
}

async function exerciseOpenPack(command, capture, evidence) {
  const mouse = (type, x, y, params = {}) => command('Input.dispatchMouseEvent', {
    type, x, y, ...params,
  });
  const click = async (x, y) => {
    await mouse('mousePressed', x, y, { button: 'left', buttons: 1, clickCount: 1 });
    await mouse('mouseReleased', x, y, { button: 'left', buttons: 0, clickCount: 1 });
  };
  const key = async (key, windowsVirtualKeyCode) => {
    const event = { key, code: key, windowsVirtualKeyCode };
    await command('Input.dispatchKeyEvent', { type: 'rawKeyDown', ...event });
    await command('Input.dispatchKeyEvent', { type: 'keyUp', ...event });
  };
  const checkpoint = async (name, settleMs) => {
    await delay(settleMs);
    evidence[name] = await capture(name + '.png');
  };

  // These coordinates match the CCG portrait UI at the 450 × 974 test viewport.
  await click(141, 945);
  await checkpoint('backpack-entry', 900);
  await click(225, 945);
  await checkpoint('card-face-entry', 1050);
  await click(355, 144);
  await checkpoint('layer-menu', 300);
  await click(353, 255);
  await mouse('mouseMoved', 146, 435);
  await checkpoint('layer-left', 550);
  await mouse('mouseMoved', 310, 455);
  await checkpoint('layer-motion', 550);
  await click(355, 144);
  await delay(300);
  await click(353, 304);
  await mouse('mouseMoved', 310, 455);
  await checkpoint('layer-full-foil', 550);

  await click(65, 917);
  await checkpoint('home-return', 650);
  await click(333, 770);
  await checkpoint('pack-picker', 2800);
  await click(225, 512);
  await checkpoint('pack-seal', 1800);

  // The current close-up uses a straight guide at 9.5% of wrapper height.
  const from = { x: 51, y: 502 };
  const to = { x: 429, y: 502 };
  await mouse('mousePressed', from.x, from.y, { button: 'left', buttons: 1, clickCount: 1 });
  for (let step = 1; step <= 12; step++) {
    const portion = step / 12;
    const x = Math.round(from.x + (to.x - from.x) * portion);
    const y = Math.round(from.y + (to.y - from.y) * portion);
    await mouse('mouseMoved', x, y, { buttons: 1 });
    await delay(24);
  }
  await mouse('mouseReleased', to.x, to.y, { button: 'left', buttons: 0, clickCount: 1 });
  await checkpoint('pack-first-card', 2850);
  await click(225, 514);
  await checkpoint('pack-second-card', 750);
  for (let remaining = 0; remaining < 4; remaining++) {
    await click(225, 514);
    await delay(710);
  }
  await checkpoint('pack-results', 850);
  await click(225, 918);
  await checkpoint('collection-registration', 3200);
  await key('ArrowUp', 38);
  await checkpoint('collection-results', 5500);
}

async function smoke(input, browserName, openPack, reopen) {
  if (!process.env.CCG_TMP_TASK) {
    throw new Error('请将 CCG_TMP_TASK 指向本次构建或测试的临时目录。');
  }
  const here = realpathSync(process.env.CCG_TMP_TASK);
  const testDirectory = mkdtempSync(join(here, browserName + (reopen ? '-reopen-' : '-smoke-')));
  const originalRun = reopen ? realpathSync(input) : testDirectory;
  if (dirname(originalRun) !== here) {
    throw new Error('Reopen requires one of this runner’s own test directories.');
  }
  const isolated = join(originalRun, 'file-only');
  const localHtml = join(isolated, '本地单文件 CCG.html');
  if (!reopen) {
    mkdirSync(isolated);
    copyFileSync(input, localHtml);
  }
  const digest = createHash('sha256');
  for await (const chunk of createReadStream(localHtml)) {
    digest.update(chunk);
  }
  const report = { browser: browserName, file: localHtml, sha256: digest.digest('hex'), reopen };
  const url = pathToFileURL(localHtml).href;
  const stderr = [];
  const browser = spawn(browsers[browserName], [
    '--headless=new',
    '--remote-debugging-pipe',
    '--user-data-dir=' + join(originalRun, 'browser-profile'),
    '--disable-background-networking',
    '--disable-component-update',
    '--disable-sync',
    '--no-default-browser-check',
    '--no-first-run',
    'about:blank',
  ], {
    windowsHide: true,
    // Windows Chromium's crash handler needs an inherited stdin pipe.
    stdio: ['pipe', 'pipe', 'pipe', 'pipe', 'pipe'],
  });
  browser.stderr.setEncoding('utf8');
  browser.stderr.on('data', (value) => stderr.push(value));
  const unexpectedRequests = new Set();
  const errors = new Set();
  const send = connect(browser, (method, event) => {
    if (method === 'Network.requestWillBeSent') {
      const request = event.request.url;
      if (/^(https?|wss?):/.test(request) || (request.startsWith('file:') && request !== url)) {
        unexpectedRequests.add(request);
      }
    } else if (method === 'Runtime.exceptionThrown') {
      errors.add(event.exceptionDetails.exception?.description || event.exceptionDetails.text);
    } else if (method === 'Runtime.consoleAPICalled' && event.type === 'error') {
      errors.add(event.args.map((argument) => argument.value || argument.description).join(' '));
    } else if (method === 'Log.entryAdded' && event.entry.level === 'error') {
      errors.add(event.entry.text);
    }
  });

  try {
    report.product = (await send('Browser.getVersion')).product;
    const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
    const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
    const command = (method, params) => send(method, params, sessionId);
    await Promise.all([
      command('Network.enable'),
      command('Page.enable'),
      command('Runtime.enable'),
      command('Log.enable'),
    ]);
    await command('Network.setBlockedURLs', { urls: ['http://*', 'https://*', 'ws://*', 'wss://*'] });
    await command('Page.addScriptToEvaluateOnNewDocument', {
      source: '(' + probeAudioWorklets.toString() + ')();(' + probeAudioSignal.toString() + ')();',
    });
    await command('Emulation.setDeviceMetricsOverride', {
      width: 450, height: 974, deviceScaleFactor: 1, mobile: false,
    });

    const startedAt = Date.now();
    const navigation = await command('Page.navigate', { url });
    if (navigation.errorText) {
      throw new Error(navigation.errorText);
    }
    const state = async () => {
      const evaluation = await command('Runtime.evaluate', {
        expression: '(' + pageStatus.toString() + ')()',
        returnByValue: true,
      });
      return evaluation.result.value;
    };
    while (Date.now() - startedAt < 45_000) {
      report.state = await state();
      if (report.state?.ready || report.state?.notice) {
        break;
      }
      await delay(200);
    }
    if (!report.state?.ready || report.state.location !== url) {
      throw new Error('The Godot canvas did not reach the running state: ' + (report.state?.notice || 'timeout'));
    }
    report.startupMs = Date.now() - startedAt;
    await command('Input.dispatchMouseEvent', { type: 'mousePressed', x: 14, y: 34, button: 'left', clickCount: 1 });
    await command('Input.dispatchMouseEvent', { type: 'mouseReleased', x: 14, y: 34, button: 'left', clickCount: 1 });
    await delay(1200);
    report.state = await state();
    const capture = async (filename) => {
      const path = join(testDirectory, filename);
      const result = await command('Page.captureScreenshot', { format: 'png' });
      const png = Buffer.from(result.data, 'base64');
      writeFileSync(path, png);
      return { path, sha256: createHash('sha256').update(png).digest('hex') };
    };
    const startup = await capture('startup.png');
    await command('Input.dispatchMouseEvent', { type: 'mouseMoved', x: 310, y: 455 });
    await delay(550);
    const pointer = await capture('pointer.png');
    report.screenshot = startup.path;
    report.interaction = {
      pointerScreenshot: pointer.path,
      frameChanged: startup.sha256 !== pointer.sha256,
    };
    if (openPack) {
      report.openPack = {};
      await exerciseOpenPack(command, capture, report.openPack);
      report.state = await state();
    }
    if (reopen) {
      await command('Input.dispatchMouseEvent', { type: 'mousePressed', x: 141, y: 945, button: 'left', clickCount: 1 });
      await command('Input.dispatchMouseEvent', { type: 'mouseReleased', x: 141, y: 945, button: 'left', clickCount: 1 });
      await delay(1000);
      report.reopenedBackpack = await capture('reopened-backpack.png');
    }

    if (!report.state.worklets.length ||
        report.state.worklets.some((item) => !item.loaded || item.protocol !== 'data:')) {
      throw new Error('Expected the engine audio Worklet modules to load from embedded data URLs.');
    }
    try {
      report.peakRendererWorkingSetBytes = await readPeakRendererMemory(send);
    } catch (error) {
      report.memoryMeasurementError = error.message;
    }
  } catch (error) {
    report.error = error.message;
    report.browserDiagnostics = stderr.join('').slice(-5000);
  } finally {
    await send('Browser.close').catch(() => {});
    if (browser.exitCode === null) {
      browser.kill();
    }
  }

  report.unexpectedRequests = [...unexpectedRequests];
  report.engineErrors = [...errors];
  report.passed = !report.error && !report.unexpectedRequests.length && !report.engineErrors.length;
  writeFileSync(join(testDirectory, 'report.json'), JSON.stringify(report, null, 2) + '\n');
  return report;
}

const [input, ...selected] = process.argv.slice(2);
const openPack = selected.includes('--open-pack');
const reopen = selected.includes('--reopen');
const namedBrowsers = selected.filter((name) => !['--open-pack', '--reopen'].includes(name));
const selection = namedBrowsers.length ? namedBrowsers : Object.keys(browsers);
if (!input || selection.some((name) => !Object.hasOwn(browsers, name)) || (reopen && (openPack || selection.length !== 1))) {
  console.error('Usage: node smoke-web.mjs <single-file.html> [chrome] [edge] [--open-pack]. To reopen: <test-directory> <browser> --reopen');
  process.exitCode = 1;
} else {
  for (const browser of selection) {
    const report = await smoke(resolve(input), browser, openPack, reopen);
    console.log(JSON.stringify(report, null, 2));
    if (!report.passed) {
      process.exitCode = 1;
    }
  }
}
