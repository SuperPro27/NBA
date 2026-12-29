import { randomUUID } from 'node:crypto';
import { closeSync, openSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { basename, dirname, extname, join, relative, resolve } from 'node:path';
import { constants, gzipSync } from 'node:zlib';

const runtimeFiles = [
  ['wasm', 'application/wasm'],
  ['pck', 'application/octet-stream'],
  ['audio.worklet.js', 'text/javascript'],
  ['audio.position.worklet.js', 'text/javascript'],
];

// The stock 4.7.2 loader resolves WASM, PCK and the two Worklets by basename.
// Serve those exact requests from page memory while preserving the loader.
function installEmbeddedFiles() {
  const embedded = new Map();
  for (const element of document.querySelectorAll('script[data-ccg-file]')) {
    const url = new URL(element.dataset.ccgFile, document.baseURI).href;
    if (!embedded.has(url)) embedded.set(url, []);
    embedded.get(url).push(element);
  }

  function readEmbedded(element) {
    const encoded = element.textContent;
    element.textContent = '';
    element.remove();
    if (typeof Uint8Array.fromBase64 === 'function') {
      return Uint8Array.fromBase64(encoded);
    }
    const binary = atob(encoded);
    const bytes = new Uint8Array(binary.length);
    for (let index = 0; index < binary.length; index++) {
      bytes[index] = binary.charCodeAt(index);
    }
    return bytes;
  }

  const nativeFetch = globalThis.fetch.bind(globalThis);
  globalThis.fetch = async function (input, init) {
    const requestUrl = input instanceof Request ? input.url : String(input);
    const url = new URL(requestUrl, document.baseURI).href;
    const parts = embedded.get(url);
    const element = parts?.[0];
    if (!element || element.dataset.ccgMime === 'text/javascript') {
      return nativeFetch(input, init);
    }
    const gzipped = element.dataset.ccgEncoding === 'gzip';
    if (gzipped && typeof globalThis.DecompressionStream !== 'function') {
      throw new Error('This bundled game needs a browser with gzip DecompressionStream support.');
    }
    embedded.delete(url);
    let bytes;
    if (parts.length === 1) {
      bytes = readEmbedded(element);
    } else {
      bytes = new Uint8Array(Number(element.dataset.ccgSize));
      let offset = 0;
      for (const part of parts) {
        const chunk = readEmbedded(part);
        bytes.set(chunk, offset);
        offset += chunk.length;
      }
      if (offset !== bytes.length) throw new Error('Incomplete embedded game pack.');
    }
    const body = gzipped
      ? new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'))
      : bytes;
    return new Response(body, {
      headers: {
        'Content-Type': element.dataset.ccgMime,
        'Content-Length': element.dataset.ccgSize,
      },
    });
  };

  const audioWorklet = globalThis.AudioWorklet?.prototype;
  if (audioWorklet && typeof audioWorklet.addModule === 'function') {
    const nativeAddModule = audioWorklet.addModule;
    const workletUrls = new Map();
    audioWorklet.addModule = function (input, options) {
      const url = new URL(input, document.baseURI).href;
      const element = embedded.get(url)?.[0];
      if (!element || element.dataset.ccgMime !== 'text/javascript') {
        return nativeAddModule.call(this, input, options);
      }
      if (!workletUrls.has(url)) {
        // Chromium gives a file page an opaque origin. Worklet module fetches
        // may reject that page's blob:null URLs, while data URLs are local.
        workletUrls.set(url, 'data:text/javascript;base64,' + element.textContent);
        element.textContent = '';
        element.remove();
      }
      return nativeAddModule.call(this, workletUrls.get(url), options);
    };
  }
}

function bundle(source, destination, title) {
  const directory = dirname(source);
  const stem = basename(source, '.html');
  if (extname(source) !== '.html' || !/^[A-Za-z0-9_-]+$/.test(stem)) {
    throw new Error('Expected a Godot export HTML with an ASCII filename.');
  }
  if (!relative(source, destination) || extname(destination).toLowerCase() !== '.html') {
    throw new Error('Choose a separate .html output path.');
  }

  let html = readFileSync(source, 'utf8');
  if (!/\bconst GODOT_THREADS_ENABLED\s*=\s*false\s*;/.test(html)) {
    throw new Error('The Godot Web preset must have thread support disabled.');
  }
  const configText = html.match(/\bconst GODOT_CONFIG\s*=\s*(\{[^\r\n]*\})\s*;/)?.[1];
  if (!configText) {
    throw new Error('The standard Godot Web shell config was not found.');
  }
  const config = JSON.parse(configText);
  if (config.executable !== stem || config.serviceWorker || config.gdextensionLibs?.length) {
    throw new Error('Expected a matching Godot basename without PWA or extension libraries.');
  }
  if (title) {
    const escaped = title.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
    html = html.replace(/<title>[^<]*<\/title>/, () => '<title>' + escaped + '</title>');
    // Godot sets the window title during startup, so restore the page title
    // after the standard shell transitions to the running game.
    const titleLiteral = JSON.stringify(title).replaceAll('<', '\\u003c');
    html = html.replace("setStatusMode('hidden');", () => (
      "setStatusMode('hidden'); document.title = " + titleLiteral + ';'
    ));
  }

  const packaged = [];
  const readAsset = (filename) => {
    const bytes = readFileSync(join(directory, filename));
    if (!bytes.length) {
      throw new Error('Empty export file: ' + filename);
    }
    const expected = config.fileSizes?.[filename];
    if (Number.isInteger(expected) && bytes.length !== expected) {
      throw new Error('The export size does not match the shell configuration: ' + filename);
    }
    packaged.push({ filename, size: bytes.length });
    return bytes;
  };

  const payloads = [];
  let wasm;
  for (const [suffix, mime] of runtimeFiles) {
    const filename = stem + '.' + suffix;
    const bytes = readAsset(filename);
    const gzipped = suffix === 'wasm';
    const payload = gzipped ? gzipSync(bytes, { level: constants.Z_BEST_COMPRESSION }) : bytes;
    if (gzipped) {
      wasm = { originalBytes: bytes.length, gzipBytes: payload.length };
    }
    const encoding = gzipped ? ' data-ccg-encoding="gzip"' : '';
    // Keep both Node and the browser below V8's single-string size limit.
    const chunkSize = suffix === 'pck' ? 12 * 1024 * 1024 : payload.length;
    for (let offset = 0; offset < payload.length; offset += chunkSize) {
      payloads.push({
        header: '<script type="application/octet-stream" data-ccg-mime="' + mime +
          '" data-ccg-file="' + filename + '" data-ccg-size="' + bytes.length + '"' + encoding + '>',
        bytes: payload.subarray(offset, offset + chunkSize),
      });
    }
  }

  const scriptTag = '<script src="' + stem + '.js"></script>';
  const scriptIndex = html.indexOf(scriptTag);
  if (scriptIndex < 0 || html.indexOf(scriptTag, scriptIndex + scriptTag.length) >= 0) {
    throw new Error('Expected exactly one standard Godot engine script tag.');
  }
  // Godot 4.7.2 probes PWA registrations even when the preset disables PWA.
  // Local file origins cannot access this API, and its rejection is unhandled.
  const engine = readAsset(stem + '.js').toString('utf8').replace(
    /(['"])serviceWorker\1\s*in\s+navigator\b/g,
    (check) => "(location.protocol !== 'file:' && " + check + ')',
  );
  if (/<\/script/i.test(engine)) {
    throw new Error('The Godot loader contains HTML script closing text.');
  }

  // Inline the splash and optional icons generated by this shell.
  const imageFiles = [stem + '.png', stem + '.icon.png', stem + '.apple-touch-icon.png'];
  for (const name of imageFiles) {
    if (html.includes('"' + name + '"')) {
      const dataUrl = 'data:image/png;base64,' + readAsset(name).toString('base64');
      html = html.replaceAll('"' + name + '"', '"' + dataUrl + '"');
    }
  }

  const insertIndex = html.indexOf(scriptTag);
  const pending = destination + '.' + randomUUID() + '.pending';
  try {
    const file = openSync(pending, 'wx');
    try {
      writeFileSync(file, html.slice(0, insertIndex));
      for (const { header, bytes } of payloads) {
        writeFileSync(file, header + bytes.toString('base64') + '</script>\n');
      }
      writeFileSync(file, '<script>(' + installEmbeddedFiles.toString() +
        ')();</script>\n<script>\n' + engine + '\n</script>' + html.slice(insertIndex + scriptTag.length));
    } finally {
      closeSync(file);
    }
    renameSync(pending, destination);
  } finally {
    rmSync(pending, { force: true });
  }
  return { output: destination, bytes: statSync(destination).size, wasm, files: packaged };
}

try {
  const [input, output, title, ...extra] = process.argv.slice(2);
  if (!input || !output || extra.length) {
    throw new Error('Usage: node bundle-web.mjs <godot-export.html> <single-file.html> [page-title]');
  }
  console.log(JSON.stringify(bundle(resolve(input), resolve(output), title), null, 2));
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
