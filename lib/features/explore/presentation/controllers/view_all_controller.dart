import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/logger/app_logger.dart';

import '../../../../core/domain/entity/multimedia_item.dart';
import '../../data/explore_tmdb_provider.dart';
import '../../data/explore_language_provider.dart';
import '../../data/explore_filter_provider.dart';
import '../view_all_screen.dart'; // for ViewAllCategory

part 'view_all_controller.g.dart';

class ViewAllState {
  final ViewAllCategory? category;
  final List<MultimediaItem> items;
  final int page;
  final bool isLoading;
  final bool hasMore;

  const ViewAllState({
    this.category,
    this.items = const [],
    this.page = 1,
    this.isLoading = false,
    this.hasMore = true,
  });

  ViewAllState copyWith({
    ViewAllCategory? category,
    List<MultimediaItem>? items,
    int? page,
    bool? isLoading,
    bool? hasMore,
  }) {
    return ViewAllState(
      category: category ?? this.category,
      items: items ?? this.items,
      page: page ?? this.page,
      isLoading: isLoading ?? this.isLoading,
      hasMore: hasMore ?? this.hasMore,
    );
  }
}

@riverpod
class ViewAllController extends _$ViewAllController {
  @override
  ViewAllState build(ViewAllCategory category) {
    ref.watch(languageProvider);
    ref.watch(exploreFilterProvider);
    return ViewAllState(category: category);
  }

  /// Further pages of a provider's row; null when its plugin cannot page.
  HomeSectionLoader? _loadPage;

  /// [initialItems] are page 1, the row as Home showed it. A provider's row
  /// pages on through [loadPage] where its plugin can; TMDB rows always can.
  void init(List<MultimediaItem> initialItems, {HomeSectionLoader? loadPage}) {
    if (state.items.isEmpty && state.page == 1) {
      _loadPage = loadPage;
      final pages =
          category != ViewAllCategory.providerContent || loadPage != null;
      state = state.copyWith(items: List.from(initialItems), hasMore: pages);
    }
  }

  /// The next page of a provider's row, past what is already listed.
  Future<void> _fetchProviderPage(HomeSectionLoader loadPage) async {
    final nextPage = state.page + 1;
    try {
      final result = await loadPage(nextPage);
      if (!ref.mounted) return;
      final seen = {for (final item in state.items) item.url};
      final fresh = [
        for (final item in result?.items ?? const <MultimediaItem>[])
          if (seen.add(item.url)) item,
      ];
      state = state.copyWith(
        items: [...state.items, ...fresh],
        page: nextPage,
        isLoading: false,
        // A page with nothing new ends it as well: a plugin that ignores the
        // page number answers page 1 again forever, still saying hasNext.
        hasMore: (result?.hasNext ?? false) && fresh.isNotEmpty,
      );
    } catch (error) {
      // Stopped rather than retried: the list asks again on every scroll
      // event near its end, and a failing page would be fetched for each.
      talker.warning('View more: page $nextPage failed: $error');
      if (ref.mounted) state = state.copyWith(isLoading: false, hasMore: false);
    }
  }

  Future<void> fetchNextPage() async {
    if (state.isLoading || !state.hasMore) return;

    state = state.copyWith(isLoading: true);

    final loadPage = _loadPage;
    if (category == ViewAllCategory.providerContent) {
      if (loadPage == null) {
        state = state.copyWith(hasMore: false, isLoading: false);
      } else {
        await _fetchProviderPage(loadPage);
      }
      return;
    }

    try {
      final tmdbService = ref.read(tmdbServiceProvider);
      final lang = ref.read(languageProvider);
      final filters = ref.read(exploreFilterProvider);
      final bool isEmpty = state.items.isEmpty;
      final nextPage = isEmpty ? 1 : state.page + 1;
      List<MultimediaItem> newItems = [];

      switch (category) {
        case ViewAllCategory.popularMovies:
          newItems = await tmdbService.getPopularMovies(
            language: lang,
            genreId: filters.selectedGenre?.id,
            year: filters.selectedYear,
            minRating: filters.minRating,
            page: nextPage,
          );
          break;
        case ViewAllCategory.popularTV:
          newItems = await tmdbService.getPopularTV(
            language: lang,
            genreId: filters.selectedGenre?.id,
            year: filters.selectedYear,
            minRating: filters.minRating,
            page: nextPage,
          );
          break;
        case ViewAllCategory.nowPlayingMovies:
          newItems = await tmdbService.getNowPlayingMovies(
            language: lang,
            genreId: filters.selectedGenre?.id,
            year: filters.selectedYear,
            minRating: filters.minRating,
            page: nextPage,
          );
          break;
        case ViewAllCategory.onTheAirTV:
          newItems = await tmdbService.getOnTheAirTV(
            language: lang,
            genreId: filters.selectedGenre?.id,
            year: filters.selectedYear,
            minRating: filters.minRating,
            page: nextPage,
          );
          break;
        case ViewAllCategory.topRatedMovies:
          newItems = await tmdbService.getTopRated(
            language: lang,
            genreId: filters.selectedGenre?.id,
            year: filters.selectedYear,
            minRating: filters.minRating,
            page: nextPage,
          );
          break;
        case ViewAllCategory.topRatedTV:
          newItems = await tmdbService.getTopRatedTV(
            language: lang,
            genreId: filters.selectedGenre?.id,
            year: filters.selectedYear,
            minRating: filters.minRating,
            page: nextPage,
          );
          break;
        case ViewAllCategory.airingTodayTV:
          newItems = await tmdbService.getAiringTodayTV(
            language: lang,
            genreId: filters.selectedGenre?.id,
            year: filters.selectedYear,
            minRating: filters.minRating,
            page: nextPage,
          );
          break;
        case ViewAllCategory.trending:
          newItems = await tmdbService.getTrending(
            language: lang,
            genreId: filters.selectedGenre?.id,
            year: filters.selectedYear,
            minRating: filters.minRating,
            page: nextPage,
          );
          break;
        case ViewAllCategory.trendingTV:
          newItems = await tmdbService.getTrendingTV(
            language: lang,
            genreId: filters.selectedGenre?.id,
            year: filters.selectedYear,
            minRating: filters.minRating,
            page: nextPage,
          );
          break;
        case ViewAllCategory.providerContent:
          return; // Paged above, by its provider.
      }

      if (newItems.isEmpty) {
        state = state.copyWith(hasMore: false, isLoading: false);
      } else {
        state = state.copyWith(
          items: [...state.items, ...newItems],
          page: nextPage,
          isLoading: false,
        );
      }
    } catch (e) {
      state = state.copyWith(isLoading: false);
    }
  }
}
