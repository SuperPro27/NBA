import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, realpathSync, rmSync, unlinkSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { tmpdir } from 'node:os';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { gunzipSync } from 'node:zlib';

const here = realpathSync(dirname(fileURLToPath(import.meta.url)));
const bundler = join(here, 'bundle-web.mjs');

function fixture(t, threads = false) {
  const scratch = realpathSync(process.env.CCG_TMP_TASK || tmpdir());
  const dir = mkdtempSync(join(scratch, 'fixture-'));
  t.after(() => {
    assert.equal(dirname(realpathSync(dir)), scratch);
    rmSync(dir, { recursive: true });
  });
  const html = join(dir, 'index.html');
  const bundled = join(dir, 'single.html');
  writeFileSync(html, `<!doctype html><html><head>
    <link rel="icon" type="image/png" href="index.icon.png"/>
    </head><body><canvas id="canvas"></canvas>
    <img id="status-splash" src="index.png" alt="">
    <script src="index.js"></script>
    <script>
    const GODOT_CONFIG = {"executable":"index","gdextensionLibs":[]};
    const GODOT_THREADS_ENABLED = ${threads};
    </script></body></html>`);
  writeFileSync(join(dir, 'index.js'), 'globalThis.fixtureEngine = true;');
  writeFileSync(join(dir, 'index.wasm'), Buffer.from([0, 0x61, 0x73, 0x6d, 1, 0, 0, 0]));
  writeFileSync(join(dir, 'index.pck'), 'GDPC fixture');
  writeFileSync(join(dir, 'index.audio.worklet.js'), 'audio worklet');
  writeFileSync(join(dir, 'index.audio.position.worklet.js'), 'position worklet');
  writeFileSync(join(dir, 'index.png'), 'splash');
  writeFileSync(join(dir, 'index.icon.png'), 'icon');
  return { html, bundled, dir };
}

function bundle({ html, bundled }) {
  return spawnSync(process.execPath, [bundler, html, bundled], { encoding: 'utf8' });
}

test('embeds a lossless gzip WASM with the engine, worklets, game pack and shell assets', (t) => {
  const files = fixture(t);
  const result = bundle(files);
  assert.equal(result.status, 0, result.stderr);
  const output = readFileSync(files.bundled, 'utf8');
  assert.match(output, /globalThis\.fixtureEngine = true/);
  const wasm = output.match(/data-ccg-file="index\.wasm"[^>]*>([A-Za-z0-9+/=]+)<\/script>/);
  assert.ok(wasm, 'expected an embedded WASM payload');
  assert.deepEqual(gunzipSync(Buffer.from(wasm[1], 'base64')), readFileSync(join(files.dir, 'index.wasm')));
  assert.match(output, /R0RQQyBmaXh0dXJl/);
  assert.match(output, /YXVkaW8gd29ya2xldA==/);
  assert.match(output, /cG9zaXRpb24gd29ya2xldA==/);
  assert.match(output, /href="data:image\/png;base64,aWNvbg=="/);
  assert.match(output, /src="data:image\/png;base64,c3BsYXNo"/);
  assert.doesNotMatch(output, /(?:href|src)="index\./);
});

test('writes a large game pack in ordered, independently decodable chunks', (t) => {
  const files = fixture(t);
  const pack = Buffer.alloc(12 * 1024 * 1024 + 7, 0x43);
  pack.write('CCG end', pack.length - 7);
  writeFileSync(join(files.dir, 'index.pck'), pack);
  const result = bundle(files);
  assert.equal(result.status, 0, result.stderr);
  const output = readFileSync(files.bundled, 'utf8');
  const chunks = Array.from(output.matchAll(/data-ccg-file="index\.pck"[^>]*>([^<]+)<\/script>/g),
    (match) => Buffer.from(match[1], 'base64'));
  assert.equal(chunks.length, 2);
  assert.deepEqual(Buffer.concat(chunks), pack);
  assert.equal(JSON.parse(result.stdout).bytes, Buffer.byteLength(output));
});

test('rejects threaded exports before creating an output', (t) => {
  const files = fixture(t, true);
  const result = bundle(files);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /thread/i);
  assert.equal(existsSync(files.bundled), false);
});

test('refuses to produce a partial bundle with a missing worklet', (t) => {
  const files = fixture(t);
  unlinkSync(join(files.dir, 'index.audio.position.worklet.js'));
  const result = bundle(files);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /audio\.position\.worklet\.js/);
  assert.equal(existsSync(files.bundled), false);
});
