import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show appFlavor;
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

  @override
  Future<void> download(Uri from, File to, void Function(double share) progress) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final response = await _get(client, from);
      final out = to.openWrite();
      var got = 0;
      try {
        await for (final chunk in response.timeout(const Duration(seconds: 60))) {
          got += chunk.length;
          if (got > 300 << 20) throw const HttpException('too large');
          out.add(chunk);
          if (response.contentLength > 0) progress(got / response.contentLength);
        }
      } finally {
        await out.close();
      }
    } finally {
      client.close(force: true);
    }
  }
}

/// Only the released app updates itself; the others are installed from this computer.
final updateSourceProvider = Provider<UpdateSource?>((_) => appFlavor == 'prod' ? const GitHubUpdates() : null);

/// [problem]: 'offline', 'permission' or 'failed'. [current] is true once a check found nothing newer.
typedef UpdateState = ({Release? available, bool checking, bool current, double? progress, String? problem});

final updateProvider = NotifierProvider<Updater, UpdateState>(Updater.new);

class Updater extends Notifier<UpdateState> {
  DateTime? _checked;
  String? _dismissed;

  @override
  UpdateState build() => (available: null, checking: false, current: false, progress: null, problem: null);

  void _set({Release? available, bool checking = false, bool current = false, double? progress, String? problem}) {
    if (ref.mounted) state = (available: available, checking: checking, current: current, progress: progress, problem: problem);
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
  Future<void> install() async {
    final source = ref.read(updateSourceProvider), release = state.available;
    if (source == null || release == null || state.progress != null) return;
    _set(available: release, progress: 0);
    File? file;
    try {
      final folder = await ref.read(vaultProvider.notifier).workFolder();
      file = File(p.join(folder.path, 'update.apk'));
      await source.download(release.apk, file, (share) => _set(available: release, progress: share));
      // A last copy online first, when signed in.
      await ref.read(cloudProvider.notifier).sync();
      final result = await ref.read(deviceProvider).install(file.path, release.sha256);
      _set(available: release, problem: result == 'started' ? null : result == 'permission' ? 'permission' : 'failed');
    } on Object {
      _set(available: release, problem: 'offline');
    } finally {
      if (file != null && file.existsSync()) file.deleteSync();
    }
  }
}
