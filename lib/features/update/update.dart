import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show MethodChannel, appFlavor;
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/state.dart';
import '../backup/cloud_backup.dart';

/// A newer version that can be downloaded. [sha256] is what the download page says the file's contents add up to.
typedef Release = ({String version, Uri apk, String? sha256});

const _downloads = 'https://github.com/navarojreddy48/samvahi/releases/download/';

/// Reads the answer of the download page. Null when it holds no file of this app's own releases.
Release? releaseFrom(Map<String, Object?> answer) {
  final tag = answer['tag_name'];
  if (tag is! String) return null;
  final version = tag.startsWith('v') ? tag.substring(1) : tag;
  if (!RegExp(r'^\d+(\.\d+){1,3}$').hasMatch(version)) return null;
  for (final a in (answer['assets'] as List<Object?>? ?? const []).whereType<Map<String, Object?>>()) {
    final url = a['browser_download_url'], digest = a['digest'];
    if (url is String && url.startsWith(_downloads) && url.endsWith('.apk')) {
      return (version: version, apk: Uri.parse(url), sha256: digest is String && digest.startsWith('sha256:') ? digest.substring(7) : null);
    }
  }
  return null;
}

bool isNewer(String version, String than) {
  List<int> parts(String v) => [for (final s in v.split('.')) int.tryParse(s) ?? 0];
  final a = parts(version), b = parts(than);
  for (var i = 0; i < a.length || i < b.length; i++) {
    final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

abstract interface class UpdateSource {
  Future<Release?> latest();
  Future<void> download(Uri from, File to, void Function(double share) progress);
}

/// The public releases of the app. Nothing about the person or their records is sent.
class GitHubUpdates implements UpdateSource {
  const GitHubUpdates();

  Future<HttpClientResponse> _get(HttpClient client, Uri url) async {
    final request = await client.getUrl(url);
    request.headers.set(HttpHeaders.userAgentHeader, 'samvahi');
    final response = await request.close();
    if (response.statusCode != 200) throw HttpException('status ${response.statusCode}');
    return response;
  }

  @override
  Future<Release?> latest() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final response = await _get(client, Uri.parse('https://api.github.com/repos/navarojreddy48/samvahi/releases/latest'));
      final text = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 30));
      return releaseFrom(jsonDecode(text) as Map<String, Object?>);
    } finally {
      client.close(force: true);
    }
  }

  static const _phone = MethodChannel('samvahi/device');

  /// Android's download manager does the fetching, so it carries on when the person leaves the app.
  @override
  Future<void> download(Uri from, File to, void Function(double share) progress) async {
    final id = await _phone.invokeMethod<int>('download', {'url': '$from'});
    var last = -1.0, still = 0;
    while (true) {
      final state = await _phone.invokeMapMethod<String, Object?>('downloadState', {'id': id, 'path': to.path});
      if (state?['status'] == 'done') return;
      if (state?['status'] != 'running') throw const HttpException('download failed');
      final share = state!['share']! as double;
      progress(share);
      still = share == last ? still + 1 : 0;
      last = share;
      // Two minutes without a byte: say so. The download stays queued, and the next press picks it up.
      if (still > 240) throw const HttpException('stalled');
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }
}

/// Only the released app updates itself; the others are installed from this computer.
final updateSourceProvider = Provider<UpdateSource?>((_) => appFlavor == 'prod' ? const GitHubUpdates() : null);

/// [problem]: 'offline', 'permission' or 'failed'. [current] is true once a check found nothing newer.
/// [ready]: the new version is already on the phone and only needs installing.
typedef UpdateState = ({Release? available, bool checking, bool current, double? progress, String? problem, bool ready});

final updateProvider = NotifierProvider<Updater, UpdateState>(Updater.new);

class Updater extends Notifier<UpdateState> {
  DateTime? _checked;
  String? _dismissed;

  /// The version downloaded in full, and whether Android's permission screen is open for it.
  String? _downloaded;
  bool _awaitingPermission = false;

  /// Set when the download finished while the app wasn't in front: Android only shows its installer to an app that is.
  bool _awaitingReturn = false;

  @override
  UpdateState build() => (available: null, checking: false, current: false, progress: null, problem: null, ready: false);

  void _set({Release? available, bool checking = false, bool current = false, double? progress, String? problem}) {
    final ready = available != null && available.version == _downloaded;
    if (ref.mounted) state = (available: available, checking: checking, current: current, progress: progress, problem: problem, ready: ready);
  }

  /// Looks for a newer version. [asked]: the person pressed the button, so say what happened and ignore "Not now".
  Future<void> check({bool asked = false}) async {
    final source = ref.read(updateSourceProvider);
    if (source == null || state.checking || state.progress != null) return;
    final now = ref.read(clockProvider)(), last = _checked;
    if (!asked && last != null && now.difference(last).abs() < const Duration(minutes: 30)) return;
    final before = state.available;
    if (asked) _set(available: before, checking: true);
    try {
      final latest = await source.latest();
      _checked = now;
      final newer = latest != null && isNewer(latest.version, await ref.read(deviceProvider).appVersion());
      final wanted = newer && (asked || latest.version != _dismissed);
      _set(available: wanted ? latest : null, current: asked && !newer);
    } on Object {
      _set(available: before, problem: asked ? 'offline' : null);
    }
  }

  void notNow() {
    _dismissed = state.available?.version;
    _set();
  }

  /// Downloads the new version and hands it to Android, which installs it over this one. Records stay where they are.
  /// The download is kept until the app starts again, so a second try doesn't fetch it twice.
  Future<void> install() async {
    final source = ref.read(updateSourceProvider), release = state.available;
    if (source == null || release == null || state.progress != null) return;
    _awaitingPermission = _awaitingReturn = false;
    _set(available: release, progress: 0);
    try {
      final folder = await ref.read(vaultProvider.notifier).workFolder();
      final file = File(p.join(folder.path, 'update.apk'));
      if (_downloaded != release.version || !file.existsSync()) {
        _downloaded = null;
        await source.download(release.apk, file, (share) => _set(available: release, progress: share));
        _downloaded = release.version;
      }
      final shown = WidgetsBinding.instance.lifecycleState;
      if (shown != null && shown != AppLifecycleState.resumed) {
        _awaitingReturn = true;
        return _set(available: release);
      }
      // A last copy online first, when signed in.
      await ref.read(cloudProvider.notifier).sync();
      final result = await ref.read(deviceProvider).install(file.path, release.sha256);
      _awaitingPermission = result == 'permission';
      // A file Android or the checksum refuses is fetched again next time.
      if (result != 'started' && result != 'permission') _downloaded = null;
      _set(available: release, problem: result == 'started' ? null : result == 'permission' ? 'permission' : 'failed');
    } on Object {
      _set(available: release, problem: 'offline');
    }
  }

  /// Back in the app: if the download finished meanwhile, or installs have just been allowed, carry on without another press.
  Future<void> resumed() async {
    if (!_awaitingReturn && (!_awaitingPermission || !await ref.read(deviceProvider).canInstall())) return;
    await install();
  }
}
