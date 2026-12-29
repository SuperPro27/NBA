import { mkdir, rename, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { join } from 'node:path';
import { crc32, inflateRawSync } from 'node:zlib';

const archiveUrl = 'https://godot-releases.nbg1.your-objectstorage.com/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz';
const destination = process.argv[2];
if (!destination) throw new Error('Provide an export-template directory.');

async function requestRange(start, end) {
  const range = end === undefined ? `bytes=-${start}` : `bytes=${start}-${end}`;
  const response = await fetch(archiveUrl, {
    headers: { Range: range },
    signal: AbortSignal.timeout(120_000),
  });
  const contentRange = response.headers.get('content-range');
  const bounds = /^bytes (\d+)-(\d+)\/(\d+)$/.exec(contentRange ?? '');
  if (response.status !== 206 || !bounds || (end !== undefined && (+bounds[1] !== start || +bounds[2] !== end))) {
    throw new Error(`Unexpected HTTP response for ${range}: ${response.status} ${contentRange}`);
  }
  const data = Buffer.from(await response.arrayBuffer());
  if (data.length !== Number(bounds[2]) - Number(bounds[1]) + 1) {
    throw new Error(`Incomplete range ${range}`);
  }
  return { data, start: Number(bounds[1]) };
}

const { data: tail, start: tailStart } = await requestRange(65_557);
let eocd = tail.length - 22;
while (eocd >= 0 && (tail.readUInt32LE(eocd) !== 0x06054b50 || eocd + 22 + tail.readUInt16LE(eocd + 20) !== tail.length)) eocd--;
if (eocd < 0) throw new Error('End of central directory not found.');
const directorySize = tail.readUInt32LE(eocd + 12);
const directoryStart = tail.readUInt32LE(eocd + 16);
const directory = directoryStart >= tailStart
  ? tail.subarray(directoryStart - tailStart, directoryStart - tailStart + directorySize)
  : (await requestRange(directoryStart, directoryStart + directorySize - 1)).data;
const entries = [];
for (let at = 0; at < directory.length;) {
  if (directory.readUInt32LE(at) !== 0x02014b50) throw new Error('Invalid central-directory entry.');
  const nameLength = directory.readUInt16LE(at + 28);
  const extraLength = directory.readUInt16LE(at + 30);
  const commentLength = directory.readUInt16LE(at + 32);
  const name = directory.toString('utf8', at + 46, at + 46 + nameLength);
  entries.push({
    name,
    method: directory.readUInt16LE(at + 10),
    crc: directory.readUInt32LE(at + 16),
    compressedBytes: directory.readUInt32LE(at + 20),
    bytes: directory.readUInt32LE(at + 24),
    offset: directory.readUInt32LE(at + 42),
  });
  at += 46 + nameLength + extraLength + commentLength;
}

const required = process.argv[3] === '--icu-only' ? [/^icudt_godot\.dat$/] : [
  /^version\.txt$/,
  /^windows_release_x86_64\.exe$/,
  /^android_release\.apk$/,
  /^web_(?:nothreads_release|release_nothreads)\.zip$/,
];
const selected = [];
for (const match of required) {
  const entry = entries.find(({name}) => name.startsWith('templates/') && match.test(name.slice('templates/'.length)));
  if (!entry) throw new Error(`Archive entry missing for ${match}. Available files: ${entries.map(({name}) => name).join(', ')}`);
  selected.push(entry);
}
await mkdir(destination, { recursive: true });
await Promise.all(selected.map(async (entry) => {
  const endOfHeader = entry.offset + 29;
  const { data: header } = await requestRange(entry.offset, endOfHeader);
  if (header.readUInt32LE(0) !== 0x04034b50) throw new Error(`Invalid local-file header: ${entry.name}`);
  const start = endOfHeader + 1 + header.readUInt16LE(26) + header.readUInt16LE(28);
  const { data: compressed } = await requestRange(start, start + entry.compressedBytes - 1);
  if (entry.method !== 0 && entry.method !== 8) throw new Error(`Unsupported ZIP compression: ${entry.method}`);
  const extracted = entry.method === 0 ? compressed : inflateRawSync(compressed);
  if (extracted.length !== entry.bytes || crc32(extracted) !== entry.crc) throw new Error(`ZIP integrity check failed: ${entry.name}`);
  const output = join(destination, entry.name.slice('templates/'.length));
  await writeFile(`${output}.part`, extracted);
  await rename(`${output}.part`, output);
  console.log(`${entry.name} ${extracted.length} bytes SHA-256 ${createHash('sha256').update(extracted).digest('hex')}`);
}));
