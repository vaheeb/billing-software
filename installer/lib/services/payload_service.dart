import 'dart:async';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;

/// Extracts the bundled `assets/payload/app_payload.zip` (the built main
/// app) into the install root. Reports incremental progress so the
/// progress bar advances in real time during the unzip.
class PayloadService {
  static const _assetPath = 'assets/payload/app_payload.zip';

  /// Reads the asset bundle, decodes the zip and writes every entry to
  /// [targetDir]. Calls [onProgress] with a 0..1 fraction after each file.
  Future<void> extract(
    String targetDir, {
    void Function(double fraction, String currentFile)? onProgress,
  }) async {
    // Make sure the target directory exists, fresh.
    final dir = Directory(targetDir);
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }

    // Load the asset blob into memory. Flutter caches it under the hood.
    final byteData = await rootBundle.load(_assetPath);
    final bytes = byteData.buffer.asUint8List();

    final archive = ZipDecoder().decodeBytes(bytes);
    final total = archive.files.where((f) => f.isFile).length;
    var done = 0;

    for (final entry in archive.files) {
      final outPath = p.join(targetDir, entry.name);
      if (!entry.isFile) {
        await Directory(outPath).create(recursive: true);
        continue;
      }
      final outFile = File(outPath);
      await outFile.parent.create(recursive: true);
      await outFile.writeAsBytes(entry.content as List<int>, flush: true);
      done++;
      onProgress?.call(done / total, entry.name);
      // Yield to the event loop so the UI keeps animating.
      if (done % 12 == 0) await Future<void>.delayed(Duration.zero);
    }
  }
}
