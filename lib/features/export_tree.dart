import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:archive/archive.dart' show getCrc32;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import '../core/ui.dart';
import 'bracket.dart';

class _Bytes implements Sink<List<int>> {
  final data = BytesBuilder(copy: false);
  @override
  void add(List<int> bytes) => data.add(bytes);
  @override
  void close() {}
}

Uint8List _int(int n) => (ByteData(4)..setUint32(0, n)).buffer.asUint8List();
void _chunk(BytesBuilder out, String name, Uint8List content) {
  final type = name.codeUnits;
  out
    ..add(_int(content.length))
    ..add(type)
    ..add(content)
    ..add(_int(getCrc32(content, getCrc32(type))));
}

/// Rasterize in horizontal strips so tall draws never require a full-canvas GPU texture.
Future<Uint8List> bracketBytes(Tree tree, String format) async {
  final zoom = tree.size.height > 12000 ? 1.0 : 2.0;
  final w = (tree.size.width * zoom).ceil(),
      h = (tree.size.height * zoom).ceil();
  final pdf = format == 'pdf';
  final buffer = _Bytes();
  final compressor = ZLibCodec(level: 4).encoder.startChunkedConversion(buffer);
  final images = <pw.Widget>[];
  final unit = min(.5, 14000 / h);
  final doc = pw.Document();
  final stride = w * 4;
  for (int y = 0; y < h; y += 768) {
    final rows = min(h - y, 768);
    final recorder = ui.PictureRecorder();
    final canvas =
        Canvas(recorder, Rect.fromLTWH(0, 0, w.toDouble(), rows.toDouble()))
          ..translate(0, -y.toDouble())
          ..scale(zoom);
    tree.paint(canvas, tree.size);
    final picture = recorder.endRecording();
    final image = await picture.toImage(w, rows);
    picture.dispose();
    final data = await image.toByteData(
      format: pdf ? ui.ImageByteFormat.png : ui.ImageByteFormat.rawRgba,
    );
    image.dispose();
    final bytes = data!.buffer.asUint8List();
    if (pdf) {
      images.add(
        pw.Positioned(
          top: y * unit,
          left: 0,
          child: pw.Image(
            pw.MemoryImage(bytes),
            width: w * unit,
            height: rows * unit,
            fit: pw.BoxFit.fill,
          ),
        ),
      );
    } else {
      final strip = Uint8List((stride + 1) * rows);
      for (int j = 0; j < rows; j++) {
        final start = j * (stride + 1) + 1;
        strip.setRange(start, start + stride, bytes, j * stride);
      }
      compressor.add(strip);
    }
  }
  compressor.close();
  if (pdf) {
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(w * unit, h * unit),
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.SizedBox(
          width: w * unit,
          height: h * unit,
          child: pw.Stack(children: images),
        ),
      ),
    );
    return doc.save();
  }
  final png = BytesBuilder(copy: false)..add([137, 80, 78, 71, 13, 10, 26, 10]);
  _chunk(
    png,
    'IHDR',
    Uint8List.fromList([..._int(w), ..._int(h), 8, 6, 0, 0, 0]),
  );
  _chunk(png, 'IDAT', buffer.data.takeBytes());
  _chunk(png, 'IEND', Uint8List(0));
  return png.takeBytes();
}

Future<void> exportTree(BuildContext context, Tree tree) async {
  final pick = await showModalBottomSheet<(String, bool)>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final format in ['png', 'pdf'])
              for (final share in [false, if (Platform.isAndroid) true])
                ListTile(
                  leading: Icon(share ? Icons.share : Icons.save_alt),
                  title: Text(
                    '${share ? 'اشتراک‌گذاری' : 'ذخیره'} ${format.toUpperCase()}',
                  ),
                  onTap: () => Navigator.pop(ctx, (format, share)),
                ),
          ],
        ),
      ),
    ),
  );
  if (pick == null || !context.mounted) return;
  final (format, share) = pick;
  final name = 'Arena-${uid()}.$format';
  final nav = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator()),
    ),
  );
  try {
    final bytes = await bracketBytes(tree, format);
    if (share) {
      final dir = await Directory(
        '${(await getTemporaryDirectory()).path}/brackets',
      ).create(recursive: true);
      await File('${dir.path}/$name').writeAsBytes(bytes, flush: true);
      await const MethodChannel('arena/export').invokeMethod('share', name);
    } else if (await FilePicker.platform.saveFile(
          fileName: name,
          bytes: bytes,
        ) !=
        null) {
      toast('برکت ذخیره شد');
    }
  } catch (e) {
    toast('خروجی برکت انجام نشد');
  } finally {
    if (nav.mounted) nav.pop();
  }
}
