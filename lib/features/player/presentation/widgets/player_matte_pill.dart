import 'package:flutter/material.dart';
import 'package:skystream/shared/widgets/matte_glass_pill.dart';

/// The matte behind a group of the player's bottom-bar controls.
///
/// Solid, not frosted: a backdrop blur over the video re-reads and re-blurs
/// the moving picture on every frame the bar is up. That made playback stutter
/// whenever the controls were open on Windows and on TV boxes (upstream #166),
/// and over the macOS/iOS platform view any filter layer risks black frames.
/// A denser tint keeps the pill as legible as the glass was.
class PlayerMattePill extends StatelessWidget {
  const PlayerMattePill({super.key, required this.child});

  final Widget child;

  /// The glass's tint at the density its blur used to add.
  static const surface = Color(0x8C181C20);

  @override
  Widget build(BuildContext context) {
    return MatteGlassPill(
      frosted: false,
      surfaceColor: surface,
      child: child,
    );
  }
}
