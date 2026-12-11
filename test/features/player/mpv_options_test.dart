/// The mpv engine reads the same media description the screen gives libVLC
/// ([playbackMediaOptions]) and turns it into mpv properties. These pin the
/// translation, so the buffer plan, decoder choice, rendition cap and audio
/// language reach libmpv as they reach libVLC.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/mpv_options.dart';

void main() {
  MpvSetup setup({
    List<String> options = const [],
    Map<String, String> headers = const {},
    bool live = false,
    bool hardwareDecoding = true,
    TargetPlatform platform = TargetPlatform.android,
    String url = 'https://cdn.example/video.mp4',
    bool directVideo = false,
  }) => mpvSetupFor(
    mediaOptions: options,
    headers: headers,
    live: live,
    hardwareDecoding: hardwareDecoding,
    platform: platform,
    url: url,
    directVideo: directVideo,
  );

  group('parseVlcMediaOptions', () {
    test('reads `:name=value` pairs, values keeping their own `=`', () {
      expect(
        parseVlcMediaOptions([
          ':network-caching=1500',
          ':codec=all',
          'audio-language=eng,en',
          ':http-referrer=https://a.example/?x=1',
          ':no-video-title-show',
        ]),
        {
          'network-caching': '1500',
          'codec': 'all',
          'audio-language': 'eng,en',
          'http-referrer': 'https://a.example/?x=1',
          'no-video-title-show': '',
        },
      );
    });
  });

  group('the decoder', () {
    test('is hardware by default, the safe list on Windows', () {
      expect(setup().properties['hwdec'], 'auto');
      expect(
        setup(platform: TargetPlatform.windows).properties['hwdec'],
        'auto-safe',
      );
    });

    test('is software when the viewer turned hardware decoding off', () {
      expect(setup(hardwareDecoding: false).properties['hwdec'], 'no');
    });

    test("is software on the screen's software retry (:codec=all)", () {
      expect(setup(options: [':codec=all']).properties['hwdec'], 'no');
    });
  });

  group('the buffer plan', () {
    test('turns the adaptive buffer into read-ahead seconds', () {
      final properties = setup(
        options: [':adaptive-maxbuffer=45000'],
      ).properties;
      expect(properties['demuxer-readahead-secs'], '45');
      expect(properties['cache-secs'], '45');
    });

    test('falls back to the 2.7.6 read-ahead, short for live', () {
      expect(
        setup().properties['demuxer-readahead-secs'],
        '$kMpvVodReadaheadSeconds',
      );
      expect(
        setup(live: true).properties['demuxer-readahead-secs'],
        '$kMpvLiveReadaheadSeconds',
      );
    });

    test('turns the read-ahead ring into the demuxer cache, with a floor', () {
      expect(
        setup(
          options: [':prefetch-buffer-size=${200 * 1024}'],
        ).properties['demuxer-max-bytes'],
        '200MiB',
      );
      expect(
        setup(
          options: [':prefetch-buffer-size=${4 * 1024}'],
        ).properties['demuxer-max-bytes'],
        '${kMpvMinCacheMiB}MiB',
      );
      expect(setup().properties.containsKey('demuxer-max-bytes'), isFalse);
    });

    test('keeps the refill wait between one and five seconds', () {
      expect(
        setup(
          options: [':network-caching=300'],
        ).properties['cache-pause-wait'],
        '1.0',
      );
      expect(
        setup(
          options: [':network-caching=3000'],
        ).properties['cache-pause-wait'],
        '3.0',
      );
      expect(
        setup(
          options: [':network-caching=60000'],
        ).properties['cache-pause-wait'],
        '5.0',
      );
    });
  });

  group('requests', () {
    test('carry the agent and referrer, and the cookie to HLS segments', () {
      final properties = setup(
        headers: {
          'User-Agent': 'UA/1',
          'Referer': 'https://site.example/',
          'Cookie': 'a=1; b=2',
        },
        url: 'https://cdn.example/master.m3u8',
      ).properties;
      expect(properties['user-agent'], 'UA/1');
      expect(properties['referrer'], 'https://site.example/');
      expect(
        properties['demuxer-lavf-o'],
        contains('headers=%18%Cookie: a=1; b=2\r\n'),
      );
    });

    test('keep a cookie with commas one value of the option list', () {
      final lavf = setup(
        headers: {'Cookie': 'exp=Mon, 01 Dec 2026; t=é'},
      ).properties['demuxer-lavf-o']!;
      const header = 'Cookie: exp=Mon, 01 Dec 2026; t=é\r\n';
      expect(lavf, endsWith('headers=%${utf8.encode(header).length}%$header'));
      expect(mpvListValue('a,b'), '%3%a,b');
    });

    test('accept HLS segments disguised as other files, live or not', () {
      for (final live in [false, true]) {
        final lavf = setup(live: live).properties['demuxer-lavf-o']!;
        expect(lavf, contains('allowed_extensions=ALL'));
        expect(lavf, contains('extension_picky=0'));
      }
    });

    test('probe HLS shallowly and progressive files deeply', () {
      expect(
        setup(
          url: 'https://cdn.example/a/master.m3u8',
        ).properties['demuxer-lavf-probesize'],
        '5242880',
      );
      expect(setup().properties['demuxer-lavf-probesize'], '33554432');
    });

    test('reconnect on live streams instead of forcing seekability', () {
      final live = setup(live: true).properties;
      expect(live['stream-lavf-o'], contains('reconnect_streamed=1'));
      expect(live['demuxer-lavf-o'], contains('seg_max_retry=5'));
      expect(live.containsKey('force-seekable'), isFalse);
      expect(live['cache-pause-wait'], '2');

      final vod = setup().properties;
      expect(vod['force-seekable'], 'yes');
      expect(vod['stream-lavf-o'], 'seekable=1,icy=0');
    });
  });

  test('passes the audio language preference on in order', () {
    expect(
      setup(options: [':audio-language=hin,hi,eng']).properties['alang'],
      'hin,hi,eng',
    );
    expect(setup().properties.containsKey('alang'), isFalse);
  });

  test('puts back what the last media set and the next one does not', () {
    final vod = setup(
      headers: {'Referer': 'https://one.example/', 'User-Agent': 'UA/1'},
      options: [':audio-language=hin'],
    );
    final live = setup(live: true);
    const originals = {
      'referrer': '',
      'user-agent': 'libmpv',
      'alang': '',
      'force-seekable': 'no',
    };
    final restore = mpvRestoreFor(vod.properties.keys, live, originals);
    expect(restore, {
      'referrer': '',
      'user-agent': 'libmpv',
      'alang': '',
      'force-seekable': 'no',
    });
    expect(
      mpvRestoreFor(vod.properties.keys, vod, originals),
      isEmpty,
      reason: 'what the next media sets itself is left to it',
    );
  });

  test('leaves the subtitles to the screen', () {
    expect(setup().properties['sub-visibility'], 'no');
  });

  group('the rendition cap', () {
    test('is read from the adaptive max height', () {
      expect(setup(options: [':adaptive-maxheight=720']).maxHeight, 720);
      expect(setup().maxHeight, isNull);
    });

    test('picks the tallest rendition that fits', () {
      expect(
        mpvTrackForCap({'1': 1080, '2': 720, '3': 480}, 720),
        '2',
      );
      expect(
        mpvTrackForCap({'1': 2160, '2': 1080, '3': 720}, 900),
        '3',
      );
    });

    test('falls back to the shortest when none fits', () {
      expect(mpvTrackForCap({'1': 1080, '2': 720}, 360), '2');
    });

    test('has nothing to pick without a cap or a choice', () {
      expect(mpvTrackForCap({'1': 1080, '2': 720}, null), isNull);
      expect(mpvTrackForCap({'1': 1080}, 720), isNull);
    });
  });

  group('direct video (Android mediacodec_embed)', () {
    test('names MediaCodec, which that output shows', () {
      final direct = setup(directVideo: true);
      expect(direct.properties['hwdec'], 'mediacodec');
      expect(direct.software, isFalse);
    });

    test('software decoding stays software, and says so', () {
      expect(
        setup(directVideo: true, hardwareDecoding: false).properties['hwdec'],
        'no',
      );
      expect(setup(hardwareDecoding: false).software, isTrue);
      final retry = setup(directVideo: true, options: [':codec=all']);
      expect(retry.properties['hwdec'], 'no');
      expect(retry.software, isTrue);
    });

    test('the outputs: direct, or a GPU path made cheap', () {
      final direct = mpvAndroidVideoOutput(direct: true);
      expect(direct.vo, 'mediacodec_embed');
      expect(direct.hwdec, 'mediacodec');
      expect(direct.extra, isEmpty);
      final gpu = mpvAndroidVideoOutput(direct: false);
      expect(gpu.vo, 'gpu');
      expect(gpu.hwdec, 'auto');
      expect(gpu.extra['hdr-compute-peak'], 'no');
      expect(gpu.extra['deband'], 'no');
    });
  });
}
