/// How a media the screen describes in libVLC's terms is told to libmpv.
///
/// The player screen speaks one language to its engine: a [VlcMediaSource]
/// with libVLC media options (see `playbackMediaOptions`). The mpv engine
/// reads the same description here and turns it into mpv properties, so the
/// screen's buffer plan, decoder choice, rendition cap and audio language
/// reach libmpv without the screen knowing which engine plays.
///
/// Pure: no player, no platform channel, so every rule is testable.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

/// What [mpvSetupFor] works out for one media.
@immutable
class MpvSetup {
  const MpvSetup({
    required this.properties,
    this.maxHeight,
    this.software = false,
  });

  /// Properties to set before the media is opened, in order.
  final Map<String, String> properties;

  /// The tallest video rendition to pick, or null for no cap. mpv has no
  /// property for it: the engine picks the track once the renditions are
  /// listed.
  final int? maxHeight;

  /// Whether this media decodes in software: the viewer's switch is off, or
  /// the screen retries in software (`:codec=all`). Software frames can't be
  /// shown through `mediacodec_embed` (see [mpvAndroidVideoOutput]).
  final bool software;
}

/// How libmpv draws on Android.
///
/// [direct] is `vo=mediacodec_embed` with `hwdec=mediacodec`: MediaCodec
/// decodes straight into the surface Flutter composites, as ExoPlayer does,
/// and mpv's own renderer never runs. Without it (`vo=gpu`), mpv draws every
/// frame again with OpenGL at the video's full size - a 4K film is rendered
/// at 4K, then scaled down by Flutter - and a television's GPU, built to show
/// the decoder's output rather than redraw it, drops frames: the lag viewers
/// report on mpv and not on VLC. Software decoding needs `vo=gpu`, so the
/// engine falls back to it for a media that decodes in software.
@immutable
class MpvVideoOutput {
  const MpvVideoOutput({
    required this.vo,
    required this.hwdec,
    this.extra = const {},
  });

  final String vo;
  final String hwdec;

  /// Engine-wide properties set once the output is chosen.
  final Map<String, String> extra;
}

/// The video output for an Android engine; see [MpvVideoOutput].
///
/// The GPU path is made cheap where it costs a weak GPU most for nothing the
/// viewer sees: per-frame HDR peak detection and the high-order scalers
/// (the surface is the video's own size, so they only resample chroma).
MpvVideoOutput mpvAndroidVideoOutput({required bool direct}) => direct
    ? const MpvVideoOutput(vo: 'mediacodec_embed', hwdec: 'mediacodec')
    : const MpvVideoOutput(
        vo: 'gpu',
        hwdec: 'auto',
        extra: {
          'hdr-compute-peak': 'no',
          'scale': 'bilinear',
          'cscale': 'bilinear',
          'dscale': 'bilinear',
          'deband': 'no',
          'dither-depth': 'no',
        },
      );

/// Read-ahead when the screen's plan names none, as in SkyStream 2.7.6.
const int kMpvVodReadaheadSeconds = 180;
const int kMpvLiveReadaheadSeconds = 8;

/// The smallest demuxer cache handed to mpv. Below this a 1080p HLS segment
/// does not fit and playback stutters at every segment boundary.
const int kMpvMinCacheMiB = 32;

/// The libVLC options in [mediaOptions] (`:name=value`) as one map.
Map<String, String> parseVlcMediaOptions(Iterable<String> mediaOptions) {
  final out = <String, String>{};
  for (final raw in mediaOptions) {
    final option = raw.startsWith(':') ? raw.substring(1) : raw;
    final equals = option.indexOf('=');
    if (equals <= 0) {
      if (option.isNotEmpty) out[option] = '';
      continue;
    }
    out[option.substring(0, equals)] = option.substring(equals + 1);
  }
  return out;
}

/// The mpv setup for one media.
///
/// [hardwareDecoding] is the viewer's setting; a `:codec=all` option (the
/// screen's software retry) overrides it. [headers] are the request headers
/// the media needs: media_kit sends them as `http-header-fields` itself, so
/// only what libavformat needs separately is set here (the agent, the
/// referrer, and the cookie for HLS segments and init sections).
MpvSetup mpvSetupFor({
  required Iterable<String> mediaOptions,
  required Map<String, String> headers,
  required bool live,
  required bool hardwareDecoding,
  required TargetPlatform platform,
  required String url,
  bool directVideo = false,
}) {
  final options = parseVlcMediaOptions(mediaOptions);
  final lower = <String, String>{
    for (final entry in headers.entries) entry.key.toLowerCase(): entry.value,
  };
  final properties = <String, String>{};

  // Decoder. Windows takes the safe list: plain `auto` reaches D3D11VA, which
  // has crashed in DASH negotiation before the codec parameters are known.
  // [directVideo] (Android's mediacodec_embed) takes MediaCodec by name: an
  // `auto` there could settle on mediacodec-copy, which that output can't
  // show.
  final software = options.containsKey('codec') || !hardwareDecoding;
  properties['hwdec'] = software
      ? 'no'
      : directVideo
      ? 'mediacodec'
      : (platform == TargetPlatform.windows ? 'auto-safe' : 'auto');

  if (lower['user-agent'] case final agent? when agent.isNotEmpty) {
    properties['user-agent'] = agent;
  }
  if (lower['referer'] case final referer? when referer.isNotEmpty) {
    properties['referrer'] = referer;
  }

  // Buffer: the screen's plan, in mpv's units.
  final readahead = switch (int.tryParse(options['adaptive-maxbuffer'] ?? '')) {
    final ms? when ms > 0 => (ms / 1000).ceil(),
    _ => live ? kMpvLiveReadaheadSeconds : kMpvVodReadaheadSeconds,
  };
  properties['cache'] = 'yes';
  properties['demuxer-readahead-secs'] = '$readahead';
  properties['cache-secs'] = '$readahead';
  final ringKiB = int.tryParse(options['prefetch-buffer-size'] ?? '');
  final cacheMiB = ringKiB == null
      ? null
      : (ringKiB / 1024).ceil().clamp(kMpvMinCacheMiB, 1024);
  if (cacheMiB != null) properties['demuxer-max-bytes'] = '${cacheMiB}MiB';
  // How long a refill waits before playing on: libVLC's caching, in
  // seconds, kept short so a stall on a fast link is brief.
  final cachingMs = int.tryParse(options['network-caching'] ?? '');
  if (cachingMs != null && cachingMs > 0) {
    properties['cache-pause-wait'] = (cachingMs / 1000)
        .clamp(1, 5)
        .toStringAsFixed(1);
  }

  // Seeking and HLS, as tuned for 2.7.6. icy=0 keeps the SHOUTcast probe
  // header off requests, which some CDNs answer with audio only.
  final lavf = <String>[];
  if (live) {
    properties['cache-pause-initial'] = 'yes';
    properties['network-timeout'] = '30';
    properties['stream-lavf-o'] =
        'reconnect_on_network_error=1,reconnect_delay_max=5,'
        'reconnect_on_eof=1,reconnect_streamed=1';
    properties['framedrop'] = 'decoder';
    properties['hr-seek-framedrop'] = 'yes';
    lavf.add('seg_max_retry=5');
    properties['cache-pause-wait'] ??= '2';
  } else {
    properties['stream-lavf-o'] = 'seekable=1,icy=0';
    properties['force-seekable'] = 'yes';
    lavf.add('icy=0');
    final hls = _looksHls(url);
    // HLS lists its streams in the playlist, so a deep probe only delays the
    // start; a progressive file needs one to find its tracks.
    properties['demuxer-lavf-probesize'] = hls ? '5242880' : '33554432';
    properties['demuxer-lavf-analyzeduration'] = hls ? '2' : '30';
  }
  // Many hosts disguise HLS segments as images or pages (.jpg, .png, .html):
  // FFmpeg 7.1+ refuses such segments unless told not to be picky. Unknown
  // to an older FFmpeg, the option is only logged as unused.
  lavf
    ..add('allowed_extensions=ALL')
    ..add('extension_picky=0');
  // libavformat fetches HLS segments, init sections and child playlists with
  // its own HTTP context: only one `headers=` is honoured, so it carries the
  // cookie, which is what CDNs check there.
  if (lower['cookie'] case final cookie? when cookie.isNotEmpty) {
    lavf.add('headers=${mpvListValue('Cookie: $cookie\r\n')}');
  }
  properties['demuxer-lavf-o'] = lavf.join(',');

  // Renditions: `highest` is a Quality pick, and the cap is applied by track.
  final maxHeight = int.tryParse(options['adaptive-maxheight'] ?? '');
  properties['hls-bitrate'] = 'max';

  // Audio language preference, ISO 639 codes in order.
  if (options['audio-language'] case final languages?
      when languages.isNotEmpty) {
    properties['alang'] = languages;
  }

  // The screen draws subtitles itself (see SubtitleCueLayer): mpv only reads
  // them out.
  properties['sub-visibility'] = 'no';
  properties['tls-verify'] = 'no';

  return MpvSetup(
    properties: properties,
    maxHeight: maxHeight != null && maxHeight > 0 ? maxHeight : null,
    software: software,
  );
}

/// What to put back before [next] opens: each property the previous media
/// set ([previous]) that [next] leaves alone, at the value the engine had
/// before SkyStream first set it ([originals]).
///
/// mpv keeps a property until it is set again, so without this one episode's
/// referrer, agent, audio language or forced seeking would carry into the
/// next media, which may be from another site or live.
Map<String, String> mpvRestoreFor(
  Iterable<String> previous,
  MpvSetup next,
  Map<String, String> originals,
) => {
  for (final name in previous)
    if (!next.properties.containsKey(name) && originals.containsKey(name))
      name: originals[name]!,
};

/// The video track for [maxHeight] among renditions of [heights] (by id): the
/// tallest that fits, or the shortest when none does. Null with no cap, or
/// with fewer than two renditions to choose between.
String? mpvTrackForCap(Map<String, int> heights, int? maxHeight) {
  if (maxHeight == null || heights.length < 2) return null;
  String? best;
  var bestHeight = -1;
  String? shortest;
  var shortestHeight = 1 << 30;
  heights.forEach((id, height) {
    if (height <= maxHeight && height > bestHeight) {
      best = id;
      bestHeight = height;
    }
    if (height < shortestHeight) {
      shortest = id;
      shortestHeight = height;
    }
  });
  return best ?? shortest;
}

/// [value] as one entry value of an mpv key-value list option, in mpv's
/// length-prefixed form `%bytes%value`: a cookie with a comma stays one value
/// instead of splitting the list.
String mpvListValue(String value) => '%${utf8.encode(value).length}%$value';

bool _looksHls(String url) {
  final lower = url.toLowerCase();
  return lower.contains('.m3u8') || lower.contains('/hls/');
}
