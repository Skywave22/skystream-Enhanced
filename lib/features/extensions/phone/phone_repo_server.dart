/// "Manage from phone": the TV serves a small page on the local network, the
/// phone opens it from a QR code and edits the repository list there, and
/// the TV confirms each change before it is applied - NuvioTV's flow
/// (`core/server/RepositoryConfigServer`), on `dart:io`.
///
/// - The server runs only while the QR dialog is open, on the first free port
///   from [PhoneRepoServer.firstPort], and every request must carry the
///   random token the QR link holds: anyone else on the network gets 403.
/// - `GET /` is the page; `GET /api/repositories` the current list as
///   `[{url, name}]`; `POST /api/repositories {"urls": [...]}` proposes the
///   whole new list and answers `{status: "pending_confirmation", id}`;
///   `GET /api/status/<id>` answers `pending`, `confirmed`, `rejected` or
///   `not_found`.
/// - A proposal is turned into what it adds and removes against the list
///   the TV has now, and goes to [PhoneRepoServer.proposals] for the TV to
///   confirm with [PhoneRepoServer.resolve].
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'phone_repo_page.dart';

/// One repository as the phone sees it.
@immutable
class PhoneRepo {
  const PhoneRepo({required this.url, required this.name});

  /// What identifies it, and what adding it again takes.
  final String url;
  final String name;

  Map<String, String> toJson() => {'url': url, 'name': name};
}

/// The repository list of one extension ecosystem, for the phone to edit.
abstract interface class PhoneRepoTarget {
  /// The ecosystem's name, shown on the phone's page.
  String get title;

  /// What the field on the phone asks for (a link, or also a shortcode).
  String get inputHint;

  List<PhoneRepo> list();

  /// Adds each of [add] (as typed on the phone) and removes each of
  /// [remove] (urls from [list]). Returns the inputs that failed to add,
  /// each with its reason.
  Future<List<String>> apply({
    required List<String> add,
    required List<String> remove,
  });
}

enum PhoneChangeStatus { pending, confirmed, rejected }

/// What the phone proposed, against what the TV had.
class PhoneRepoChange {
  PhoneRepoChange({required this.id, required this.add, required this.remove});

  final String id;
  final List<String> add;
  final List<String> remove;
  PhoneChangeStatus status = PhoneChangeStatus.pending;

  bool get isEmpty => add.isEmpty && remove.isEmpty;
}

/// [proposed] against [current]: what is new, and what is gone. Inputs are
/// trimmed, blank lines dropped, duplicates kept once, at most [maxUrls].
({List<String> add, List<String> remove}) diffPhoneRepos(
  List<String> current,
  Iterable<String> proposed, {
  int maxUrls = PhoneRepoServer.maxUrls,
}) {
  final wanted = <String>[];
  for (final raw in proposed) {
    final url = raw.trim();
    if (url.isEmpty || url.length > 2048 || wanted.contains(url)) continue;
    wanted.add(url);
    if (wanted.length >= maxUrls) break;
  }
  return (
    add: [for (final url in wanted) if (!current.contains(url)) url],
    remove: [for (final url in current) if (!wanted.contains(url)) url],
  );
}

class PhoneRepoServer {
  PhoneRepoServer._(this._server, this.target, this.token, this.address);

  static const int firstPort = 8090;
  static const int portsTried = 10;
  static const int maxUrls = 100;
  static const int maxBody = 64 * 1024;

  final HttpServer _server;
  final PhoneRepoTarget target;

  /// What every request must carry as `?t=`.
  final String token;

  /// This device's address on the local network.
  final String address;

  final Map<String, PhoneRepoChange> _changes = {};
  final StreamController<PhoneRepoChange> _proposals =
      StreamController<PhoneRepoChange>.broadcast();

  int get port => _server.port;

  /// The link the QR code holds.
  String get url => 'http://$address:$port/?t=$token';

  /// Proposals from the phone, one at a time: another is refused while one
  /// waits for the TV.
  Stream<PhoneRepoChange> get proposals => _proposals.stream;

  /// Starts serving [target] on [address] (this device's local address when
  /// null). Throws [SocketException] when no address or port is free.
  static Future<PhoneRepoServer> start(
    PhoneRepoTarget target, {
    String? address,
    InternetAddress? bindTo,
    int port = firstPort,
  }) async {
    final host = address ?? await localAddress();
    if (host == null) {
      throw const SocketException('No local network address');
    }
    HttpServer? server;
    Object? lastError;
    for (var p = port; p < port + portsTried && server == null; p++) {
      try {
        server = await HttpServer.bind(bindTo ?? InternetAddress.anyIPv4, p);
      } on SocketException catch (error) {
        lastError = error;
      }
    }
    if (server == null) {
      throw lastError ?? const SocketException('No free port');
    }
    final random = Random.secure();
    final token = [
      for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    final instance = PhoneRepoServer._(server, target, token, host);
    server.listen(
      (request) => unawaited(instance._handle(request)),
      onError: (Object _) {},
    );
    return instance;
  }

  /// The first IPv4 address of a local network interface: Wi-Fi or Ethernet
  /// first, a mobile link last; null with none.
  static Future<String?> localAddress() async {
    final List<NetworkInterface> interfaces;
    try {
      interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    } on Object {
      return null;
    }
    int rank(NetworkInterface i) {
      final name = i.name.toLowerCase();
      if (name.startsWith('wlan') || name.startsWith('wl') || name.startsWith('en') || name.startsWith('eth')) {
        return 0;
      }
      if (name.startsWith('rmnet') || name.startsWith('ccmni') || name.startsWith('pdp')) return 2;
      return 1;
    }

    final sorted = [...interfaces]..sort((a, b) => rank(a).compareTo(rank(b)));
    for (final interface in sorted) {
      for (final address in interface.addresses) {
        if (!address.isLoopback && !address.isLinkLocal) return address.address;
      }
    }
    return null;
  }

  /// The TV's answer to [change]: [accepted] once applied, or rejected.
  void resolve(PhoneRepoChange change, {required bool accepted}) {
    change.status = accepted ? PhoneChangeStatus.confirmed : PhoneChangeStatus.rejected;
  }

  Future<void> close() async {
    await _proposals.close();
    await _server.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      response.headers.set('Cache-Control', 'no-store');
      if (request.uri.queryParameters['t'] != token) {
        await _send(response, HttpStatus.forbidden, {'error': 'forbidden'});
        return;
      }
      final path = request.uri.path;
      if (request.method == 'GET' && (path == '/' || path == '/index.html')) {
        response.headers.contentType = ContentType.html;
        response.write(phoneRepoPage(title: target.title, inputHint: target.inputHint));
        await response.close();
      } else if (path == '/api/repositories' && request.method == 'GET') {
        await _send(response, HttpStatus.ok, [for (final r in target.list()) r.toJson()]);
      } else if (path == '/api/repositories' && request.method == 'POST') {
        await _propose(request);
      } else if (path.startsWith('/api/status/') && request.method == 'GET') {
        final change = _changes[path.substring('/api/status/'.length)];
        await _send(response, HttpStatus.ok, {'status': change?.status.name ?? 'not_found'});
      } else {
        await _send(response, HttpStatus.notFound, {'error': 'not found'});
      }
    } catch (error) {
      try {
        await _send(response, HttpStatus.internalServerError, {'error': '$error'});
      } on Object {
        // The phone went away.
      }
    }
  }

  Future<void> _propose(HttpRequest request) async {
    final response = request.response;
    if (_changes.values.any((c) => c.status == PhoneChangeStatus.pending)) {
      await _send(response, HttpStatus.conflict, {'error': 'A change is already waiting for the TV'});
      return;
    }
    final bytes = <int>[];
    await for (final chunk in request) {
      bytes.addAll(chunk);
      if (bytes.length > maxBody) {
        await _send(response, HttpStatus.requestEntityTooLarge, {'error': 'too large'});
        return;
      }
    }
    final Object? body;
    try {
      body = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      await _send(response, HttpStatus.badRequest, {'error': 'not JSON'});
      return;
    }
    final urls = body is Map && body['urls'] is List ? body['urls'] as List : null;
    if (urls == null) {
      await _send(response, HttpStatus.badRequest, {'error': 'urls missing'});
      return;
    }
    final current = [for (final r in target.list()) r.url];
    final diff = diffPhoneRepos(current, urls.whereType<String>());
    final change = PhoneRepoChange(id: _newId(), add: diff.add, remove: diff.remove);
    if (change.isEmpty) {
      change.status = PhoneChangeStatus.confirmed;
      _changes[change.id] = change;
      await _send(response, HttpStatus.ok, {'status': 'confirmed', 'id': change.id});
      return;
    }
    _changes[change.id] = change;
    if (!_proposals.isClosed) _proposals.add(change);
    await _send(response, HttpStatus.ok, {'status': 'pending_confirmation', 'id': change.id});
  }

  int _ids = 0;
  String _newId() => '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${(_ids++).toRadixString(36)}';

  static Future<void> _send(HttpResponse response, int status, Object body) async {
    response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await response.close();
  }
}
