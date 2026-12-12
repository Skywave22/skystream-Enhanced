// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Czech (`cs`).
class AppLocalizationsCs extends AppLocalizations {
  AppLocalizationsCs([String locale = 'cs']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Čeština';

  @override
  String get addonHealthChecking => 'Checking add-on…';

  @override
  String addonHealthWorking(int ms) {
    return 'Working · $ms ms';
  }

  @override
  String get addonHealthUnavailable => 'Unavailable';

  @override
  String get home => 'Domů';

  @override
  String get search => 'Hledat';

  @override
  String get explore => 'Prozkoumat';

  @override
  String get exploreAnime => 'Prozkoumat anime';

  @override
  String get exploreMovies => 'Prozkoumat filmy';

  @override
  String get library => 'Knihovna';

  @override
  String get settings => 'Nastavení';

  @override
  String get extensions => 'Rozšíření';

  @override
  String get aniyomiExtensions => 'Aniyomi Extensions';

  @override
  String get aniyomiExtensionsSubtitle =>
      'Install and manage Aniyomi (.jar) extensions';

  @override
  String get updateAvailable => 'Dostupná aktualizace';

  @override
  String get retry => 'Zkusit znovu';

  @override
  String get factoryReset => 'Tovární nastavení';

  @override
  String get startupError => 'Chyba při spuštění';

  @override
  String get general => 'Obecné';

  @override
  String get appTheme => 'Motiv aplikace';

  @override
  String get recordWatchHistory => 'Zaznamenávat historii sledování';

  @override
  String get fullScreenMode => 'Celá obrazovka';

  @override
  String get fullScreenModeSubtitle => 'Přepne na televizní rozhraní';

  @override
  String get defaultHomeScreen => 'Výchozí domovská obrazovka';

  @override
  String get titlePosition => 'Pozice názvu';

  @override
  String get titlePositionBelowPoster => 'Pod plakátem';

  @override
  String get titlePositionInsidePoster => 'Na plakátu';

  @override
  String get player => 'Přehrávač';

  @override
  String get defaultPlayer => 'Výchozí přehrávač';

  @override
  String get leftGesture => 'Levé gesto';

  @override
  String get rightGesture => 'Pravé gesto';

  @override
  String get doubleTapToSeek => 'Poklepáním posunout';

  @override
  String get swipeToSeek => 'Přejetím posunout';

  @override
  String get seekDuration => 'Délka posunu';

  @override
  String get defaultResizeMode => 'Výchozí režim velikosti';

  @override
  String get hardwareDecoding => 'Hardwarové dekódování';

  @override
  String get network => 'Síť';

  @override
  String get dnsOverHttps => 'DNS přes HTTPS';

  @override
  String get dohProvider => 'Poskytovatel DoH';

  @override
  String get githubProxy => 'Proxy GitHubu';

  @override
  String get githubProxySubtitle =>
      'Směrovat stahování rozšíření přes jsDelivr a obejít tak blokování poskytovatelem.';

  @override
  String get manageExtensions => 'Spravovat rozšíření';

  @override
  String get appData => 'Data aplikace';

  @override
  String get resetDataKeepExtensions => 'Resetovat data (ponechat rozšíření)';

  @override
  String get developer => 'Vývojář';

  @override
  String get developerOptions => 'Možnosti pro vývojáře';

  @override
  String get about => 'O aplikaci';

  @override
  String get version => 'Verze';

  @override
  String get openSourceLicences => 'Open-source licences';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream is free software under the GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 SkyStream contributors.\nSkyStream is free software: you can redistribute it and modify it under the terms of the GNU General Public License, version 3. It comes with ABSOLUTELY NO WARRANTY. Its source code is at github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Povoleno';

  @override
  String get disabled => 'Zakázáno';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Připojte se k našemu serveru';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Připojte se k našemu kanálu';

  @override
  String developedBy(String name) {
    return 'Developed by $name';
  }

  @override
  String get system => 'Systém';

  @override
  String get dark => 'Tmavý';

  @override
  String get light => 'Světlý';

  @override
  String get later => 'Později';

  @override
  String get updateNow => 'Aktualizovat nyní';

  @override
  String get save => 'Uložit';

  @override
  String get cancel => 'Zrušit';

  @override
  String get close => 'Zavřít';

  @override
  String get delete => 'Smazat';

  @override
  String get viewDetails => 'Zobrazit podrobnosti';

  @override
  String get clearAll => 'Vymazat vše';

  @override
  String get clearAllHistory => 'Vymazat historii';

  @override
  String get all => 'Vše';

  @override
  String get none => 'Nic';

  @override
  String get confirmDownload => 'Potvrdit stahování';

  @override
  String get downloadNow => 'Stáhnout nyní';

  @override
  String get selectSource => 'Vybrat zdroj';

  @override
  String get downloadUnavailable => 'Nedostupné';

  @override
  String get selectAnotherSource => 'Vybrat jiný zdroj';

  @override
  String get watchHistoryCleared => 'Historie sledování byla vymazána';

  @override
  String get downloadingUpdate => 'Stahování aktualizace...';

  @override
  String errorPrefix(String message) {
    return 'Chyba: $message';
  }

  @override
  String updateAvailableTag(String tag) {
    return 'Dostupná aktualizace: $tag';
  }

  @override
  String get selectProviderToStart => 'Vyberte poskytovatele a začněte';

  @override
  String get tapExtensionIcon => 'Klepněte na ikonu rozšíření v rohu';

  @override
  String get continueWatching => 'Pokračovat ve sledování';

  @override
  String get noInternetConnection => 'Žádné připojení k internetu';

  @override
  String get siteNotReachable => 'Stránka není dostupná';

  @override
  String get checkConnectionOrDownloads =>
      'Zkontrolujte připojení nebo své stažené soubory.';

  @override
  String get tryVpnOrConnection => 'Zkuste VPN nebo zkontrolujte připojení.';

  @override
  String errorDetails(String error) {
    return 'Podrobnosti o chybě: $error';
  }

  @override
  String get goToDownloads => 'Přejít ke stahování';

  @override
  String get selectProvider => 'Vybrat poskytovatele';

  @override
  String get searchHint => 'Hledat filmy, seriály...';

  @override
  String get searchFavoriteContent => 'Hledejte svůj oblíbený obsah';

  @override
  String get pressSearchOrEnter =>
      'Začněte stisknutím klávesy Hledat nebo Enter';

  @override
  String get recentSearches => 'Recent searches';

  @override
  String removeFromSearchHistory(String query) {
    return 'Remove $query from search history';
  }

  @override
  String get noResultsFound => 'Nebyly nalezeny žádné výsledky.';

  @override
  String get couldNotLoadTrending => 'Nepodařilo se načíst trendy';

  @override
  String get popularMovies => 'Populární filmy';

  @override
  String get popularTVShows => 'Populární seriály';

  @override
  String get newMovies => 'Nové filmy';

  @override
  String get newTVShows => 'Nové seriály';

  @override
  String get featuredMovies => 'Doporučené filmy';

  @override
  String get featuredTVShows => 'Doporučené seriály';

  @override
  String get lastVideosTVShows => 'Poslední videa';

  @override
  String get downloads => 'Stahování';

  @override
  String get bookmarks => 'Záložky';

  @override
  String get noDownloadsYet => 'Zatím žádná stažení';

  @override
  String episodesCount(int count, int done) {
    return '$count epizod • $done dokončeno';
  }

  @override
  String get deleteAllEpisodes => 'Smazat všechny epizody';

  @override
  String confirmDeleteAllEpisodes(int count, String title) {
    return 'Opravdu chcete smazat všech $count epizod balíčku \"$title\" a jejich soubory?';
  }

  @override
  String get deleteAll => 'Smazat vše';

  @override
  String get completed => 'Dokončeno';

  @override
  String get statusQueued => 'Ve frontě...';

  @override
  String get statusDownloading => 'Stahování...';

  @override
  String get statusFinished => 'Dokončeno';

  @override
  String get statusFailed => 'Selhalo';

  @override
  String get statusCanceled => 'Zrušeno';

  @override
  String get statusPaused => 'Pozastaveno';

  @override
  String get statusWaiting => 'Čekání...';

  @override
  String get fileNotFoundRemoving =>
      'Soubor nebyl nalezen. Odstranění záznamu.';

  @override
  String get fileNotFound => 'Soubor nebyl nalezen';

  @override
  String get deleteDownload => 'Smazat stažení';

  @override
  String get confirmDeleteDownload => 'Opravdu chcete smazat toto stažení?';

  @override
  String get libraryEmpty => 'Vaše knihovna je prázdná';

  @override
  String get language => 'Jazyk';

  @override
  String get english => 'Angličtina';

  @override
  String get hindi => 'Hindština';

  @override
  String get kannada => 'Kannadština';

  @override
  String get unknown => 'Neznámý';

  @override
  String get recommended => 'Doporučeno';

  @override
  String get on => 'Zap';

  @override
  String get off => 'Vyp';

  @override
  String get installRemoveProviders => 'Instalovat/odebrat poskytovatele';

  @override
  String get resetDataSubtitle => 'Vymazat nastavení a DB, ponechat pluginy';

  @override
  String get factoryResetSubtitle =>
      'Smazat všechna data, nastavení a rozšíření';

  @override
  String get developerOptionsSubtitle =>
      'Nástroje pro ladění a lokální přehrávání';

  @override
  String get loading => 'Načítání...';

  @override
  String get sec => 's';

  @override
  String get min => 'min';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zpět o $count sekund',
      many: 'Zpět o $count sekundy',
      few: 'Zpět o $count sekundy',
      one: 'Zpět o $count sekundu',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vpřed o $count sekund',
      many: 'Vpřed o $count sekundy',
      few: 'Vpřed o $count sekundy',
      one: 'Vpřed o $count sekundu',
    );
    return '$_temp0';
  }

  @override
  String get internalPlayer => 'Interní';

  @override
  String get builtInPlayer => 'Vestavěný přehrávač';

  @override
  String get playerEngine => 'Built-in player engine';

  @override
  String get playerEngineVlcHint =>
      'libVLC. The default, plays the widest range of sources';

  @override
  String get playerEngineMpvHint => 'libmpv. The engine from SkyStream 2.7.6';

  @override
  String get customNotSet => 'Vlastní (nenastaveno)';

  @override
  String selectGesture(String side) {
    return 'Vybrat $side gesto';
  }

  @override
  String get left => 'levé';

  @override
  String get right => 'pravé';

  @override
  String get selectSeekDuration => 'Vybrat délku posunu';

  @override
  String get subtitleSettings => 'Nastavení titulků';

  @override
  String size(int size) {
    return 'Velikost: $size';
  }

  @override
  String get background => 'Pozadí';

  @override
  String get customDohUrlLabel => 'Vlastní DoH URL';

  @override
  String get enterCustomDohUrl => 'Zadejte vlastní DoH URL';

  @override
  String get chooseTheme => 'Vybrat motiv';

  @override
  String get resetDataDialogTitle => 'Resetovat data?';

  @override
  String get resetDataDialogContent =>
      'Toto vymaže Nastavení, Oblíbené a Historii. Nainstalovaná rozšíření zůstanou.';

  @override
  String get factoryResetDialogTitle => 'Tovární nastavení?';

  @override
  String get factoryResetDialogContent =>
      'Toto smaže VŠE. Tuto akci nelze vrátit zpět.';

  @override
  String get selectLanguage => 'Vybrat jazyk';

  @override
  String get synopsis => 'Synopse';

  @override
  String get noDescription => 'Popis není k dispozici.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Toto video je již staženo. Co chcete udělat?';

  @override
  String get playNow => 'Přehrát nyní';

  @override
  String get upNext => 'Následuje';

  @override
  String get deleteDownloadPrompt => 'Smazat stažení?';

  @override
  String get deleteDownloadConfirmation =>
      'Opravdu chcete odstranit tento soubor? Akci nelze vrátit zpět.';

  @override
  String get no => 'Ne';

  @override
  String get yesDelete => 'Ano, smazat';

  @override
  String get downloadPaused => 'Stahování pozastaveno';

  @override
  String get downloading => 'Stahování';

  @override
  String get speed => 'Rychlost';

  @override
  String get remaining => 'Zbývá';

  @override
  String get resume => 'Obnovit';

  @override
  String get pause => 'Pozastavit';

  @override
  String get torrentContent => 'Obsah torrentu';

  @override
  String get audioTracks => 'Zvukové stopy';

  @override
  String get noAudioTracks => 'Nenalezeny žádné zvukové stopy';

  @override
  String get subtitles => 'Titulky';

  @override
  String get options => 'Možnosti';

  @override
  String get noSubtitlesFound => 'Nenalezeny žádné titulky';

  @override
  String get playbackSpeed => 'Rychlost přehrávání';

  @override
  String get subtitleOptions => 'Možnosti titulků';

  @override
  String get hlsSubtitleWarning =>
      'Externí titulky nejsou na této platformě s HLS podporovány.';

  @override
  String get loadFromDevice => 'Načíst ze zařízení';

  @override
  String get syncDelay => 'Synchronizace / Zpoždění';

  @override
  String get styleSettings => 'Nastavení stylu';

  @override
  String get searchOnline => 'Hledat online';

  @override
  String get subtitleSync => 'Synchronizace titulků';

  @override
  String get subtitleDelayWarning =>
      'Zpoždění titulků není aktuálním přehrávačem podporováno.';

  @override
  String get resetDelay => 'Resetovat zpoždění';

  @override
  String get subtitleStyles => 'Styly titulků';

  @override
  String get resetToDefault => 'Obnovit výchozí';

  @override
  String get fontSize => 'Velikost písma';

  @override
  String get verticalPosition => 'Vertikální poloha';

  @override
  String get textColor => 'Barva textu';

  @override
  String get backgroundColor => 'Barva pozadí';

  @override
  String get backgroundOpacity => 'Průhlednost pozadí';

  @override
  String get subtitleSearch => 'Hledání titulků';

  @override
  String get searchSubtitleNameHint => 'Název titulků...';

  @override
  String get enterSearchSubtitlePrompt =>
      'Zadejte název pro vyhledání titulků.';

  @override
  String get noSubtitleResults => 'Žádné výsledky.';

  @override
  String get downloadingApplyingSubtitle => 'Stahování a aplikace titulků...';

  @override
  String get failedToDownloadSubtitle => 'Nepodařilo se stáhnout titulky.';

  @override
  String get failedToLoadSubtitles =>
      'Nepodařilo se načíst titulky. Zkuste to znovu.';

  @override
  String get noReposFound => 'Nebyla nalezena žádná úložiště';

  @override
  String get downloadAllProviders => 'Stáhnout vše';

  @override
  String get removeRepository => 'Odstranit úložiště';

  @override
  String get addRepo => 'Přidat úložiště';

  @override
  String get extensionsNotInRepos => 'Rozšíření mimo úložiště';

  @override
  String get noLongerInRepo => 'Již není v seznamu úložišť';

  @override
  String get addRepoToBrowse => 'Přidejte úložiště pro procházení pluginů';

  @override
  String get debugExtensions => 'Ladit rozšíření';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Odstranit $repoName?';
  }

  @override
  String get removeRepoWarning => 'Toto odinstaluje VŠECHNY jeho pluginy.';

  @override
  String get addRepository => 'Přidat úložiště';

  @override
  String get repoUrlOrShortcode => 'URL úložiště nebo kód';

  @override
  String get assetPlugin => 'Plugin z aktiv';

  @override
  String get installed => 'Nainstalováno';

  @override
  String get repositories => 'Repozitáře';

  @override
  String get noExtensionsInstalled => 'Nejsou nainstalována žádná rozšíření';

  @override
  String get browseRepositoriesToInstall =>
      'Otevřete kartu Repozitáře a objevte a nainstalujte rozšíření.';

  @override
  String get browseRepositories => 'Procházet repozitáře';

  @override
  String get addRepoDescription =>
      'Přidejte URL repozitáře nebo zkrácený kód a objevte a nainstalujte pluginy rozšíření.';

  @override
  String updateTo(String version) {
    return 'Aktualizovat na $version';
  }

  @override
  String get install => 'Instalovat';

  @override
  String get installFromThisRepository => 'Install from this repository';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Install $pluginName from this repository?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'The copy you have came from $source. This installs version $version from $repoName in its place, and from then on its updates come from $repoName only.';
  }

  @override
  String get discoverSearchHint => 'Search community add-ons';

  @override
  String get discoverClearSearch => 'Clear';

  @override
  String get discoverNeedsWebSetup =>
      'Needs quick setup on the add-on\'s website';

  @override
  String get discoverOpenSetup => 'Set up on the add-on website';

  @override
  String get error => 'Chyba';

  @override
  String get ok => 'OK';

  @override
  String pluginSettings(String pluginName) {
    return 'Nastavení $pluginName';
  }

  @override
  String get movies => 'Filmy';

  @override
  String get series => 'Seriály';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'Živé přenosy';

  @override
  String get debug => 'LADĚNÍ';

  @override
  String extensionsUpdated(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aktualizováno $count rozšíření',
      few: 'Aktualizována $count rozšíření',
      one: 'Aktualizováno 1 rozšíření',
    );
    return '$_temp0';
  }

  @override
  String extensionsNewRepositories(int count, String source) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nových repozitářů v $source',
      many: '$count nového repozitáře v $source',
      few: '$count nové repozitáře v $source',
      one: 'Nový repozitář v $source',
    );
    return '$_temp0';
  }

  @override
  String extensionsNewPlugins(int count, String repository) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nových pluginů v $repository',
      many: '$count nového pluginu v $repository',
      few: '$count nové pluginy v $repository',
      one: 'Nový plugin v $repository',
    );
    return '$_temp0';
  }

  @override
  String get invalidNavigation => 'Neplatná navigace.';

  @override
  String get startOver => 'Začít znovu';

  @override
  String get goBack => 'Zpět';

  @override
  String get restartApp => 'Restartovat aplikaci';

  @override
  String get resolving => 'Získávání odkazů...';

  @override
  String get downloaded => 'Staženo';

  @override
  String get download => 'Stáhnout';

  @override
  String get debugOnlyFeature => 'Pouze pro vývojové verze';

  @override
  String get streamUrl => 'URL streamu';

  @override
  String get play => 'Přehrát';

  @override
  String get verifyingSourceSize => 'Ověřování...';

  @override
  String get fileSaveLocationNotification =>
      'Soubor bude uložen do složky Stažené soubory.';

  @override
  String get resumingPlayback => 'Obnovování přehrávání';

  @override
  String pausedAt(String time) {
    return 'Pozastaveno v $time';
  }

  @override
  String resumesAutomatically(int count) {
    return 'Automaticky za $count s';
  }

  @override
  String get resumeNow => 'Obnovit nyní';

  @override
  String get playbackError => 'Chyba přehrávání';

  @override
  String get confirmClearHistory => 'Vymazat celou historii?';

  @override
  String seasonWithNumber(Object number) {
    return '$number. řada';
  }

  @override
  String get starting => 'Spouštění...';

  @override
  String percentWatched(int percent) {
    return '$percent% zhlédnuto';
  }

  @override
  String get sub => 'Sub';

  @override
  String get dub => 'Dub';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label S$season E$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label E$episode';
  }

  @override
  String get debugTools => 'Nástroje pro ladění';

  @override
  String get playLocalVideo => 'Místní video';

  @override
  String get playLocalVideoSubtitle => 'Přehrát soubor ze zařízení';

  @override
  String get streamUrlSubtitle => 'Přehrát z URL';

  @override
  String get streamTorrent => 'Streamovat torrent';

  @override
  String get streamTorrentSubtitle => 'Vyberte soubor torrentu';

  @override
  String get loadPluginFromAssets => 'Načíst plugin z aktiv';

  @override
  String get enterVideoUrlHint => 'URL videa';

  @override
  String get networkStream => 'Síťový stream';

  @override
  String removedFromHistory(String title) {
    return 'Odstraněno z historie: $title';
  }

  @override
  String get custom => 'Vlastní';

  @override
  String get refreshingLiveStream => 'Obnovování...';

  @override
  String get removeFromHistory => 'Odstranit z historie';

  @override
  String get live => 'ŽIVĚ';

  @override
  String get volume => 'Hlasitost';

  @override
  String get decrease => 'Decrease';

  @override
  String get increase => 'Increase';

  @override
  String get brightness => 'Jas';

  @override
  String get fit => 'Přizpůsobit';

  @override
  String get zoom => 'Přiblížit';

  @override
  String get stretch => 'Roztáhnout';

  @override
  String titleWithParam(String title) {
    return 'Název: $title';
  }

  @override
  String sourceWithParam(String source) {
    return 'Zdroj: $source';
  }

  @override
  String sizeWithParam(String size) {
    return 'Velikost: $size';
  }

  @override
  String usingInternalPlayerError(String error) {
    return 'Chyba: $error. Použit interní přehrávač.';
  }

  @override
  String externalPlayerCannotSendHeaders(String playerName, String headers) {
    return '$playerName cannot send $headers. Using internal player.';
  }

  @override
  String playerNotDetected(String playerName) {
    return '$playerName nebyl nalezen.';
  }

  @override
  String seasonWithEpisodes(Object number, int count) {
    return '$number. řada ($count ep.)';
  }

  @override
  String get cloudflare => 'Cloudflare';

  @override
  String get google => 'Google';

  @override
  String get adguard => 'AdGuard';

  @override
  String get dnsWatch => 'DNS.Watch';

  @override
  String get quad9 => 'Quad9';

  @override
  String get dnsSb => 'DNS.SB';

  @override
  String get canadianShield => 'Canadian Shield';

  @override
  String get tmdb => 'TMDB';

  @override
  String selectSourceForPlayer(String playerName) {
    return 'Zdroj pro $playerName';
  }

  @override
  String get noPluginsInstalled => 'Nejsou nainstalovány žádné pluginy';

  @override
  String get noPluginsMessage =>
      'Nainstalujte rozšíření pro procházení a streamování obsahu.';

  @override
  String get goToExtensions => 'Přejít na rozšíření';

  @override
  String get availableSources => 'Dostupné zdroje';

  @override
  String get seasons => 'Řady';

  @override
  String get episodes => 'Epizody';

  @override
  String get selectSourceToPlay => 'Vyberte zdroj k přehrání.';

  @override
  String episodeCountOnly(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count epizod',
      few: '$count epizody',
      one: '1 epizoda',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Nenalezeny žádné epizody';

  @override
  String get local => 'Místní';

  @override
  String get remote => 'Vzdálený';

  @override
  String get torrent => 'Torrent';

  @override
  String get unlock => 'Odemknout';

  @override
  String get lock => 'Zamknout';

  @override
  String get sources => 'Zdroje';

  @override
  String get tracks => 'Stopy';

  @override
  String get content => 'Obsah';

  @override
  String get stats => 'Statistiky';

  @override
  String get resize => 'Velikost';

  @override
  String get next => 'Další';

  @override
  String get previous => 'Previous';

  @override
  String get pip => 'Obraz v obraze';

  @override
  String get rotate => 'Otočit';

  @override
  String get windowed => 'V okně';

  @override
  String get fullscreen => 'Celá obrazovka';

  @override
  String get movieDetails => 'Podrobnosti';

  @override
  String get showDetails => 'Zobrazit detaily';

  @override
  String get tagline => 'Slogan';

  @override
  String get status => 'Stav';

  @override
  String get releaseDate => 'Datum vydání';

  @override
  String get firstAirDate => 'První vysílání';

  @override
  String get originalLanguage => 'Původní jazyk';

  @override
  String get originCountry => 'Země původu';

  @override
  String get budgetLabel => 'Rozpočet';

  @override
  String get revenueLabel => 'Tržby';

  @override
  String get paused => 'Pozastaveno';

  @override
  String get watched => 'Zhlédnuto';

  @override
  String get watching => 'Sleduji';

  @override
  String get lastWatched => 'Naposledy';

  @override
  String get movie => 'Film';

  @override
  String get tvShow => 'Seriál';

  @override
  String get failedToLoadContent => 'Chyba při načítání';

  @override
  String get director => 'Režisér';

  @override
  String get creator => 'Tvůrce';

  @override
  String get showMore => 'Více';

  @override
  String get showLess => 'Méně';

  @override
  String get viewAll => 'Vše';

  @override
  String seasonsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count řad',
      few: '$count řady',
      one: '1 řada',
    );
    return '$_temp0';
  }

  @override
  String get noInternetError => 'Žádný internet';

  @override
  String get timeoutError => 'Čas vypršel.';

  @override
  String get serverError => 'Chyba serveru.';

  @override
  String get contentNotFoundError => 'Nenalezeno.';

  @override
  String get accessDeniedError => 'Přístup odepřen.';

  @override
  String get serviceUnavailableError => 'Služba není dostupná.';

  @override
  String get generalError => 'Chyba.';

  @override
  String get skip => 'Přeskočit';

  @override
  String get skipIntro => 'Přeskočit úvod';

  @override
  String get skipOutro => 'Přeskočit závěr';

  @override
  String get skipRecap => 'Přeskočit shrnutí';

  @override
  String get goLive => 'Živě';

  @override
  String get dismiss => 'Zavřít';

  @override
  String get nextUp => 'Další';

  @override
  String sourceAttempt(int index, int total) {
    return 'Pokus $index z $total';
  }

  @override
  String get trying => 'Zkoušení';

  @override
  String get failed => 'Selhalo';

  @override
  String get selected => 'Vybráno';

  @override
  String get playing => 'Přehrává se';

  @override
  String get pending => 'Čeká';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference => 'Wi-Fi & Wired Quality Preference';

  @override
  String get playerNotOnThisDevice => 'Not offered on this device';

  @override
  String get mobileQualityPreference => 'Preference kvality mobilních dat';

  @override
  String get anyNoPreference => 'Žádná preference';

  @override
  String get subtitleAccounts => 'Účty titulků';

  @override
  String get accounts => 'Účty';

  @override
  String get notLoggedIn => 'Not logged in';

  @override
  String loggedInAs(String username) {
    return 'Logged in as $username';
  }

  @override
  String get apiKeyConfigured => 'API Key configured';

  @override
  String get keyNotSet => 'Key not set';

  @override
  String get testConnection => 'Testovat připojení';

  @override
  String get connectedSuccessfully => 'Připojeno úspěšně';

  @override
  String get connectionFailed => 'Připojení selhalo';

  @override
  String get username => 'Username';

  @override
  String get password => 'Password';

  @override
  String get noAccountRegister => 'Don\'t have an account? Register here';

  @override
  String get apiKey => 'API klíč';

  @override
  String get email => 'Email';

  @override
  String get fetchMyApiKey => 'Fetch My API Key';

  @override
  String get keyVerified => 'Key Verified';

  @override
  String get invalidApiKey => 'Invalid API Key';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Enter your account credentials for higher limits and ad-free subtitles.';

  @override
  String get subDlAuthSubtitle =>
      'Enter your SubDL API Key directly, or fetch it using your account credentials below.';

  @override
  String get orFetchViaAccount => 'OR FETCH VIA ACCOUNT';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource works out-of-the-box, but you can add a personal official API key to override the default for better reliability.';

  @override
  String get apiKeyOptionalOverride => 'API Key (Optional Override)';

  @override
  String get enterKeyToOverrideDefault => 'Enter key to override default';

  @override
  String get getApiKeyFromProfile => 'Get your API Key from SubSource Profile';

  @override
  String get qualityNotGuaranteed =>
      'Kvalita není zaručena. Zdroje se řadí podle této předvolby a stream s více kvalitami se přehrává v ní nebo v nejbližší nižší. Přehrávání závisí na tom, co poskytovatel skutečně nabízí.';

  @override
  String get keepSourcesOriginalOrder => 'Keep sources in original order';

  @override
  String get openLink => 'Open link';

  @override
  String get diagnostics => 'Diagnostika';

  @override
  String get viewLogs => 'Zobrazit logy';

  @override
  String get viewLogsSubtitle => 'Zobrazit aktivitu aplikace a chyby';

  @override
  String get clearCache => 'Clear image and video cache';

  @override
  String get clearCacheSubtitle =>
      'Frees up storage used by cached images and videos';

  @override
  String get clearCacheDialogTitle => 'Clear cache?';

  @override
  String get clearCacheDialogContent =>
      'This will delete cached images and video files. Your settings, history, and extensions will not be affected.';

  @override
  String get clearCacheNow => 'Clear Cache';

  @override
  String get cacheCleared => 'Cache cleared';

  @override
  String get calculating => 'Calculating…';

  @override
  String get playerControls => 'Player Controls';

  @override
  String get playerControlsSubtitle => 'Show or hide player control buttons';

  @override
  String get showPip => 'Picture-in-Picture button';

  @override
  String get showResize => 'Resize button';

  @override
  String get showRotate => 'Tlačítko otočení';

  @override
  String get showPlaybackSpeed => 'Playback speed button';

  @override
  String get showVolume => 'Volume button';

  @override
  String get showEpisodeNavigation => 'Previous / next episode buttons';

  @override
  String get playerNoProviderSelected => 'No provider selected.';

  @override
  String get playerNothingToPlay => 'Nothing to play.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Could not load sources: $error';
  }

  @override
  String get playerResolutionCancelled => 'Cancelled.';

  @override
  String get playerNoStreamsFound => 'No streams found.';

  @override
  String get playerDrmWidevine =>
      'This channel uses Widevine DRM, which needs a licence module this player does not have.';

  @override
  String get playerDrmPlayReady =>
      'This channel uses PlayReady DRM, which needs a licence module this player does not have.';

  @override
  String get playerDrmLicenceServer =>
      'This channel needs a decryption key from a licence server, and the server did not provide a usable one.';

  @override
  String get playerDrmUnknown =>
      'This channel is encrypted and no usable decryption key was provided.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Playback failed: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'None of the $count sources would play.',
      one: 'The only source would not play.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'None of the $count sources would play - $reason',
      one: 'The only source would not play - $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Preparing torrent…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total peers · $speed · $loaded loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared => 'torrent could not be prepared';

  @override
  String get playerReasonNoPlayableAddress => 'source has no playable address';

  @override
  String get playerReasonLiveFeedDropped => 'live feed dropped repeatedly';

  @override
  String get playerReasonStreamEndedEarly => 'stream ended before its duration';

  @override
  String get playerReasonPlaybackError => 'playback error';

  @override
  String get playerReasonSourceStoppedResponding =>
      'the source stopped responding';

  @override
  String get playerReasonSourceNeverStarted => 'the source never started';

  @override
  String get playerReasonNetworkDropped => 'the network dropped';

  @override
  String get playerReasonSkipped => 'you skipped this source';

  @override
  String get playerSkipSource => 'Skip source';

  @override
  String get playerSourceReachable => 'Reachable';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'stream ended before it played';

  @override
  String playerFinished(String title) {
    return 'You\'ve finished $title';
  }

  @override
  String get playerReconnecting => 'Reconnecting…';

  @override
  String get playerWaitingForNetwork => 'Waiting for network…';

  @override
  String get playerSpeedNormal => 'Normal';

  @override
  String get torrentStats => 'Torrent stats';

  @override
  String get original => 'Original';

  @override
  String playerCouldNotReadTracks(String error) {
    return 'Could not read tracks: $error';
  }

  @override
  String playerTrackNumber(int id) {
    return 'Track $id';
  }

  @override
  String get subtitleDelay => 'Subtitle delay';

  @override
  String get playerSourceRestoredPrevious =>
      'That source would not play. Restored the previous one.';

  @override
  String get playerTorrentFileNotReady =>
      'That file is not ready to stream yet.';

  @override
  String get torrentFiles => 'Torrent files';

  @override
  String get audio => 'Audio';

  @override
  String get noAudioTracksReported => 'No audio tracks reported';

  @override
  String get loadSubtitleFile => 'Load subtitle file';

  @override
  String get searchSubtitlesOnline => 'Search online';

  @override
  String get searchOnlineSubtitles => 'Search online subtitles';

  @override
  String get subtitleLanguage => 'Subtitle language';

  @override
  String get subtitleDownloadFailed =>
      'That subtitle could not be downloaded. Try another result.';

  @override
  String subtitleSearchFailed(String error) {
    return 'Search failed: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Search for a title to find subtitles for it.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'No subtitles found. Try a different title or language.';

  @override
  String get seedsPeers => 'Seeds / Peers';

  @override
  String get subtitleAppearanceNote =>
      'Changes show at once. While a video plays, Subtitle style in the player\'s Subtitles tab changes them too.';

  @override
  String get textSize => 'Text size';

  @override
  String get subtitleTextColour => 'Text colour';

  @override
  String get resetSubtitleAppearance => 'Reset subtitle appearance';

  @override
  String get resetSubtitleAppearanceSubtitle => 'Back to white text at size 22';

  @override
  String get subtitlePreviewSample => 'The quick brown fox';

  @override
  String subtitleBackgroundSummary(String color, int percent) {
    return '$color · $percent%';
  }

  @override
  String get opacityOff => 'Opacity: off';

  @override
  String opacityPercent(int percent) {
    return 'Opacity: $percent%';
  }

  @override
  String get colorWhite => 'White';

  @override
  String get colorYellow => 'Yellow';

  @override
  String get colorCyan => 'Cyan';

  @override
  String get colorGreen => 'Green';

  @override
  String get colorMagenta => 'Magenta';

  @override
  String get colorRed => 'Red';

  @override
  String get colorBlack => 'Black';

  @override
  String get colorDarkGrey => 'Dark grey';

  @override
  String get subtitleStyle => 'Subtitle style';

  @override
  String subtitleStyleSummary(int size, String color) {
    return '$size · $color';
  }

  @override
  String get subtitleBackgroundOpacity => 'Background opacity';

  @override
  String get subtitleOutline => 'Outline';

  @override
  String get subtitleOutlineNone => 'None';

  @override
  String get subtitleOutlineThin => 'Thin';

  @override
  String get subtitleOutlineNormal => 'Normal';

  @override
  String get subtitleOutlineThick => 'Thick';

  @override
  String get subtitlePosition => 'Position';

  @override
  String get subtitlePositionBottom => 'Bottom';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Bold';

  @override
  String get subtitleFont => 'Font';

  @override
  String get subtitleFontDefault => 'Default';

  @override
  String get subtitleFontSerif => 'Serif';

  @override
  String get subtitleFontMonospace => 'Monospace';

  @override
  String get subtitleTextOpacity => 'Text opacity';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Encoding';

  @override
  String get subtitleEncodingAuto => 'Auto';

  @override
  String get subtitleEncodingCentralEuropean => 'Central European';

  @override
  String get subtitleEncodingCyrillic => 'Cyrillic';

  @override
  String get subtitleEncodingWestern => 'Western';

  @override
  String get subtitleEncodingGreek => 'Greek';

  @override
  String get subtitleEncodingTurkish => 'Turkish';

  @override
  String get subtitleEncodingHebrew => 'Hebrew';

  @override
  String get subtitleEncodingArabic => 'Arabic';

  @override
  String get subtitleEncodingBaltic => 'Baltic';

  @override
  String get subtitleEncodingVietnamese => 'Vietnamese';

  @override
  String get subtitleNextTime => 'Next time the player opens';

  @override
  String get subtitleNextTimeNote =>
      'These change subtitle files at once, and subtitles inside the video the next time the player opens.';

  @override
  String get resetSubtitleStyle => 'Reset subtitle style';

  @override
  String get stepperDecrease => 'Decrease';

  @override
  String get stepperIncrease => 'Increase';

  @override
  String get playerNowPlaying => 'Now playing';

  @override
  String get playerQualityFilterDropped =>
      'Nothing matched your quality preference, so every source is listed.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seeders',
      one: '1 seeder',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Files';

  @override
  String playerSeasonEpisode(int season, int episode) {
    return 'S$season E$episode';
  }

  @override
  String playerEpisodeNumber(int episode) {
    return 'E$episode';
  }

  @override
  String playerRuntimeMinutes(int count) {
    return '$count min';
  }

  @override
  String get audioDelay => 'Audio delay';

  @override
  String get subtitleSearchTitleFallback =>
      'Nothing matched this title\'s ID. Showing title matches instead.';

  @override
  String get subtitleSearchSeasonFallback =>
      'No subtitles for this episode. These are for the whole season, so check the episode number in the file name.';

  @override
  String get sourcesSearching => 'Hledání ve scraperech…';

  @override
  String get sourcesEmptyFiltered => 'Žádný odkaz neodpovídá filtrům.';

  @override
  String get sourcesEmptyNoTmdbId =>
      'Tento titul nemá TMDB ID. Zadejte ho přes \'Search manually\'.';

  @override
  String get sourcesEmptyNoScrapers =>
      'Není zapnutý žádný scraper. Přidejte ho v \'Nuvio Plugins\'.';

  @override
  String get sourcesEmptyAllFailed =>
      'Všechny scrapery selhaly. Zkontrolujte připojení nebo je aktualizujte.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Nenalezeny žádné odkazy. Selhalo $failed z $total scraperů.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Žádný z vašich scraperů tento titul nemá.';

  @override
  String get subtitleDefault => 'Subtitles by default';

  @override
  String get subtitleDefaultAuto => 'Auto';

  @override
  String get subtitleDefaultAutoDetail =>
      'A video starts with the subtitle its source selects, preferring your subtitle language when the source offers it.';

  @override
  String get subtitleDefaultOffDetail =>
      'A video starts with no subtitle. You can still turn one on from the Subtitles menu in the player.';

  @override
  String get audioLanguage => 'Audio language';

  @override
  String get audioLanguageAuto => 'Auto';

  @override
  String get audioLanguageAutoDetail =>
      'A video starts with the audio its source selects.';

  @override
  String get networkBuffer => 'Network buffer';

  @override
  String get networkBufferSubtitle =>
      'How much of a stream to hold in memory. A larger buffer makes seeking smoother and rides out a shaky connection, at the cost of memory.';

  @override
  String get selectNetworkBuffer => 'Select network buffer';

  @override
  String playerGettingLinks(String plugin) {
    return 'Getting links from $plugin…';
  }

  @override
  String get playerSourceChecking => 'Checking…';

  @override
  String get playerSourceOpening => 'Opening…';

  @override
  String get playerSourceNotChecked => 'Not checked';

  @override
  String get playerReasonNoAnswer => 'no answer from the link';

  @override
  String get playerSourceUnplayable => 'Unplayable';

  @override
  String get playerSourceCannotSeek => 'Can\'t seek';

  @override
  String get playerSourceNotVideo => 'Not a video';

  @override
  String get nuvioPlugins => 'Nuvio plugins';

  @override
  String get nuvioSearchForStreams => 'Search for streams';

  @override
  String get nuvioChooseEpisode => 'Choose an episode';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scrapers',
      one: '1 scraper',
    );
    return '$_temp0';
  }

  @override
  String get stremioAddons => 'Stremio add-ons';

  @override
  String get stremioSearchAddons => 'Search Stremio add-ons';

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'Search add-ons: S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count add-ons',
      one: '1 add-on',
    );
    return '$_temp0';
  }

  @override
  String get addonSourcesSearchTooltip => 'Search links';

  @override
  String get addonSourcesCloseSearchTooltip => 'Close search';

  @override
  String get addonSourcesSearchHint => 'Add-on, provider, quality…';

  @override
  String get addonSourcesNoMatchFilter =>
      'No links match. Clear search or try \"All\".';

  @override
  String get addonManageSearchHint => 'Search installed add-ons…';

  @override
  String addonManageNoMatch(String query) {
    return 'No installed add-on matches \"$query\".';
  }

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchSource => 'Search source';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagAniyomi => 'Aniyomi';

  @override
  String get searchTagVega => 'Vega';

  @override
  String get searchTagSeanime => 'Seanime';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get searchNuvioSeriesFailed => 'Couldn\'t load this series\' episodes';

  @override
  String get cloudStreamExtensions => 'CloudStream Extensions';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Install and manage CloudStream (.cs3) extensions';

  @override
  String get cloudStreamOn =>
      'Providers from installed extensions appear on Home, in search and in the provider list.';

  @override
  String get cloudStreamOff =>
      'Off: no CloudStream extension is loaded, and their providers are hidden everywhere. Nothing is uninstalled.';

  @override
  String get cloudStreamCheckUpdates => 'Check Updates';

  @override
  String cloudStreamCheckUpdatesCount(int count) {
    return 'Check Updates ($count)';
  }

  @override
  String get cloudStreamChecking => 'Checking…';

  @override
  String get cloudStreamAddRepositoryTitle => 'Add CloudStream Repository';

  @override
  String get cloudStreamAddRepositoryMessage =>
      'Paste a repository URL (repo.json), a plugin list URL (plugins.json) or a cloudstreamrepo:// link, or enter a shortcode such as megarepo.';

  @override
  String get cloudStreamAdd => 'Add';

  @override
  String cloudStreamRepositoryAdded(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Added $name · $count extensions',
      one: 'Added $name · 1 extension',
    );
    return '$_temp0';
  }

  @override
  String cloudStreamCouldNotAdd(String error) {
    return 'Could not add repository: $error';
  }

  @override
  String get cloudStreamUpToDate => 'Everything is up to date';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count updates available',
      one: '1 update available',
    );
    return '$_temp0';
  }

  @override
  String cloudStreamCouldNotCheck(String names) {
    return 'Could not check $names';
  }

  @override
  String cloudStreamCouldNotCheckRepository(String name, String error) {
    return 'Could not check $name: $error';
  }

  @override
  String get cloudStreamRemove => 'Remove';

  @override
  String cloudStreamCouldNotRemove(String name, String error) {
    return 'Could not remove $name: $error';
  }

  @override
  String get cloudStreamNoRepositories => 'No repositories yet';

  @override
  String cloudStreamRepositorySummary(int count, int installed) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions',
      one: '1 extension',
    );
    return '$_temp0 · $installed installed';
  }

  @override
  String get cloudStreamLastCheckFailed => 'last check failed';

  @override
  String get cloudStreamRefreshRepository => 'Refresh Repository';

  @override
  String cloudStreamProviders(String names) {
    return 'Providers: $names';
  }

  @override
  String cloudStreamCouldNotLoad(String error) {
    return 'Could not load: $error';
  }

  @override
  String get cloudStreamUpdate => 'Update';

  @override
  String get cloudStreamUninstall => 'Uninstall';

  @override
  String cloudStreamInstalled(String name) {
    return 'Installed $name';
  }

  @override
  String cloudStreamUpdated(String name) {
    return 'Updated $name';
  }

  @override
  String cloudStreamUninstalled(String name) {
    return 'Removed $name';
  }

  @override
  String cloudStreamInstalledNotLoading(String name, String error) {
    return '$name is installed, but it does not load: $error';
  }

  @override
  String cloudStreamFailed(String error) {
    return 'Failed: $error';
  }

  @override
  String get cloudStreamStatusDown => 'down';

  @override
  String get cloudStreamStatusSlow => 'slow';

  @override
  String get cloudStreamStatusBeta => 'beta';

  @override
  String get clearanceVerify => 'Verify';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Checking $count sites automatically…',
      one: 'Checking 1 site automatically…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sites need you',
      one: '1 site needs you',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return '$count cleared';
  }

  @override
  String checksChecking(int count) {
    return '$count checking';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count couldn\'t be checked',
      one: '1 couldn\'t be checked',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'Opening $site\'s check…';
  }

  @override
  String get checksVerifyAll => 'Verify all';

  @override
  String get checksShow => 'Show the sites';

  @override
  String get checksHide => 'Hide the sites';

  @override
  String checkStateChecking(int seconds) {
    return 'Checking automatically… $seconds s';
  }

  @override
  String get checkStateNeedsYou => 'Needs a quick check from you';

  @override
  String checkStateOpening(int seconds) {
    return 'Opening the check… $seconds s';
  }

  @override
  String get checkStateCleared => 'Cleared';

  @override
  String get checkStateSearchingAgain => 'Cleared · searching again…';

  @override
  String get checkStateUnreachable => 'Couldn\'t reach the site';

  @override
  String get checkStateBlocked => 'Blocked by the site; try without a VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Sends the browser to $host; the extension may need updating';
  }

  @override
  String get checkStateStillNotCleared => 'Still not cleared';

  @override
  String get checkStateOutdated =>
      'Update Android System WebView to clear this site\'s check';

  @override
  String get checkStateTooOld =>
      'This device\'s browser is too old for this site\'s check';

  @override
  String get checkStateIneffective =>
      'The check passed, but this site still refuses SkyStream. Trying again in a few minutes.';

  @override
  String get checkStateKeepsAsking =>
      'This site keeps asking. Try later, or without a VPN.';

  @override
  String get checkUpdateWebView => 'Update';

  @override
  String get checkAskAgain => 'Ask again';

  @override
  String get checkQuietNote => 'Won\'t open by itself';

  @override
  String checkMovedFrom(String site) {
    return 'moved from $site';
  }

  @override
  String get checkCloudStreamExtension => 'A CloudStream extension';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Checking $site automatically… $seconds s';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site needs a quick check';
  }

  @override
  String get extensionSheetCantShow =>
      'This part can\'t be shown in SkyStream yet.';

  @override
  String get extensionSheetClose => 'Close';

  @override
  String get extensionSheetForceClose => 'Force close';

  @override
  String get extensionSheetMore => 'More';

  @override
  String extensionSheetError(String error) {
    return 'The extension didn\'t take that: $error';
  }

  @override
  String get extensionCopied => 'Copied';

  @override
  String get extensionOpenLink => 'Open link';

  @override
  String get cloudStreamSettings => 'Settings';

  @override
  String get cloudStreamSettingsApplying => 'Applying settings…';

  @override
  String cloudStreamSettingsApplied(String name) {
    return '$name\'s settings applied';
  }

  @override
  String cloudStreamSettingsFailed(String name, String error) {
    return 'Couldn\'t open $name\'s settings: $error';
  }

  @override
  String cloudStreamSettingsApplyFailed(String name, String error) {
    return '$name\'s settings are saved, but it didn\'t reload: $error';
  }

  @override
  String get cloudStreamSupport => 'Support';

  @override
  String cloudStreamSupportFailed(String name, String error) {
    return 'Couldn\'t open $name\'s messages: $error';
  }

  @override
  String cloudStreamSettingsStopped(String name, String error) {
    return '$name\'s settings stopped: $error';
  }

  @override
  String get swipeAgainToBoost => 'Swipe up again to go past 100%';

  @override
  String get showStatusOngoing => 'Probíhá';

  @override
  String get showStatusCompleted => 'Dokončeno';

  @override
  String get comingSoon => 'Již brzy';

  @override
  String episodeAirsOn(String date) {
    return 'Vysílání $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Řada $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Hrají: $names';
  }

  @override
  String get actorRoleMain => 'Hlavní';

  @override
  String get actorRoleSupporting => 'Vedlejší';

  @override
  String get actorRoleBackground => 'Epizodní';

  @override
  String get playerQuality => 'Kvalita';

  @override
  String get playerQualityAuto => 'Automaticky';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Automaticky · $height';
  }

  @override
  String get networkBufferAuto => 'Automaticky (doporučeno)';

  @override
  String get networkBufferAutoHint =>
      'Velikost se volí pro každé video podle jeho datového toku a paměti tohoto zařízení.';

  @override
  String get devQoeLog => 'Protokol QoE';

  @override
  String get devQoeLogSubtitle =>
      'Zapisuje časy přehrávání do protokolu aplikace';

  @override
  String get playerGoLive => 'Přejít na živé vysílání';

  @override
  String playerBehindLive(String time) {
    return '$time za živým vysíláním';
  }

  @override
  String get cloudStreamUpdateAll => 'Update all';

  @override
  String get cloudStreamUpdatingAll => 'Updating…';

  @override
  String get cloudStreamInstallAll => 'Install all';

  @override
  String get cloudStreamInstallingAll => 'Installing…';

  @override
  String cloudStreamInstalledAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Installed $count extensions',
      one: 'Installed 1 extension',
    );
    return '$_temp0';
  }

  @override
  String cloudStreamCouldNotInstallAll(String names) {
    return 'Could not install: $names';
  }

  @override
  String get providerSearchHint => 'Search providers';

  @override
  String get providerDetailsTitle => 'Provider details';

  @override
  String get providerDetailsType => 'Type';

  @override
  String get providerDetailsFrom => 'From';

  @override
  String get providerDetailsId => 'ID';

  @override
  String get fontSizeDescription =>
      'Make the text bigger or smaller, everywhere in the app.';

  @override
  String get aniyomi => 'Aniyomi';

  @override
  String get aniyomiOff =>
      'Off: no Aniyomi extension is loaded, and their providers are hidden everywhere. Nothing is uninstalled.';

  @override
  String get aniyomiAddRepositoryTitle => 'Add Aniyomi Repository';

  @override
  String get aniyomiAddRepositoryMessage =>
      'Paste the index.min.json address of an Aniyomi extension repository.';

  @override
  String get aniyomiAddRepoDescription =>
      'Add a repository address to browse the extensions it offers and install them here.';

  @override
  String get extensionNeedsSetup => 'Extension Needs Setup';

  @override
  String get extensionSetupHint =>
      'This extension needs configuration before it can load content. Open its settings from the provider or the Extensions screen.';

  @override
  String get noContentFromSite => 'Nothing to Show';

  @override
  String get noContentFromSiteHint =>
      'The site answered, but there was no content this time. It may be empty, blocked, or need a different provider.';

  @override
  String get exploreLoadFailed =>
      'Could not load Explore content. Check your internet connection or verify your TMDB API key.';

  @override
  String get vegaProviders => 'Vega Providers';

  @override
  String get vegaProvidersSubtitle => 'Add sources by shortcode or link';

  @override
  String get vegaSwitchOn => 'Installed providers show on Home and in search';

  @override
  String get vegaSwitchOff => 'Off: installed providers are hidden';

  @override
  String get vegaChecking => 'Checking…';

  @override
  String get vegaCheckForUpdates => 'Check for updates';

  @override
  String vegaCheckForUpdatesCount(int count) {
    return 'Check for updates ($count)';
  }

  @override
  String get vegaAddSource => 'Add source';

  @override
  String get vegaAddSourceTitle => 'Add a Vega source';

  @override
  String get vegaAddSourceMessage =>
      'A shortcode — Zenda-Cross, vega-org, or author@cb / author@gl / author@bb for Codeberg, GitLab or Bitbucket — or a link to a repository or its manifest.json.';

  @override
  String get vegaAddSourceHint => 'Shortcode or link';

  @override
  String get vegaAdd => 'Add';

  @override
  String vegaSourceAdded(String source, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count providers',
      one: '1 provider',
    );
    return 'Added $source: $_temp0';
  }

  @override
  String vegaAddSourceFailed(String error) {
    return 'Could not add the source: $error';
  }

  @override
  String get vegaUpToDate => 'Everything is up to date';

  @override
  String vegaUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count updates available',
      one: '1 update available',
    );
    return '$_temp0';
  }

  @override
  String vegaRemoveSourceTitle(String source) {
    return 'Remove $source?';
  }

  @override
  String vegaRemoveSourceBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Its $count installed providers are removed too.',
      one: 'Its installed provider is removed too.',
      zero: 'The source is removed from this device.',
    );
    return '$_temp0';
  }

  @override
  String get vegaRemove => 'Remove';

  @override
  String get vegaRemoveSource => 'Remove source';

  @override
  String get vegaUpdate => 'Update';

  @override
  String vegaProviderInstalled(String name) {
    return '$name installed';
  }

  @override
  String vegaInstalledVersion(String version) {
    return 'Installed v$version';
  }

  @override
  String vegaVersionAvailable(String version) {
    return 'v$version available';
  }

  @override
  String get vegaTurnedOffByAuthor => 'Turned off by its author';

  @override
  String get vegaEmpty =>
      'No sources yet. Add one with a shortcode such as Zenda-Cross or vega-org, or paste a GitHub or raw link to a providers repository.';

  @override
  String get seanimeExtensions => 'Seanime Extensions';

  @override
  String get seanimeExtensionsSubtitle =>
      'Anime streaming and torrent extensions, through AniList';

  @override
  String get seanimeSwitchOn =>
      'Installed extensions show on Home and in search';

  @override
  String get seanimeSwitchOff => 'Off: installed extensions are hidden';

  @override
  String get seanimeIncludeDub => 'Dubbed episodes too';

  @override
  String get seanimeIncludeDubSubtitle =>
      'Extensions that have dubs list them next to the subbed links';

  @override
  String get seanimeLoginNeeded =>
      'Seanime extensions find anime through your AniList account. Log in to AniList to use them.';

  @override
  String get seanimeLogIn => 'Log in to AniList';

  @override
  String get seanimeChecking => 'Checking…';

  @override
  String get seanimeCheckForUpdates => 'Check for updates';

  @override
  String seanimeCheckForUpdatesCount(int count) {
    return 'Check for updates ($count)';
  }

  @override
  String get seanimeAddSource => 'Add source';

  @override
  String get seanimeAddSourceTitle => 'Add a Seanime source';

  @override
  String get seanimeAddSourceMessage =>
      'A link to a Seanime marketplace (a list of extensions) or to one extension’s manifest. GitHub page links work too.';

  @override
  String get seanimeAddSourceHint => 'Marketplace or manifest link';

  @override
  String get seanimeSuggestedSources => 'Marketplaces listed on wotaku.wiki';

  @override
  String get seanimeOtherLink => 'Another link…';

  @override
  String get seanimeAdd => 'Add';

  @override
  String seanimeSourceAdded(String source, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions',
      one: '1 extension',
    );
    return 'Added $source: $_temp0';
  }

  @override
  String seanimeAddSourceFailed(String error) {
    return 'Could not add the source: $error';
  }

  @override
  String get seanimeUpToDate => 'Everything is up to date';

  @override
  String seanimeUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count updates available',
      one: '1 update available',
    );
    return '$_temp0';
  }

  @override
  String seanimeRemoveSourceTitle(String source) {
    return 'Remove $source?';
  }

  @override
  String seanimeRemoveSourceBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Its $count installed extensions are removed too.',
      one: 'Its installed extension is removed too.',
      zero: 'The source is removed from this device.',
    );
    return '$_temp0';
  }

  @override
  String get seanimeRemove => 'Remove';

  @override
  String get seanimeRemoveSource => 'Remove source';

  @override
  String get seanimeUpdate => 'Update';

  @override
  String seanimeExtensionInstalled(String name) {
    return '$name installed';
  }

  @override
  String seanimeInstalledVersion(String version) {
    return 'Installed v$version';
  }

  @override
  String seanimeVersionAvailable(String version) {
    return 'v$version available';
  }

  @override
  String get seanimeKindStreaming => 'Streaming';

  @override
  String get seanimeKindTorrent => 'Torrents';

  @override
  String seanimeHidden(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count extensions of other kinds (manga, plugins) are hidden: they do not run in SkyStream',
      one: '1 extension of another kind (manga, plugins) is hidden: it does not run in SkyStream',
    );
    return '$_temp0';
  }

  @override
  String get seanimeExtensionSettings => 'Extension settings';

  @override
  String seanimeSettingsTitle(String name) {
    return '$name settings';
  }

  @override
  String get seanimeSettingsSaved => 'Settings saved';

  @override
  String get seanimeEmpty =>
      'No sources yet. Add a Seanime marketplace, or paste a link to an extension’s manifest.';

  @override
  String get trackerConnected => 'Connected';

  @override
  String get trackerNotSetUp =>
      'Not set up in this build. Tap to add your own API app';

  @override
  String get trackerOwnApp => 'Use your own API app';

  @override
  String trackerOwnAppIntro(String tracker) {
    return 'Sign in to $tracker with an API app of your own. It\'s free and takes a minute:';
  }

  @override
  String get trackerOwnAppStepCreate =>
      '1. Open this page and create a new app (any name):';

  @override
  String get trackerOwnAppStepRedirect => '2. Set its redirect URI to exactly:';

  @override
  String get trackerOwnAppStepPaste =>
      '3. Copy the app\'s values here and save.';

  @override
  String get trackerOwnAppInUse => 'Signing in with your own API app';

  @override
  String trackerOwnAppSaved(String tracker) {
    return 'Saved. Sign in to $tracker now.';
  }

  @override
  String get trackerUseBuiltIn => 'Use built-in';

  @override
  String trackerOptional(String label) {
    return '$label (optional)';
  }

  @override
  String trackerConnectedTo(String tracker) {
    return 'Connected to $tracker';
  }

  @override
  String trackerSignInFailed(String tracker) {
    return 'Couldn\'t sign in to $tracker. Check the API app\'s client ID and redirect URI, then try again.';
  }

  @override
  String trackerDisconnectTitle(String tracker) {
    return 'Disconnect $tracker';
  }

  @override
  String trackerDisconnectBody(String tracker) {
    return 'Are you sure you want to disconnect your $tracker account?';
  }

  @override
  String get trackerDisconnect => 'Disconnect';

  @override
  String get trackerCopy => 'Copy';

  @override
  String get trackerCopied => 'Copied';

  @override
  String get frameRateMatch => 'Match frame rate';

  @override
  String get frameRateMatchSeamless => 'Seamless only';

  @override
  String get frameRateMatchSeamlessDetail =>
      'Switches the TV\'s refresh rate to suit the video only where the screen won\'t go black (Android 12 and later). Smooth pans in films.';

  @override
  String get frameRateMatchAlways => 'Always';

  @override
  String get frameRateMatchAlwaysDetail =>
      'Also switches where the TV goes black for a moment while it changes.';

  @override
  String get frameRateMatchOffDetail =>
      'Keeps the TV\'s refresh rate as it is. 24 fps films can stutter on a 60 Hz TV.';

  @override
  String get extensionsInstallAll => 'Install all';

  @override
  String extensionsInstallAllConfirm(int count, String repository) {
    return 'Install $count extensions from $repository?';
  }

  @override
  String get extensionsInstallAllConfirmBody =>
      'Extensions already installed from this repository are updated when it has a newer version. Ones installed from another repository are left alone, and adult ones are left for you to install one by one.';

  @override
  String extensionsInstallAllNothing(String repository) {
    return 'Everything in $repository is installed and up to date.';
  }

  @override
  String extensionsInstallAllProgress(String name, int done, int total) {
    return 'Installing $name ($done of $total)';
  }

  @override
  String extensionsInstallAllDone(int installed, int updated, int failed) {
    return '$installed installed · $updated updated · $failed failed';
  }

  @override
  String get extensionsInstallAllStop => 'Stop';

  @override
  String extensionSettingsTitle(String name) {
    return '$name settings';
  }

  @override
  String get extensionSettingsEmpty =>
      'This extension has no settings right now.';

  @override
  String extensionSettingsFailed(String error) {
    return 'Couldn\'t open the settings: $error';
  }

  @override
  String get extensionSettingsSaved => 'Settings saved';

  @override
  String get manageFromPhone => 'Manage from phone';

  @override
  String get manageFromPhoneHint =>
      'Scan with a phone on the same Wi-Fi to add or remove repositories. You confirm each change here.';

  @override
  String get manageFromPhoneNoNetwork =>
      'Connect this device to Wi-Fi or Ethernet first.';

  @override
  String manageFromPhoneFailed(String error) {
    return 'Couldn\'t start phone management: $error';
  }

  @override
  String get phoneChangesTitle => 'Confirm repository changes';

  @override
  String get phoneChangesAdd => 'Add';

  @override
  String get phoneChangesRemove => 'Remove';

  @override
  String get phoneChangesApply => 'Apply';

  @override
  String get phoneChangesReject => 'Reject';

  @override
  String get phoneChangesApplied => 'Repositories updated from your phone';

  @override
  String phoneChangesFailed(int count) {
    return '$count could not be added';
  }

  @override
  String get seanimeNeedsSetup => 'Needs setup: open its settings';

  @override
  String extensionSourceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sources',
      one: '1 source',
    );
    return '$_temp0';
  }

  @override
  String get extensionStatusBroken => 'Broken';

  @override
  String get extensionStatusDeprecated => 'Deprecated';

  @override
  String get extensionStatusWorking => 'Working';

  @override
  String get extensionInDevelopment => 'In development';

  @override
  String vegaResetConfirm(String name) {
    return 'Reset all settings and stored data for $name? This can\'t be undone.';
  }

  @override
  String vegaResetDone(String name) {
    return '$name was reset to its defaults';
  }

  @override
  String seanimeSettingDefault(String value) {
    return 'Default: $value';
  }

  @override
  String get seanimeSettingsOutdated =>
      'This extension\'s settings changed in an update. Check them and save to use it again.';

  @override
  String get seanimeSettingsRequired =>
      'Fill out the required settings to use this extension.';

  @override
  String aniyomiSettingRejected(String extension) {
    return '$extension didn\'t accept this value, so it wasn\'t saved.';
  }
}
