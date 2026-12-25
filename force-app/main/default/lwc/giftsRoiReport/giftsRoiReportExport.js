const SHEET_NAME = 'Gifts ROI';

const STYLE = {
  DEFAULT: 0,
  TITLE: 1,
  META: 2,
  SECTION: 3,
  NUMBER: 4
};

const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let i = 0; i < 256; i += 1) {
    let c = i;
    for (let j = 0; j < 8; j += 1) {
      c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    }
    table[i] = c;
  }
  return table;
})();

function crc32(bytes) {
  let crc = 0xffffffff;
  for (let i = 0; i < bytes.length; i += 1) {
    crc = CRC_TABLE[(crc ^ bytes[i]) & 0xff] ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function textEncoder(str) {
  return new TextEncoder().encode(str);
}

function createZip(files) {
  const chunks = [];
  const central = [];
  let offset = 0;

  for (const file of files) {
    const nameBytes = textEncoder(file.path);
    const dataBytes = file.content instanceof Uint8Array ? file.content : textEncoder(file.content);
    const localHeader = new Uint8Array(30 + nameBytes.length);
    const view = new DataView(localHeader.buffer);
    view.setUint32(0, 0x04034b50, true);
    view.setUint16(4, 20, true);
    view.setUint16(6, 0, true);
    view.setUint16(8, 0, true);
    view.setUint16(10, 0, true);
    view.setUint16(12, 0, true);
    view.setUint32(14, crc32(dataBytes), true);
    view.setUint32(18, dataBytes.length, true);
    view.setUint32(22, dataBytes.length, true);
    view.setUint16(26, nameBytes.length, true);
    view.setUint16(28, 0, true);
    localHeader.set(nameBytes, 30);

    const centralHeader = new Uint8Array(46 + nameBytes.length);
    const centralView = new DataView(centralHeader.buffer);
    centralView.setUint32(0, 0x02014b50, true);
    centralView.setUint16(4, 20, true);
    centralView.setUint16(6, 20, true);
    centralView.setUint16(8, 0, true);
    centralView.setUint16(10, 0, true);
    centralView.setUint16(12, 0, true);
    centralView.setUint16(14, 0, true);
    centralView.setUint32(16, crc32(dataBytes), true);
    centralView.setUint32(20, dataBytes.length, true);
    centralView.setUint32(24, dataBytes.length, true);
    centralView.setUint16(28, nameBytes.length, true);
    centralView.setUint16(30, 0, true);
    centralView.setUint16(32, 0, true);
    centralView.setUint16(34, 0, true);
    centralView.setUint16(36, 0, true);
    centralView.setUint32(38, 0, true);
    centralView.setUint32(42, offset, true);
    centralHeader.set(nameBytes, 46);

    chunks.push(localHeader, dataBytes);
    central.push(centralHeader);
    offset += localHeader.length + dataBytes.length;
  }

  const centralSize = central.reduce((sum, part) => sum + part.length, 0);
  const end = new Uint8Array(22);
  const endView = new DataView(end.buffer);
  endView.setUint32(0, 0x06054b50, true);
  endView.setUint16(8, files.length, true);
  endView.setUint16(10, files.length, true);
  endView.setUint32(12, centralSize, true);
  endView.setUint32(16, offset, true);

  const totalLength =
    chunks.reduce((sum, part) => sum + part.length, 0) + centralSize + end.length;
  const zip = new Uint8Array(totalLength);
  let cursor = 0;
  chunks.forEach((part) => {
    zip.set(part, cursor);
    cursor += part.length;
  });
  central.forEach((part) => {
    zip.set(part, cursor);
    cursor += part.length;
  });
  zip.set(end, cursor);
  return zip;
}

function xmlEscape(value) {
  return String(value ?? '')
    .replace(/[\x00-\x08\x0B\x0C\x0E-\x1F]/g, '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function cellRef(col, row) {
  let label = '';
  let n = col;
  while (n > 0) {
    const mod = (n - 1) % 26;
    label = String.fromCharCode(65 + mod) + label;
    n = Math.floor((n - 1) / 26);
  }
  return `${label}${row}`;
}

function rangeRef(c1, r1, c2, r2) {
  return `${cellRef(c1, r1)}:${cellRef(c2, r2)}`;
}

function cell(value, style = STYLE.DEFAULT) {
  if (value == null || value === '') {
    return { value: '', style };
  }
  if (typeof value === 'number') {
    return { value, style: style === STYLE.DEFAULT ? STYLE.NUMBER : style, type: 'n' };
  }
  return { value, style, type: 's' };
}

function blankRow() {
  return [];
}

function renderCell(ref, item) {
  if (!item || item.value === '' || item.value == null) {
    return `<c r="${ref}"/>`;
  }
  const styleAttr = item.style != null ? ` s="${item.style}"` : '';
  if (item.type === 'n') {
    return `<c r="${ref}"${styleAttr}><v>${item.value}</v></c>`;
  }
  return `<c r="${ref}"${styleAttr} t="inlineStr"><is><t>${xmlEscape(item.value)}</t></is></c>`;
}

function sheetXml({ rows, tables, chartStartRow, lastRow }) {
  const rowXml = rows
    .map((row, rowIndex) => {
      const cells = row
        .map((item, colIndex) => renderCell(cellRef(colIndex + 1, rowIndex + 1), item))
        .join('');
      const height = rowIndex === 0 ? ' ht="28"' : '';
      return `<row r="${rowIndex + 1}"${height}>${cells}</row>`;
    })
    .join('');

  const tableParts = tables
    .map((table, index) => `<tablePart r:id="rId${index + 2}"/>`)
    .join('');

  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <dimension ref="A1:G${lastRow}"/>
  <cols>
    <col min="1" max="1" width="14" customWidth="1"/>
    <col min="2" max="2" width="24" customWidth="1"/>
    <col min="3" max="3" width="16" customWidth="1"/>
    <col min="4" max="4" width="16" customWidth="1"/>
    <col min="5" max="5" width="18" customWidth="1"/>
    <col min="6" max="6" width="16" customWidth="1"/>
    <col min="7" max="7" width="22" customWidth="1"/>
  </cols>
  <sheetData>${rowXml}</sheetData>
  <drawing r:id="rId1"/>
  <tableParts count="${tables.length}">${tableParts}</tableParts>
</worksheet>`;
}

function stylesXml() {
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <numFmts count="1">
    <numFmt numFmtId="164" formatCode="#,##0.00"/>
  </numFmts>
  <fonts count="4">
    <font><sz val="11"/><color theme="1"/><name val="Calibri"/><family val="2"/></font>
    <font><b/><sz val="18"/><color rgb="FF0F172A"/><name val="Calibri"/><family val="2"/></font>
    <font><sz val="10"/><color rgb="FF64748B"/><name val="Calibri"/><family val="2"/></font>
    <font><b/><sz val="11"/><color rgb="FF1E3A8A"/><name val="Calibri"/><family val="2"/></font>
  </fonts>
  <fills count="2">
    <fill><patternFill patternType="none"/></fill>
    <fill><patternFill patternType="gray125"/></fill>
  </fills>
  <borders count="1">
    <border><left/><right/><top/><bottom/><diagonal/></border>
  </borders>
  <cellStyleXfs count="1">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
  </cellStyleXfs>
  <cellXfs count="5">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
    <xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>
    <xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1"/>
    <xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1"/>
    <xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>
  </cellXfs>
</styleSheet>`;
}

function tableXml({ id, name, ref, columns, styleName }) {
  const columnXml = columns
    .map((column, index) => `<tableColumn id="${index + 1}" name="${xmlEscape(column)}"/>`)
    .join('');
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<table xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" id="${id}" name="${name}" displayName="${name}" ref="${ref}" headerRowCount="1" totalsRowShown="0">
  <autoFilter ref="${ref}"/>
  <tableColumns count="${columns.length}">${columnXml}</tableColumns>
  <tableStyleInfo name="${styleName}" showFirstColumn="0" showLastColumn="0" showRowStripes="1" showColumnStripes="0"/>
</table>`;
}

function chartXml(dataStartRow, dataEndRow, selectedIndex) {
  const catRef = `'${SHEET_NAME}'!$A$${dataStartRow + 1}:$A$${dataEndRow}`;
  const valRef = `'${SHEET_NAME}'!$B$${dataStartRow + 1}:$B$${dataEndRow}`;
  const selectedPoint =
    selectedIndex >= 0
      ? `<c:dPt><c:idx val="${selectedIndex}"/><c:marker><c:symbol val="circle"/><c:size val="10"/></c:marker><c:spPr><a:solidFill><a:srgbClr val="F0ABFC"/></a:solidFill><a:ln w="25400"><a:solidFill><a:srgbClr val="38BDF8"/></a:solidFill></a:ln></c:spPr></c:dPt>`
      : '';
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<c:chartSpace xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <c:chart>
    <c:title><c:tx><c:rich><a:bodyPr/><a:lstStyle/><a:p><a:r><a:t>Revenue by month (gift month highlighted)</a:t></a:r></a:p></c:rich></c:tx></c:title>
    <c:plotArea>
      <c:layout/>
      <c:lineChart>
        <c:grouping val="standard"/>
        <c:varyColors val="0"/>
        <c:ser>
          <c:idx val="0"/>
          <c:order val="0"/>
          <c:tx><c:strRef><c:f>'${SHEET_NAME}'!$B$${dataStartRow}</c:f><c:strCache><c:ptCount val="1"/><c:pt idx="0"><c:v>Avg revenue</c:v></c:pt></c:strCache></c:strRef></c:tx>
          <c:cat><c:strRef><c:f>${catRef}</c:f><c:strCache><c:ptCount val="1"/><c:pt idx="0"><c:v>Month</c:v></c:pt></c:strCache></c:strRef></c:cat>
          <c:val><c:numRef><c:f>${valRef}</c:f><c:numCache><c:formatCode>#,##0.00</c:formatCode><c:ptCount val="1"/><c:pt idx="0"><c:v>0</c:v></c:pt></c:numCache></c:numRef></c:val>
          ${selectedPoint}
          <c:smooth val="1"/>
          <c:marker><c:symbol val="circle"/></c:marker>
        </c:ser>
        <c:axId val="10"/>
        <c:axId val="20"/>
      </c:lineChart>
      <c:catAx>
        <c:axId val="10"/>
        <c:scaling><c:orientation val="minMax"/></c:scaling>
        <c:axPos val="b"/>
        <c:crossAx val="20"/>
      </c:catAx>
      <c:valAx>
        <c:axId val="20"/>
        <c:scaling><c:orientation val="minMax"/></c:scaling>
        <c:axPos val="l"/>
        <c:crossAx val="10"/>
        <c:numFmt formatCode="#,##0"/>
      </c:valAx>
    </c:plotArea>
    <c:legend><c:legendPos val="b"/></c:legend>
  </c:chart>
</c:chartSpace>`;
}

function drawingXml(chartStartRow) {
  const toRow = chartStartRow + 18;
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <xdr:twoCellAnchor>
    <xdr:from><xdr:col>0</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>${chartStartRow}</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>
    <xdr:to><xdr:col>9</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>${toRow}</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to>
    <xdr:graphicFrame macro="">
      <xdr:nvGraphicFramePr>
        <xdr:cNvPr id="2" name="Revenue chart"/>
        <xdr:cNvGraphicFramePr/>
      </xdr:nvGraphicFramePr>
      <xdr:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/></xdr:xfrm>
      <a:graphic>
        <a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/chart">
          <c:chart r:id="rId1"/>
        </a:graphicData>
      </a:graphic>
    </xdr:graphicFrame>
    <xdr:clientData/>
  </xdr:twoCellAnchor>
</xdr:wsDr>`;
}

function buildSheetModel(snapshot) {
  const filterColumns = [
    'Month',
    'Activity / Gift',
    'Voucher',
    'Value band',
    'Company',
    'Revenue type',
    'Account'
  ];
  const kpiColumns = [
    'No. of accounts',
    'Cost',
    'Avg 3 months before',
    'Avg 3 months after',
    'Growth %',
    'Avg 3 months after (LY)',
    'Growth % vs LY'
  ];
  const revenueColumns = ['Month', 'Avg revenue', 'Gift month'];

  const rows = [];
  rows.push([
    cell('Gifts ROI export', STYLE.TITLE),
    cell(''),
    cell('Generated', STYLE.META),
    cell(snapshot.generatedAt, STYLE.META)
  ]);
  rows.push(blankRow());
  rows.push([cell('Filters', STYLE.SECTION)]);

  const filtersHeaderRow = rows.length + 1;
  rows.push(filterColumns.map((label) => cell(label)));
  rows.push([
    cell(snapshot.monthLabel || ''),
    cell(snapshot.categoryLabel || ''),
    cell(snapshot.voucherName || ''),
    cell(snapshot.valueBand || ''),
    cell(snapshot.company || 'All companies'),
    cell(snapshot.revenueType || 'All'),
    cell(snapshot.account || 'All accounts')
  ]);
  const filtersEndRow = rows.length;

  rows.push(blankRow());
  rows.push([cell('KPIs', STYLE.SECTION)]);

  const kpiHeaderRow = rows.length + 1;
  rows.push(kpiColumns.map((label) => cell(label)));
  rows.push([
    cell(snapshot.accountCount ?? 0, STYLE.NUMBER),
    cell(snapshot.costDisplay || ''),
    cell(snapshot.avgBeforeDisplay || ''),
    cell(snapshot.avgAfterDisplay || ''),
    cell(snapshot.growthDisplay || ''),
    cell(snapshot.avgAfterLyDisplay || ''),
    cell(snapshot.growthLyDisplay || '')
  ]);
  const kpiEndRow = rows.length;

  rows.push(blankRow());
  rows.push([cell('Revenue by month', STYLE.SECTION)]);

  const revenueHeaderRow = rows.length + 1;
  rows.push(revenueColumns.map((label) => cell(label)));

  let selectedIndex = -1;
  (snapshot.chartPoints || []).forEach((point, index) => {
    if (point.isSelectedMonth) {
      selectedIndex = index;
    }
    rows.push([
      cell(point.label || point.monthValue || ''),
      cell(Number(point.avgRevenue) || 0, STYLE.NUMBER),
      cell(point.isSelectedMonth ? 'Yes' : '')
    ]);
  });
  const revenueEndRow = rows.length;
  const chartStartRow = revenueEndRow + 2;

  const tables = [
    {
      id: 1,
      name: 'Filters',
      ref: rangeRef(1, filtersHeaderRow, 7, filtersEndRow),
      columns: filterColumns,
      styleName: 'TableStyleMedium2',
      relId: 2,
      file: 'table1.xml'
    },
    {
      id: 2,
      name: 'KPIs',
      ref: rangeRef(1, kpiHeaderRow, 7, kpiEndRow),
      columns: kpiColumns,
      styleName: 'TableStyleMedium2',
      relId: 3,
      file: 'table2.xml'
    },
    {
      id: 3,
      name: 'RevenueByMonth',
      ref: rangeRef(1, revenueHeaderRow, 3, revenueEndRow),
      columns: revenueColumns,
      styleName: 'TableStyleMedium2',
      relId: 4,
      file: 'table3.xml'
    }
  ];

  return {
    rows,
    tables,
    dataStartRow: revenueHeaderRow,
    dataEndRow: revenueEndRow,
    selectedIndex,
    chartStartRow,
    lastRow: chartStartRow + 20
  };
}

function buildWorkbookFiles(snapshot) {
  const model = buildSheetModel(snapshot);
  const tableRels = model.tables
    .map(
      (table) =>
        `<Relationship Id="rId${table.relId}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/table" Target="../tables/${table.file}"/>`
    )
    .join('');

  const tableFiles = model.tables.map((table) => ({
    path: `xl/tables/${table.file}`,
    content: tableXml(table)
  }));

  const contentTypeOverrides = model.tables
    .map(
      (table) =>
        `<Override PartName="/xl/tables/${table.file}" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.table+xml"/>`
    )
    .join('');

  return [
    {
      path: '[Content_Types].xml',
      content: `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
  <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
  <Override PartName="/xl/charts/chart1.xml" ContentType="application/vnd.openxmlformats-officedocument.drawingml.chart+xml"/>
  <Override PartName="/xl/drawings/drawing1.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/>
  ${contentTypeOverrides}
</Types>`
    },
    {
      path: '_rels/.rels',
      content: `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>`
    },
    {
      path: 'xl/workbook.xml',
      content: `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>
    <sheet name="${SHEET_NAME}" sheetId="1" r:id="rId1"/>
  </sheets>
</workbook>`
    },
    {
      path: 'xl/_rels/workbook.xml.rels',
      content: `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>`
    },
    { path: 'xl/styles.xml', content: stylesXml() },
    {
      path: 'xl/worksheets/sheet1.xml',
      content: sheetXml({
        rows: model.rows,
        tables: model.tables,
        chartStartRow: model.chartStartRow,
        lastRow: model.lastRow
      })
    },
    {
      path: 'xl/worksheets/_rels/sheet1.xml.rels',
      content: `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/drawing1.xml"/>
  ${tableRels}
</Relationships>`
    },
    ...tableFiles,
    { path: 'xl/drawings/drawing1.xml', content: drawingXml(model.chartStartRow) },
    {
      path: 'xl/drawings/_rels/drawing1.xml.rels',
      content: `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/chart" Target="../charts/chart1.xml"/>
</Relationships>`
    },
    {
      path: 'xl/charts/chart1.xml',
      content: chartXml(model.dataStartRow, model.dataEndRow, model.selectedIndex)
    },
    {
      path: 'xl/charts/_rels/chart1.xml.rels',
      content: `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"/>`
    }
  ];
}

export function buildGiftsRoiWorkbook(snapshot) {
  return createZip(buildWorkbookFiles(snapshot));
}

export function downloadWorkbook(bytes, filename) {
  const blob = new Blob([bytes], { type: 'application/octet-stream' });
  const link = document.createElement('a');
  link.href = URL.createObjectURL(blob);
  link.download = filename;
  link.click();
  URL.revokeObjectURL(link.href);
}

export function buildExportFilename(monthValue) {
  const safeMonth = (monthValue || 'report').replace(/[^\w-]+/g, '_');
  return `gifts_roi_${safeMonth}.xlsx`;
}