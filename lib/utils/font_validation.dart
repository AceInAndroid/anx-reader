import 'dart:io';

/// Checks the SFNT directory and name records before a file is exposed to the
/// reader's font list. Extension checks are handled by the upload endpoint.
Future<bool> isUsableFont(File file) async {
  final input = await file.open();
  try {
    final length = await input.length();
    if (length < 12) return false;
    final header = await input.read(12);
    final signature = String.fromCharCodes(header.take(4));
    final isTrueType =
        header[0] == 0 && header[1] == 1 && header[2] == 0 && header[3] == 0 ||
            signature == 'true';
    if (!isTrueType && signature != 'OTTO') {
      return false;
    }

    int u16(List<int> b, int offset) => (b[offset] << 8) | b[offset + 1];
    int u32(List<int> b, int offset) =>
        (b[offset] << 24) |
        (b[offset + 1] << 16) |
        (b[offset + 2] << 8) |
        b[offset + 3];
    bool inside(int offset, int size) =>
        offset >= 0 && size >= 0 && offset <= length && size <= length - offset;

    final numTables = u16(header, 4);
    if (numTables == 0 || !inside(12, numTables * 16)) return false;
    final directory = await input.read(numTables * 16);
    if (directory.length != numTables * 16) return false;
    int? nameOffset;
    int? nameSize;
    final tables = <String, int>{};
    for (var i = 0; i < numTables; i++) {
      final entry = i * 16;
      final offset = u32(directory, entry + 8);
      final size = u32(directory, entry + 12);
      if (!inside(offset, size)) return false;
      final tag = String.fromCharCodes(directory.sublist(entry, entry + 4));
      if (size > 0) tables[tag] = size;
      if (tag == 'name') {
        nameOffset = offset;
        nameSize = size;
      }
    }
    // An SFNT name table alone is not a renderable font.
    if ((tables['cmap'] ?? 0) < 4 ||
        (tables['head'] ?? 0) < 54 ||
        (tables['hhea'] ?? 0) < 36 ||
        (tables['hmtx'] ?? 0) < 4 ||
        (tables['maxp'] ?? 0) < 6 ||
        (isTrueType
            ? !tables.containsKey('glyf')
            : !tables.containsKey('CFF ') && !tables.containsKey('CFF2'))) {
      return false;
    }
    if (nameOffset == null || nameSize == null || nameSize < 6) {
      return false;
    }
    await input.setPosition(nameOffset);
    final nameHeader = await input.read(6);
    if (nameHeader.length != 6 || u16(nameHeader, 0) > 1) {
      return false;
    }
    final count = u16(nameHeader, 2);
    final stringsStart = u16(nameHeader, 4);
    if (count == 0 ||
        stringsStart < 6 + count * 12 ||
        6 + count * 12 > nameSize ||
        stringsStart > nameSize) {
      return false;
    }
    final records = await input.read(count * 12);
    if (records.length != count * 12) {
      return false;
    }
    var hasFamilyName = false;
    for (var i = 0; i < count; i++) {
      final entry = i * 12;
      final stringLength = u16(records, entry + 8);
      final stringOffset = u16(records, entry + 10);
      if (stringsStart + stringOffset + stringLength > nameSize) {
        return false;
      }
      if (u16(records, entry + 6) == 1 && stringLength > 0) {
        if (u16(records, entry) == 3 && stringLength.isOdd) {
          return false;
        }
        hasFamilyName = true;
      }
    }
    return hasFamilyName;
  } on FileSystemException {
    return false;
  } finally {
    await input.close();
  }
}
