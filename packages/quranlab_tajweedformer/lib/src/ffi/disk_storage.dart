// Windows and Linux: `client.storage()` while a download holds the C SDK's lock (plugin 4.2.2). The C SDK 4.1.0's
// tf_client_storage_json takes the Client's lock, which tf_client_prefetch and tf_client_model hold for the whole
// download (and the model's open), and it has no other public way to read its storage. While the plugin knows one of
// those calls is running, it reads the same files by the same rules as the C SDK 4.1.0 (src/tf/tf_store.c,
// tf__store_json): one entry per build folder under `models/` (40 lower-case hex digits) whose manifest.json names a
// version, or, while the build is still being fetched, whose `version` marker does; the bytes of its files; and the
// bytes of `outbox/`, the sharing queue. The C SDK's own call stays the answer whenever it would not wait. Internal.
import 'dart:convert';
import 'dart:io';

import '../messages.g.dart';

/// The C SDK's storage folder for [appId] when the app names none (tf_api.c default_storage of the C SDK 4.1.0):
/// `%LOCALAPPDATA%\<app id>\tajweedformer` on Windows, `$XDG_DATA_HOME/<app id>/tajweedformer` (else
/// `~/.local/share/...`) on Linux, the app id with anything outside letters, digits, `.`, `_` and `-` as `_`.
/// Null when the environment names no base folder.
String? defaultStorageDir(String appId, {Map<String, String>? environment, bool? windows}) {
  final env = environment ?? Platform.environment;
  final win = windows ?? Platform.isWindows;
  String? base;
  if (win) {
    final la = env['LOCALAPPDATA'];
    if (la != null && la.isNotEmpty) base = la;
  } else {
    final xdg = env['XDG_DATA_HOME'], home = env['HOME'];
    if (xdg != null && xdg.isNotEmpty) {
      base = xdg;
    } else if (home != null && home.isNotEmpty) {
      base = '$home/.local/share';
    }
  }
  if (base == null) return null;
  final safe = appId.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  final sep = win ? r'\' : '/';
  return '$base$sep$safe${sep}tajweedformer';
}

final _build = RegExp(r'^[0-9a-f]{40}$');
final _version = RegExp(r'^(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,5})$');

/// What the C SDK 4.1.0 holds in [dir], read from its files with no lock: what tf_client_storage_json reports.
StorageMessage storageOnDisk(String dir) {
  final models = <StoredModelMessage>[];
  final root = Directory('$dir${Platform.pathSeparator}models');
  final List<FileSystemEntity> entries;
  try {
    entries = root.existsSync() ? root.listSync(followLinks: false) : const [];
  } on FileSystemException {
    return StorageMessage(models: const [], sharingQueueBytes: _bytes('$dir${Platform.pathSeparator}outbox'));
  }
  for (final e in entries) {
    final name = e.path.split(RegExp(r'[\\/]')).last;
    if (e is! Directory || !_build.hasMatch(name)) continue;
    final version = _versionOf(e.path);
    if (version == null) continue;
    models.add(StoredModelMessage(version: version, build: name, bytes: _bytes(e.path)));
  }
  models.sort((a, b) {
    final v = _compare(a.version, b.version);
    return v != 0 ? v : a.build.compareTo(b.build);
  });
  return StorageMessage(models: models, sharingQueueBytes: _bytes('$dir${Platform.pathSeparator}outbox'));
}

/// The build's version: its manifest's, else (no manifest yet) the marker the C SDK writes while it fetches the build.
String? _versionOf(String build) {
  final sep = Platform.pathSeparator;
  String? v;
  try {
    final m = jsonDecode(File('$build${sep}manifest.json').readAsStringSync());
    if (m is Map && m['version'] is String) v = m['version'] as String;
  } catch (_) {
    // no manifest yet, or one being replaced
  }
  if (v == null) {
    try {
      v = File('$build${sep}version').readAsStringSync();
    } catch (_) {}
  }
  return v != null && _version.hasMatch(v) ? v : null;
}

int _compare(String a, String b) {
  final x = a.split('.').map(int.parse).toList(), y = b.split('.').map(int.parse).toList();
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i] < y[i] ? -1 : 1;
  }
  return 0;
}

/// The bytes of the files under [path] (or of the file itself), links not followed, 16 levels deep, as the C SDK
/// counts them; a file that goes away meanwhile counts nothing.
int _bytes(String path, [int depth = 0]) {
  final type = FileSystemEntity.typeSync(path, followLinks: false);
  if (type == FileSystemEntityType.file) {
    try {
      return File(path).lengthSync();
    } on FileSystemException {
      return 0;
    }
  }
  if (type != FileSystemEntityType.directory || depth >= 16) return 0;
  var total = 0;
  try {
    for (final e in Directory(path).listSync(followLinks: false)) {
      total += _bytes(e.path, depth + 1);
    }
  } on FileSystemException {
    // a folder that went away meanwhile
  }
  return total;
}
