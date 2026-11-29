import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_ar_apc.dart';
import 'app_localizations_as.dart';
import 'app_localizations_az.dart';
import 'app_localizations_be.dart';
import 'app_localizations_bg.dart';
import 'app_localizations_bn.dart';
import 'app_localizations_cs.dart';
import 'app_localizations_de.dart';
import 'app_localizations_el.dart';
import 'app_localizations_es.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_gu.dart';
import 'app_localizations_he.dart';
import 'app_localizations_hi.dart';
import 'app_localizations_hr.dart';
import 'app_localizations_hu.dart';
import 'app_localizations_id.dart';
import 'app_localizations_it.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_kn.dart';
import 'app_localizations_ko.dart';
import 'app_localizations_lv.dart';
import 'app_localizations_mk.dart';
import 'app_localizations_ml.dart';
import 'app_localizations_mr.dart';
import 'app_localizations_nl.dart';
import 'app_localizations_pa.dart';
import 'app_localizations_pl.dart';
import 'app_localizations_pt.dart';
import 'app_localizations_pt_BR.dart';
import 'app_localizations_ro.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_sv.dart';
import 'app_localizations_ta.dart';
import 'app_localizations_te.dart';
import 'app_localizations_tr.dart';
import 'app_localizations_uk.dart';
import 'app_localizations_ur.dart';
import 'app_localizations_vi.dart';
import 'app_localizations_zh.dart';
import 'app_localizations_zh_Hant.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
/// ```
abstract class AppLocalizations {
  AppLocalizations([String locale = 'en']) : _locale = locale;

  final String _locale;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// The default locale: `en`.
  static AppLocalizations get instance => AppLocalizations();

  /// The current locale: `en` by default, overridable via `setLocale`.
  Locale get currentLocale => Locale(_locale);

  /// The list of supported locales.
  static Iterable<Locale> get supportedLocales => _supported;

  /// The name of the current locale, in the current locale's language.
  String get languageName;

  String get appTitle;

  String get languageName;

  String get addonHealthChecking;

  String addonHealthWorking(int ms);

  String get addonHealthUnavailable;

  String get home;

  String get search;

  String get explore;

  String get exploreAnime;

  String get exploreMovies;

  String get library;

  String get settings;

  String get extensions;

  String get aniyomiExtensions;

  String get aniyomiExtensionsSubtitle;

  String get updateAvailable;

  String get retry;

  String get factoryReset;

  String get startupError;

  String get general;

  String get appTheme;

  String get recordWatchHistory;

  String get fullScreenMode;

  String get fullScreenModeSubtitle;

  String get defaultHomeScreen;

  String get titlePosition;

  String get titlePositionBelowPoster;

  String get titlePositionInsidePoster;

  String get player;

  String get defaultPlayer;

  String get leftGesture;

  String get rightGesture;

  String get doubleTapToSeek;

  String get swipeToSeek;

  String get seekDuration;

  String get defaultResizeMode;

  String get hardwareDecoding;

  String get network;

  String get dnsOverHttps;

  String get dohProvider;

  String get githubProxy;

  String get githubProxySubtitle;

  String get manageExtensions;

  String get appData;

  String get resetDataKeepExtensions;

  String get developer;

  String get developerOptions;

  String get about;

  String get version;

  String get openSourceLicences;

  String get openSourceLicencesSubtitle;

  String get appLegalese;

  String get enabled;

  String get disabled;

  String get discord;

  String get discordSubtitle;

  String get telegram;

  String get telegramSubtitle;

  String developedBy(String name);

  String get system;

  String get dark;

  String get light;

  String get later;

  String get updateNow;

  String get save;

  String get cancel;

  String get close;

  String get delete;

  String get viewDetails;

  String get clearAll;

  String get clearAllHistory;

  String get all;

  String get none;

  String get confirmDownload;

  String get downloadNow;

  String get selectSource;

  String get downloadUnavailable;

  String get selectAnotherSource;

  String get watchHistoryCleared;

  String get downloadingUpdate;

  String errorPrefix(String message);

  String updateAvailableTag(String tag);

  String get selectProviderToStart;

  String get tapExtensionIcon;

  String get continueWatching;

  String get noInternetConnection;

  String get siteNotReachable;

  String get checkConnectionOrDownloads;

  String get tryVpnOrConnection;

  String errorDetails(String error);

  String get goToDownloads;

  String get selectProvider;

  String get searchHint;

  String get searchFavoriteContent;

  String get pressSearchOrEnter;

  String get recentSearches;

  String removeFromSearchHistory(String query);

  String get noResultsFound;

  String get couldNotLoadTrending;

  String get popularMovies;

  String get popularTVShows;

  String get newMovies;

  String get newTVShows;

  String get featuredMovies;

  String get featuredTVShows;

  String get lastVideosTVShows;

  String get downloads;

  String get bookmarks;

  String get noDownloadsYet;

  String episodesCount(int count, int done);

  String get deleteAllEpisodes;

  String confirmDeleteAllEpisodes(int count, String title);

  String get deleteAll;

  String get completed;

  String get statusQueued;

  String get statusDownloading;

  String get statusFinished;

  String get statusFailed;

  String get statusCanceled;

  String get statusPaused;

  String get statusWaiting;

  String get fileNotFoundRemoving;

  String get fileNotFound;

  String get deleteDownload;

  String get confirmDeleteDownload;

  String get libraryEmpty;

  String get language;

  String get english;

  String get hindi;

  String get kannada;

  String get unknown;

  String get recommended;

  String get on;

  String get off;

  String get installRemoveProviders;

  String get resetDataSubtitle;

  String get factoryResetSubtitle;

  String get developerOptionsSubtitle;

  String get loading;

  String get sec;

  String get min;

  String playerRewindSeconds(int count);

  String playerForwardSeconds(int count);

  String get internalPlayer;

  String get builtInPlayer;

  String get customNotSet;

  String selectGesture(String side);

  String get left;

  String get right;

  String get selectSeekDuration;

  String get subtitleSettings;

  String size(int size);

  String get background;

  String get customDohUrlLabel;

  String get enterCustomDohUrl;

  String get chooseTheme;

  String get resetDataDialogTitle;

  String get resetDataDialogContent;

  String get factoryResetDialogTitle;

  String get factoryResetDialogContent;

  String get selectLanguage;

  String get synopsis;

  String get noDescription;

  String get videoAlreadyDownloadedPrompt;

  String get playNow;

  String get upNext;

  String get deleteDownloadPrompt;

  String get deleteDownloadConfirmation;

  String get no;

  String get yesDelete;

  String get downloadPaused;

  String get downloading;

  String get speed;

  String get remaining;

  String get resume;

  String get pause;

  String get torrentContent;

  String get audioTracks;

  String get noAudioTracks;

  String get subtitles;

  String get options;

  String get noSubtitlesFound;

  String get playbackSpeed;

  String get subtitleOptions;

  String get hlsSubtitleWarning;

  String get loadFromDevice;

  String get syncDelay;

  String get styleSettings;

  String get searchOnline;

  String get subtitleSync;

  String get subtitleDelayWarning;

  String get resetDelay;

  String get subtitleStyles;

  String get resetToDefault;

  String get fontSize;

  String get verticalPosition;

  String get textColor;

  String get backgroundColor;

  String get backgroundOpacity;

  String get subtitleSearch;

  String get searchSubtitleNameHint;

  String get enterSearchSubtitlePrompt;

  String get noSubtitleResults;

  String get downloadingApplyingSubtitle;

  String get failedToDownloadSubtitle;

  String get failedToLoadSubtitles;

  String get noReposFound;

  String get downloadAllProviders;

  String get removeRepository;

  String get addRepo;

  String get extensionsNotInRepos;

  String get noLongerInRepo;

  String get addRepoToBrowse;

  String get debugExtensions;

  String removeRepoConfirm(String repoName);

  String get removeRepoWarning;

  String get addRepository;

  String get repoUrlOrShortcode;

  String get assetPlugin;

  String get installed;

  String get repositories;

  String get noExtensionsInstalled;

  String get browseRepositoriesToInstall;

  String get browseRepositories;

  String get addRepoDescription;

  String updateTo(String version);

  String get install;

  String get installFromThisRepository;

  String installFromThisRepositoryTitle(String pluginName);

  String installFromThisRepositoryMessage(String source, String version, String repoName, String repoName);

  String get discoverSearchHint;

  String get discoverClearSearch;

  String get discoverNeedsWebSetup;

  String get discoverOpenSetup;

  String get error;

  String get ok;

  String pluginSettings(String pluginName);

  String get movies;

  String get series;

  String get anime;

  String get liveStreams;

  String get debug;

  String extensionsUpdated(Object count);

  String extensionsNewRepositories(String source, int count, String source);

  String extensionsNewPlugins(String repository, int count, String repository);

  String get invalidNavigation;

  String get startOver;

  String get goBack;

  String get restartApp;

  String get resolving;

  String get downloaded;

  String get download;

  String get debugOnlyFeature;

  String get streamUrl;

  String get play;

  String get verifyingSourceSize;

  String get fileSaveLocationNotification;

  String get resumingPlayback;

  String pausedAt(String time);

  String resumesAutomatically(int count);

  String get resumeNow;

  String get playbackError;

  String get confirmClearHistory;

  String seasonWithNumber(Object number);

  String get starting;

  String percentWatched(int percent);

  String get sub;

  String get dub;

  String playEpisode(String label, Object season, Object episode);

  String playEpisodeOnly(String label, int episode);

  String get debugTools;

  String get playLocalVideo;

  String get playLocalVideoSubtitle;

  String get streamUrlSubtitle;

  String get streamTorrent;

  String get streamTorrentSubtitle;

  String get loadPluginFromAssets;

  String get enterVideoUrlHint;

  String get networkStream;

  String removedFromHistory(String title);

  String get custom;

  String get refreshingLiveStream;

  String get removeFromHistory;

  String get live;

  String get volume;

  String get decrease;

  String get increase;

  String get brightness;

  String get fit;

  String get zoom;

  String get stretch;

  String titleWithParam(String title);

  String sourceWithParam(String source);

  String sizeWithParam(String size);

  String usingInternalPlayerError(String error);

  String externalPlayerCannotSendHeaders(String playerName, String headers);

  String playerNotDetected(String playerName);

  String seasonWithEpisodes(Object number, int count);

  String get cloudflare;

  String get google;

  String get adguard;

  String get dnsWatch;

  String get quad9;

  String get dnsSb;

  String get canadianShield;

  String get tmdb;

  String selectSourceForPlayer(String playerName);

  String get noPluginsInstalled;

  String get noPluginsMessage;

  String get goToExtensions;

  String get availableSources;

  String get seasons;

  String get episodes;

  String get selectSourceToPlay;

  String episodeCountOnly(Object count);

  String get noEpisodesFound;

  String get local;

  String get remote;

  String get torrent;

  String get unlock;

  String get lock;

  String get sources;

  String get tracks;

  String get content;

  String get stats;

  String get resize;

  String get next;

  String get previous;

  String get pip;

  String get rotate;

  String get windowed;

  String get fullscreen;

  String get movieDetails;

  String get showDetails;

  String get tagline;

  String get status;

  String get releaseDate;

  String get firstAirDate;

  String get originalLanguage;

  String get originCountry;

  String get budgetLabel;

  String get revenueLabel;

  String get paused;

  String get watched;

  String get watching;

  String get lastWatched;

  String get movie;

  String get tvShow;

  String get failedToLoadContent;

  String get director;

  String get creator;

  String get showMore;

  String get showLess;

  String get viewAll;

  String seasonsCount(int count);

  String get noInternetError;

  String get timeoutError;

  String get serverError;

  String get contentNotFoundError;

  String get accessDeniedError;

  String get serviceUnavailableError;

  String get generalError;

  String get skip;

  String get skipIntro;

  String get skipOutro;

  String get skipRecap;

  String get goLive;

  String get dismiss;

  String get nextUp;

  String sourceAttempt(int index, int total);

  String get trying;

  String get failed;

  String get selected;

  String get playing;

  String get pending;

  String get openSubtitles;

  String get subDl;

  String get subSource;

  String get unmeteredQualityPreference;

  String get playerNotOnThisDevice;

  String get mobileQualityPreference;

  String get anyNoPreference;

  String get subtitleAccounts;

  String get accounts;

  String get notLoggedIn;

  String loggedInAs(String username);

  String get apiKeyConfigured;

  String get keyNotSet;

  String get testConnection;

  String get connectedSuccessfully;

  String get connectionFailed;

  String get username;

  String get password;

  String get noAccountRegister;

  String get apiKey;

  String get email;

  String get fetchMyApiKey;

  String get keyVerified;

  String get invalidApiKey;

  String get openSubtitlesAuthSubtitle;

  String get subDlAuthSubtitle;

  String get orFetchViaAccount;

  String get subSourceAuthSubtitle;

  String get apiKeyOptionalOverride;

  String get enterKeyToOverrideDefault;

  String get getApiKeyFromProfile;

  String get qualityNotGuaranteed;

  String get keepSourcesOriginalOrder;

  String get openLink;

  String get diagnostics;

  String get viewLogs;

  String get viewLogsSubtitle;

  String get clearCache;

  String get clearCacheSubtitle;

  String get clearCacheDialogTitle;

  String get clearCacheDialogContent;

  String get clearCacheNow;

  String get cacheCleared;

  String get calculating;

  String get playerControls;

  String get playerControlsSubtitle;

  String get showPip;

  String get showResize;

  String get showRotate;

  String get showPlaybackSpeed;

  String get showVolume;

  String get showEpisodeNavigation;

  String get playerNoProviderSelected;

  String get playerNothingToPlay;

  String playerCouldNotLoadSources(String error);

  String get playerResolutionCancelled;

  String get playerNoStreamsFound;

  String get playerDrmWidevine;

  String get playerDrmPlayReady;

  String get playerDrmLicenceServer;

  String get playerDrmUnknown;

  String playerPlaybackFailed(String error);

  String playerNoSourcesPlayable(int count);

  String playerNoSourcesPlayableWithReason(String reason, int count, String reason);

  String get playerPreparingTorrent;

  String playerTorrentPeers(int connected, int total, String speed, String loaded);

  String get playerReasonTorrentNotPrepared;

  String get playerReasonNoPlayableAddress;

  String get playerReasonLiveFeedDropped;

  String get playerReasonStreamEndedEarly;

  String get playerReasonPlaybackError;

  String get playerReasonSourceStoppedResponding;

  String get playerReasonSourceNeverStarted;

  String get playerReasonNetworkDropped;

  String get playerReasonSkipped;

  String get playerSkipSource;

  String get playerSourceReachable;

  String get playerReasonStreamEndedBeforePlaying;

  String playerFinished(String title);

  String get playerReconnecting;

  String get playerWaitingForNetwork;

  String get playerSpeedNormal;

  String get torrentStats;

  String get original;

  String playerCouldNotReadTracks(String error);

  String playerTrackNumber(int id);

  String get subtitleDelay;

  String get playerSourceRestoredPrevious;

  String get playerTorrentFileNotReady;

  String get torrentFiles;

  String get audio;

  String get noAudioTracksReported;

  String get loadSubtitleFile;

  String get searchSubtitlesOnline;

  String get searchOnlineSubtitles;

  String get subtitleLanguage;

  String get subtitleDownloadFailed;

  String subtitleSearchFailed(String error);

  String get subtitleSearchPrompt;

  String get noSubtitlesFoundTryAnother;

  String get seedsPeers;

  String get subtitleAppearanceNote;

  String get textSize;

  String get subtitleTextColour;

  String get resetSubtitleAppearance;

  String get resetSubtitleAppearanceSubtitle;

  String get subtitlePreviewSample;

  String subtitleBackgroundSummary(String color, int percent);

  String get opacityOff;

  String opacityPercent(int percent);

  String get colorWhite;

  String get colorYellow;

  String get colorCyan;

  String get colorGreen;

  String get colorMagenta;

  String get colorRed;

  String get colorBlack;

  String get colorDarkGrey;

  String get subtitleStyle;

  String subtitleStyleSummary(int size, String color);

  String get subtitleBackgroundOpacity;

  String get subtitleOutline;

  String get subtitleOutlineNone;

  String get subtitleOutlineThin;

  String get subtitleOutlineNormal;

  String get subtitleOutlineThick;

  String get subtitlePosition;

  String get subtitlePositionBottom;

  String subtitlePositionRaised(int percent);

  String get subtitleBold;

  String get subtitleFont;

  String get subtitleFontDefault;

  String get subtitleFontSerif;

  String get subtitleFontMonospace;

  String get subtitleTextOpacity;

  String subtitlePercent(int percent);

  String get subtitleEncoding;

  String get subtitleEncodingAuto;

  String get subtitleEncodingCentralEuropean;

  String get subtitleEncodingCyrillic;

  String get subtitleEncodingWestern;

  String get subtitleEncodingGreek;

  String get subtitleEncodingTurkish;

  String get subtitleEncodingHebrew;

  String get subtitleEncodingArabic;

  String get subtitleEncodingBaltic;

  String get subtitleEncodingVietnamese;

  String get subtitleNextTime;

  String get subtitleNextTimeNote;

  String get resetSubtitleStyle;

  String get stepperDecrease;

  String get stepperIncrease;

  String get playerNowPlaying;

  String get playerQualityFilterDropped;

  String playerSeeders(int count);

  String get playerFiles;

  String playerSeasonEpisode(int season, int episode);

  String playerEpisodeNumber(int episode);

  String playerRuntimeMinutes(int count);

  String get audioDelay;

  String get subtitleSearchTitleFallback;

  String get subtitleSearchSeasonFallback;

  String get sourcesSearching;

  String get sourcesEmptyFiltered;

  String get sourcesEmptyNoTmdbId;

  String get sourcesEmptyNoScrapers;

  String get sourcesEmptyAllFailed;

  String sourcesEmptySomeFailed(int failed, int total);

  String get sourcesEmptyNothingFound;

  String get subtitleDefault;

  String get subtitleDefaultAuto;

  String get subtitleDefaultAutoDetail;

  String get subtitleDefaultOffDetail;

  String get audioLanguage;

  String get audioLanguageAuto;

  String get audioLanguageAutoDetail;

  String get networkBuffer;

  String get networkBufferSubtitle;

  String get selectNetworkBuffer;

  String playerGettingLinks(String plugin);

  String get playerSourceChecking;

  String get playerSourceOpening;

  String get playerSourceNotChecked;

  String get playerReasonNoAnswer;

  String get playerSourceUnplayable;

  String get playerSourceCannotSeek;

  String get playerSourceNotVideo;

  String get nuvioPlugins;

  String get nuvioSearchForStreams;

  String get nuvioChooseEpisode;

  String nuvioScraperCount(int count);

  String get stremioAddons;

  String get stremioSearchAddons;

  String stremioSearchAddonsForEpisode(int season, int episode);

  String stremioAddonCount(int count);

  String get addonSourcesSearchTooltip;

  String get addonSourcesCloseSearchTooltip;

  String get addonSourcesSearchHint;

  String get addonSourcesNoMatchFilter;

  String get addonManageSearchHint;

  String addonManageNoMatch(String query);

  String get cloudStream;

  String get searchTagSkyStream;

  String get searchTagStremio;

  String get searchTagNuvio;

  String get searchNuvioSeriesFailed;

  String get cloudStreamExtensions;

  String get cloudStreamExtensionsSubtitle;

  String get cloudStreamOn;

  String get cloudStreamOff;

  String get cloudStreamCheckUpdates;

  String cloudStreamCheckUpdatesCount(int count);

  String get cloudStreamChecking;

  String get cloudStreamAddRepositoryTitle;

  String get cloudStreamAddRepositoryMessage;

  String get cloudStreamAdd;

  String cloudStreamRepositoryAdded(String name, String name, int count);

  String cloudStreamCouldNotAdd(String error);

  String get cloudStreamUpToDate;

  String cloudStreamUpdatesAvailable(int count);

  String cloudStreamCouldNotCheck(String names);

  String cloudStreamCouldNotCheckRepository(String name, String error);

  String get cloudStreamRemove;

  String cloudStreamCouldNotRemove(String name, String error);

  String get cloudStreamNoRepositories;

  String cloudStreamRepositorySummary(int count, int installed);

  String get cloudStreamLastCheckFailed;

  String get cloudStreamRefreshRepository;

  String cloudStreamProviders(String names);

  String cloudStreamCouldNotLoad(String error);

  String get cloudStreamUpdate;

  String get cloudStreamUninstall;

  String cloudStreamInstalled(String name);

  String cloudStreamUpdated(String name);

  String cloudStreamUninstalled(String name);

  String cloudStreamInstalledNotLoading(String name, String error);

  String cloudStreamFailed(String error);

  String get cloudStreamStatusDown;

  String get cloudStreamStatusSlow;

  String get cloudStreamStatusBeta;

  String get clearanceVerify;

  String checksCheckingAll(int count);

  String checksNeedYou(int count);

  String checksCleared(int count);

  String checksChecking(int count);

  String checksFailed(int count);

  String checksOpening(String site);

  String get checksVerifyAll;

  String get checksShow;

  String get checksHide;

  String checkStateChecking(int seconds);

  String get checkStateNeedsYou;

  String checkStateOpening(int seconds);

  String get checkStateCleared;

  String get checkStateSearchingAgain;

  String get checkStateUnreachable;

  String get checkStateBlocked;

  String checkStateSentElsewhere(String host);

  String get checkStateStillNotCleared;

  String get checkStateOutdated;

  String get checkStateTooOld;

  String get checkStateIneffective;

  String get checkStateKeepsAsking;

  String get checkUpdateWebView;

  String get checkAskAgain;

  String get checkQuietNote;

  String checkMovedFrom(String site);

  String get checkCloudStreamExtension;

  String checkLineChecking(String site, int seconds);

  String checkLineNeedsYou(String site);

  String get extensionSheetCantShow;

  String get extensionSheetClose;

  String get extensionSheetForceClose;

  String get extensionSheetMore;

  String extensionSheetError(String error);

  String get extensionCopied;

  String get extensionOpenLink;

  String get cloudStreamSettings;

  String get cloudStreamSettingsApplying;

  String cloudStreamSettingsApplied(String name);

  String cloudStreamSettingsFailed(String name, String error);

  String cloudStreamSettingsApplyFailed(String name, String error);

  String get cloudStreamSupport;

  String cloudStreamSupportFailed(String name, String error);

  String cloudStreamSettingsStopped(String name, String error);

  String get swipeAgainToBoost;

  String get showStatusOngoing;

  String get showStatusCompleted;

  String get comingSoon;

  String episodeAirsOn(String date);

  String seasonNumberAndName(Object number, String name);

  String castLine(String names);

  String get actorRoleMain;

  String get actorRoleSupporting;

  String get actorRoleBackground;

  String get playerQuality;

  String get playerQualityAuto;

  String playerQualityAutoPlaying(String height);

  String get networkBufferAuto;

  String get networkBufferAutoHint;

  String get devQoeLog;

  String get devQoeLogSubtitle;

  String get playerGoLive;

  String playerBehindLive(String time);

  String get cloudStreamUpdateAll;

  String get cloudStreamUpdatingAll;

  String get cloudStreamInstallAll;

  String get cloudStreamInstallingAll;

  String cloudStreamInstalledAll(int count);

  String cloudStreamCouldNotInstallAll(String names);

  String get providerSearchHint;

  String get providerDetailsTitle;

  String get providerDetailsType;

  String get providerDetailsFrom;

  String get providerDetailsId;

  String get fontSizeDescription;

  @override
  String toString() => 'AppLocalizations(locale: $_locale)';
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => _supported.contains(locale);

  @override
  Future<AppLocalizations> load(Locale locale) async =>
      SynchronousFuture<AppLocalizations>(AppLocalizations(locale));

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppLocalizations> old) => false;
}

final _supported = <Locale>{
    Locale('ar'),
    Locale('ar', 'apc'),
    Locale('as'),
    Locale('az'),
    Locale('be'),
    Locale('bg'),
    Locale('bn'),
    Locale('cs'),
    Locale('de'),
    Locale('el'),
    Locale('en'),
    Locale('es'),
    Locale('fr'),
    Locale('gu'),
    Locale('he'),
    Locale('hi'),
    Locale('hr'),
    Locale('hu'),
    Locale('id'),
    Locale('it'),
    Locale('ja'),
    Locale('kn'),
    Locale('ko'),
    Locale('lv'),
    Locale('mk'),
    Locale('ml'),
    Locale('mr'),
    Locale('nl'),
    Locale('pa'),
    Locale('pl'),
    Locale('pt'),
    Locale('pt', 'BR'),
    Locale('ro'),
    Locale('ru'),
    Locale('sv'),
    Locale('ta'),
    Locale('te'),
    Locale('tr'),
    Locale('uk'),
    Locale('ur'),
    Locale('vi'),
    Locale('zh'),
    Locale('zh', 'Hant'),
};
