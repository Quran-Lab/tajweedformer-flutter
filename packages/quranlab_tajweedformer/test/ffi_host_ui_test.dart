// Windows and Linux: the C SDK's calls that wait (for the network, or for the Client's lock that a download holds)
// never run on the UI isolate, and the Client outlives every call that uses it. No real library: a stand-in for the
// C SDK whose symbols are Dart functions behind native pointers (NativeCallable), so FfiHost calls them exactly as it
// calls tajweedformer.dll; each one that waits in the real SDK sleeps here. Every isolate that opens the libraries
// makes its own stand-in, as TfNative.open does, and every call is written to a log with the isolate it ran on.
//
// Plugin 4.2.2: client.model(onProgress:) on the desktop, cancelDownload() and storage() during a download. The
// stand-in's tf_client_prefetch holds the Client's lock as the C SDK 4.1.0 does (a lock file here, which its
// tf_client_storage_json waits for), fills a build folder in the storage folder as it downloads, and reports its
// bytes; like the C SDK 4.1.0 it cannot be stopped. The engine isolate's answers are a stand-in too.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quranlab_tajweedformer/quranlab_tajweedformer.dart';
import 'package:quranlab_tajweedformer/src/ffi/ffi_host.dart';
import 'package:quranlab_tajweedformer/src/ffi/native.dart';
import 'package:quranlab_tajweedformer/src/ffi/tajweedformer.g.dart';
import 'package:quranlab_tajweedformer/src/messages.g.dart';

import 'fake_native.dart' show modelMessage;

/// How long a call of the stand-in that waits in the real SDK takes.
const _slow = Duration(milliseconds: 600);

/// True on the test's own isolate (the app's UI isolate); top-level state is per isolate, so false everywhere else.
bool _ui = false;

final _log = File('${Directory.systemTemp.path}${Platform.pathSeparator}quranlab_ffi_host_ui_test_$pid.log');

void _note(String call) =>
    _log.writeAsStringSync('${_ui ? 'ui' : 'other'}\t$call\n', mode: FileMode.append, flush: true);

/// The calls in the order they were made: (the isolate, the call).
List<(String, String)> _calls() => [
      for (final l in _log.readAsLinesSync())
        if (l.isNotEmpty) (l.split('\t')[0], l.split('\t')[1]),
    ];

Pointer<Char> _text(String s) => s.toNativeUtf8().cast<Char>();

int _background(Pointer<TfClient> c) {
  _note('tf_client_background');
  sleep(_slow); // the telemetry is sent; then the ask in hand is taken back
  _note('tf_client_background end');
  return 0;
}

int _ask(Pointer<TfClient> c) {
  _note('tf_sharing_ask');
  return 0; // no ask due
}

int _status(Pointer<TfClient> c, Pointer<TfSharing> out) => 0; // nothing pending (the caller's struct is zeroed)

int _foreground(Pointer<TfClient> c) {
  _note('tf_client_foreground');
  sleep(_slow); // the config is asked for
  return 0;
}

Pointer<Char> _items(Pointer<TfClient> c) {
  _note('tf_sharing_items_json');
  sleep(_slow); // the Client's lock, held by a download
  return _text('[{"created": 1764201600, "completed": true}]');
}

final _tmp = Directory.systemTemp.path;
final _sep = Platform.pathSeparator;

/// The Client's lock while the stand-in's prefetch holds it (a file: the calls run on different isolates).
final _lock = File('$_tmp${_sep}quranlab_ffi_host_ui_test_$pid.lock');

/// The C SDK's storage folder in these tests.
final _storageDir = Directory('$_tmp${_sep}quranlab_ffi_host_ui_test_${pid}_storage');

/// The build the stand-in downloads, and the pieces it takes (one every 100 ms, 64 KiB each).
const _build = 'b6ae4d8b73d8b6ae4d8b73d8b6ae4d8b73d8b6ae';
const _pieces = 15, _piece = 65536;

/// What the stand-in's tf_client_storage_json answers (the C SDK's JSON).
final _storageJson = File('$_tmp${_sep}quranlab_ffi_host_ui_test_$pid.storage.json');

Pointer<Char> _storage(Pointer<TfClient> c) {
  _note('tf_client_storage_json start');
  sleep(_slow);
  // the C SDK 4.1.0 takes the Client's lock, which a download holds to its end
  while (_lock.existsSync()) {
    sleep(const Duration(milliseconds: 20));
  }
  _note('tf_client_storage_json end');
  return _text(_storageJson.existsSync() ? _storageJson.readAsStringSync() : '{"models": [], "sharingQueueBytes": 0}');
}

/// tf_client_prefetch as the C SDK 4.1.0 runs it: the lock for the whole download, the build's folder with its
/// version marker, its bytes as they come, progress (bytes done, total), and no way to stop it but destroy.
int _prefetchStandIn(Pointer<TfClient> c, Pointer<TfPrefetchOptions> o) {
  _note('tf_client_prefetch start');
  _lock.writeAsStringSync('held');
  try {
    final dir = Directory('${_storageDir.path}${_sep}models$_sep$_build')..createSync(recursive: true);
    File('${dir.path}${_sep}version').writeAsStringSync('4.1.0');
    final part = File('${dir.path}${_sep}encoder.onnx.part');
    final report = o.ref.on_progress == nullptr
        ? null
        : o.ref.on_progress.asFunction<void Function(Pointer<Void>, int, int)>();
    final have = part.existsSync() ? part.lengthSync() ~/ _piece : 0;
    for (var i = have; i < _pieces; i++) {
      sleep(const Duration(milliseconds: 100));
      part.writeAsBytesSync(List.filled(_piece, 1), mode: FileMode.append, flush: true);
      report?.call(o.ref.user, (i + 1) * _piece, _pieces * _piece);
    }
    File('${dir.path}${_sep}manifest.json').writeAsStringSync('{"version": "4.1.0"}');
    _note('tf_client_prefetch end');
    return 0;
  } finally {
    _lock.deleteSync();
  }
}

void _destroy(Pointer<TfClient> c) => _note('tf_client_destroy');

final Map<String, Pointer> _symbols = {};
final Map<int, int> _slots = {};
TfNative? _standIn;

Pointer<T> _lookup<T extends NativeType>(String name) => (_symbols[name] ??= switch (name) {
      'tf_client_background' =>
        NativeCallable<Int Function(Pointer<TfClient>)>.isolateLocal(_background, exceptionalReturn: -1).nativeFunction,
      'tf_client_foreground' =>
        NativeCallable<Int Function(Pointer<TfClient>)>.isolateLocal(_foreground, exceptionalReturn: -1).nativeFunction,
      'tf_sharing_ask' => NativeCallable<Int Function(Pointer<TfClient>)>.isolateLocal(_ask, exceptionalReturn: -1).nativeFunction,
      'tf_sharing_status' => NativeCallable<Int Function(Pointer<TfClient>, Pointer<TfSharing>)>.isolateLocal(_status,
              exceptionalReturn: -1)
          .nativeFunction,
      'tf_sharing_items_json' => NativeCallable<Pointer<Char> Function(Pointer<TfClient>)>.isolateLocal(_items).nativeFunction,
      'tf_client_storage_json' =>
        NativeCallable<Pointer<Char> Function(Pointer<TfClient>)>.isolateLocal(_storage).nativeFunction,
      'tf_client_destroy' => NativeCallable<Void Function(Pointer<TfClient>)>.isolateLocal(_destroy).nativeFunction,
      'tf_client_prefetch' => NativeCallable<Int Function(Pointer<TfClient>, Pointer<TfPrefetchOptions>)>.isolateLocal(
              _prefetchStandIn,
              exceptionalReturn: -1)
          .nativeFunction,
      _ => throw StateError('the stand-in has no $name'),
    })
        .cast<T>();

/// The libraries of the isolate that calls it: top-level, so FfiHost can send it to its short-lived isolates.
TfNative _openStandIn() => _standIn ??= TfNative.forTest(TfBindings.fromLookup(_lookup), (s) => _slots[s] ?? 0, (s, v) {
      final before = _slots[s] ?? 0;
      _slots[s] = v;
      return before;
    });

FfiHost _host() => FfiHost(openNative: _openStandIn)..adoptClientForTest(0x1000);

/// A host whose engine isolate is a stand-in: [modelOpen] is what it holds, every call it answers is in [engine].
FfiHost _modelHost(List<String> engine, {bool modelOpen = false}) => _host()
  ..storageDirForTest = _storageDir.path
  ..engineForTest = (op, args) async {
    engine.add(op);
    return switch (op) {
      'modelOpen' => modelOpen,
      'model' => modelMessage(),
      _ => null,
    };
  };

/// The progress updates of [host], as `id done/total`.
List<String> _progress(List<UpdateMessage> updates) =>
    [for (final u in updates.whereType<ProgressUpdate>()) '${u.callId} ${u.done}/${u.total}'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _ui = true;
  setUp(() {
    _log.writeAsStringSync('');
    if (_storageDir.existsSync()) _storageDir.deleteSync(recursive: true);
    if (_storageJson.existsSync()) _storageJson.deleteSync();
  });
  tearDownAll(() {
    if (_log.existsSync()) _log.deleteSync();
    if (_storageDir.existsSync()) _storageDir.deleteSync(recursive: true);
    if (_storageJson.existsSync()) _storageJson.deleteSync();
  });

  test('leaving the foreground and coming back waits for nothing on the UI isolate, and the two calls keep their order',
      () async {
    final host = _host();
    final sw = Stopwatch()..start();
    // minimized and restored, as Windows reports it (paused and a second hidden change nothing more)
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      host.didChangeAppLifecycleState(s);
    }
    expect(sw.elapsed, lessThan(_slow ~/ 3), reason: 'the window must not freeze while the SDK reaches Quran Lab');
    await host.lifecycleSettled;
    expect(_calls(),
        [('other', 'tf_client_background'), ('other', 'tf_client_background end'), ('other', 'tf_client_foreground')]);
  });

  test('an ask right after the window came back waits until the SDK took the old ask back', () async {
    final host = _host();
    host
      ..didChangeAppLifecycleState(AppLifecycleState.hidden)
      ..didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(await host.sharingAsk(), isFalse);
    await host.lifecycleSettled;
    final calls = _calls().map((c) => c.$2).toList();
    expect(calls, containsAll(['tf_client_background end', 'tf_sharing_ask']));
    // asked before the background call returned, an ask would be taken back under a sheet that stays on screen
    expect(calls.indexOf('tf_sharing_ask'), greaterThan(calls.indexOf('tf_client_background end')));
  });

  test('a window that only loses and regains the focus has not left the foreground: nothing is called', () async {
    final host = _host();
    host
      ..didChangeAppLifecycleState(AppLifecycleState.inactive)
      ..didChangeAppLifecycleState(AppLifecycleState.resumed)
      ..didChangeAppLifecycleState(AppLifecycleState.inactive)
      ..didChangeAppLifecycleState(AppLifecycleState.resumed);
    await host.lifecycleSettled;
    expect(_calls(), isEmpty);
  });

  test('the sharing queue is read off the UI isolate: the UI keeps running while the Client\'s lock is held', () async {
    final host = _host();
    var ticks = 0;
    final timer = Timer.periodic(const Duration(milliseconds: 50), (_) => ticks++);
    final sw = Stopwatch()..start();
    final pending = host.sharingItems();
    expect(sw.elapsed, lessThan(_slow ~/ 3));
    final items = await pending;
    timer.cancel();
    expect(ticks, greaterThanOrEqualTo(2), reason: 'the UI isolate ran while the items were read');
    expect(items.single.status, 'uploaded');
    expect(items.single.day, '2025-11-27');
    expect(_calls(), [('other', 'tf_sharing_items_json')]);
  });

  test('a Client another engine of the process closed already is not freed again', () async {
    final first = _host(), second = _host(); // a debug build's second window takes the same Client
    await first.closeClient();
    await second.closeClient();
    expect(_calls().map((c) => c.$2), ['tf_client_destroy']);
  });

  test('closing the client waits for a call that still uses it before freeing it', () async {
    final host = _host();
    final storage = host.storage();
    await host.closeClient();
    await storage;
    expect(_calls().map((c) => c.$2), ['tf_client_storage_json start', 'tf_client_storage_json end', 'tf_client_destroy']);
  });

  group('client.model(onProgress:), cancelDownload() and storage() during a download (plugin 4.2.2)', () {
    test('a model that is open comes back with no prefetch and no look at the storage', () async {
      final engine = <String>[];
      final host = _modelHost(engine, modelOpen: true);
      final m = await host.model(null, 7);
      expect(m.version, '4.0.0');
      expect(engine, ['modelOpen', 'model']);
      expect(_calls(), isEmpty);
    });

    test('a build on the disk opens with no prefetch: no request before tf_client_model', () async {
      _storageJson.writeAsStringSync('{"models": [{"version": "4.1.0", "build": "$_build", "bytes": 983040}], '
          '"sharingQueueBytes": 0}');
      final engine = <String>[];
      final updates = <UpdateMessage>[];
      final host = _modelHost(engine);
      host.updates().listen(updates.add);
      await host.model(null, 7);
      expect(engine, ['modelOpen', 'model']);
      expect(_calls().map((c) => c.$2), ['tf_client_storage_json start', 'tf_client_storage_json end']);
      expect(_progress(updates), isEmpty, reason: 'no download, no progress');
    });

    test('with nothing on the disk the download runs first, with its progress, then the open', () async {
      final engine = <String>[];
      final updates = <UpdateMessage>[];
      final host = _modelHost(engine);
      host.updates().listen(updates.add);
      await host.model(null, 7);
      expect(engine, ['modelOpen', 'model']);
      final calls = _calls().map((c) => c.$2).toList();
      expect(calls, ['tf_client_storage_json start', 'tf_client_storage_json end', 'tf_client_prefetch start',
          'tf_client_prefetch end']);
      expect(_calls().where((c) => c.$2.startsWith('tf_client_prefetch')).map((c) => c.$1), ['other', 'other']);
      expect(_progress(updates).last, '7 ${_pieces * _piece}/${_pieces * _piece}');
    });

    test('storage() answers during a download, from the C SDK\'s folder, without waiting for the lock', () async {
      final engine = <String>[];
      final host = _modelHost(engine);
      final first = Completer<void>();
      host.updates().listen((u) {
        if (u is ProgressUpdate && !first.isCompleted) first.complete();
      });
      final download = host.prefetch(7);
      await first.future;
      final sw = Stopwatch()..start();
      final s = await host.storage();
      expect(sw.elapsed, lessThan(_slow), reason: 'the lock is held for the whole download (1.5 s here)');
      expect(_lock.existsSync(), isTrue, reason: 'the download still ran');
      expect(s.models.single.version, '4.1.0');
      expect(s.models.single.build, _build);
      expect(s.models.single.bytes, greaterThan(0));
      expect(s.sharingQueueBytes, 0);
      await download;
      expect(_calls().map((c) => c.$2), isNot(contains('tf_client_storage_json start')));
      // after the download the C SDK's own call answers again
      _storageJson.writeAsStringSync(jsonEncode({
        'models': [
          {'version': '4.1.0', 'build': _build, 'bytes': 7}
        ],
        'sharingQueueBytes': 0,
      }));
      expect((await host.storage()).models.single.bytes, 7);
    });

    test('cancelDownload() ends model() at once with cancelled and the open never runs; the C SDK 4.1.0 cannot stop '
        'its download, so a later model() joins it with its own progress and opens', () async {
      final engine = <String>[];
      final updates = <UpdateMessage>[];
      final host = _modelHost(engine);
      host.updates().listen(updates.add);
      final first = host.model(null, 7).then<Object?>((m) => m, onError: (Object e) => e);
      while (_progress(updates).isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      final sw = Stopwatch()..start();
      await host.cancelDownload();
      final got = await first;
      expect(sw.elapsed, lessThan(const Duration(milliseconds: 300)));
      expect(got, isA<TajweedError>().having((e) => e.code, 'code', TajweedErrorCode.cancelled));
      expect(engine, ['modelOpen'], reason: 'a cancelled call starts no open');
      expect(_lock.existsSync(), isTrue, reason: 'the C SDK 4.1.0 goes on downloading');
      // the next call joins the download that still runs: its progress, then the open
      final m = await host.model(null, 8);
      expect(m.version, '4.0.0');
      expect(engine, ['modelOpen', 'modelOpen', 'model']);
      expect(_calls().where((c) => c.$2 == 'tf_client_prefetch start'), hasLength(1), reason: 'one download');
      expect(_progress(updates).where((p) => p.startsWith('8 ')), isNotEmpty);
      expect(_progress(updates).last, '8 ${_pieces * _piece}/${_pieces * _piece}');
    });

    test('cancelDownload() with nothing running does nothing; prefetch() it ended is cancelled too', () async {
      final host = _modelHost(<String>[]);
      await host.cancelDownload();
      final p = host.prefetch(null).then<Object?>((_) => null, onError: (Object e) => e);
      while (!_lock.existsSync()) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      await host.cancelDownload();
      expect(await p, isA<TajweedError>().having((e) => e.code, 'code', TajweedErrorCode.cancelled));
      // a later prefetch finds the download running and ends with it
      await host.prefetch(null);
      expect(_calls().where((c) => c.$2 == 'tf_client_prefetch start'), hasLength(1));
      expect(File('${_storageDir.path}${_sep}models$_sep$_build${_sep}manifest.json').existsSync(), isTrue);
    });
  });
}
