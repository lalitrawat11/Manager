import 'dart:convert';
import 'dart:typed_data';

import '../models/work_models.dart';
import 'browser_helpers.dart';

enum ExportFormat {
  csv('CSV (.csv)', 'csv', 'text/csv; charset=utf-8'),
  xlsx(
    'Excel (.xlsx)',
    'xlsx',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  ),
  pdf('PDF (.pdf)', 'pdf', 'application/pdf');

  const ExportFormat(this.label, this.extension, this.mimeType);
  final String label;
  final String extension;
  final String mimeType;
}

/// Structured tabular report model shared by CSV, XLSX, and PDF exporters.
class ReportTable {
  const ReportTable({
    required this.title,
    required this.subtitle,
    required this.fileStem,
    required this.headers,
    required this.rows,
    this.columnWeights,
    this.summary = const [],
  });

  final String title;
  final String subtitle;
  final String fileStem;
  final List<String> headers;
  final List<List<String>> rows;
  final List<double>? columnWeights;
  final List<String> summary;
}

class ReportExportResult {
  const ReportExportResult({
    required this.fileName,
    required this.downloadedInBrowser,
    this.savedPath,
  });

  final String fileName;
  final bool downloadedInBrowser;
  final String? savedPath;
}

/// Reusable export engine supporting CSV (UTF-8 BOM), native OOXML XLSX,
/// and multi-page Landscape A4 PDF — with zero third-party dependencies.
class ReportExporter {
  ReportExporter._();

  static ReportTable buildTasksTable(
    List<WorkTask> tasks, {
    String? filterDescription,
  }) {
    final now = DateTime.now();
    final dateTag =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    final openCount = tasks.where((t) => t.isOpen).length;
    final overdueCount = tasks.where((t) => t.isOverdue).length;
    final doneCount = tasks.where((t) => t.status == TaskStatus.done).length;
    final totalMins = tasks.fold<int>(0, (sum, t) => sum + t.elapsedMinutes);

    final rows = tasks.map((t) {
      final assignees = t.collaborators.isNotEmpty
          ? t.collaborators.map((m) => m.name).join(', ')
          : t.assignee;
      return <String>[
        t.code,
        t.title,
        '${t.projectCode} - ${t.projectName}',
        (t.siteName != null && t.siteName!.isNotEmpty)
            ? t.siteName!
            : 'In-house',
        t.priority.label,
        t.status.label,
        assignees,
        t.assignedBy ?? '-',
        t.startDate != null ? formatDateWithYear(t.startDate!) : '-',
        formatDateWithYear(t.dueDate),
        formatDurationHm(t.elapsedMinutes),
      ];
    }).toList();

    return ReportTable(
      title: 'WorkOps — Tasks Report',
      subtitle:
          'Generated ${formatFullDateTime(now)}${filterDescription != null && filterDescription.isNotEmpty ? '  |  $filterDescription' : ''}',
      fileStem: 'workops_tasks_$dateTag',
      headers: const [
        'Code',
        'Title',
        'Project',
        'Site',
        'Priority',
        'Status',
        'Assignees',
        'Assigned By',
        'Start Date',
        'Due Date',
        'Logged',
      ],
      columnWeights: const [
        0.9, // Code
        2.2, // Title
        1.5, // Project
        1.4, // Site
        0.8, // Priority
        0.95, // Status
        1.5, // Assignees
        1.1, // Assigned By
        0.95, // Start Date
        0.95, // Due Date
        0.75, // Logged
      ],
      summary: [
        'Total: ${tasks.length}',
        'Open: $openCount',
        'Overdue: $overdueCount',
        'Done: $doneCount',
        'Time Logged: ${formatDurationHm(totalMins)}',
      ],
      rows: rows,
    );
  }

  static ReportExportResult export(ReportTable table, ExportFormat format) {
    final bytes = switch (format) {
      ExportFormat.csv => generateCsv(table),
      ExportFormat.xlsx => generateXlsx(table),
      ExportFormat.pdf => generatePdf(table),
    };
    final fileName = '${table.fileStem}.${format.extension}';
    final inBrowser = downloadBytesInBrowser(bytes, fileName, format.mimeType);
    String? savedPath;
    if (!inBrowser) {
      savedPath = saveBytesToLocalFile(bytes, fileName);
    }
    return ReportExportResult(
      fileName: fileName,
      downloadedInBrowser: inBrowser,
      savedPath: savedPath,
    );
  }

  // ---------------------------------------------------------------------------
  // 1. CSV (UTF-8 with BOM so Excel renders Unicode/Hindi cleanly)
  // ---------------------------------------------------------------------------
  static Uint8List generateCsv(ReportTable table) {
    String esc(String v) {
      final clean = v.replaceAll('\r\n', ' ').replaceAll('\n', ' ');
      if (clean.contains(',') || clean.contains('"')) {
        return '"${clean.replaceAll('"', '""')}"';
      }
      return clean;
    }

    final sb = StringBuffer();
    sb.writeln(table.headers.map(esc).join(','));
    for (final row in table.rows) {
      sb.writeln(row.map(esc).join(','));
    }

    final utf8Bytes = utf8.encode(sb.toString());
    final out = Uint8List(3 + utf8Bytes.length);
    out[0] = 0xEF;
    out[1] = 0xBB;
    out[2] = 0xBF;
    out.setRange(3, out.length, utf8Bytes);
    return out;
  }

  // ---------------------------------------------------------------------------
  // 2. Native OOXML XLSX (Styled Excel workbook using minimal STORED ZIP)
  // ---------------------------------------------------------------------------
  static Uint8List generateXlsx(ReportTable table) {
    String xmlEsc(String s) => s
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');

    String colName(int idx) {
      var n = idx + 1;
      var s = '';
      while (n > 0) {
        final rem = (n - 1) % 26;
        s = String.fromCharCode(65 + rem) + s;
        n = (n - 1) ~/ 26;
      }
      return s;
    }

    // Compute clean column widths from content
    final colWidths = List<double>.generate(table.headers.length, (c) {
      var maxLen = table.headers[c].length;
      for (final row in table.rows) {
        if (c < row.length && row[c].length > maxLen) {
          maxLen = row[c].length;
        }
      }
      return (maxLen + 4).clamp(11, 42).toDouble();
    });

    final sheet = StringBuffer();
    sheet.write(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<sheetViews><sheetView workbookViewId="0">'
        '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'
        '</sheetView></sheetViews>'
        '<cols>');
    for (var c = 0; c < colWidths.length; c++) {
      sheet.write(
          '<col min="${c + 1}" max="${c + 1}" width="${colWidths[c].toStringAsFixed(1)}" customWidth="1"/>');
    }
    sheet.write('</cols><sheetData>');

    // Header row (Row 1, style s="1" = bold white on Jira blue)
    sheet.write('<row r="1" ht="22" customHeight="1">');
    for (var c = 0; c < table.headers.length; c++) {
      sheet.write(
          '<c r="${colName(c)}1" t="inlineStr" s="1"><is><t>${xmlEsc(table.headers[c])}</t></is></c>');
    }
    sheet.write('</row>');

    // Data rows (Rows 2..N+1)
    for (var r = 0; r < table.rows.length; r++) {
      final rowIdx = r + 2;
      final styleId = r.isOdd ? 2 : 0;
      sheet.write('<row r="$rowIdx">');
      final row = table.rows[r];
      for (var c = 0; c < table.headers.length; c++) {
        final val = c < row.length ? row[c] : '';
        sheet.write(
            '<c r="${colName(c)}$rowIdx" t="inlineStr" s="$styleId"><is><t>${xmlEsc(val)}</t></is></c>');
      }
      sheet.write('</row>');
    }
    sheet.write('</sheetData></worksheet>');

    const contentTypes =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '</Types>';

    const rels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>';

    const workbook =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="Tasks" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>';

    const workbookRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>';

    const styles =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fonts count="2">'
        '<font><sz val="10"/><color rgb="FF172B4D"/><name val="Calibri"/></font>'
        '<font><b/><sz val="10"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
        '</fonts>'
        '<fills count="4">'
        '<fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FF0052CC"/><bgColor indexed="64"/></patternFill></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FFF4F7FC"/><bgColor indexed="64"/></patternFill></fill>'
        '</fills>'
        '<borders count="2">'
        '<border><left/><right/><top/><bottom/><diagonal/></border>'
        '<border>'
        '<left style="thin"><color rgb="FFE2E8F0"/></left>'
        '<right style="thin"><color rgb="FFE2E8F0"/></right>'
        '<top style="thin"><color rgb="FFE2E8F0"/></top>'
        '<bottom style="thin"><color rgb="FFE2E8F0"/></bottom>'
        '<diagonal/>'
        '</border>'
        '</borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="3">'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"/>'
        '<xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>'
        '<xf numFmtId="0" fontId="0" fillId="3" borderId="1" xfId="0" applyFill="1" applyBorder="1"/>'
        '</cellXfs>'
        '</styleSheet>';

    return _buildStoredZip({
      '[Content_Types].xml': utf8.encode(contentTypes),
      '_rels/.rels': utf8.encode(rels),
      'xl/workbook.xml': utf8.encode(workbook),
      'xl/_rels/workbook.xml.rels': utf8.encode(workbookRels),
      'xl/styles.xml': utf8.encode(styles),
      'xl/worksheets/sheet1.xml': utf8.encode(sheet.toString()),
    });
  }

  // ---------------------------------------------------------------------------
  // 3. Multi-page Landscape A4 PDF 1.4 (Clean styled header + KPI strip + table)
  // ---------------------------------------------------------------------------
  static Uint8List generatePdf(ReportTable table) {
    const pageW = 842.0; // A4 Landscape width in pt
    const pageH = 595.0; // A4 Landscape height in pt
    const margin = 32.0;
    const usableW = pageW - margin * 2;
    const headerH = 22.0;
    const rowH = 20.0;
    const footerY = 22.0;

    final weights = table.columnWeights ??
        List<double>.filled(table.headers.length, 1.0);
    final weightSum = weights.fold<double>(0, (a, b) => a + b);
    final colW = weights.map((w) => usableW * (w / weightSum)).toList();

    String pdfEsc(String input) {
      final sb = StringBuffer();
      for (final rune in input.runes) {
        if (rune == 0x5C) {
          sb.write(r'\\');
        } else if (rune == 0x28) {
          sb.write(r'\(');
        } else if (rune == 0x29) {
          sb.write(r'\)');
        } else if (rune == 0x2014 || rune == 0x2013) {
          sb.write('-');
        } else if (rune == 0x00B7) {
          sb.write(' - ');
        } else if (rune >= 32 && rune <= 126) {
          sb.writeCharCode(rune);
        } else {
          sb.write(' ');
        }
      }
      return sb.toString();
    }

    String clipText(String text, double widthPt, double fontSize) {
      final maxChars = ((widthPt - 8) / (fontSize * 0.54)).floor().clamp(3, 120);
      final clean = text.replaceAll('\r\n', ' ').replaceAll('\n', ' ').trim();
      if (clean.length <= maxChars) return clean;
      return '${clean.substring(0, maxChars - 2)}..';
    }

    // Paginate rows
    const firstPageTableTop = pageH - margin - 66.0;
    const nextPageTableTop = pageH - margin - 26.0;
    final rowsPerFirstPage =
        ((firstPageTableTop - headerH - footerY - 14) / rowH).floor().clamp(1, 50);
    final rowsPerNextPage =
        ((nextPageTableTop - headerH - footerY - 14) / rowH).floor().clamp(1, 50);

    final pages = <List<List<String>>>[];
    if (table.rows.isEmpty) {
      pages.add(const []);
    } else {
      var idx = 0;
      while (idx < table.rows.length) {
        final limit = pages.isEmpty ? rowsPerFirstPage : rowsPerNextPage;
        final end = (idx + limit).clamp(0, table.rows.length);
        pages.add(table.rows.sublist(idx, end));
        idx = end;
      }
    }

    final contentStreams = <String>[];
    for (var p = 0; p < pages.length; p++) {
      final s = StringBuffer();
      final isFirst = p == 0;
      var y = pageH - margin;

      if (isFirst) {
        // Title
        s.writeln('0.09 0.17 0.30 rg');
        s.writeln('BT /F2 16 Tf $margin ${(y - 14).toStringAsFixed(1)} Td (${pdfEsc(table.title)}) Tj ET');
        y -= 26;

        // Subtitle
        s.writeln('0.37 0.42 0.52 rg');
        s.writeln('BT /F1 8.5 Tf $margin ${(y - 4).toStringAsFixed(1)} Td (${pdfEsc(table.subtitle)}) Tj ET');
        y -= 16;

        // Summary strip
        if (table.summary.isNotEmpty) {
          final summaryText = table.summary.join('   |   ');
          s.writeln('0.91 0.95 1.00 rg');
          s.writeln('$margin ${(y - 18).toStringAsFixed(1)} $usableW 18 re f');
          s.writeln('0.00 0.32 0.80 rg');
          s.writeln('BT /F2 8.5 Tf ${(margin + 8).toStringAsFixed(1)} ${(y - 12).toStringAsFixed(1)} Td (${pdfEsc(summaryText)}) Tj ET');
          y -= 24;
        }
      } else {
        s.writeln('0.37 0.42 0.52 rg');
        s.writeln('BT /F2 9 Tf $margin ${(y - 10).toStringAsFixed(1)} Td (${pdfEsc(table.title)} (cont.)) Tj ET');
        y -= 22;
      }

      // Table Header Row (Jira Blue)
      s.writeln('0.00 0.32 0.80 rg');
      s.writeln('$margin ${(y - headerH).toStringAsFixed(1)} $usableW $headerH re f');
      s.writeln('1 1 1 rg');
      var x = margin;
      for (var c = 0; c < table.headers.length; c++) {
        final label = clipText(table.headers[c], colW[c], 8.5);
        s.writeln('BT /F2 8.5 Tf ${(x + 4).toStringAsFixed(1)} ${(y - 14).toStringAsFixed(1)} Td (${pdfEsc(label)}) Tj ET');
        x += colW[c];
      }
      y -= headerH;

      // Data Rows
      final pageRows = pages[p];
      if (pageRows.isEmpty) {
        s.writeln('0.45 0.50 0.58 rg');
        s.writeln('BT /F1 9 Tf ${(margin + 6).toStringAsFixed(1)} ${(y - 16).toStringAsFixed(1)} Td (No tasks matching the current filters.) Tj ET');
      } else {
        for (var r = 0; r < pageRows.length; r++) {
          final row = pageRows[r];
          if (r.isOdd) {
            s.writeln('0.96 0.97 0.99 rg');
            s.writeln('$margin ${(y - rowH).toStringAsFixed(1)} $usableW $rowH re f');
          }
          // Bottom hairline border
          s.writeln('0.88 0.91 0.94 RG 0.5 w');
          s.writeln('$margin ${(y - rowH).toStringAsFixed(1)} m ${(margin + usableW).toStringAsFixed(1)} ${(y - rowH).toStringAsFixed(1)} l S');

          s.writeln('0.09 0.17 0.30 rg');
          x = margin;
          for (var c = 0; c < table.headers.length; c++) {
            final raw = c < row.length ? row[c] : '';
            final cell = clipText(raw, colW[c], 8.0);
            final font = c == 0 ? '/F2' : '/F1';
            s.writeln('BT $font 8 Tf ${(x + 4).toStringAsFixed(1)} ${(y - 13).toStringAsFixed(1)} Td (${pdfEsc(cell)}) Tj ET');
            x += colW[c];
          }
          y -= rowH;
        }
      }

      // Footer page number
      s.writeln('0.48 0.53 0.60 rg');
      s.writeln('BT /F1 8 Tf $margin $footerY Td (WorkOps Report) Tj ET');
      final pageLabel = 'Page ${p + 1} of ${pages.length}';
      s.writeln('BT /F1 8 Tf ${(pageW - margin - 54).toStringAsFixed(1)} $footerY Td (${pdfEsc(pageLabel)}) Tj ET');

      contentStreams.add(s.toString());
    }

    return _assemblePdf(
      contentStreams: contentStreams,
      pageW: pageW,
      pageH: pageH,
    );
  }

  static Uint8List _assemblePdf({
    required List<String> contentStreams,
    required double pageW,
    required double pageH,
  }) {
    // Object numbering:
    // 1: Catalog
    // 2: Pages
    // 3: Font F1 (Helvetica)
    // 4: Font F2 (Helvetica-Bold)
    // For each page i (0..N-1):
    //   Page obj = 5 + i*2
    //   Content obj = 6 + i*2
    final objects = <String>[];
    final pageRefs = <String>[];
    for (var i = 0; i < contentStreams.length; i++) {
      pageRefs.add('${5 + i * 2} 0 R');
    }

    objects.add('<< /Type /Catalog /Pages 2 0 R >>');
    objects.add(
        '<< /Type /Pages /Kids [${pageRefs.join(' ')}] /Count ${contentStreams.length} >>');
    objects.add(
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>');
    objects.add(
        '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>');

    for (var i = 0; i < contentStreams.length; i++) {
      final streamBytes = latin1.encode(contentStreams[i]);
      final contentObjId = 6 + i * 2;
      objects.add(
        '<< /Type /Page /Parent 2 0 R '
        '/MediaBox [0 0 ${pageW.toStringAsFixed(0)} ${pageH.toStringAsFixed(0)}] '
        '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> '
        '/Contents $contentObjId 0 R >>',
      );
      objects.add(
        '<< /Length ${streamBytes.length} >>\nstream\n${contentStreams[i]}endstream',
      );
    }

    final out = BytesBuilder();
    out.add(latin1.encode('%PDF-1.4\n'));
    final offsets = <int>[0];
    for (var i = 0; i < objects.length; i++) {
      offsets.add(out.length);
      out.add(latin1.encode('${i + 1} 0 obj\n${objects[i]}\nendobj\n'));
    }

    final xrefPos = out.length;
    out.add(latin1.encode('xref\n0 ${objects.length + 1}\n'));
    out.add(latin1.encode('0000000000 65535 f \n'));
    for (var i = 1; i <= objects.length; i++) {
      out.add(latin1.encode(
          '${offsets[i].toString().padLeft(10, '0')} 00000 n \n'));
    }
    out.add(latin1.encode(
      'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n'
      'startxref\n$xrefPos\n%%EOF',
    ));
    return out.toBytes();
  }

  // ---------------------------------------------------------------------------
  // Minimal STORED ZIP writer (CRC32 + local headers + central directory)
  // ---------------------------------------------------------------------------
  static Uint8List _buildStoredZip(Map<String, List<int>> files) {
    final out = BytesBuilder();
    final central = BytesBuilder();
    var entryCount = 0;

    void writeU16(BytesBuilder b, int v) =>
        b.add([v & 0xFF, (v >> 8) & 0xFF]);
    void writeU32(BytesBuilder b, int v) => b.add([
          v & 0xFF,
          (v >> 8) & 0xFF,
          (v >> 16) & 0xFF,
          (v >> 24) & 0xFF,
        ]);

    for (final entry in files.entries) {
      final nameBytes = utf8.encode(entry.key);
      final data = entry.value;
      final crc = _crc32(data);
      final offset = out.length;

      // Local file header
      writeU32(out, 0x04034b50);
      writeU16(out, 20); // version needed
      writeU16(out, 0); // flags
      writeU16(out, 0); // method 0 = STORED
      writeU16(out, 0); // mod time
      writeU16(out, 0); // mod date
      writeU32(out, crc);
      writeU32(out, data.length);
      writeU32(out, data.length);
      writeU16(out, nameBytes.length);
      writeU16(out, 0); // extra length
      out.add(nameBytes);
      out.add(data);

      // Central directory header
      writeU32(central, 0x02014b50);
      writeU16(central, 20); // version made by
      writeU16(central, 20); // version needed
      writeU16(central, 0); // flags
      writeU16(central, 0); // method = STORED
      writeU16(central, 0);
      writeU16(central, 0);
      writeU32(central, crc);
      writeU32(central, data.length);
      writeU32(central, data.length);
      writeU16(central, nameBytes.length);
      writeU16(central, 0);
      writeU16(central, 0);
      writeU16(central, 0);
      writeU16(central, 0);
      writeU32(central, 0);
      writeU32(central, offset);
      central.add(nameBytes);

      entryCount++;
    }

    final centralOffset = out.length;
    final centralBytes = central.toBytes();
    out.add(centralBytes);

    // End of central directory record
    writeU32(out, 0x06054b50);
    writeU16(out, 0);
    writeU16(out, 0);
    writeU16(out, entryCount);
    writeU16(out, entryCount);
    writeU32(out, centralBytes.length);
    writeU32(out, centralOffset);
    writeU16(out, 0);

    return out.toBytes();
  }

  static int _crc32(List<int> data) {
    var crc = 0xFFFFFFFF;
    for (final b in data) {
      crc ^= b;
      for (var i = 0; i < 8; i++) {
        if ((crc & 1) != 0) {
          crc = (crc >>> 1) ^ 0xEDB88320;
        } else {
          crc >>>= 1;
        }
      }
    }
    return crc ^ 0xFFFFFFFF;
  }
}
