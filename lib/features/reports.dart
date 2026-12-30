import 'dart:convert';
import 'dart:ui' as ui;
import 'dart:typed_data';
import 'dart:math';
import 'package:archive/archive.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:file_picker/file_picker.dart';
import '../core/ui.dart';
import 'bracket.dart';

typedef Rows = List<List<dynamic>>;
Uint8List workbook(Rows rows) {
  final archive = Archive();
  void add(String path, String body) => archive.addFile(
    ArchiveFile.string(path, '<?xml version="1.0" encoding="UTF-8"?>$body'),
  );
  const office =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const rel = 'http://schemas.openxmlformats.org/package/2006/relationships';
  add(
    '[Content_Types].xml',
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>',
  );
  add(
    '_rels/.rels',
    '<Relationships xmlns="$rel"><Relationship Id="rId1" Type="$office/officeDocument" Target="xl/workbook.xml"/></Relationships>',
  );
  add(
    'xl/workbook.xml',
    '<workbook xmlns="$main" xmlns:r="$office"><sheets><sheet name="گزارش" sheetId="1" r:id="rId1"/></sheets></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '<Relationships xmlns="$rel"><Relationship Id="rId1" Type="$office/worksheet" Target="worksheets/sheet1.xml"/></Relationships>',
  );
  final xml = StringBuffer(
    '<worksheet xmlns="$main"><sheetViews><sheetView workbookViewId="0" rightToLeft="1"/></sheetViews><cols><col min="1" max="12" width="32" customWidth="1"/></cols><sheetData>',
  );
  for (final row in rows) {
    xml.write('<row>');
    for (final v in row) {
      xml.write(
        v is int
            ? '<c t="n"><v>$v</v></c>'
            : '<c t="inlineStr"><is><t>${htmlEscape.convert('$v')}</t></is></c>',
      );
    }
    xml.write('</row>');
  }
  add('xl/worksheets/sheet1.xml', '$xml</sheetData></worksheet>');
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Future<Uint8List> render(
  String title,
  Rows lines, {
  Tree? tree,
  double top = 0,
  double? height,
}) async {
  final rec = ui.PictureRecorder(),
      size = tree?.size ?? Size(850, 84.0 + lines.length * 42);
  final h = height ?? size.height;
  final scale = min(2.0, min(7600 / h, 5000 / size.width));
  final canvas = Canvas(rec)
    ..scale(scale)
    ..drawColor(ink, BlendMode.src)
    ..translate(0, -top);
  if (tree != null) {
    tree.paint(canvas, size);
  } else {
    paintLine(
      canvas,
      title,
      const Offset(22, 16),
      size.width - 44,
      style(23, green),
    );
    for (int i = 0; i < lines.length; i++) {
      final y = 66.0 + i * 42;
      canvas.drawRect(
        Rect.fromLTWH(14, y, size.width - 28, 40),
        Paint()..color = i.isEven ? panel : ink,
      );
      paintLine(
        canvas,
        fa(lines[i].join('    •    ')),
        Offset(24, y + 6),
        size.width - 48,
        style(14),
      );
    }
  }
  final picture = rec.endRecording();
  final image = await picture.toImage(
    (size.width * scale).ceil(),
    (h * scale).ceil(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}

Future<Uint8List> report(
  String type,
  String title,
  Rows rows, {
  Tree? tree,
}) async {
  if (type == 'xlsx') {
    return workbook([
      [title],
      ...rows,
    ]);
  }
  if (type == 'png') return render(title, rows, tree: tree);
  final doc = pw.Document();
  void page(Uint8List bytes) {
    final image = pw.MemoryImage(bytes);
    doc.addPage(
      pw.Page(
        pageFormat: image.width! > image.height!
            ? PdfPageFormat.a4.landscape
            : PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(14),
        build: (_) => pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
      ),
    );
  }

  if (tree != null) {
    for (double y = 0; y < tree.size.height; y += 1080) {
      page(
        await render(
          title,
          [],
          tree: tree,
          top: y,
          height: min(1080, tree.size.height - y),
        ),
      );
    }
  }
  for (int i = 0; i < rows.length; i += 25) {
    page(await render(title, rows.sublist(i, min(i + 25, rows.length))));
  }
  return doc.save();
}

Future<void> exportReport(
  BuildContext context,
  String title,
  Rows rows, {
  Tree? tree,
}) async {
  final type = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final t in ['pdf', 'xlsx', 'png'])
            ListTile(
              leading: const Icon(Icons.file_download),
              onTap: () => Navigator.pop(ctx, t),
              title: Text(
                t == 'png' && tree != null
                    ? 'تصویر جدول انتخابی'
                    : t.toUpperCase(),
              ),
            ),
        ],
      ),
    ),
  );
  if (type == null) return;
  try {
    final bytes = await report(type, title, rows, tree: tree);
    final path = await FilePicker.platform.saveFile(
      fileName: 'Zero-${uid()}.$type',
      bytes: bytes,
    );
    if (path != null) toast('گزارش ذخیره شد');
  } catch (_) {
    toast('ذخیره گزارش انجام نشد');
  }
}
