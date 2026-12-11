import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/simkl_service.dart';
import '../data/trakt_service.dart';
import '../data/mal_service.dart';
import '../data/anilist_service.dart';

part 'tracking_auth_provider.g.dart';

@riverpod
class TrackingAuth extends _$TrackingAuth {
  @override
  FutureOr<Map<String, bool>> build() async {
    final simkl = ref.watch(simklServiceProvider);
    final trakt = ref.watch(traktServiceProvider);
    final mal = ref.watch(malServiceProvider);
    final anilist = ref.watch(aniListServiceProvider);

    // Asked together, and each on its own: one tracker whose stored session
    // can't be read must not turn every tile to "Unknown".
    final answers = await Future.wait([
      for (final service in [simkl, trakt, mal, anilist])
        service.isLoggedIn.catchError((Object _) => false),
    ]);
    return {
      'simkl': answers[0],
      'trakt': answers[1],
      'mal': answers[2],
      'anilist': answers[3],
    };
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async => await build());
  }
}
