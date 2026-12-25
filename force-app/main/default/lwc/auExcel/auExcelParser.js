const REL_NS = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const MAX_FILE_BYTES = 5 * 1024 * 1024;

const REGION_HEADERS = new Set([
  'externalidcleanregionc',
  'externalidcleanregion',
  'cleanregion',
  'region'
]);

const ACCOUNT_EXT_HEADERS = new Set([
  'accountexternalid',
  'accountexternalidc',
  'accountextid',
  'accountid'
]);

const USER_HEADERS = new Set([
  'userexternalid',
  'userextid',
  'userexternalidc'
]);

function normalizeHeader(value) {
  return String(value || '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]/g, '');
}

/** Excel often stores numeric IDs as 21645.0; Salesforce User.External_Id__c is "21645". */
function normalizeExcelIdentifier(value) {
  const text = String(value ?? '').trim();
  if (!text) {
    return '';
  }
  const asNum = Number(text);
  if (!Number.isNaN(asNum) && Number.isFinite(asNum) && Number.isInteger(asNum)) {
    return String(asNum);
  }
  return text;
}

function u16(view, offset) {
  return view.getUint16(offset, true);
}

function u32(view, offset) {
  return view.getUint32(offset, true);
}

function decodeUtf8(bytes) {
  return new TextDecoder('utf-8').decode(bytes);
}

function byLocalName(parent, name) {
  return [...parent.getElementsByTagName('*')].filter((node) => node.localName === name);
}

function firstByLocalName(parent, name) {
  return byLocalName(parent, name)[0] || null;
}

function attr(el, name, ns) {
  if (!el) {
    return '';
  }
  if (ns) {
    return el.getAttributeNS(ns, name) || el.getAttribute(name) || '';
  }
  return el.getAttribute(name) || '';
}

function colFromRef(ref) {
  const letters = /^([A-Za-z]+)/.exec(ref || '');
  if (!letters) {
    return 0;
  }
  let n = 0;
  for (const ch of letters[1].toUpperCase()) {
    n = n * 26 + (ch.charCodeAt(0) - 64);
  }
  return n - 1;
}

function resolveZipPath(fromFile, target) {
  const raw = String(target || '').replace(/\\/g, '/');
  if (raw.startsWith('/')) {
    return raw.replace(/^\/+/, '');
  }
  const parts = fromFile.split('/');
  parts.pop();
  for (const segment of raw.split('/')) {
    if (!segment || segment === '.') {
      continue;
    }
    if (segment === '..') {
      parts.pop();
    } else {
      parts.push(segment);
    }
  }
  return parts.join('/');
}

async function inflateRaw(bytes) {
  if (typeof DecompressionStream === 'undefined') {
    throw new Error('This browser cannot read Excel files.');
  }
  const stream = new Blob([bytes]).stream().pipeThrough(
    new DecompressionStream('deflate-raw')
  );
  return new Uint8Array(await new Response(stream).arrayBuffer());
}

function findEocdOffset(bytes) {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const min = Math.max(0, bytes.length - 22 - 65535);
  for (let i = bytes.length - 22; i >= min; i -= 1) {
    if (view.getUint32(i, true) === 0x06054b50) {
      return i;
    }
  }
  throw new Error('Invalid Excel file.');
}

async function unzip(arrayBuffer) {
  const bytes = new Uint8Array(arrayBuffer);
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const eocd = findEocdOffset(bytes);
  const count = u16(view, eocd + 10);
  let offset = u32(view, eocd + 16);
  const files = new Map();

  for (let i = 0; i < count; i += 1) {
    if (u32(view, offset) !== 0x02014b50) {
      throw new Error('Invalid Excel file.');
    }
    const method = u16(view, offset + 10);
    const compressedSize = u32(view, offset + 20);
    const nameLen = u16(view, offset + 28);
    const extraLen = u16(view, offset + 30);
    const commentLen = u16(view, offset + 32);
    const localOffset = u32(view, offset + 42);
    const name = decodeUtf8(bytes.subarray(offset + 46, offset + 46 + nameLen)).replace(/\\/g, '/');
    offset += 46 + nameLen + extraLen + commentLen;

    if (!name || name.endsWith('/')) {
      continue;
    }

    const localNameLen = u16(view, localOffset + 26);
    const localExtraLen = u16(view, localOffset + 28);
    const dataStart = localOffset + 30 + localNameLen + localExtraLen;
    const packed = bytes.subarray(dataStart, dataStart + compressedSize);
    let content;
    if (method === 0) {
      content = packed;
    } else if (method === 8) {
      content = await inflateRaw(packed);
    } else {
      throw new Error('Unsupported Excel compression.');
    }
    files.set(name.toLowerCase(), content);
  }
  return files;
}

function parseXml(bytes) {
  const xml = decodeUtf8(bytes);
  const doc = new DOMParser().parseFromString(xml, 'application/xml');
  if (doc.getElementsByTagName('parsererror').length) {
    throw new Error('The Excel sheet could not be read.');
  }
  return doc;
}

function getZipFile(files, path) {
  return files.get(String(path || '').replace(/\\/g, '/').toLowerCase()) || null;
}

function parseSharedStrings(files) {
  const bytes = getZipFile(files, 'xl/sharedStrings.xml');
  if (!bytes) {
    return [];
  }
  const doc = parseXml(bytes);
  return byLocalName(doc, 'si').map((si) =>
    byLocalName(si, 't')
      .map((t) => t.textContent || '')
      .join('')
  );
}

function parseFirstSheetPath(files) {
  const workbookBytes = getZipFile(files, 'xl/workbook.xml');
  if (!workbookBytes) {
    throw new Error('The Excel workbook is missing.');
  }
  const workbook = parseXml(workbookBytes);
  const sheet = firstByLocalName(workbook, 'sheet');
  if (!sheet) {
    throw new Error('The Excel file has no sheets.');
  }
  const rid = attr(sheet, 'id', REL_NS);
  const relsBytes = getZipFile(files, 'xl/_rels/workbook.xml.rels');
  if (!relsBytes) {
    return 'xl/worksheets/sheet1.xml';
  }
  const rels = parseXml(relsBytes);
  const rel = byLocalName(rels, 'Relationship').find((node) => attr(node, 'Id') === rid);
  const target = rel ? attr(rel, 'Target') : 'worksheets/sheet1.xml';
  return resolveZipPath('xl/workbook.xml', target);
}

function cellValue(cell, sharedStrings) {
  const type = attr(cell, 't');
  if (type === 's') {
    const idx = Number.parseInt((firstByLocalName(cell, 'v') || {}).textContent || '', 10);
    return Number.isNaN(idx) ? '' : String(sharedStrings[idx] || '');
  }
  if (type === 'inlineStr') {
    const inline = firstByLocalName(cell, 'is');
    return inline ? byLocalName(inline, 't').map((t) => t.textContent || '').join('') : '';
  }
  const value = firstByLocalName(cell, 'v');
  return value ? String(value.textContent || '') : '';
}

function sheetToMatrix(files) {
  const sharedStrings = parseSharedStrings(files);
  const sheetPath = parseFirstSheetPath(files);
  const sheetBytes = getZipFile(files, sheetPath);
  if (!sheetBytes) {
    throw new Error('The first Excel sheet could not be found.');
  }
  const doc = parseXml(sheetBytes);
  const rows = new Map();
  let maxCol = 0;
  let maxRow = 0;

  byLocalName(doc, 'c').forEach((cell) => {
    const ref = attr(cell, 'r');
    const rowMatch = /([0-9]+)$/.exec(ref);
    const rowNum = rowMatch ? Number.parseInt(rowMatch[1], 10) : 0;
    if (!rowNum) {
      return;
    }
    const col = colFromRef(ref);
    const value = cellValue(cell, sharedStrings).trim();
    if (!rows.has(rowNum)) {
      rows.set(rowNum, []);
    }
    const line = rows.get(rowNum);
    line[col] = value;
    maxCol = Math.max(maxCol, col);
    maxRow = Math.max(maxRow, rowNum);
  });

  const matrix = [];
  for (let r = 1; r <= maxRow; r += 1) {
    const source = rows.get(r) || [];
    const line = [];
    for (let c = 0; c <= maxCol; c += 1) {
      line.push(source[c] ? String(source[c]).trim() : '');
    }
    matrix.push(line);
  }
  return matrix;
}

function findAccountExtIdColumn(headerRow) {
  for (let i = 0; i < headerRow.length; i += 1) {
    const norm = normalizeHeader(headerRow[i]);
    if (ACCOUNT_EXT_HEADERS.has(norm)) {
      return i;
    }
  }
  for (let i = 0; i < headerRow.length; i += 1) {
    const norm = normalizeHeader(headerRow[i]);
    if (norm === 'externalid') {
      return i;
    }
  }
  return -1;
}

function findUserExtIdColumn(headerRow) {
  for (let i = 0; i < headerRow.length; i += 1) {
    const norm = normalizeHeader(headerRow[i]);
    if (USER_HEADERS.has(norm)) {
      return i;
    }
  }
  return -1;
}

function mapRows(matrix, accountKeyField = 'cleanRegion') {
  if (!matrix.length) {
    return [];
  }
  const first = matrix[0];
  const userIdx = findUserExtIdColumn(first);
  let accountIdx = -1;
  let start = 0;

  if (accountKeyField === 'accountExternalId') {
    accountIdx = findAccountExtIdColumn(first);
    if (accountIdx >= 0) {
      start = 1;
    } else {
      accountIdx = 0;
      start = matrix.length > 1 ? 1 : 0;
    }
  } else {
    accountIdx = first.findIndex((cell) => REGION_HEADERS.has(normalizeHeader(cell)));
    if (accountIdx >= 0) {
      start = 1;
    } else {
      accountIdx = 0;
      start = 1;
    }
  }

  const rows = [];
  for (let i = start; i < matrix.length; i += 1) {
    const line = matrix[i] || [];
    const userExtId = userIdx >= 0 ? normalizeExcelIdentifier(line[userIdx]) : '';
    if (accountKeyField === 'accountExternalId') {
      const accountExtId = normalizeExcelIdentifier(line[accountIdx]);
      if (!accountExtId) {
        continue;
      }
      rows.push({ accountExtId, userExtId });
    } else {
      const cleanRegion = normalizeExcelIdentifier(line[accountIdx]);
      if (!cleanRegion) {
        continue;
      }
      rows.push({ cleanRegion, userExtId });
    }
  }
  return rows;
}

export async function parseExcelAuRows(arrayBuffer, fileSize, accountKeyField) {
  if (!arrayBuffer) {
    throw new Error('Please choose an Excel file.');
  }
  if (fileSize > MAX_FILE_BYTES) {
    throw new Error('Excel file must be 5 MB or smaller.');
  }
  const files = await unzip(arrayBuffer);
  const matrix = sheetToMatrix(files);
  const keyField = accountKeyField === 'accountExternalId' ? 'accountExternalId' : 'cleanRegion';
  const rows = mapRows(matrix, keyField);
  if (rows.length === 0) {
    const hint =
      keyField === 'accountExternalId'
        ? 'No rows found. First sheet needs Account External ID and User External ID columns.'
        : 'No AU rows found in the first sheet.';
    throw new Error(hint);
  }
  return rows;
}
/**
 * Reads the first sheet of an .xlsx file into a matrix of trimmed strings (row 1 first).
 * Used by tabs that need their own column mapping.
 */
export async function parseExcelMatrix(arrayBuffer, fileSize) {
  if (!arrayBuffer) {
    throw new Error('Please choose an Excel file.');
  }
  if (fileSize > MAX_FILE_BYTES) {
    throw new Error('Excel file must be 5 MB or smaller.');
  }
  const files = await unzip(arrayBuffer);
  return sheetToMatrix(files);
}