// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppLocalizationsIt extends AppLocalizations {
  AppLocalizationsIt([String locale = 'it']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Italiano';

  @override
  String get addonHealthChecking => 'Checking add-on…';

  @override
  String addonHealthWorking(int ms) {
    return 'Working · $ms ms';
  }

  @override
  String get addonHealthUnavailable => 'Unavailable';

  @override
  String get home => 'Home';

  @override
  String get search => 'Cerca';

  @override
  String get explore => 'Esplora';

  @override
  String get exploreAnime => 'Esplora anime';

  @override
  String get exploreMovies => 'Esplora film';

  @override
  String get library => 'Libreria';

  @override
  String get settings => 'Impostazioni';

  @override
  String get extensions => 'Estensioni';

  @override
  String get aniyomiExtensions => 'Aniyomi Extensions';

  @override
  String get aniyomiExtensionsSubtitle =>
      'Install and manage Aniyomi (.jar) extensions';

  @override
  String get updateAvailable => 'Aggiornamento disponibile';

  @override
  String get retry => 'Riprova';

  @override
  String get factoryReset => 'Ripristino di fabbrica';

  @override
  String get startupError => 'Errore di avvio';

  @override
  String get general => 'Generale';

  @override
  String get appTheme => 'Tema applicazione';

  @override
  String get recordWatchHistory => 'Registra cronologia';

  @override
  String get fullScreenMode => 'Schermo intero';

  @override
  String get fullScreenModeSubtitle => 'Passa all\'interfaccia TV';

  @override
  String get defaultHomeScreen => 'Schermata home predefinita';

  @override
  String get titlePosition => 'Posizione del titolo';

  @override
  String get titlePositionBelowPoster => 'Sotto il poster';

  @override
  String get titlePositionInsidePoster => 'Nel poster';

  @override
  String get player => 'Lettore';

  @override
  String get defaultPlayer => 'Lettore predefinito';

  @override
  String get leftGesture => 'Gesto sinistro';

  @override
  String get rightGesture => 'Gesto destro';

  @override
  String get doubleTapToSeek => 'Doppio tocco per cercare';

  @override
  String get swipeToSeek => 'Scorri per cercare';

  @override
  String get seekDuration => 'Durata salto';

  @override
  String get defaultResizeMode => 'Ridimensionamento predefinito';

  @override
  String get hardwareDecoding => 'Decodifica hardware';

  @override
  String get network => 'Rete';

  @override
  String get dnsOverHttps => 'DNS su HTTPS';

  @override
  String get dohProvider => 'Provider DoH';

  @override
  String get githubProxy => 'Proxy GitHub';

  @override
  String get githubProxySubtitle =>
      'Instrada i download delle estensioni tramite jsDelivr per aggirare i blocchi dell\'operatore.';

  @override
  String get manageExtensions => 'Gestisci estensioni';

  @override
  String get appData => 'Dati applicazione';

  @override
  String get resetDataKeepExtensions => 'Ripristina dati (mantieni estensioni)';

  @override
  String get developer => 'Sviluppatore';

  @override
  String get developerOptions => 'Opzioni sviluppatore';

  @override
  String get about => 'Informazioni';

  @override
  String get version => 'Versione';

  @override
  String get openSourceLicences => 'Open-source licences';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream is free software under the GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 SkyStream contributors.\nSkyStream is free software: you can redistribute it and modify it under the terms of the GNU General Public License, version 3. It comes with ABSOLUTELY NO WARRANTY. Its source code is at github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Attivato';

  @override
  String get disabled => 'Disattivato';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Unisciti al nostro server';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Unisciti al nostro canale';

  @override
  String developedBy(String name) {
    return 'Sviluppato da $name';
  }

  @override
  String get system => 'Sistema';

  @override
  String get dark => 'Scuro';

  @override
  String get light => 'Chiaro';

  @override
  String get later => 'Più tardi';

  @override
  String get updateNow => 'Aggiorna ora';

  @override
  String get save => 'Salva';

  @override
  String get cancel => 'Annulla';

  @override
  String get close => 'Chiudi';

  @override
  String get delete => 'Elimina';

  @override
  String get viewDetails => 'Visualizza dettagli';

  @override
  String get clearAll => 'Cancella tutto';

  @override
  String get clearAllHistory => 'Cancella cronologia';

  @override
  String get all => 'Tutto';

  @override
  String get none => 'Nessuno';

  @override
  String get confirmDownload => 'Conferma download';

  @override
  String get downloadNow => 'Scarica ora';

  @override
  String get selectSource => 'Seleziona fonte';

  @override
  String get downloadUnavailable => 'Download non disponibile';

  @override
  String get selectAnotherSource => 'Seleziona un\'altra fonte';

  @override
  String get watchHistoryCleared => 'Cronologia cancellata';

  @override
  String get downloadingUpdate => 'Scaricamento aggiornamento...';

  @override
  String errorPrefix(String message) {
    return 'Errore: $message';
  }

  @override
  String updateAvailableTag(String tag) {
    return 'Aggiornamento disponibile: $tag';
  }

  @override
  String get selectProviderToStart => 'Seleziona un provider per iniziare';

  @override
  String get tapExtensionIcon => 'Tocca l\'icona dell\'estensione nell\'angolo';

  @override
  String get continueWatching => 'Continua a guardare';

  @override
  String get noInternetConnection => 'Nessuna connessione Internet';

  @override
  String get siteNotReachable => 'Sito non raggiungibile';

  @override
  String get checkConnectionOrDownloads =>
      'Controlla la connessione o guarda i contenuti scaricati.';

  @override
  String get tryVpnOrConnection =>
      'Prova ad accedere con una VPN o controlla la connessione.';

  @override
  String errorDetails(String error) {
    return 'Dettagli errore: $error';
  }

  @override
  String get goToDownloads => 'Vai ai download';

  @override
  String get selectProvider => 'Seleziona provider';

  @override
  String get searchHint => 'Cerca film, serie...';

  @override
  String get searchFavoriteContent => 'Cerca i tuoi contenuti preferiti';

  @override
  String get pressSearchOrEnter => 'Premi Cerca o Invio per iniziare';

  @override
  String get recentSearches => 'Recent searches';

  @override
  String removeFromSearchHistory(String query) {
    return 'Remove $query from search history';
  }

  @override
  String get noResultsFound => 'Nessun risultato trovato.';

  @override
  String get couldNotLoadTrending => 'Impossibile caricare i trend';

  @override
  String get popularMovies => 'Film popolari';

  @override
  String get popularTVShows => 'Serie TV popolari';

  @override
  String get newMovies => 'Nuovi film';

  @override
  String get newTVShows => 'Nuove serie TV';

  @override
  String get featuredMovies => 'Film in evidenza';

  @override
  String get featuredTVShows => 'Serie TV in evidenza';

  @override
  String get lastVideosTVShows => 'Ultime serie TV';

  @override
  String get downloads => 'Download';

  @override
  String get bookmarks => 'Segnalibri';

  @override
  String get noDownloadsYet => 'Nessun download presente';

  @override
  String episodesCount(int count, int done) {
    return '$count Episodi • $done Completati';
  }

  @override
  String get deleteAllEpisodes => 'Elimina tutti gli episodi';

  @override
  String confirmDeleteAllEpisodes(int count, String title) {
    return 'Sei sicuro di voler eliminare tutti i $count episodi di \"$title\" e i relativi file?';
  }

  @override
  String get deleteAll => 'Elimina tutto';

  @override
  String get completed => 'Completato';

  @override
  String get statusQueued => 'In coda...';

  @override
  String get statusDownloading => 'Scaricamento...';

  @override
  String get statusFinished => 'Finito';

  @override
  String get statusFailed => 'Fallito';

  @override
  String get statusCanceled => 'Annullato';

  @override
  String get statusPaused => 'In pausa';

  @override
  String get statusWaiting => 'In attesa...';

  @override
  String get fileNotFoundRemoving =>
      'File non trovato sul disco. Rimozione record.';

  @override
  String get fileNotFound => 'File non trovato';

  @override
  String get deleteDownload => 'Elimina download';

  @override
  String get confirmDeleteDownload =>
      'Sei sicuro di voler eliminare questo download e il relativo file?';

  @override
  String get libraryEmpty => 'La tua libreria è vuota';

  @override
  String get language => 'Lingua';

  @override
  String get english => 'Inglese';

  @override
  String get hindi => 'Hindi';

  @override
  String get kannada => 'Kannada';

  @override
  String get unknown => 'Sconosciuto';

  @override
  String get recommended => 'Consigliato';

  @override
  String get on => 'ON';

  @override
  String get off => 'OFF';

  @override
  String get installRemoveProviders => 'Installa o rimuovi provider';

  @override
  String get resetDataSubtitle =>
      'Cancella impostazioni e database, mantieni plugin';

  @override
  String get factoryResetSubtitle =>
      'Elimina tutti i dati, impostazioni ed estensioni';

  @override
  String get developerOptionsSubtitle =>
      'Strumenti di debug e riproduzione locale';

  @override
  String get loading => 'Caricamento...';

  @override
  String get sec => 'sec';

  @override
  String get min => 'min';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Indietro di $count secondi',
      one: 'Indietro di 1 secondo',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Avanti di $count secondi',
      one: 'Avanti di 1 secondo',
    );
    return '$_temp0';
  }

  @override
  String get internalPlayer => 'Interno';

  @override
  String get builtInPlayer => 'Lettore integrato';

  @override
  String get playerEngine => 'Built-in player engine';

  @override
  String get playerEngineVlcHint =>
      'libVLC. The default, plays the widest range of sources';

  @override
  String get playerEngineMpvHint => 'libmpv. The engine from SkyStream 2.7.6';

  @override
  String get customNotSet => 'Personalizzato (non impostato)';

  @override
  String selectGesture(String side) {
    return 'Seleziona gesto $side';
  }

  @override
  String get left => 'Sinistra';

  @override
  String get right => 'Destra';

  @override
  String get selectSeekDuration => 'Durata salto';

  @override
  String get subtitleSettings => 'Impostazioni sottotitoli';

  @override
  String size(int size) {
    return 'Dimensione: $size';
  }

  @override
  String get background => 'Sfondo';

  @override
  String get customDohUrlLabel => 'URL DoH personalizzato';

  @override
  String get enterCustomDohUrl => 'Inserisci il tuo URL DoH';

  @override
  String get chooseTheme => 'Scegli tema';

  @override
  String get resetDataDialogTitle => 'Ripristina dati?';

  @override
  String get resetDataDialogContent =>
      'Questo cancellerà Impostazioni, Preferiti e Cronologia. Le estensioni installate NON verranno eliminate.';

  @override
  String get factoryResetDialogTitle => 'Ripristino di fabbrica?';

  @override
  String get factoryResetDialogContent =>
      'Questo eliminerà TUTTO: Preferiti, Cronologia, Impostazioni e TUTTE le estensioni. L\'azione è irreversibile.';

  @override
  String get selectLanguage => 'Seleziona lingua';

  @override
  String get synopsis => 'Sinossi';

  @override
  String get noDescription => 'Nessuna descrizione disponibile.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Questo video è già stato scaricato. Cosa vuoi fare?';

  @override
  String get playNow => 'Riproduci ora';

  @override
  String get upNext => 'In arrivo';

  @override
  String get deleteDownloadPrompt => 'Elimina download?';

  @override
  String get deleteDownloadConfirmation =>
      'Sei sicuro di voler eliminare questo file? L\'azione è irreversibile.';

  @override
  String get no => 'No';

  @override
  String get yesDelete => 'Sì, elimina';

  @override
  String get downloadPaused => 'Download in pausa';

  @override
  String get downloading => 'Scaricamento';

  @override
  String get speed => 'Velocità';

  @override
  String get remaining => 'Rimanente';

  @override
  String get resume => 'Riprendi';

  @override
  String get pause => 'Pausa';

  @override
  String get torrentContent => 'Contenuto Torrent';

  @override
  String get audioTracks => 'Tracce Audio';

  @override
  String get noAudioTracks => 'Nessuna traccia audio trovata';

  @override
  String get subtitles => 'Sottotitoli';

  @override
  String get options => 'Opzioni';

  @override
  String get noSubtitlesFound => 'Nessuna traccia sottotitoli trovata';

  @override
  String get playbackSpeed => 'Velocità di riproduzione';

  @override
  String get subtitleOptions => 'Opzioni sottotitoli';

  @override
  String get hlsSubtitleWarning =>
      'I sottotitoli esterni non sono supportati dal lettore HLS attivo su questa piattaforma.';

  @override
  String get loadFromDevice => 'Carica dal dispositivo';

  @override
  String get syncDelay => 'Sincronizzazione / Ritardo';

  @override
  String get styleSettings => 'Impostazioni stile';

  @override
  String get searchOnline => 'Cerca online (Subtitle Search)';

  @override
  String get subtitleSync => 'Sincronia sottotitoli';

  @override
  String get subtitleDelayWarning =>
      'Il ritardo sottotitoli non è supportato dal motore di riproduzione attuale.';

  @override
  String get resetDelay => 'Ripristina ritardo';

  @override
  String get subtitleStyles => 'Stili sottotitoli';

  @override
  String get resetToDefault => 'Ripristina predefiniti';

  @override
  String get fontSize => 'Dimensione carattere';

  @override
  String get verticalPosition => 'Posizione verticale';

  @override
  String get textColor => 'Colore testo';

  @override
  String get backgroundColor => 'Colore sfondo';

  @override
  String get backgroundOpacity => 'Opacità sfondo';

  @override
  String get subtitleSearch => 'Ricerca sottotitoli';

  @override
  String get searchSubtitleNameHint => 'Cerca nome sottotitolo...';

  @override
  String get enterSearchSubtitlePrompt =>
      'Inserisci un nome per trovare i sottotitoli.';

  @override
  String get noSubtitleResults =>
      'Nessun risultato trovato. Prova un\'altra ricerca.';

  @override
  String get downloadingApplyingSubtitle =>
      'Scaricamento e applicazione sottotitolo...';

  @override
  String get failedToDownloadSubtitle => 'Scaricamento sottotitolo fallito.';

  @override
  String get failedToLoadSubtitles =>
      'Caricamento sottotitoli fallito. Riprova.';

  @override
  String get noReposFound => 'Nessun repository o plugin trovato';

  @override
  String get downloadAllProviders => 'Scarica tutto';

  @override
  String get removeRepository => 'Rimuovi repository';

  @override
  String get addRepo => 'Aggiungi repository';

  @override
  String get extensionsNotInRepos => 'Estensioni non nei repository';

  @override
  String get noLongerInRepo => 'Non più presente in alcun repository';

  @override
  String get addRepoToBrowse =>
      'Aggiungi un repository per sfogliare e aggiornare i plugin';

  @override
  String get debugExtensions => 'Debug estensioni';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Rimuovere $repoName?';
  }

  @override
  String get removeRepoWarning =>
      'Questo rimuoverà il repository e disinstallerà TUTTI i suoi plugin.';

  @override
  String get addRepository => 'Aggiungi repository';

  @override
  String get repoUrlOrShortcode => 'URL o Shortcode repository';

  @override
  String get assetPlugin => 'Plugin asset';

  @override
  String get installed => 'Installato';

  @override
  String get repositories => 'Repository';

  @override
  String get noExtensionsInstalled => 'Nessuna estensione installata';

  @override
  String get browseRepositoriesToInstall =>
      'Apri la scheda Repository per scoprire e installare estensioni.';

  @override
  String get browseRepositories => 'Sfoglia i repository';

  @override
  String get addRepoDescription =>
      'Aggiungi l\'URL di un repository o un codice breve per scoprire e installare plugin di estensione.';

  @override
  String updateTo(String version) {
    return 'Aggiorna a $version';
  }

  @override
  String get install => 'Installa';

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
  String get error => 'Errore';

  @override
  String get ok => 'OK';

  @override
  String pluginSettings(String pluginName) {
    return 'Impostazioni $pluginName';
  }

  @override
  String get movies => 'Film';

  @override
  String get series => 'Serie TV';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'Dirette live';

  @override
  String get debug => 'DEBUG';

  @override
  String extensionsUpdated(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count estensioni aggiornate',
      one: '1 estensione aggiornata',
    );
    return '$_temp0';
  }

  @override
  String extensionsNewRepositories(int count, String source) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nuovi repository in $source',
      one: 'Nuovo repository in $source',
    );
    return '$_temp0';
  }

  @override
  String extensionsNewPlugins(int count, String repository) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nuovi plugin in $repository',
      one: 'Nuovo plugin in $repository',
    );
    return '$_temp0';
  }

  @override
  String get invalidNavigation => 'Navigazione non valida. Torna indietro.';

  @override
  String get startOver => 'Ricomincia';

  @override
  String get goBack => 'Torna indietro';

  @override
  String get restartApp => 'Riavvia l\'app';

  @override
  String get resolving => 'Risoluzione...';

  @override
  String get downloaded => 'Scaricato';

  @override
  String get download => 'Scarica';

  @override
  String get debugOnlyFeature =>
      'Questa funzione è disponibile solo nelle build di Debug';

  @override
  String get streamUrl => 'URL Streaming';

  @override
  String get play => 'Riproduci';

  @override
  String get verifyingSourceSize => 'Verifica fonte e dimensioni...';

  @override
  String get fileSaveLocationNotification =>
      'Il file verrà salvato nella cartella Download.';

  @override
  String get resumingPlayback => 'Ripresa riproduzione';

  @override
  String pausedAt(String time) {
    return 'In pausa a $time';
  }

  @override
  String resumesAutomatically(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ripresa automatica tra $count secondi',
      one: 'Ripresa automatica tra 1 secondo',
    );
    return '$_temp0';
  }

  @override
  String get resumeNow => 'Riprendi ora';

  @override
  String get playbackError => 'Errore riproduzione';

  @override
  String get confirmClearHistory =>
      'Sei sicuro di voler rimuovere tutti gli elementi dalla cronologia?';

  @override
  String seasonWithNumber(Object number) {
    return 'Stagione $number';
  }

  @override
  String get starting => 'Avvio...';

  @override
  String percentWatched(int percent) {
    return '$percent% guardato';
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
  String get debugTools => 'Strumenti debug';

  @override
  String get playLocalVideo => 'Riproduci file video locale';

  @override
  String get playLocalVideoSubtitle =>
      'Riproduci qualsiasi video dal dispositivo';

  @override
  String get streamUrlSubtitle => 'Riproduci da URL di rete';

  @override
  String get streamTorrent => 'Streaming torrent';

  @override
  String get streamTorrentSubtitle =>
      'Seleziona un file torrent locale per la riproduzione';

  @override
  String get loadPluginFromAssets => 'Carica plugin dagli asset';

  @override
  String get enterVideoUrlHint => 'Inserisci URL video (http, magnet, ecc.)';

  @override
  String get networkStream => 'Streaming di rete';

  @override
  String removedFromHistory(String title) {
    return '$title rimosso dalla cronologia';
  }

  @override
  String get custom => 'Personalizzato';

  @override
  String get refreshingLiveStream => 'Aggiornamento diretta live...';

  @override
  String get removeFromHistory => 'Rimuovi dalla cronologia';

  @override
  String get live => 'LIVE';

  @override
  String get volume => 'Volume';

  @override
  String get decrease => 'Decrease';

  @override
  String get increase => 'Increase';

  @override
  String get brightness => 'Luminosità';

  @override
  String get fit => 'Adatta';

  @override
  String get zoom => 'Zoom';

  @override
  String get stretch => 'Allunga';

  @override
  String titleWithParam(String title) {
    return 'Titolo: $title';
  }

  @override
  String sourceWithParam(String source) {
    return 'Fonte: $source';
  }

  @override
  String sizeWithParam(String size) {
    return 'Dimensione: $size';
  }

  @override
  String usingInternalPlayerError(String error) {
    return 'Errore: $error. Utilizzo del lettore interno.';
  }

  @override
  String externalPlayerCannotSendHeaders(String playerName, String headers) {
    return '$playerName cannot send $headers. Using internal player.';
  }

  @override
  String playerNotDetected(String playerName) {
    return '$playerName non rilevato. Avvio lettore interno.';
  }

  @override
  String seasonWithEpisodes(Object number, int count) {
    return 'Stagione $number ($count Episodi)';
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
    return 'Seleziona fonte per $playerName';
  }

  @override
  String get noPluginsInstalled => 'Nessun plugin installato';

  @override
  String get noPluginsMessage =>
      'Installa le estensioni per sfogliare e trasmettere contenuti.';

  @override
  String get goToExtensions => 'Vai alle estensioni';

  @override
  String get availableSources => 'Fonti disponibili';

  @override
  String get seasons => 'Stagioni';

  @override
  String get episodes => 'Episodi';

  @override
  String get selectSourceToPlay => 'Seleziona una fonte sopra per riprodurre.';

  @override
  String episodeCountOnly(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Episodi',
      one: '1 Episodio',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Nessun episodio trovato';

  @override
  String get local => 'Locale';

  @override
  String get remote => 'Remoto';

  @override
  String get torrent => 'Torrent';

  @override
  String get unlock => 'Sblocca';

  @override
  String get lock => 'Blocca';

  @override
  String get sources => 'Fonti';

  @override
  String get tracks => 'Tracce';

  @override
  String get content => 'Contenuto';

  @override
  String get stats => 'Statistiche';

  @override
  String get resize => 'Ridimensiona';

  @override
  String get next => 'Successivo';

  @override
  String get previous => 'Previous';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Ruota';

  @override
  String get windowed => 'Finestra';

  @override
  String get fullscreen => 'Schermo intero';

  @override
  String get movieDetails => 'Dettagli Film';

  @override
  String get showDetails => 'Mostra Dettagli';

  @override
  String get tagline => 'Tagline';

  @override
  String get status => 'Stato';

  @override
  String get releaseDate => 'Data d\'uscita';

  @override
  String get firstAirDate => 'Data prima messa in onda';

  @override
  String get originalLanguage => 'Lingua originale';

  @override
  String get originCountry => 'Paese d\'origine';

  @override
  String get budgetLabel => 'Budget';

  @override
  String get revenueLabel => 'Incasso';

  @override
  String get paused => 'In pausa';

  @override
  String get watched => 'Visto';

  @override
  String get watching => 'In visione';

  @override
  String get lastWatched => 'Ultima visione';

  @override
  String get movie => 'Film';

  @override
  String get tvShow => 'Serie TV';

  @override
  String get failedToLoadContent => 'Caricamento contenuti fallito';

  @override
  String get director => 'Regista';

  @override
  String get creator => 'Creatore';

  @override
  String get showMore => 'Mostra di più';

  @override
  String get showLess => 'Mostra meno';

  @override
  String get viewAll => 'Vedi tutto';

  @override
  String seasonsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Stagioni',
      one: '1 Stagione',
    );
    return '$_temp0';
  }

  @override
  String get noInternetError => 'Nessuna connessione Internet';

  @override
  String get timeoutError => 'Richiesta scaduta. Riprova.';

  @override
  String get serverError => 'Errore del server. Riprova più tardi.';

  @override
  String get contentNotFoundError => 'Contenuto non trovato.';

  @override
  String get accessDeniedError =>
      'Accesso negato. Controlla le tue credenziali.';

  @override
  String get serviceUnavailableError =>
      'Server non disponibile. Riprova più tardi.';

  @override
  String get generalError => 'Si è verificato un errore. Per favore riprova.';

  @override
  String get skip => 'Salta';

  @override
  String get skipIntro => 'Salta introduzione';

  @override
  String get skipOutro => 'Salta finale';

  @override
  String get skipRecap => 'Salta riepilogo';

  @override
  String get goLive => 'Vai in diretta';

  @override
  String get dismiss => 'Chiudi';

  @override
  String get nextUp => 'Prossimo';

  @override
  String sourceAttempt(int index, int total) {
    return 'Fonte $index di $total';
  }

  @override
  String get trying => 'Tentativo';

  @override
  String get failed => 'Fallito';

  @override
  String get selected => 'Selezionato';

  @override
  String get playing => 'In riproduzione';

  @override
  String get pending => 'In attesa';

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
  String get mobileQualityPreference => 'Preferenza qualità mobile';

  @override
  String get anyNoPreference => 'Qualsiasi (nessuna preferenza)';

  @override
  String get subtitleAccounts => 'Account sottotitoli';

  @override
  String get accounts => 'Account';

  @override
  String get notLoggedIn => 'Accesso non effettuato';

  @override
  String loggedInAs(String username) {
    return 'Accesso effettuato come $username';
  }

  @override
  String get apiKeyConfigured => 'Chiave API configurata';

  @override
  String get keyNotSet => 'Chiave non impostata';

  @override
  String get testConnection => 'Testa connessione';

  @override
  String get connectedSuccessfully => 'Connesso con successo';

  @override
  String get connectionFailed => 'Connessione fallita';

  @override
  String get username => 'Nome utente';

  @override
  String get password => 'Password';

  @override
  String get noAccountRegister => 'Non hai un account? Registrati qui';

  @override
  String get apiKey => 'Chiave API';

  @override
  String get email => 'Email';

  @override
  String get fetchMyApiKey => 'Recupera la mia chiave API';

  @override
  String get keyVerified => 'Chiave verificata';

  @override
  String get invalidApiKey => 'Chiave API non valida';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Inserisci le tue credenziali per limiti più elevati e sottotitoli senza pubblicità.';

  @override
  String get subDlAuthSubtitle =>
      'Inserisci direttamente la tua chiave API SubDL o recuperala inserendo le tue credenziali.';

  @override
  String get orFetchViaAccount => 'O RECUPERA TRAMITE ACCOUNT';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource funziona normalmente, ma puoi aggiungere una chiave API ufficiale per maggiore affidabilità.';

  @override
  String get apiKeyOptionalOverride => 'Chiave API (Opzionale)';

  @override
  String get enterKeyToOverrideDefault =>
      'Inserisci chiave per sovrascrivere predefinita';

  @override
  String get getApiKeyFromProfile =>
      'Ottieni la tua chiave API dal profilo SubSource';

  @override
  String get qualityNotGuaranteed =>
      'La qualità non è garantita. Le fonti sono ordinate secondo questa preferenza, e uno stream con più qualità viene riprodotto in questa o nella più vicina inferiore. La riproduzione dipende da ciò che il fornitore offre davvero.';

  @override
  String get keepSourcesOriginalOrder =>
      'Mantieni l\'ordine originale delle fonti';

  @override
  String get openLink => 'Apri link';

  @override
  String get diagnostics => 'Diagnostica';

  @override
  String get viewLogs => 'Visualizza registri';

  @override
  String get viewLogsSubtitle =>
      'Visualizza attività ed errori dell\'applicazione';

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
  String get showRotate => 'Pulsante di rotazione';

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
  String get sourcesSearching => 'Ricerca negli scraper…';

  @override
  String get sourcesEmptyFiltered => 'Nessun link corrisponde ai filtri.';

  @override
  String get sourcesEmptyNoTmdbId =>
      'Nessun ID TMDB per questo titolo. Inseriscilo con \'Search manually\'.';

  @override
  String get sourcesEmptyNoScrapers =>
      'Nessuno scraper attivo. Aggiungine uno in \'Nuvio Plugins\'.';

  @override
  String get sourcesEmptyAllFailed =>
      'Tutti gli scraper hanno fallito. Controlla la connessione o aggiornali.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Nessun link trovato. $failed scraper su $total hanno fallito.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Nessuno dei tuoi scraper ha questo titolo.';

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
  String get showStatusOngoing => 'In corso';

  @override
  String get showStatusCompleted => 'Concluso';

  @override
  String get comingSoon => 'Prossimamente';

  @override
  String episodeAirsOn(String date) {
    return 'In onda il $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Stagione $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Cast: $names';
  }

  @override
  String get actorRoleMain => 'Principale';

  @override
  String get actorRoleSupporting => 'Secondario';

  @override
  String get actorRoleBackground => 'Comparsa';

  @override
  String get playerQuality => 'Qualità';

  @override
  String get playerQualityAuto => 'Automatica';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Automatica · $height';
  }

  @override
  String get networkBufferAuto => 'Automatico (consigliato)';

  @override
  String get networkBufferAutoHint =>
      'Dimensionato per ogni video in base al suo bitrate e alla memoria di questo dispositivo.';

  @override
  String get devQoeLog => 'Registro QoE';

  @override
  String get devQoeLogSubtitle =>
      'Scrive i tempi di riproduzione nel registro dell\'app';

  @override
  String get playerGoLive => 'Vai alla diretta';

  @override
  String playerBehindLive(String time) {
    return '$time dietro la diretta';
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
