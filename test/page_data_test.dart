import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muso_copilot/src/data/page_data.dart';

void main() {
  test('a page keeps the JSON it loaded and hands it over shrunk, secrets hidden', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) {
      final history = {
        'data': {
          'items': [
            for (var i = 0; i < 40; i++) {'date': '2026-12-0${i % 9 + 1}', 'action': 'call $i', 'note': null},
          ],
        },
        'accessToken': 'abc',
      };
      r.response.headers.contentType = ContentType.json;
      r.response.write(r.uri.path == '/img' ? 'not json' : jsonEncode(history));
      r.response.close();
    });
    final page = Object();
    PageData.currentPage = () => page;
    PageData.visiblePages = () => [page];
    await HttpOverrides.runWithHttpOverrides(() async {
      final dio = Dio();
      final got = await dio.get<Map<String, dynamic>>('http://127.0.0.1:${server.port}/lead/12/history?page=1');
      expect((got.data!['data']['items'] as List).length, 40);
    }, PageData(null));
    await server.close();

    final loaded = PageData.current.single;
    expect(loaded.summary['source'], 'GET /lead/12/history?page=1');
    expect(loaded.summary['items'], 40);
    expect(loaded.summary['fields'], ['date', 'action', 'note']);
    final sent = jsonEncode(shrink(loaded.json));
    expect(sent, contains('"accessToken":"(hidden)"'));
    expect(sent, isNot(contains('note')));
    expect(PageData.byId(loaded.id), same(loaded));
  });

  test('big lists are cut down to fit, saying how many were left out', () {
    final big = [for (var i = 0; i < 5000; i++) {'name': 'lead $i', 'about': 'x' * 400}];
    final out = shrink(big) as List;
    expect(jsonEncode(out).length, lessThanOrEqualTo(32000));
    expect(out.last, startsWith('(+'));
    expect((out.first as Map)['about'], hasLength(301));
  });
}
