/// The mpv engine behind the built-in player.
///
/// The player screen is written against [VlcPlayerController]: its controls,
/// recovery, progress, skip and track memory all read [VlcPlayerValue] and
/// call the controller's methods. [MpvPlayerController] is that same contract
/// on libmpv (through media_kit, the engine SkyStream shipped up to 2.7.6), so
/// the viewer's choice of engine changes what decodes the video and nothing
/// else.
///
/// What libmpv has no word for is answered the way the screen reads "not
/// available": no held picture, no start gate, no audio-focus interruptions.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:vlc_player/vlc_player.dart';

import '../../domain/mpv_options.dart';

/// How close the position must come to a seek's target for the seek to count
/// as landed. mpv seeks precisely on most media, but a keyframe seek on a
/// stream without an index lands up to a GOP away.
const Duration _kSeekLandsWithin = Duration(milliseconds: 1500);

/// How long a seek target stands without the position reaching it.
const Duration _kSeekGivesUpAfter = Duration(seconds: 10);

/// How long the playback clock may run on from the last position report.
const Duration _kClockRunOn = Duration(seconds: 1);

/// How far a position report may differ from the running reading before
/// the clock's listeners are told it jumped.
const Duration _kClockJump = Duration(milliseconds: 200);

/// The loudest the volume can be set, as on the VLC engine (a 200% boost).
const int _kMaxVolume = 200;

class MpvPlayerController extends ValueNotifier<VlcPlayerValue>
    implements VlcPlayerController {
  /// Creates the engine. [hardwareDecoding] is read at each open, so a change
  /// to the setting reaches the next media.
  ///
  /// [directVideo] (Android) asks for MediaCodec's direct output, read at
  /// each open as well; see [mpvAndroidVideoOutput]. [frameRateMatch] is the
  /// television's display-mode policy, applied once each media says its
  /// frame rate (see [VlcDisplayFrameRate]).
  MpvPlayerController({
    required ValueGetter<bool> hardwareDecoding,
    ValueGetter<bool>? directVideo,
    ValueGetter<VlcFrameRateMatch>? frameRateMatch,
    this.eventThrottleInterval = const Duration(milliseconds: 250),
    this.stallIndicatorDelay = const Duration(milliseconds: 1000),
    VlcBackgroundPolicy? backgroundPolicy,
  }) : _hardwareDecoding = hardwareDecoding,
       _directVideo = directVideo,
       _frameRateMatch = frameRateMatch,
       backgroundPolicy =
           backgroundPolicy ?? VlcPlayerConfig.platformDefaultBackgroundPolicy,
       super(const VlcPlayerValue()) {
    MediaKit.ensureInitialized();
    _buildEngine(_outputFor(software: !_hardwareDecoding()));
    _lifecycle = AppLifecycleListener(
      onHide: _pauseForBackground,
      onPause: _pauseForBackground,
      onResume: _resumeFromBackground,
    );
    _watch = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _checkStall(),
    );
  }

  final ValueGetter<bool> _hardwareDecoding;
  final ValueGetter<bool>? _directVideo;
  final ValueGetter<VlcFrameRateMatch>? _frameRateMatch;
  late Player _player;
  NativePlayer? _native;

  /// The Android output the engine was built with; null elsewhere.
  MpvVideoOutput? _output;

  ValueNotifier<VideoController>? _videoController;

  /// What the video view draws from. A new one when the engine is rebuilt
  /// for another video output (see [_open]).
  ValueListenable<VideoController> get videoController => _videoController!;

  /// The video output for a media, on Android; null elsewhere.
  MpvVideoOutput? _outputFor({required bool software}) {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    final direct = !software && (_directVideo?.call() ?? false);
    return mpvAndroidVideoOutput(direct: direct);
  }

  /// Builds libmpv and its video controller for [output].
  ///
  /// An Android video controller's output is fixed when it is made, so a
  /// media that needs the other one (software decoding can't be shown
  /// through `mediacodec_embed`) gets a new engine.
  void _buildEngine(MpvVideoOutput? output) {
    _output = output;
    _player = Player(
      configuration: const PlayerConfiguration(
        title: 'SkyStream',
        // Subtitles are read out as text and drawn by the screen.
        libass: false,
        logLevel: MPVLogLevel.warn,
      ),
    );
    final controller = VideoController(
      _player,
      configuration: output == null
          ? const VideoControllerConfiguration()
          : VideoControllerConfiguration(vo: output.vo, hwdec: output.hwdec),
    );
    _native = _player.platform is NativePlayer
        ? _player.platform as NativePlayer
        : null;
    _listen();
    unawaited(_setProperty('volume-max', '$_kMaxVolume'));
    for (final entry in (output?.extra ?? const <String, String>{}).entries) {
      unawaited(_setProperty(entry.key, entry.value));
    }
    final view = _videoController;
    if (view == null) {
      _videoController = ValueNotifier<VideoController>(controller);
    } else {
      view.value = controller;
    }
  }

  /// Replaces the engine with one for [output], keeping the viewer's volume,
  /// speed and delays. The old one is released once the view has let go of
  /// it.
  Future<void> _rebuildEngine(MpvVideoOutput? output) async {
    final old = _player;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    _native = null;
    _originals.clear();
    _mediaProperties = const {};
    _buildEngine(output);
    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: 500),
        () => old.dispose(),
      ).catchError((Object _) {}),
    );
    if (_volume != 100) await _player.setVolume(_volume);
    if (_speed != 1) await _player.setRate(_speed);
    if (_audioDelay != Duration.zero) {
      await _setProperty('audio-delay', _seconds(_audioDelay));
    }
    if (_subtitleDelay != Duration.zero) {
      await _setProperty('sub-delay', _seconds(_subtitleDelay));
    }
  }

  final List<StreamSubscription<Object?>> _subscriptions = [];
  AppLifecycleListener? _lifecycle;
  Timer? _watch;
  Timer? _publishTimer;
  Timer? _seekTimer;
  Timer? _seekGiveUp;
  bool _disposed = false;

  // ---------------------------------------------------------------- contract

  @override
  bool get autoPlay => true;

  @override
  List<String> get options => const <String>[];

  @override
  final Duration? eventThrottleInterval;

  @override
  final Duration stallIndicatorDelay;

  @override
  final VlcBackgroundPolicy backgroundPolicy;

  @override
  bool get isAttached => !_disposed;

  // ------------------------------------------------------------- media state

  VlcMediaSource? _source;
  int? _maxHeight;

  /// The per-media properties the current media set, and what the engine
  /// had for each before SkyStream first set it (see [mpvRestoreFor]).
  Set<String> _mediaProperties = const {};
  final Map<String, String> _originals = {};
  Duration? _durationCap;

  /// The engine has started the current file (`idle-active` went false).
  bool _started = false;

  /// The current file has published something that shows it opened.
  bool _loaded = false;
  bool _stopped = true;
  bool _ended = false;
  String? _failure;
  String? _lastError;

  bool _playing = false;
  bool _buffering = false;
  double _bufferingPercent = 0;
  Duration _rawPosition = Duration.zero;
  Duration _rawDuration = Duration.zero;
  double _volume = 100;
  double _speed = 1;
  Duration _audioDelay = Duration.zero;
  Duration _subtitleDelay = Duration.zero;
  bool _seekable = false;

  /// Set while a new file is being opened, so the outgoing file's last
  /// reports aren't taken for the new one's.
  bool _opening = false;
  Size? _videoSize;
  Tracks _tracks = const Tracks();
  Track _track = const Track();
  int _trackRevision = 0;
  bool _stalled = false;

  /// Where the position last moved, for the stall flag.
  Duration _movedAt = Duration.zero;
  Duration _lastMovedPosition = Duration.zero;

  final ValueNotifier<List<String>> _subtitleLines = ValueNotifier(const []);

  /// The subtitle lines inside the video that are due now, for the screen to
  /// draw in the viewer's style.
  ValueListenable<List<String>> get subtitleLines => _subtitleLines;

  // ---------------------------------------------------------------- seeking

  final ValueNotifier<Duration?> _pendingSeek = ValueNotifier<Duration?>(null);
  Duration? _seekAfterLoad;
  DateTime? _lastSeekSentAt;
  Duration? _mergedSeek;
  int _seekRequests = 0;
  int _pauseRequests = 0;

  @override
  ValueListenable<Duration?> get pendingSeekTarget => _pendingSeek;

  @override
  int get seekRequests => _seekRequests;

  @override
  int get pauseRequests => _pauseRequests;

  late final _MpvClock _clock = _MpvClock();

  @override
  VlcPlaybackClock get playbackClock => _clock;

  // -------------------------------------------------------------- background

  bool _pausedForBackground = false;

  void _pauseForBackground() {
    if (_disposed || backgroundPolicy != VlcBackgroundPolicy.pause) return;
    if (!_playing || _pausedForBackground) return;
    _pausedForBackground = true;
    _pauseRequests += 1;
    unawaited(_player.pause().catchError((Object _) {}));
  }

  void _resumeFromBackground() {
    if (_disposed || !_pausedForBackground) return;
    _pausedForBackground = false;
    unawaited(_player.play().catchError((Object _) {}));
  }

  // ---------------------------------------------------------------- streams

  void _listen() {
    final stream = _player.stream;
    _subscriptions
      ..add(
        stream.playing.listen((playing) {
          _playing = playing;
          if (playing) _noteLoaded();
          _publish();
        }),
      )
      ..add(
        stream.buffering.listen((buffering) {
          _buffering = buffering;
          _publish();
        }),
      )
      ..add(
        stream.bufferingPercentage.listen((percent) {
          _bufferingPercent = percent;
          if (_buffering || !_loaded) _publish();
        }),
      )
      ..add(
        stream.completed.listen((completed) {
          if (_opening) return;
          // keep-open holds the last picture at the end, so the end is the
          // flag rather than the engine going idle.
          _ended = completed && _source != null;
          _publish();
        }),
      )
      ..add(stream.position.listen(_onPosition))
      ..add(
        stream.duration.listen((duration) {
          if (_opening) return;
          _rawDuration = duration;
          if (duration > Duration.zero) _noteLoaded();
          _publish();
        }),
      )
      ..add(
        stream.volume.listen((volume) {
          _volume = volume;
          _publish();
        }),
      )
      ..add(
        stream.rate.listen((rate) {
          _speed = rate;
          _publish();
        }),
      )
      ..add(
        stream.tracks.listen((tracks) {
          _tracks = tracks;
          _trackRevision += 1;
          _applyRenditionCap();
          _publish();
        }),
      )
      ..add(
        stream.track.listen((track) {
          _track = track;
          _publish();
        }),
      )
      ..add(
        stream.videoParams.listen((params) {
          if (_opening) return;
          final width = params.dw ?? params.w;
          final height = params.dh ?? params.h;
          _videoSize = width != null && height != null && width > 0
              ? Size(width.toDouble(), height.toDouble())
              : null;
          if (_videoSize != null) {
            _noteLoaded();
            _offerFrameRate();
          }
          _publish();
        }),
      )
      ..add(
        stream.subtitle.listen((lines) {
          final primary = lines.isEmpty ? '' : lines.first.trim();
          final next = primary.isEmpty ? const <String>[] : <String>[primary];
          if (!listEquals(next, _subtitleLines.value)) {
            _subtitleLines.value = next;
          }
        }),
      )
      ..add(
        stream.error.listen((message) {
          // media_kit raises these from error log lines, most of them not
          // fatal (a subtitle that would not load, a corrupt frame). The
          // engine going idle is what says playback failed; this is the why.
          _lastError = message;
        }),
      );

    final native = _native;
    if (native == null) return;
    unawaited(
      native.observeProperty('idle-active', (value) async {
        if (_disposed) return;
        final idle = value == 'yes';
        if (!idle) {
          _started = true;
          return;
        }
        // Idle after the file started: it ended on an error (keep-open holds
        // a file that reached its end, so a normal end never gets here).
        if (_started && !_stopped && _source != null && !_ended) {
          _failure = _lastError ?? 'Playback stopped';
          _publish();
        }
      }),
    );
    unawaited(
      native.observeProperty('seekable', (value) async {
        _seekable = value == 'yes';
        _publish();
      }),
    );
  }

  /// Whether the current media's frame rate has gone to the display.
  bool _frameRateOffered = false;

  /// Whether a display mode was asked for, to hand back on dispose.
  bool _frameRateAsked = false;

  /// Asks the television for a refresh rate the media's frame rate divides,
  /// once per media, as libVLC's view does (see [VlcFrameRateMatch]).
  void _offerFrameRate() {
    if (_frameRateOffered) return;
    final policy = _frameRateMatch?.call() ?? VlcFrameRateMatch.off;
    final native = _native;
    if (policy == VlcFrameRateMatch.off || native == null) return;
    _frameRateOffered = true;
    final source = _source;
    unawaited(() async {
      try {
        var fps = double.tryParse(await native.getProperty('container-fps'));
        if (fps == null || !(fps > 0)) {
          fps = double.tryParse(await native.getProperty('estimated-vf-fps'));
        }
        if (_disposed || !identical(_source, source)) return;
        if (fps == null || !(fps > 0)) return;
        _frameRateAsked = true;
        await VlcDisplayFrameRate.match(fps, policy);
      } on Object {
        // No plugin here, or no rate to say: the display stays as it is.
      }
    }());
  }

  void _noteLoaded() {
    if (_loaded || _source == null || _opening) return;
    _loaded = true;
    final pending = _seekAfterLoad;
    _seekAfterLoad = null;
    if (pending != null) unawaited(_sendSeek(pending));
  }

  void _onPosition(Duration position) {
    // The outgoing file's, while a new one is being opened.
    if (_opening) return;
    _rawPosition = position;
    if (position != _lastMovedPosition) {
      _lastMovedPosition = position;
      _movedAt = _clock.now();
      if (position > Duration.zero) _noteLoaded();
    }
    _clock.report(position, playing: _playing && !_buffering, speed: _speed);
    final target = _pendingSeek.value;
    if (target != null &&
        _seekTimer == null &&
        (position - target).abs() <= _kSeekLandsWithin) {
      _settleSeek();
    }
    _publishThrottled();
  }

  void _checkStall() {
    if (_disposed) return;
    final running = _playing && _loaded && !_ended && _failure == null;
    final stalled = running && _clock.now() - _movedAt >= stallIndicatorDelay;
    if (stalled != _stalled) {
      _stalled = stalled;
      _publish();
    }
  }

  // ---------------------------------------------------------------- publish

  void _publishThrottled() {
    final interval = eventThrottleInterval;
    if (interval == null || interval <= Duration.zero) {
      _publish();
      return;
    }
    _publishTimer ??= Timer(interval, () {
      _publishTimer = null;
      _publish();
    });
  }

  void _publish() {
    if (_disposed) return;
    _publishTimer?.cancel();
    _publishTimer = null;
    final duration = switch (_durationCap) {
      final cap? when _rawDuration > cap => cap,
      _ => _rawDuration,
    };
    final state = _state();
    value = VlcPlayerValue(
      state: state,
      position: _rawPosition,
      duration: duration,
      volume: _volume.round(),
      playbackSpeed: _speed,
      audioDelay: _audioDelay,
      subtitleDelay: _subtitleDelay,
      activeAudioTrackId: _idOf(_track.audio.id),
      activeSubtitleTrackId: _idOf(_track.subtitle.id),
      trackRevision: _trackRevision,
      isReady: _loaded,
      isSeekable: _seekable || duration > Duration.zero,
      isLive: _source?.isLive ?? false,
      isStalled: _stalled,
      videoSize: _videoSize,
      codedVideoSize: _videoSize,
      bufferingProgress:
          state == VlcPlaybackState.buffering ||
              state == VlcPlaybackState.opening
          ? (_bufferingPercent / 100).clamp(0.0, 1.0)
          : null,
      positionFraction: duration > Duration.zero
          ? (_rawPosition.inMilliseconds / duration.inMilliseconds).clamp(
              0.0,
              1.0,
            )
          : null,
      error: _failure == null
          ? null
          : VlcPlayerError(
              code: VlcPlayerErrorCode.playbackError,
              message: _failure,
            ),
      errorDescription: _failure,
    );
  }

  VlcPlaybackState _state() {
    if (_failure != null) return VlcPlaybackState.error;
    if (_source == null) {
      return _stopped ? VlcPlaybackState.stopped : VlcPlaybackState.idle;
    }
    if (_stopped) return VlcPlaybackState.stopped;
    if (_ended) return VlcPlaybackState.ended;
    if (!_loaded) return VlcPlaybackState.opening;
    if (_buffering) return VlcPlaybackState.buffering;
    return _playing ? VlcPlaybackState.playing : VlcPlaybackState.paused;
  }

  /// mpv's track id as the screen's: a number, with `no` and `auto` as null.
  static int? _idOf(String id) => int.tryParse(id);

  // ------------------------------------------------------------------ media

  @override
  VlcMediaSource? get currentMediaSource => _source;

  @override
  Future<void> setMedia(
    VlcMediaSource source, {
    bool autoPlay = false,
    bool keepPicture = false,
  }) async {
    _ensureNotDisposed();
    _playlist = const [];
    _playlistIndex = null;
    await _open(source, autoPlay: autoPlay);
  }

  Future<void> _open(VlcMediaSource source, {required bool autoPlay}) async {
    final outgoing = _source;
    _source = source;
    _opening = true;
    _durationCap = null;
    _started = false;
    _loaded = false;
    _stopped = false;
    _ended = false;
    _failure = null;
    _lastError = null;
    _rawPosition = source.startPosition;
    _rawDuration = Duration.zero;
    _videoSize = null;
    _seekable = false;
    _seekAfterLoad = null;
    _stalled = false;
    _movedAt = _clock.now();
    _readBytes = 0;
    _statsAt = null;
    _subtitleLines.value = const [];
    _cancelSeek();
    _clock.reset(source.startPosition);
    _publish();

    if (outgoing != null) {
      // The outgoing file plays on - reporting its position, length and
      // playing flag - until the new one loads, and every such report would
      // read as the new file's: loaded at once, at the old position, with a
      // resume seek spent on the old file. Stop it first.
      try {
        await _player.stop();
      } on Object {
        // Already stopped, or the player is going away.
      }
      if (_disposed || !identical(_source, source)) return;
      _playing = false;
      _buffering = false;
      _ended = false;
      _rawPosition = source.startPosition;
      _rawDuration = Duration.zero;
      _videoSize = null;
    }

    final direct =
        defaultTargetPlatform == TargetPlatform.android &&
        (_directVideo?.call() ?? false);
    final setup = mpvSetupFor(
      mediaOptions: source.mediaOptions,
      headers: source.httpHeaders,
      live: source.isLive,
      hardwareDecoding: _hardwareDecoding(),
      platform: defaultTargetPlatform,
      url: source.uri.toString(),
      directVideo: direct,
    );
    final output = _outputFor(software: setup.software);
    if (output?.vo != _output?.vo) {
      await _rebuildEngine(output);
      if (_disposed || !identical(_source, source)) return;
    }
    _frameRateOffered = false;
    _maxHeight = setup.maxHeight;
    final restore = mpvRestoreFor(_mediaProperties, setup, _originals);
    _mediaProperties = setup.properties.keys.toSet();
    for (final entry in restore.entries) {
      await _setProperty(entry.key, entry.value);
    }
    for (final entry in setup.properties.entries) {
      await _rememberOriginal(entry.key);
      await _setProperty(entry.key, entry.value);
    }
    if (_disposed || !identical(_source, source)) return;
    // Reports from here on are the new file's.
    _opening = false;
    try {
      await _player.open(
        Media(
          source.uri.toString(),
          httpHeaders: source.httpHeaders.isEmpty ? null : source.httpHeaders,
          start: source.startPosition > Duration.zero
              ? source.startPosition
              : null,
        ),
        play: autoPlay,
      );
    } on Object catch (error) {
      if (!identical(_source, source)) return;
      _failure = error.toString();
      _publish();
    }
  }

  /// Picks the tallest rendition under the cap once mpv lists them.
  void _applyRenditionCap() {
    final heights = <String, int>{
      for (final track in _tracks.video)
        if (int.tryParse(track.id) != null && (track.h ?? 0) > 0)
          track.id: track.h!,
    };
    final pick = mpvTrackForCap(heights, _maxHeight);
    if (pick == null || pick == _track.video.id) return;
    final track = _tracks.video.firstWhere((t) => t.id == pick);
    unawaited(_player.setVideoTrack(track).catchError((Object _) {}));
  }

  @override
  void setDurationCap(Duration? cap) {
    _durationCap = cap;
    _publish();
  }

  // --------------------------------------------------------------- playlist

  List<VlcMediaSource> _playlist = const [];
  int? _playlistIndex;
  VlcPlaylistLoopMode _loopMode = VlcPlaylistLoopMode.none;

  @override
  List<VlcMediaSource> get playlist => List.unmodifiable(_playlist);

  @override
  int? get playlistIndex => _playlistIndex;

  @override
  VlcPlaylistLoopMode get playlistLoopMode => _loopMode;

  @override
  bool get hasNext {
    final index = _playlistIndex;
    return index != null && index + 1 < _playlist.length;
  }

  @override
  bool get hasPrevious {
    final index = _playlistIndex;
    return index != null && index > 0;
  }

  @override
  Future<void> setPlaylist(
    List<VlcMediaSource> sources, {
    int initialIndex = 0,
    bool autoPlay = false,
    bool autoAdvance = true,
    VlcPlaylistLoopMode loopMode = VlcPlaylistLoopMode.none,
  }) async {
    _ensureNotDisposed();
    if (sources.isEmpty) {
      await clearPlaylist();
      return;
    }
    _playlist = List.of(sources);
    _loopMode = loopMode;
    await jumpTo(initialIndex.clamp(0, sources.length - 1), autoPlay: autoPlay);
  }

  @override
  Future<bool> next({bool autoPlay = true}) async {
    final index = _playlistIndex;
    if (index == null || _playlist.isEmpty) return false;
    if (index + 1 < _playlist.length) {
      await jumpTo(index + 1, autoPlay: autoPlay);
      return true;
    }
    if (_loopMode == VlcPlaylistLoopMode.loopAll) {
      await jumpTo(0, autoPlay: autoPlay);
      return true;
    }
    return false;
  }

  @override
  Future<bool> previous({bool autoPlay = true}) async {
    final index = _playlistIndex;
    if (index == null || _playlist.isEmpty) return false;
    if (index > 0) {
      await jumpTo(index - 1, autoPlay: autoPlay);
      return true;
    }
    if (_loopMode == VlcPlaylistLoopMode.loopAll) {
      await jumpTo(_playlist.length - 1, autoPlay: autoPlay);
      return true;
    }
    return false;
  }

  @override
  Future<void> jumpTo(int index, {bool autoPlay = true}) async {
    RangeError.checkValidIndex(index, _playlist, 'index');
    _playlistIndex = index;
    await _open(_playlist[index], autoPlay: autoPlay);
  }

  @override
  Future<void> addToPlaylist(VlcMediaSource source) async {
    _playlist = [..._playlist, source];
  }

  @override
  Future<void> insertIntoPlaylist(int index, VlcMediaSource source) async {
    RangeError.checkValueInInterval(index, 0, _playlist.length, 'index');
    _playlist = [..._playlist]..insert(index, source);
    final current = _playlistIndex;
    if (current != null && index <= current) _playlistIndex = current + 1;
  }

  @override
  Future<void> removeFromPlaylistAt(int index, {bool autoPlay = true}) async {
    RangeError.checkValidIndex(index, _playlist, 'index');
    final current = _playlistIndex;
    _playlist = [..._playlist]..removeAt(index);
    if (current == null) return;
    if (_playlist.isEmpty) {
      await clearPlaylist();
    } else if (index < current) {
      _playlistIndex = current - 1;
    } else if (index == current) {
      await jumpTo(math.min(index, _playlist.length - 1), autoPlay: autoPlay);
    }
  }

  @override
  Future<void> clearPlaylist() async {
    _playlist = const [];
    _playlistIndex = null;
    await stop();
  }

  @override
  Future<void> shufflePlaylist({int? seed}) async {
    if (_playlist.length < 2) return;
    final current = _playlistIndex == null ? null : _playlist[_playlistIndex!];
    _playlist = [..._playlist]..shuffle(math.Random(seed));
    if (current != null) _playlistIndex = _playlist.indexOf(current);
  }

  // --------------------------------------------------------------- playback

  @override
  Future<void> play() async {
    _ensureNotDisposed();
    _pausedForBackground = false;
    await _player.play();
  }

  @override
  Future<void> pause() async {
    _ensureNotDisposed();
    _pausedForBackground = false;
    _pauseRequests += 1;
    await _player.pause();
  }

  @override
  Future<void> stop() async {
    if (_disposed) return;
    _stopped = true;
    _cancelSeek();
    _subtitleLines.value = const [];
    _publish();
    await _player.stop();
  }

  @override
  Future<void> seekTo(Duration position) async {
    _ensureNotDisposed();
    if (position.isNegative) {
      throw ArgumentError.value(position, 'position', 'Must not be negative.');
    }
    await _requestSeek(position);
  }

  @override
  Future<void> seekToWindowFraction(double fraction) async {
    _ensureNotDisposed();
    if (!fraction.isFinite || fraction < 0 || fraction > 1) {
      throw ArgumentError.value(fraction, 'fraction', 'Must be 0.0 to 1.0.');
    }
    final duration = value.duration;
    if (duration <= Duration.zero) {
      throw StateError('No seekable window to place a fraction in.');
    }
    await _requestSeek(duration * fraction);
  }

  /// Moves the target at once, and sends it now or, inside the merge window
  /// of the last one sent, once the seeks stop arriving.
  Future<void> _requestSeek(Duration target) async {
    _seekRequests += 1;
    _pendingSeek.value = target;
    _clock.seekTo(target);
    _seekGiveUp?.cancel();
    _seekGiveUp = Timer(_kSeekGivesUpAfter, _settleSeek);
    if (!_loaded) {
      _seekAfterLoad = target;
      return;
    }
    final last = _lastSeekSentAt;
    final now = clock.now();
    if (last != null &&
        now.difference(last) < VlcPlayerController.seekMergeWindow) {
      _mergedSeek = target;
      _seekTimer ??= Timer(VlcPlayerController.seekMergeWindow, () {
        _seekTimer = null;
        final merged = _mergedSeek;
        _mergedSeek = null;
        if (merged != null && !_disposed) unawaited(_sendSeek(merged));
      });
      return;
    }
    await _sendSeek(target);
  }

  Future<void> _sendSeek(Duration target) async {
    _lastSeekSentAt = clock.now();
    try {
      await _player.seek(target);
    } on Object {
      _settleSeek();
    }
  }

  void _settleSeek() {
    _seekGiveUp?.cancel();
    _seekGiveUp = null;
    // A seek still in flight fails once the player is disposed.
    if (_disposed || _pendingSeek.value == null) return;
    _pendingSeek.value = null;
    _clock.seekSettled(_rawPosition);
  }

  void _cancelSeek() {
    _seekTimer?.cancel();
    _seekTimer = null;
    _mergedSeek = null;
    _seekAfterLoad = null;
    _settleSeek();
  }

  @override
  Future<void> setVolume(int volume) async {
    _ensureNotDisposed();
    await _player.setVolume(volume.clamp(0, _kMaxVolume).toDouble());
  }

  @override
  Future<void> setPlaybackSpeed(double speed) async {
    _ensureNotDisposed();
    if (!speed.isFinite || speed <= 0) {
      throw ArgumentError.value(speed, 'speed', 'Must be positive.');
    }
    await _player.setRate(speed);
  }

  /// The fit lives on the view (see `MpvVideoView`); the engine renders the
  /// whole frame either way.
  @override
  Future<void> setFit(VlcVideoFit fit) async {}

  @override
  Future<void> setAudioDelay(Duration delay) async {
    _ensureNotDisposed();
    _audioDelay = delay;
    await _setProperty('audio-delay', _seconds(delay));
    _publish();
  }

  @override
  Future<void> setSubtitleDelay(Duration delay) async {
    _ensureNotDisposed();
    _subtitleDelay = delay;
    await _setProperty('sub-delay', _seconds(delay));
    _publish();
  }

  /// The screen draws mpv's subtitle lines itself in the viewer's style, so
  /// every change already shows; nothing reaches the engine.
  @override
  Future<bool> setSubtitleLook(VlcSubtitleLook look) async => true;

  @override
  Future<Uint8List> takeSnapshot({int? width, int? height}) async {
    _ensureNotDisposed();
    final bytes = await _player.screenshot();
    if (bytes == null) throw StateError('No picture to take a snapshot of.');
    return bytes;
  }

  // ----------------------------------------------------------------- tracks

  static const VlcTrackDescription _disable = VlcTrackDescription(
    id: -1,
    name: 'Disable',
  );

  static String _trackName(String id, String? title, String? language) {
    final parts = [
      if (title != null && title.isNotEmpty) title,
      if (language != null && language.isNotEmpty) '[$language]',
    ];
    return parts.isEmpty ? 'Track $id' : 'Track $id - ${parts.join(' ')}';
  }

  @override
  Future<List<VlcTrackDescription>> getAudioTracks() async => [
    _disable,
    for (final track in _tracks.audio)
      if (int.tryParse(track.id) case final id?)
        VlcTrackDescription(
          id: id,
          name: _trackName(track.id, track.title, track.language),
          language: track.language,
        ),
  ];

  @override
  Future<void> setAudioTrack(int id) async {
    _ensureNotDisposed();
    if (id < 0) {
      await _player.setAudioTrack(AudioTrack.no());
      return;
    }
    final track = _tracks.audio.where((t) => t.id == '$id').firstOrNull;
    if (track == null) throw StateError('No audio track $id.');
    await _player.setAudioTrack(track);
  }

  @override
  Future<List<VlcTrackDescription>> getSubtitleTracks() async => [
    _disable,
    for (final track in _tracks.subtitle)
      if (int.tryParse(track.id) case final id?)
        VlcTrackDescription(
          id: id,
          name: _trackName(track.id, track.title, track.language),
          language: track.language,
        ),
  ];

  @override
  Future<void> setSubtitleTrack(int id) async {
    _ensureNotDisposed();
    if (id < 0) {
      await disableSubtitle();
      return;
    }
    final track = _tracks.subtitle.where((t) => t.id == '$id').firstOrNull;
    if (track == null) throw StateError('No subtitle track $id.');
    await _player.setSubtitleTrack(track);
  }

  @override
  Future<void> disableSubtitle() async {
    _ensureNotDisposed();
    _subtitleLines.value = const [];
    await _player.setSubtitleTrack(SubtitleTrack.no());
  }

  @override
  Future<void> addSubtitle(Uri uri) async {
    _ensureNotDisposed();
    await _player.setSubtitleTrack(SubtitleTrack.uri(uri.toString()));
  }

  @override
  Future<VlcMediaInfo> getMediaInfo() async {
    return VlcMediaInfo(
      duration: value.duration,
      videoTracks: [
        for (final t in _tracks.video)
          if (int.tryParse(t.id) != null)
            VlcMediaTrackInfo(
              type: 'video',
              codec: t.codec,
              language: t.language,
              bitrate: t.bitrate,
              width: t.w,
              height: t.h,
            ),
      ],
      audioTracks: [
        for (final t in _tracks.audio)
          if (int.tryParse(t.id) != null)
            VlcMediaTrackInfo(
              type: 'audio',
              codec: t.codec,
              language: t.language,
              bitrate: t.bitrate,
              channels: t.channelscount,
              sampleRate: t.samplerate,
            ),
      ],
      subtitleTracks: [
        for (final t in _tracks.subtitle)
          if (int.tryParse(t.id) != null)
            VlcMediaTrackInfo(
              type: 'text',
              codec: t.codec,
              language: t.language,
            ),
      ],
    );
  }

  // ------------------------------------------------------------------ stats

  int _readBytes = 0;
  DateTime? _statsAt;

  /// libmpv's counters in libVLC's shape. Bytes read are the cache's
  /// download speed summed over time; bytes demuxed are those less what sits
  /// ahead in the cache; pictures are the frame counter.
  @override
  Future<VlcMediaStats> getMediaStats() async {
    _ensureNotDisposed();
    final native = _native;
    if (native == null || _source == null || !_started) {
      return const VlcMediaStats();
    }
    final speed = double.tryParse(await native.getProperty('cache-speed')) ?? 0;
    final now = clock.now();
    final last = _statsAt;
    _statsAt = now;
    if (last != null && speed > 0) {
      final seconds = now.difference(last).inMicroseconds / 1e6;
      _readBytes += (speed * seconds.clamp(0, 5)).round();
    }
    var ahead = 0;
    try {
      final cache = jsonDecode(await native.getProperty('demuxer-cache-state'));
      if (cache is Map && cache['fw-bytes'] is num) {
        ahead = (cache['fw-bytes'] as num).toInt();
      }
    } on Object {
      ahead = 0;
    }
    // Bytes already in the cache count as read even before a speed sample.
    if (_readBytes < ahead) _readBytes = ahead;
    final frames =
        int.tryParse(await native.getProperty('estimated-frame-number')) ?? 0;
    final dropped =
        (int.tryParse(await native.getProperty('frame-drop-count')) ?? 0) +
        (int.tryParse(await native.getProperty('decoder-frame-drop-count')) ??
            0);
    final playedMs = _rawPosition.inMilliseconds;
    return VlcMediaStats(
      isAvailable: true,
      readBytes: _readBytes,
      inputBitrate: speed * 8 / 1000,
      demuxReadBytes: math.max(0, _readBytes - ahead),
      decodedVideo: frames,
      displayedPictures: frames,
      lostPictures: dropped,
      // mpv keeps no audio counter: the audio clock moving is the evidence.
      decodedAudio: playedMs ~/ 20,
      playedAudioBuffers: playedMs ~/ 20,
    );
  }

  // ---------------------------------------------------------------- helpers

  /// Notes what the engine had for [name] before SkyStream first sets it.
  Future<void> _rememberOriginal(String name) async {
    final native = _native;
    if (native == null || _disposed || _originals.containsKey(name)) return;
    try {
      _originals[name] = await native.getProperty(name);
    } on Object {
      // Unknown to this libmpv build: setting it will be refused too.
    }
  }

  Future<void> _setProperty(String name, String value) async {
    final native = _native;
    if (native == null || _disposed) return;
    try {
      await native.setProperty(name, value);
    } on Object catch (error) {
      // An option this libmpv build lacks is not a reason to stop.
      if (kDebugMode) debugPrint('[mpv] $name=$value refused: $error');
    }
  }

  static String _seconds(Duration duration) =>
      (duration.inMicroseconds / 1e6).toStringAsFixed(3);

  void _ensureNotDisposed() {
    if (_disposed) throw StateError('MpvPlayerController was disposed.');
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _lifecycle?.dispose();
    _watch?.cancel();
    _publishTimer?.cancel();
    _seekTimer?.cancel();
    _seekGiveUp?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    _native = null;
    unawaited(_player.dispose());
    if (_frameRateAsked) {
      unawaited(VlcDisplayFrameRate.release().catchError((Object _) {}));
    }
    _videoController?.dispose();
    _pendingSeek.dispose();
    _subtitleLines.dispose();
    _clock.dispose();
    super.dispose();
  }
}

/// Where playback is between position reports: the last report run on at
/// the playing speed, for at most [_kClockRunOn], and a seek's target while
/// one is on its way.
class _MpvClock extends ChangeNotifier implements VlcPlaybackClock {
  final Stopwatch _watch = Stopwatch()..start();

  Duration now() => _watch.elapsed;

  Duration _anchor = Duration.zero;
  Duration _anchorAt = Duration.zero;
  bool _running = false;
  double _speed = 1;
  Duration? _seekTarget;

  @override
  Duration get position {
    if (_seekTarget case final target?) return target;
    return _readingAt(now());
  }

  Duration _readingAt(Duration at) {
    if (!_running) return _anchor;
    var run = at - _anchorAt;
    if (run > _kClockRunOn) run = _kClockRunOn;
    if (run <= Duration.zero) return _anchor;
    return _anchor + run * _speed;
  }

  @override
  Duration? timeUntil(Duration target) {
    final at = now();
    final reading = position;
    if (target <= reading) return Duration.zero;
    if (!_running || _seekTarget != null) return null;
    final until = (target - _anchor) * (1 / _speed);
    final reachedAt = _anchorAt + until;
    if (reachedAt > _anchorAt + _kClockRunOn) return null;
    return reachedAt - at;
  }

  /// Takes a position report. Listeners hear of a start, a stop, a new
  /// speed or a jump; a report that only confirms the running reading (mpv
  /// sends one per frame) moves the anchor quietly.
  void report(
    Duration position, {
    required bool playing,
    required double speed,
  }) {
    if (_seekTarget != null) return;
    final at = now();
    final expected = _readingAt(at);
    final changed = playing != _running || speed != _speed;
    _anchor = position;
    _anchorAt = at;
    _running = playing;
    _speed = speed <= 0 ? 1 : speed;
    if (changed || (position - expected).abs() > _kClockJump) {
      notifyListeners();
    }
  }

  void seekTo(Duration target) {
    _seekTarget = target;
    notifyListeners();
  }

  void seekSettled(Duration position) {
    _seekTarget = null;
    _anchor = position;
    _anchorAt = now();
    notifyListeners();
  }

  void reset(Duration position) {
    _seekTarget = null;
    _anchor = position;
    _anchorAt = now();
    _running = false;
    notifyListeners();
  }
}
