import 'dart:io';

import 'package:anx_reader/utils/font_validation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('accepts a real OTF font', () async {
    expect(
        await isUsableFont(File('assets/fonts/SourceHanSerifSC-Regular.otf')),
        isTrue);
  });

  test('accepts a real TTF font', () async {
    final ttf = File('/System/Library/Fonts/Symbol.ttf');
    if (Platform.isMacOS && await ttf.exists()) {
      expect(await isUsableFont(ttf), isTrue);
    }
  });

  test('rejects a renamed file and an SFNT without a valid name table',
      () async {
    final dir = await Directory.systemTemp.createTemp('font-validation-');
    try {
      final fake = File('${dir.path}/fake.otf');
      await fake.writeAsBytes(List.filled(32, 42));
      expect(await isUsableFont(fake), isFalse);
      // OTF header, one "name" table whose bytes contain no family records.
      final bytes = List<int>.filled(40, 0);
      bytes.setRange(0, 4, 'OTTO'.codeUnits);
      bytes[5] = 1;
      bytes.setRange(12, 16, 'name'.codeUnits);
      bytes[23] = 28; // name table offset
      bytes[27] = 6; // name table length
      await fake.writeAsBytes(bytes);
      expect(await isUsableFont(fake), isFalse);
      // A corrupt SFNT table offset cannot be accepted either.
      bytes[23] = 255;
      await fake.writeAsBytes(bytes);
      expect(await isUsableFont(fake), isFalse);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
