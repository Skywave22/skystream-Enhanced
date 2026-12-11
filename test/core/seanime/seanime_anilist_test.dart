/// AniList as Seanime extensions see it: every installed extension shows
/// the same rows and answers the same searches, so AniList is asked once.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/seanime/seanime_anilist.dart';

class _AniListFake implements HttpClientAdapter {
  final List<Map<String, dynamic>> asked = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked.add(Map<String, dynamic>.from(options.data as Map));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return ResponseBody.fromString(
      jsonEncode({
        'data': {
          'Page': {
            'pageInfo': {'hasNextPage': false},
            'media': [
              {
                'id': 154587,
                'title': {'romaji': 'Sousou no Frieren', 'userPreferred': 'Sousou no Frieren'},
              },
            ],
          },
        },
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('one search for every extension asking at once', () async {
    final fake = _AniListFake();
    final aniList = SeanimeAniList(
      dio: Dio()..httpClientAdapter = fake,
      token: () async => null,
    );
    final answers = await Future.wait([
      for (var i = 0; i < 6; i++) aniList.search(i.isEven ? 'Frieren' : ' frieren '),
    ]);
    expect(fake.asked, hasLength(1));
    expect(fake.asked.single['variables']['search'], 'Frieren');
    for (final found in answers) {
      expect(found.single.id, 154587);
    }
    await aniList.search('One Piece');
    expect(fake.asked, hasLength(2));
  });
}
