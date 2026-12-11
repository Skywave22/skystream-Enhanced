import 'package:flutter/services.dart';

import 'vlc_player_config.dart';

/// A television's refresh rate for a video this plugin doesn't draw.
///
/// [VlcPlayer] asks for one itself (see [VlcFrameRateMatch]). This is the
/// same request for another engine in the app (libmpv): the activity window's
/// `preferredDisplayModeId`, among modes of the panel's own resolution, and
/// with [VlcFrameRateMatch.seamless] only the rates it reaches without
/// blanking.
///
/// Android only: elsewhere the calls fail with a [MissingPluginException].
abstract final class VlcDisplayFrameRate {
  static const MethodChannel _methods = MethodChannel('vlc_player');

  /// Asks for a refresh rate [frameRate] divides, under [policy].
  static Future<void> match(double frameRate, VlcFrameRateMatch policy) =>
      _methods.invokeMethod<void>('matchDisplayFrameRate', {
        'frameRate': frameRate,
        'policy': policy.name,
      });

  /// Hands the display back to the system's choice.
  static Future<void> release() =>
      _methods.invokeMethod<void>('releaseDisplayFrameRate');
}
