import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:vlc_player/vlc_player.dart';

import '../../../settings/presentation/player_settings_provider.dart';
import '../../domain/subtitle_cues.dart';
import '../vlc/side_car_subtitle_view.dart';
import 'mpv_player_controller.dart';

/// The picture of an [MpvPlayerController], in the slot the VLC engine's
/// `VlcPlayer` takes on the player screen.
///
/// Only the picture: the screen draws the controls and the subtitles, and
/// the controller handles wakelock and backgrounding as the VLC engine does,
/// so media_kit's own handling of each is off.
class MpvVideoView extends StatelessWidget {
  const MpvVideoView({
    required this.controller,
    required this.fit,
    this.backgroundColor = Colors.black,
    super.key,
  });

  final MpvPlayerController controller;
  final VlcVideoFit fit;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<VideoController>(
    valueListenable: controller.videoController,
    // Keyed by the video controller: a rebuilt engine (another video
    // output) gets a fresh view rather than the old one's surface.
    builder: (context, video, _) => Video(
      key: ObjectKey(video),
      controller: video,
      fit: boxFitFor(fit),
      fill: backgroundColor,
      // No controls of media_kit's: the screen draws its own.
      controls: null,
      wakelock: false,
      pauseUponEnteringBackgroundMode: false,
      subtitleViewConfiguration: const SubtitleViewConfiguration(
        visible: false,
      ),
    ),
  );

  /// The screen's fit as Flutter's.
  static BoxFit boxFitFor(VlcVideoFit fit) => switch (fit) {
    VlcVideoFit.contain => BoxFit.contain,
    VlcVideoFit.cover => BoxFit.cover,
    VlcVideoFit.fill => BoxFit.fill,
    VlcVideoFit.none => BoxFit.none,
  };
}

/// The subtitle lines inside the video the mpv engine reads out, drawn in
/// the viewer's style by the same layer as SkyStream's own subtitle files.
class MpvSubtitleLayer extends StatelessWidget {
  const MpvSubtitleLayer({
    required this.controller,
    required this.settings,
    this.bottomInset = 0,
    super.key,
  });

  final MpvPlayerController controller;
  final PlayerSettings settings;
  final double bottomInset;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<String>>(
    valueListenable: controller.subtitleLines,
    builder: (context, lines, _) => SubtitleCueLayer(
      cues: [
        for (final line in lines)
          SubtitleCue(
            start: Duration.zero,
            end: Duration.zero,
            spans: [SubtitleSpan(line)],
          ),
      ],
      settings: settings,
      bottomInset: bottomInset,
    ),
  );
}
