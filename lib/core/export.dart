import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart' show Database;

import '../main.dart';
import '../ui/widgets.dart';
import 'db.dart';
import 'format.dart';
import 'models.dart';
import 'repo.dart';
import 'repo_docs.dart';

Future<pw.Font> _loadFont(String asset) async {
  final data = await rootBundle.load(asset);
  return pw.Font.ttf(data);
}

String _safeFileName(String s) => s.replaceAll(RegExp(r'[^\w\u0600-\u06FF\- ]'), '_');

Future<Uint8List> buildReportPdf(ReportTable table, AppSettings settings) async {
  final base = await _loadFont('assets/fonts/Tajawal-Regular.ttf');
  final bold = await _loadFont('assets/fonts/Tajawal-Bold.ttf');
  final doc = pw.Document();
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      textDirection: pw.TextDirection.rtl,
      theme: pw.ThemeData.withFont(base: base, bold: bold),
      margin: const pw.EdgeInsets.all(24),
      header: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(settings.companyName,
                      style: pw.TextStyle(font: bold, fontSize: 14)),
                  if (settings.address.isNotEmpty)
                    pw.Text(settings.address, style: const pw.TextStyle(fontSize: 9)),
                  if (settings.phone.isNotEmpty)
                    pw.Text(settings.phone, style: const pw.TextStyle(fontSize: 9)),
                ],
              ),
              pw.Text('FOOD MASTER ERP', style: pw.TextStyle(font: bold, fontSize: 12)),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Divider(),
        ],
      ),
      footer: (ctx) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('تم الاستخراج ${fmtDateTimeAr(DateTime.now())}',
              style: const pw.TextStyle(fontSize: 8)),
          pw.Text('صفحة ${ctx.pageNumber} من ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8)),
        ],
      ),
      build: (ctx) => [
        pw.Text(table.title, style: pw.TextStyle(font: bold, fontSize: 16)),
        if (table.subtitle.isNotEmpty) pw.Text(table.subtitle, style: const pw.TextStyle(fontSize: 10)),
        pw.SizedBox(height: 10),
        pw.TableHelper.fromTextArray(
          headers: table.headers,
          data: table.rows,
          headerStyle: pw.TextStyle(font: bold, fontSize: 9, color: PdfColors.white),
          headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF172536)),
          cellStyle: const pw.TextStyle(fontSize: 8.5),
          cellAlignments: {
            for (var i = 0; i < table.headers.length; i++)
              i: table.numericColumns.contains(i)
                  ? pw.Alignment.centerLeft
                  : pw.Alignment.centerRight,
          },
          border: pw.TableBorder.all(color: const PdfColor.fromInt(0xFFE3E8EE), width: 0.5),
        ),
        if (table.totals != null) ...[
          pw.SizedBox(height: 8),
          pw.Container(
            padding: const pw.EdgeInsets.all(6),
            decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF1E6CE)),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: table.totals!
                  .where((t) => t.trim().isNotEmpty)
                  .map((t) => pw.Text(t, style: pw.TextStyle(font: bold, fontSize: 9)))
                  .toList(),
            ),
          ),
        ],
        pw.SizedBox(height: 10),
        pw.Text('العملة: ${settings.currency} - عدد السجلات: ${table.rows.length}',
            style: const pw.TextStyle(fontSize: 8)),
      ],
    ),
  );
  return doc.save();
}

Future<void> shareReportPdf(BuildContext context, ReportTable table, AppSettings settings) async {
  try {
    final bytes = await buildReportPdf(table, settings);
    await Printing.sharePdf(bytes: bytes, filename: '${_safeFileName(table.title)}.pdf');
  } catch (e) {
    if (context.mounted) toast(context, 'تعذر إنشاء PDF: $e', error: true);
  }
}

// ------------------------------------------------------------------- XLSX
String _xmlEscape(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _colName(int index) {
  var n = index + 1;
  var name = '';
  while (n > 0) {
    final rem = (n - 1) % 26;
    name = String.fromCharCode(65 + rem) + name;
    n = (n - 1) ~/ 26;
  }
  return name;
}

bool _isNumeric(String s) => double.tryParse(s.replaceAll(',', '')) != null && s.trim().isNotEmpty;

Uint8List buildReportXlsx(ReportTable table) {
  final rows = <List<String>>[
    [table.title],
    if (table.subtitle.isNotEmpty) [table.subtitle],
    [],
    table.headers,
    ...table.rows,
    if (table.totals != null) table.totals!,
  ];
  final sheet = StringBuffer();
  sheet.write(
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<sheetViews><sheetView rightToLeft="1" workbookViewId="0">'
    '<pane ySplit="4" topLeftCell="A5" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>'
    '<cols><col min="1" max="12" width="18" customWidth="1"/></cols><sheetData>',
  );
  for (var r = 0; r < rows.length; r++) {
    sheet.write('<row r="${r + 1}">');
    for (var c = 0; c < rows[r].length; c++) {
      final value = rows[r][c];
      if (value.isEmpty) continue;
      final ref = '${_colName(c)}${r + 1}';
      if (_isNumeric(value)) {
        sheet.write('<c r="$ref"><v>${value.replaceAll(',', '')}</v></c>');
      } else {
        sheet.write('<c r="$ref" t="inlineStr"><is><t>${_xmlEscape(value)}</t></is></c>');
      }
    }
    sheet.write('</row>');
  }
  sheet.write('</sheetData><autoFilter ref="A4:${_colName(table.headers.length - 1)}${rows.length}"/></worksheet>');

  final files = <String, String>{
    '[Content_Types].xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            '<Default Extension="xml" ContentType="application/xml"/>'
            '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
            '</Types>',
    '_rels/.rels':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
            '</Relationships>',
    'xl/workbook.xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
            'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            '<sheets><sheet name="${_xmlEscape(table.title.length > 28 ? table.title.substring(0, 28) : table.title)}" sheetId="1" r:id="rId1"/></sheets></workbook>',
    'xl/_rels/workbook.xml.rels':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
            '</Relationships>',
    'xl/worksheets/sheet1.xml': sheet.toString(),
  };
  final archive = Archive();
  files.forEach((name, content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  final zipped = ZipEncoder().encode(archive);
  return Uint8List.fromList(zipped);
}

Future<void> shareReportExcel(BuildContext context, ReportTable table, AppSettings settings) async {
  try {
    final bytes = buildReportXlsx(table);
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, '${_safeFileName(table.title)}.xlsx'));
    await file.writeAsBytes(bytes);
    await Share.shareXFiles([XFile(file.path)], subject: table.title);
  } catch (e) {
    if (context.mounted) toast(context, 'تعذر إنشاء ملف Excel: $e', error: true);
  }
}

// ---------------------------------------------------------------- invoice
Future<void> shareDocumentPdf(BuildContext context, int documentId) async {
  final repo = AppScope.repoOf(context);
  final settings = AppScope.of(context).settings;
  final doc = await repo.document(documentId);
  if (doc == null) return;
  final items = await repo.documentItems(documentId);
  final base = await _loadFont('assets/fonts/Tajawal-Regular.ttf');
  final bold = await _loadFont('assets/fonts/Tajawal-Bold.ttf');
  final pdf = pw.Document();
  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      textDirection: pw.TextDirection.rtl,
      theme: pw.ThemeData.withFont(base: base, bold: bold),
      margin: const pw.EdgeInsets.all(26),
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(settings.companyName, style: pw.TextStyle(font: bold, fontSize: 15)),
                  if (settings.address.isNotEmpty) pw.Text(settings.address),
                  if (settings.phone.isNotEmpty) pw.Text(settings.phone),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(doc.type.label, style: pw.TextStyle(font: bold, fontSize: 16)),
                  pw.Text(doc.docNo),
                  pw.Text(fmtDate(doc.docDate)),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Divider(),
          pw.SizedBox(height: 6),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('${doc.partyType == 'supplier' ? 'المورد' : 'العميل'}: ${doc.partyName}'),
              pw.Text('المخزن: ${doc.warehouseName}'),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.TableHelper.fromTextArray(
            headers: const ['الصنف', 'الوحدة', 'الكمية', 'السعر', 'الخصم', 'الضريبة', 'الإجمالي'],
            data: items
                .map((i) => [
                      i.productName,
                      i.unitName,
                      fmtQty(i.qty),
                      fmtMoney(i.unitPrice),
                      fmtMoney(i.discountAmount),
                      fmtMoney(i.taxAmount),
                      fmtMoney(i.lineTotal),
                    ])
                .toList(),
            headerStyle: pw.TextStyle(font: bold, fontSize: 9, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF172536)),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            border: pw.TableBorder.all(color: const PdfColor.fromInt(0xFFE3E8EE), width: 0.5),
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            alignment: pw.Alignment.centerLeft,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('الإجمالي قبل الخصم: ${fmtMoney(doc.subtotal)}'),
                pw.Text('الخصم: ${fmtMoney(doc.discountTotal)}'),
                pw.Text('الضريبة: ${fmtMoney(doc.taxTotal)}'),
                pw.Text('الصافي: ${fmtMoney(doc.grandTotal)}',
                    style: pw.TextStyle(font: bold, fontSize: 12)),
                pw.Text('المدفوع: ${fmtMoney(doc.paidTotal)}'),
                pw.Text('المتبقي: ${fmtMoney(doc.remaining)}',
                    style: pw.TextStyle(font: bold, fontSize: 11)),
              ],
            ),
          ),
          pw.Spacer(),
          pw.Divider(),
          pw.Text('العملة: ${settings.currency} - FOOD MASTER ERP',
              style: const pw.TextStyle(fontSize: 8)),
        ],
      ),
    ),
  );
  final bytes = await pdf.save();
  await Printing.sharePdf(bytes: bytes, filename: '${_safeFileName(doc.docNo)}.pdf');
}

// ---------------------------------------------------------------- backup
Future<String> backupDatabase(Repo repo, AppSettings settings) async {
  final dir = await getApplicationDocumentsDirectory();
  final backupDir = Directory(p.join(dir.path, 'backups'));
  if (!backupDir.existsSync()) backupDir.createSync(recursive: true);
  final stamp = DateTime.now()
      .toIso8601String()
      .replaceAll(':', '-')
      .split('.')
      .first;
  final target = p.join(backupDir.path, 'food_master_$stamp.db');
  // Force a checkpoint so the file on disk holds every committed row.
  await repo.db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
  final source = repo.db.path;
  final file = File(source);
  if (file.existsSync()) {
    await file.copy(target);
  }
  final size = File(target).existsSync() ? File(target).lengthSync() : 0;
  await repo.db.insert('app_backups', {
    'backup_date': DateTime.now().toIso8601String(),
    'file_path': target,
    'file_size': size,
    'status': 'ok',
    'notes': 'backup',
  });
  return target;
}

Future<void> shareBackup(BuildContext context, String path) async {
  await Share.shareXFiles([XFile(path)], subject: 'نسخة احتياطية FOOD MASTER');
}

/// Replaces the live database with the file at [sourcePath].
///
/// [safetyBackupPath] must be a copy of the current data taken just before the
/// call. It is used to roll back when the chosen file turns out to be unusable,
/// so a wrong pick can never destroy the user's data.
Future<void> restoreDatabase(
  Repo repo,
  String sourcePath, {
  required String safetyBackupPath,
}) async {
  final dbPath = repo.db.path;
  final source = File(sourcePath);
  if (!source.existsSync()) {
    throw const ValidationException('ملف النسخة غير موجود');
  }
  if (await _sqliteHeader(source) != 'SQLite format 3\u0000') {
    throw const ValidationException('الملف المختار ليس نسخة احتياطية صالحة');
  }
  await repo.db.close();
  await source.copy(dbPath);
  for (final suffix in <String>['-wal', '-shm']) {
    final f = File('$dbPath$suffix');
    if (f.existsSync()) f.deleteSync();
  }

  var usable = false;
  Database? check;
  try {
    check = await Db.openFile(dbPath);
    final rows = await check.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name IN ('settings','products','documents','warehouses')",
    );
    usable = rows.length == 4;
  } catch (_) {
    usable = false;
  } finally {
    try {
      await check?.close();
    } catch (_) {}
  }

  if (!usable) {
    await File(safetyBackupPath).copy(dbPath);
    throw const ValidationException(
      'النسخة المختارة غير صالحة، تم الرجوع لبياناتك السابقة',
    );
  }
}

Future<String> _sqliteHeader(File file) async {
  final raf = await file.open();
  try {
    final bytes = await raf.read(16);
    return String.fromCharCodes(bytes);
  } finally {
    await raf.close();
  }
}
