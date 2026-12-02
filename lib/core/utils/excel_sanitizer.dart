import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';

/// Sanitizes `.xlsx` bytes in memory to work around `package:excel` throwing
/// `custom numFmtId starts at 164` when `xl/styles.xml` declares `<numFmt>`
/// entries with `numFmtId < 164`.
Uint8List sanitizeExcelBytes(Uint8List bytes) {
  try {
    final archive = ZipDecoder().decodeBytes(bytes);
    bool modified = false;
    final newArchive = Archive();

    for (final file in archive) {
      if (file.name == 'xl/styles.xml' && file.isFile) {
        String content = utf8.decode(
          file.content as List<int>,
          allowMalformed: true,
        );

        final numFmtsSectionRegex = RegExp(
          r'<numFmts\b[^>]*>[\s\S]*?</numFmts>',
        );
        final sectionMatch = numFmtsSectionRegex.firstMatch(content);

        if (sectionMatch != null) {
          final section = sectionMatch.group(0)!;
          final idRegex = RegExp(r'numFmtId="(\d+)"');

          int maxUsedId = 163;
          final List<int> invalidIds = [];

          for (final m in idRegex.allMatches(section)) {
            final id = int.tryParse(m.group(1)!);
            if (id == null) continue;
            if (id > maxUsedId) {
              maxUsedId = id;
            }
            if (id < 164 && !invalidIds.contains(id)) {
              invalidIds.add(id);
            }
          }

          if (invalidIds.isNotEmpty) {
            final Map<int, int> remapping = {};
            int nextId = maxUsedId + 1;
            for (final oldId in invalidIds) {
              remapping[oldId] = nextId++;
            }

            for (final entry in remapping.entries) {
              content = content.replaceAll(
                'numFmtId="${entry.key}"',
                'numFmtId="${entry.value}"',
              );
            }

            final newBytes = Uint8List.fromList(utf8.encode(content));
            newArchive.addFile(
              ArchiveFile(file.name, newBytes.length, newBytes),
            );
            modified = true;
            continue;
          }
        }
      }
      newArchive.addFile(file);
    }

    if (modified) {
      final encoded = ZipEncoder().encode(newArchive);
      if (encoded != null) {
        return Uint8List.fromList(encoded);
      }
    }
  } catch (_) {}
  return bytes;
}
