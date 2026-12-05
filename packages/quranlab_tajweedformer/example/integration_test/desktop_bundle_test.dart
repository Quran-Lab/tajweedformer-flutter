// Windows and Linux with no server: the example app as Flutter builds it loads the C SDK, the Core and the plugin's
// own library from its bundle (beside the program on Windows, the bundle's lib/ on Linux), as every app does. Nothing
// here makes a request, so it runs on a build machine with any Core, the test release included:
//
//   QURANLAB_C_SDK=<a local build of the C SDK> flutter test integration_test/desktop_bundle_test.dart -d linux
//   (on a machine without a display: xvfb-run -a flutter test ...)
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:quranlab_tajweedformer/quranlab_tajweedformer.dart';
// ignore: implementation_imports
import 'package:quranlab_tajweedformer/src/ffi/native.dart';
// ignore: implementation_imports
import 'package:quranlab_tajweedformer/src/ffi/tajweedformer.g.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final desktop = Platform.isLinux || Platform.isWindows;

  test('the bundled C SDK (and the Core it links) is the release the bindings were generated from', () {
    if (!desktop) return markTestSkipped('Windows and Linux only');
    // TfNative.open() with no folder: the app's own libraries, found as the plugin finds them in an app
    final n = TfNative.open();
    expect(str(n.tf.tf_version()), TF_SDK_VERSION);
    final names = <String>[
      for (final e in TfError.values)
        if (e != TfError.TF_OK) str(n.tf.tf_error_name(e.value))!,
    ];
    expect(names.toSet(), TajweedErrorCode.all.toSet());
    for (final e in TfError.values.where((e) => e != TfError.TF_OK)) {
      expect(str(n.tf.tf_error_fix(e.value)), isNotEmpty);
    }
  });

  test('a string that is not a key is invalid_argument before anything is sent', () async {
    if (!desktop) return markTestSkipped('Windows and Linux only');
    await expectLater(TajweedClient.create('not a key'),
        throwsA(isA<TajweedError>().having((e) => e.code, 'code', TajweedErrorCode.invalidArgument)));
    expect(TajweedClient.current, isNull);
  });

  test('the plugin\'s own library keeps a value per slot (what a hot restart finds)', () {
    if (!desktop) return markTestSkipped('Windows and Linux only');
    final n = TfNative.open();
    final before = n.setSlot(TfNative.slotSession, 0x4242);
    expect(n.slot(TfNative.slotSession), 0x4242);
    n.setSlot(TfNative.slotSession, before);
  });
}
