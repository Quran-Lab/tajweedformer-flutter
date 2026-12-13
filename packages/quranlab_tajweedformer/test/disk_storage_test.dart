// Windows and Linux (plugin 4.2.2): what storage() reads from the C SDK's folder while a download holds the C SDK's
// lock is what the C SDK 4.1.0's tf_client_storage_json reports for the same folder (src/tf/tf_store.c,
// tf__store_json): a build folder (40 lower-case hex digits) with its manifest's version, or, while it is still being
// fetched, its version marker's; the bytes of its files; ordered by version, then build; the bytes of the outbox.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quranlab_tajweedformer/src/ffi/disk_storage.dart';

void main() {
  late Directory dir;
  final sep = Platform.pathSeparator;

  setUp(() => dir = Directory.systemTemp.createTempSync('quranlab_disk_storage_'));
  tearDown(() => dir.deleteSync(recursive: true));

  File put(String path, List<int> bytes) =>
      File('${dir.path}$sep${path.replaceAll('/', sep)}')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);

  const a = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', b = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
  const c = 'cccccccccccccccccccccccccccccccccccccccc';

  test('the builds and the sharing queue, as tf_client_storage_json reports them', () {
    // a whole build of 4.10.0, and one of 4.9.2: ordered by version as numbers
    put('models/$a/manifest.json', '{"version": "4.10.0", "build": "$a"}'.codeUnits);
    put('models/$a/c16_l64/encoder.qle', List.filled(1000, 1));
    put('models/$b/manifest.json', '{"version": "4.9.2"}'.codeUnits);
    // a build still being fetched: no manifest yet, the marker names its version
    put('models/$c/version', '4.10.0'.codeUnits);
    put('models/$c/encoder.qle.part', List.filled(300, 1));
    // not builds: a folder of another name, a file, a build whose version is not x.y.z
    put('models/current.json', '{"build": "$a"}'.codeUnits);
    put('models/notabuild/manifest.json', '{"version": "4.0.0"}'.codeUnits);
    put('models/${'d' * 40}/manifest.json', '{"version": "4.01.0"}'.codeUnits);
    put('outbox/1.ogg', List.filled(42, 1));

    final s = storageOnDisk(dir.path);
    expect([for (final m in s.models) '${m.version} ${m.build}'], ['4.9.2 $b', '4.10.0 $a', '4.10.0 $c']);
    final manifestA = '{"version": "4.10.0", "build": "$a"}'.length;
    expect(s.models[1].bytes, manifestA + 1000);
    expect(s.models[2].bytes, 6 + 300);
    expect(s.sharingQueueBytes, 42);
  });

  test('a manifest whose version is not one is not read past to the marker, as the C SDK does', () {
    put('models/$a/manifest.json', '{"version": "x"}'.codeUnits);
    put('models/$a/version', '4.0.0'.codeUnits);
    put('models/$b/manifest.json', 'not json'.codeUnits);
    put('models/$b/version', '4.0.0'.codeUnits);
    expect(storageOnDisk(dir.path).models.map((m) => m.build), [b]);
  });

  test('an empty or missing folder is no model and no queue', () {
    final s = storageOnDisk('${dir.path}${sep}missing');
    expect(s.models, isEmpty);
    expect(s.sharingQueueBytes, 0);
  });

  test('the C SDK\'s own folder when the app names none: per user, per app id', () {
    expect(defaultStorageDir('ai.quranlab.demo', environment: {'LOCALAPPDATA': r'C:\Users\u\AppData\Local'}, windows: true),
        r'C:\Users\u\AppData\Local\ai.quranlab.demo\tajweedformer');
    expect(defaultStorageDir('com.example/app id', environment: {'XDG_DATA_HOME': '/data'}, windows: false),
        '/data/com.example_app_id/tajweedformer');
    expect(defaultStorageDir('a', environment: {'HOME': '/home/u'}, windows: false), '/home/u/.local/share/a/tajweedformer');
    expect(defaultStorageDir('a', environment: const {}, windows: false), isNull);
    expect(defaultStorageDir('a', environment: const {}, windows: true), isNull);
  });
}
