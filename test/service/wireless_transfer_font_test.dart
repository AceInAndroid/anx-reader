import 'dart:convert';
import 'dart:io';

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/service/wireless_transfer_server.dart';
import 'package:anx_reader/service/book_player/book_player_server.dart';
import 'package:anx_reader/utils/get_path/get_base_path.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory sandbox;
  late WirelessTransferServer server;
  late HttpClient client;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    sandbox = await Directory.systemTemp.createTemp('anx-font-upload-');
    documentPath = sandbox.path;
    server = WirelessTransferServer();
    expect(await server.start(portOverride: 0), isTrue);
    client = HttpClient();
  });

  tearDown(() async {
    client.close(force: true);
    await server.stop();
    await sandbox.delete(recursive: true);
  });

  Future<(int, Map<String, dynamic>)> upload(
      String path, String name, List<int> bytes) async {
    final request =
        await client.postUrl(Uri.parse('http://127.0.0.1:${server.port}$path'));
    request.headers.set('X-File-Name', Uri.encodeComponent(name));
    request.contentLength = bytes.length;
    request.add(bytes);
    final response = await request.close();
    return (
      response.statusCode,
      jsonDecode(await utf8.decoder.bind(response).join())
          as Map<String, dynamic>
    );
  }

  test('uploads a font into the font directory without creating a book',
      () async {
    final original =
        await File('assets/fonts/SourceHanSerifSC-Regular.otf').readAsBytes();
    final revision = server.fontUploadRevision.value;
    final (code, body) = await upload('/upload-font', '测试字体.otf', original);
    expect(code, 200);
    expect((body['results'] as List).first['success'], true);
    expect(await File('${getFontDir().path}/测试字体.otf').readAsBytes(), original);
    expect(server.fontUploadRevision.value, revision + 1);
    expect(await getFileDir().exists(), false);
  });

  test('rejects renamed invalid fonts, unsupported types and duplicates',
      () async {
    final (invalidCode, invalid) =
        await upload('/upload-font', 'fake.ttf', List.filled(16, 42));
    expect(invalidCode, 400);
    expect((invalid['results'] as List).first['success'], false);
    expect(await File('${getFontDir().path}/fake.ttf').exists(), false);

    final (unsupportedCode, _) =
        await upload('/upload-font', 'book.epub', [1, 2, 3]);
    expect(unsupportedCode, 400);

    final original =
        await File('assets/fonts/SourceHanSerifSC-Regular.otf').readAsBytes();
    expect((await upload('/upload-font', 'duplicate.otf', original)).$1, 200);
    expect((await upload('/upload-font', 'duplicate.otf', original)).$1, 400);
    expect(await File('${getFontDir().path}/duplicate.otf').readAsBytes(),
        original);
  });

  test('concurrent uploads use distinct temporary files', () async {
    final original =
        await File('assets/fonts/SourceHanSerifSC-Regular.otf').readAsBytes();
    final results = await Future.wait([
      upload('/upload-font', 'first.otf', original),
      upload('/upload-font', 'second.otf', original),
    ]);
    expect(results.map((r) => r.$1), everyElement(200));
    expect(
        await File('${getFontDir().path}/first.otf').readAsBytes(), original);
    expect(
        await File('${getFontDir().path}/second.otf').readAsBytes(), original);
  });

  test('concurrent uploads of one name do not overwrite each other', () async {
    final original =
        await File('assets/fonts/SourceHanSerifSC-Regular.otf').readAsBytes();
    final results = await Future.wait([
      upload('/upload-font', 'shared.otf', original),
      upload('/upload-font', 'shared.otf', original),
    ]);
    expect(results.map((r) => r.$1).toSet(), {200, 400});
    expect(
        await File('${getFontDir().path}/shared.otf').readAsBytes(), original);
  });

  test('font URLs with spaces, percent and Chinese characters load correctly',
      () async {
    final original =
        await File('assets/fonts/SourceHanSerifSC-Regular.otf').readAsBytes();
    final name = '测试 A%20.otf';
    expect((await upload('/upload-font', name, original)).$1, 200);
    final reader = Server();
    await reader.start();
    try {
      final request = await client.getUrl(Uri.parse(
          'http://127.0.0.1:${reader.port}/fonts/${Uri.encodeComponent(name)}'));
      final response = await request.close();
      expect(response.statusCode, 200);
      expect(await response.fold<List<int>>([], (b, chunk) => b..addAll(chunk)),
          original);
    } finally {
      await reader.stop();
    }
  });

  test('book endpoint still refuses fonts', () async {
    final (code, _) = await upload('/upload-file', 'font.ttf', [1, 2, 3]);
    expect(code, 400);
  });
}
