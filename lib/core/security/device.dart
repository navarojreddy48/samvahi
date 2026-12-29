import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:share_plus/share_plus.dart';

enum FileResult { done, cancelled, failed }

/// Android features behind one interface, so that screens can be tested without a phone.
abstract interface class Device {
  Future<int> sdk();
  Future<void> setSecure(bool on);
  Future<int> freeBytes();

  /// strongbox, hardware, software or unknown. Reported, never assumed (SE-03).
  Future<String> keyProtection();
  Future<FileResult> saveFile(String path, String name);
  /// The installed version's name, such as 0.3.0.
  Future<String> appVersion();

  /// Gives a downloaded update to Android: 'started', 'permission' when it must first be allowed, or 'failed'.
  Future<String> install(String path, String? sha256);

  /// Whether Android lets this app ask to install its update.
  Future<bool> canInstall();

  /// What a scanned QR code holds: null when the person closed the scanner, empty when it couldn't be opened.
  Future<String?> scanCode();

  /// Opens a web page in the phone's browser. False when nothing can.
  Future<bool> openPage(String url);

  /// Hands a file to another app the person picks.
  Future<FileResult> share(String path);
  Future<FileResult> openFile(String path);
  Future<void> openNotificationSettings();

  /// Puts text on the clipboard marked as sensitive, so that Android doesn't show it in the preview (FR-46).
  Future<void> copy(String text);

  /// Whether the phone has a fingerprint, face or screen lock to ask for.
  Future<bool> canLock();
  Future<bool> confirmOwner(String reason);
}

class AndroidDevice implements Device {
  const AndroidDevice();
  static const _channel = MethodChannel('samvahi/device');

  @override
  Future<int> sdk() async => await _channel.invokeMethod<int>('sdk') ?? 0;
  @override
  Future<void> setSecure(bool on) => _channel.invokeMethod('secure', on);
  @override
  Future<String> appVersion() async => await _channel.invokeMethod<String>('version') ?? '';
  @override
  Future<String> install(String path, String? sha256) async => await _channel.invokeMethod<String>('install', {'path': path, 'sha256': sha256}) ?? 'failed';
  @override
  Future<bool> canInstall() async => await _channel.invokeMethod<bool>('canInstall') ?? false;

  @override
  Future<String?> scanCode() => _channel.invokeMethod<String>('scan');

  @override
  Future<bool> openPage(String url) async => await _channel.invokeMethod<bool>('openPage', {'url': url}) ?? false;
  @override
  Future<int> freeBytes() async => await _channel.invokeMethod<int>('freeBytes') ?? 0;
  @override
  Future<String> keyProtection() async => await _channel.invokeMethod<String>('keyProtection') ?? 'unknown';
  @override
  Future<FileResult> saveFile(String path, String name) => _file('saveFile', {'path': path, 'name': name});
  @override
  Future<FileResult> openFile(String path) => _file('openFile', {'path': path});
  @override
  Future<FileResult> share(String path) async {
    final shared = await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
    return shared.status == ShareResultStatus.dismissed ? FileResult.cancelled : FileResult.done;
  }
  Future<FileResult> _file(String method, Map<String, String> a) async =>
      FileResult.values.asNameMap()[await _channel.invokeMethod<String>(method, a)] ?? FileResult.failed;
  @override
  Future<void> openNotificationSettings() => _channel.invokeMethod('notificationSettings');
  @override
  Future<void> copy(String text) => _channel.invokeMethod('copy', text);

  @override
  Future<bool> canLock() => LocalAuthentication().isDeviceSupported();
  @override
  Future<bool> confirmOwner(String reason) async {
    try {
      return await LocalAuthentication().authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
    } on LocalAuthException {
      return false; // Cancelled, locked out or unavailable. The app stays locked.
    }
  }
}
