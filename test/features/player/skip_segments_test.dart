import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/domain/entity/multimedia_item.dart';
import 'package:skystream/features/player/domain/skip_segments.dart';
import 'package:skystream/features/skip/data/skip_service.dart';

void main() {
  SkipSegment seg(double start, double end, [SkipType type = SkipType.intro]) =>
      SkipSegment(startTime: start, endTime: end, type: type);

  group('skipSegmentsFor', () {
    const stream = StreamResult(
      url: 'magnet:?xt=urn:btih:abc',
      source: 'YTS',
      skips: [
        StreamSkip(start: 1300, end: 1390, title: 'Credits'),
        StreamSkip(start: 60, end: 150, title: 'Intro'),
        StreamSkip(start: 200, end: 230, title: 'Recap'),
      ],
    );

    test("the stream's own timings, typed and sorted, when no service has any", () {
      final bands = skipSegmentsFor(const [], stream);
      expect(bands.map((b) => (b.type, b.startTime)), [
        (SkipType.intro, 60.0),
        (SkipType.recap, 200.0),
        (SkipType.outro, 1300.0),
      ]);
    });

    test('a skip service the viewer turned on wins outright', () {
      final mine = [seg(30, 90)];
      expect(skipSegmentsFor(mine, stream), same(mine));
    });

    test('nothing from either is nothing', () {
      expect(skipSegmentsFor(const [], null), isEmpty);
      expect(
        skipSegmentsFor(const [], const StreamResult(url: 'u', source: 's')),
        isEmpty,
      );
    });

    test('StreamSkip reads both spellings and drops what has no span', () {
      final skips = StreamSkip.listFrom([
        {'title': 'Intro', 'from': 10, 'to': 70},
        {'type': 'outro', 'start': '900', 'end': 840},
        {'title': 'zero', 'from': 5, 'to': 5},
        {'title': 'negative', 'from': -1, 'to': 5},
        'junk',
      ])!;
      expect(skips.map((s) => (s.title, s.start, s.end)), [
        ('Intro', 10.0, 70.0),
        ('outro', 840.0, 900.0),
      ]);
      expect(StreamSkip.listFrom(const []), isNull);
      expect(StreamSkip.listFrom('x'), isNull);
    });
  });

  group('segmentAt', () {
    final segments = <SkipSegment>[
      seg(30, 90),
      seg(1200, 1260, SkipType.outro),
    ];

    test('finds the segment containing the position', () {
      expect(segmentAt(segments, const Duration(seconds: 45))?.type,
          SkipType.intro);
      expect(segmentAt(segments, const Duration(seconds: 1230))?.type,
          SkipType.outro);
    });

    test('is null between segments', () {
      expect(segmentAt(segments, const Duration(seconds: 600)), isNull);
    });

    // Half-open: start is inside, end is not, so the button disappears exactly
    // when the seek would become a no-op.
    test('includes the start instant and excludes the end instant', () {
      expect(segmentAt(segments, const Duration(seconds: 30)), isNotNull);
      expect(segmentAt(segments, const Duration(seconds: 90)), isNull);
      expect(segmentAt(segments, const Duration(seconds: 89)), isNotNull);
    });

    test('handles sub-second positions', () {
      expect(segmentAt(segments, const Duration(milliseconds: 29999)), isNull);
      expect(segmentAt(segments, const Duration(milliseconds: 30001)), isNotNull);
    });

    test('an empty list never matches', () {
      expect(segmentAt(const <SkipSegment>[], const Duration(seconds: 45)),
          isNull);
    });
  });
}
