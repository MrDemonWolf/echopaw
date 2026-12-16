// A small store-only ZIP writer and reader for the skill download. Bun.Archive writes
// only tar, and a fixed 1980-01-01 timestamp keeps every build byte-identical.

export interface ZipEntry {
  name: string;
  data: Uint8Array;
}

const crcTable = (() => {
  const table = new Uint32Array(256);
  for (let index = 0; index < 256; index += 1) {
    let value = index;
    for (let bit = 0; bit < 8; bit += 1) value = value & 1 ? 0xedb88320 ^ (value >>> 1) : value >>> 1;
    table[index] = value >>> 0;
  }
  return table;
})();

export function crc32(bytes: Uint8Array): number {
  let value = 0xffffffff;
  for (const byte of bytes) value = crcTable[(value ^ byte) & 0xff] ^ (value >>> 8);
  return (value ^ 0xffffffff) >>> 0;
}

const DOS_TIME = 0;
const DOS_DATE = (1 << 5) | 1; // 1980-01-01
const VERSION = 20;
const MADE_BY = (3 << 8) | VERSION; // Unix, so the permissions below apply
const FILE_MODE = 0o100644;
const FOLDER_MODE = 0o040755;

/** Writes entries in order. A name ending in "/" is a folder entry with no data. */
export function createZip(entries: ZipEntry[]): Uint8Array<ArrayBuffer> {
  const encoder = new TextEncoder();
  const records = entries.map((entry) => ({
    ...entry,
    nameBytes: encoder.encode(entry.name),
    crc: crc32(entry.data),
    folder: entry.name.endsWith("/"),
  }));
  const localSize = records.reduce((total, record) => total + 30 + record.nameBytes.length + record.data.length, 0);
  const centralSize = records.reduce((total, record) => total + 46 + record.nameBytes.length, 0);
  const output = new Uint8Array(localSize + centralSize + 22);
  const view = new DataView(output.buffer);
  let offset = 0;
  const offsets: number[] = [];

  for (const record of records) {
    offsets.push(offset);
    view.setUint32(offset, 0x04034b50, true);
    view.setUint16(offset + 4, VERSION, true);
    view.setUint16(offset + 6, 0, true);
    view.setUint16(offset + 8, 0, true);
    view.setUint16(offset + 10, DOS_TIME, true);
    view.setUint16(offset + 12, DOS_DATE, true);
    view.setUint32(offset + 14, record.crc, true);
    view.setUint32(offset + 18, record.data.length, true);
    view.setUint32(offset + 22, record.data.length, true);
    view.setUint16(offset + 26, record.nameBytes.length, true);
    view.setUint16(offset + 28, 0, true);
    output.set(record.nameBytes, offset + 30);
    output.set(record.data, offset + 30 + record.nameBytes.length);
    offset += 30 + record.nameBytes.length + record.data.length;
  }

  const centralStart = offset;
  records.forEach((record, index) => {
    view.setUint32(offset, 0x02014b50, true);
    view.setUint16(offset + 4, MADE_BY, true);
    view.setUint16(offset + 6, VERSION, true);
    view.setUint16(offset + 8, 0, true);
    view.setUint16(offset + 10, 0, true);
    view.setUint16(offset + 12, DOS_TIME, true);
    view.setUint16(offset + 14, DOS_DATE, true);
    view.setUint32(offset + 16, record.crc, true);
    view.setUint32(offset + 20, record.data.length, true);
    view.setUint32(offset + 24, record.data.length, true);
    view.setUint16(offset + 28, record.nameBytes.length, true);
    view.setUint16(offset + 30, 0, true);
    view.setUint16(offset + 32, 0, true);
    view.setUint16(offset + 34, 0, true);
    view.setUint16(offset + 36, 0, true);
    const attributes = record.folder ? (FOLDER_MODE << 16) | 0x10 : FILE_MODE << 16;
    view.setUint32(offset + 38, attributes >>> 0, true);
    view.setUint32(offset + 42, offsets[index], true);
    output.set(record.nameBytes, offset + 46);
    offset += 46 + record.nameBytes.length;
  });

  view.setUint32(offset, 0x06054b50, true);
  view.setUint16(offset + 8, records.length, true);
  view.setUint16(offset + 10, records.length, true);
  view.setUint32(offset + 12, offset - centralStart, true);
  view.setUint32(offset + 16, centralStart, true);
  return output;
}

/** Reads a store-only ZIP with no comment and checks every CRC. Used by the docs checks. */
export function readZip(bytes: Uint8Array): ZipEntry[] {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const end = bytes.length - 22;
  if (end < 0 || view.getUint32(end, true) !== 0x06054b50) throw new Error("ZIP end record not found.");
  const count = view.getUint16(end + 10, true);
  let offset = view.getUint32(end + 16, true);
  const decoder = new TextDecoder();
  const entries: ZipEntry[] = [];
  for (let index = 0; index < count; index += 1) {
    if (view.getUint32(offset, true) !== 0x02014b50) throw new Error("ZIP central record not found.");
    if (view.getUint16(offset + 10, true) !== 0) throw new Error("ZIP entry is compressed.");
    const crc = view.getUint32(offset + 16, true);
    const size = view.getUint32(offset + 20, true);
    const nameLength = view.getUint16(offset + 28, true);
    const name = decoder.decode(bytes.subarray(offset + 46, offset + 46 + nameLength));
    const local = view.getUint32(offset + 42, true);
    if (view.getUint32(local, true) !== 0x04034b50) throw new Error(`ZIP local record for ${name} not found.`);
    const start = local + 30 + view.getUint16(local + 26, true) + view.getUint16(local + 28, true);
    const data = bytes.subarray(start, start + size);
    if (crc32(data) !== crc) throw new Error(`ZIP entry ${name} fails its CRC check.`);
    entries.push({ name, data });
    offset += 46 + nameLength + view.getUint16(offset + 30, true) + view.getUint16(offset + 32, true);
  }
  return entries;
}
