// Contract section 43 (REFERENCE_FULL.md): the whole reference data through the plugin. The contract's vectors
// (test/fixtures/reference_vectors, byte copies of release-4.1.0 62111d4's sdk_4.0.0/reference_vectors) are held byte
// for byte (43.5.4) at each layer the plugin owns: the Dart records, the Android and iOS wire (mocked channels, as the
// native plugins send it), and the C SDK's records as Windows and Linux read them (the structs in native memory, read by
// the plugin's own code). The real native and web SDKs under the plugin: example/test/ffi_e2e_test.dart (Windows, Linux),
// example/integration_test/e2e_test.dart (Android, iOS) and example/lib/e2e_web_local.dart (the web).
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quranlab_tajweedformer/quranlab_tajweedformer.dart';
import 'package:quranlab_tajweedformer/src/ffi/native.dart';
import 'package:quranlab_tajweedformer/src/ffi/tajweedformer.g.dart';
import 'package:quranlab_tajweedformer/src/messages.g.dart';
import 'package:quranlab_tajweedformer/src/reference.dart';

import 'fake_native.dart';
import 'fixtures/reference_vectors.g.dart';

/// A vector's record: its words and its cross-ayah sides as the canonical JSON each host sends.
(String words, String crossAyah) wire(String vector) {
  final m = jsonDecode(vector) as Map<String, Object?>;
  return (jsonEncode(m['words']), jsonEncode(m['crossAyah']));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final dir = Directory('test/fixtures/reference_vectors');
  final index = jsonDecode(File('${dir.path}/index.json').readAsStringSync()) as Map<String, Object?>;

  group('the vectors (43.8)', () {
    // (each file's SHA-256 against index.json: the generator of reference_vectors.g.dart checks it)
    test('the fixture is the contract\'s 41 ayahs, and the browser\'s copy is the files', () {
      final vectors = (index['vectors'] as List).cast<Map<String, Object?>>();
      expect(vectors, hasLength(41));
      expect(referenceVectors, hasLength(41));
      for (var i = 0; i < vectors.length; i++) {
        final v = vectors[i];
        final bytes = File('${dir.path}/${v['file']}').readAsBytesSync();
        expect(referenceVectors[i], (v['surah'], v['ayah'], utf8.decode(bytes)), reason: '${v['file']}');
      }
      expect(referenceNames, index['names']);
    });

    test('43.5.4: every vector read into the Dart records serialises back to its bytes', () {
      for (final (surah, ayah, bytes) in referenceVectors) {
        final (w, c) = wire(bytes);
        final words = referenceWordsOf(w);
        final cross = referenceCrossAyahOf(c);
        expect('${referenceAyahJson(surah, ayah, words, cross)}\n', bytes, reason: '$surah:$ayah');
      }
    });

    test('43.5.2: crossAyah is the cross-ayah forms of words, by side; a one-word ayah has both on that word', () {
      for (final (surah, ayah, bytes) in referenceVectors) {
        final (w, c) = wire(bytes);
        final words = referenceWordsOf(w);
        final cross = referenceCrossAyahOf(c);
        String key(TajweedReferenceForm f) => '${f.start.name}/${f.end.name}/${f.mode.name}/${f.wajh}/${f.units}';
        final across = [for (final word in words) ...word.forms.where((f) => f.crossAyah)].map(key).toList();
        // the two sides together are the cross-ayah forms of words(), and each side keeps their order
        expect([...cross.previous, ...cross.next].map(key).toList()..sort(), [...across]..sort(), reason: '$surah:$ayah');
        bool inOrder(List<TajweedReferenceForm> side) {
          var at = 0;
          for (final k in side.map(key)) {
            at = across.indexOf(k, at);
            if (at < 0) return false;
            at++;
          }
          return true;
        }

        expect(inOrder(cross.previous) && inOrder(cross.next), isTrue, reason: '$surah:$ayah: the order of words()');
        expect(cross.previous.every((f) => f.start == TajweedFormStart.wasl), isTrue, reason: '$surah:$ayah');
        expect(cross.next.every((f) => f.end == TajweedFormEnd.wasl), isTrue, reason: '$surah:$ayah');
        if (ayah == 1) expect(cross.previous, isEmpty, reason: '$surah:$ayah: the first ayah of a surah');
      }
      // 55:64, one word: previous is wasl to waqf, next is ibtida to wasl (43.5.2)
      final (_, _, v5564) = referenceVectors.firstWhere((v) => v.$1 == 55 && v.$2 == 64);
      final c5564 = referenceCrossAyahOf(wire(v5564).$2);
      expect(c5564.previous.map((f) => (f.start, f.end)), everyElement((TajweedFormStart.wasl, TajweedFormEnd.waqf)));
      expect(c5564.next.map((f) => (f.start, f.end)), everyElement((TajweedFormStart.ibtida, TajweedFormEnd.wasl)));
    });

    test('every enum value of the vectors maps to its Dart name and back (index.json values)', () {
      final seen = <String>{};
      for (final (_, _, bytes) in referenceVectors) {
        for (final w in referenceWordsOf(wire(bytes).$1)) {
          for (final m in w.madd) {
            seen.add('maddClass:${maddClassJson(m.maddClass)}');
            seen.add('kind:${m.kind.name}');
          }
          for (final f in w.forms) {
            seen.addAll(['start:${f.start.name}', 'end:${f.end.name}', 'mode:${f.mode.name}']);
            if (f.wajh != null) seen.add('wajh:${f.wajh}');
          }
        }
      }
      expect(seen, containsAll(['maddClass:fixed2', 'maddClass:muttasil', 'maddClass:free', 'maddClass:lazim',
          'maddClass:consonant_length', 'kind:fixed', 'kind:free', 'start:ibtida', 'start:wasl', 'end:waqf', 'end:wasl',
          'mode:plain', 'mode:sukun', 'mode:rawm']));
      expect(seen.where((s) => s.startsWith('wajh:')).map((s) => s.substring(5)).toSet(), referenceNames.toSet());
      // the pack has no ishmam form; the value is part of the format and is mapped (43.5.1)
      final ishmam = referenceWordsOf('[{"index":0,"offset":0,"units":[5],"flags":[{"geminate":false,"qalqalahSite":false,'
          '"qalqalah":0,"ghunna":0,"tafkheem":0}],"madd":[],"forms":[{"start":"ibtida","end":"waqf","mode":"ishmam",'
          '"crossAyah":false,"wajh":null,"units":[5]}],"stoppableAfter":true}]');
      expect(ishmam.single.forms.single.mode, TajweedFormMode.ishmam);
      expect(referenceWordsJson(ishmam), contains('"mode":"ishmam"'));
    });

    test('a record the host sends that is not the canonical JSON is engine_failed, never a half record', () {
      for (final bad in ['{}', '[{"index":0}]', 'not json', '[{"index":0,"offset":0,"units":[1],"flags":[],"madd":'
          '[{"unit":0,"maddClass":"long","kind":"fixed","allowed":[2],"accepted":[2],"canonical":2,"maddLetter":true}],'
          '"forms":[],"stoppableAfter":true}]']) {
        expect(() => referenceWordsOf(bad),
            throwsA(isA<TajweedError>().having((e) => e.code, 'code', TajweedErrorCode.engineFailed)), reason: bad);
      }
      expect(() => referenceCrossAyahOf('{"previous":[]}'),
          throwsA(isA<TajweedError>().having((e) => e.code, 'code', TajweedErrorCode.engineFailed)));
    });
  });

  group('Windows and Linux: the C SDK\'s records (TfReferenceWords, TfReferenceCrossAyah) as the plugin reads them', () {
    /// The C SDK's structs of an ayah's record, in native memory owned by [arena], as tf_reference_words and
    /// tf_reference_cross_ayah fill them.
    (Pointer<TfReferenceWords>, Pointer<TfReferenceCrossAyah>) structs(String vector, Arena arena) {
      final m = jsonDecode(vector) as Map<String, Object?>;
      Pointer<Int> ints(List<Object?> v) {
        final p = arena<Int>(v.isEmpty ? 1 : v.length);
        for (var i = 0; i < v.length; i++) {
          p[i] = v[i]! as int;
        }
        return p;
      }

      const madd = {'fixed2': TF_MADD_FIXED2, 'muttasil': TF_MADD_MUTTASIL, 'free': TF_MADD_FREE, 'lazim': TF_MADD_LAZIM,
          'consonant_length': TF_MADD_CONSONANT_LENGTH};
      const mode = {'plain': TF_FORM_PLAIN, 'sukun': TF_FORM_SUKUN, 'rawm': TF_FORM_RAWM, 'ishmam': TF_FORM_ISHMAM};
      Pointer<TfReferenceForm> forms(List<Object?> list) {
        final p = arena<TfReferenceForm>(list.isEmpty ? 1 : list.length);
        for (var i = 0; i < list.length; i++) {
          final f = list[i]! as Map<String, Object?>;
          final units = f['units']! as List<Object?>;
          p[i]
            ..ibtida = f['start'] == 'ibtida' ? 1 : 0
            ..waqf = f['end'] == 'waqf' ? 1 : 0
            ..mode = mode[f['mode']]!
            ..cross_ayah = f['crossAyah'] == true ? 1 : 0
            ..wajh = f['wajh'] == null ? nullptr : (f['wajh']! as String).toNativeUtf8(allocator: arena).cast<Char>()
            ..n_units = units.length
            ..units = ints(units);
        }
        return p;
      }

      final words = m['words']! as List<Object?>;
      final out = arena<TfReferenceWords>();
      final w = arena<TfReferenceWord>(words.length);
      for (var i = 0; i < words.length; i++) {
        final x = words[i]! as Map<String, Object?>;
        final units = x['units']! as List<Object?>;
        final flags = x['flags']! as List<Object?>;
        final madds = x['madd']! as List<Object?>;
        final f = arena<TfReferenceUnitFlags>(flags.isEmpty ? 1 : flags.length);
        for (var k = 0; k < flags.length; k++) {
          final y = flags[k]! as Map<String, Object?>;
          f[k]
            ..geminate = y['geminate'] == true ? 1 : 0
            ..qalqalah_site = y['qalqalahSite'] == true ? 1 : 0
            ..qalqalah = y['qalqalah']! as int
            ..ghunna = y['ghunna']! as int
            ..tafkheem = y['tafkheem']! as int;
        }
        final md = arena<TfReferenceMadd>(madds.isEmpty ? 1 : madds.length);
        for (var k = 0; k < madds.length; k++) {
          final y = madds[k]! as Map<String, Object?>;
          final allowed = y['allowed']! as List<Object?>, accepted = y['accepted']! as List<Object?>;
          md[k]
            ..unit = y['unit']! as int
            ..madd_class = madd[y['maddClass']]!
            ..kind = y['kind'] == 'free' ? TF_MADD_KIND_FREE : TF_MADD_KIND_FIXED
            ..n_allowed = allowed.length
            ..allowed = ints(allowed)
            ..n_accepted = accepted.length
            ..accepted = ints(accepted)
            ..canonical = y['canonical']! as int
            ..madd_letter = y['maddLetter'] == true ? 1 : 0;
        }
        final fs = x['forms']! as List<Object?>;
        w[i]
          ..index = x['index']! as int
          ..offset = x['offset']! as int
          ..n_units = units.length
          ..units = ints(units)
          ..flags = f
          ..n_madd = madds.length
          ..madd = md
          ..n_forms = fs.length
          ..forms = forms(fs)
          ..stoppable_after = x['stoppableAfter'] == true ? 1 : 0;
      }
      out.ref
        ..n_words = words.length
        ..words = w;
      final c = m['crossAyah']! as Map<String, Object?>;
      final prev = c['previous']! as List<Object?>, next = c['next']! as List<Object?>;
      final cross = arena<TfReferenceCrossAyah>();
      cross.ref
        ..n_previous = prev.length
        ..previous = forms(prev)
        ..n_next = next.length
        ..next = forms(next);
      return (out, cross);
    }

    test('every vector\'s C record reads into its canonical bytes', () {
      for (final (surah, ayah, bytes) in referenceVectors) {
        using((arena) {
          final (words, cross) = structs(bytes, arena);
          final w = TfNative.referenceWordsJson(words.ref);
          final c = TfNative.referenceCrossAyahJson(cross.ref);
          expect(w, wire(bytes).$1, reason: '$surah:$ayah words');
          expect(c, wire(bytes).$2, reason: '$surah:$ayah crossAyah');
          expect('${referenceAyahJson(surah, ayah, referenceWordsOf(w), referenceCrossAyahOf(c))}\n', bytes);
        });
      }
    });

    test('a value of the C SDK this plugin does not know is an error, never a guess', () {
      using((arena) {
        final (words, _) = structs(referenceVectors.first.$3, arena);
        words.ref.words[0].forms[0].mode = 9;
        expect(() => TfNative.referenceWordsJson(words.ref), throwsStateError);
      });
    });
  });

  group('through the platform channel (Android and iOS send the records as the canonical JSON)', () {
    late FakeNative native;
    setUpAll(() => native = FakeNative());

    setUp(() {
      native.calls.clear();
      native.ok(['createClient', 'closeClient', 'closeModel', 'referenceFetch']);
      native.on('model', (_) => modelMessage(hasReference: true));
    });

    tearDown(() async {
      await TajweedClient.current?.close();
      native.reset();
    });

    Future<TajweedReference> reference() async {
      final client = await TajweedClient.create('qlk_v1_test');
      final model = await client.model();
      return model.reference!;
    }

    test('model.reference is the native model\'s: non-null when the native SDK has one', () async {
      native.on('model', (_) => modelMessage());
      final client = await TajweedClient.create('qlk_v1_test');
      expect((await client.model()).reference, isNull);
      await (await client.model()).close();
      native.on('model', (_) => modelMessage(hasReference: true));
      expect((await client.model()).reference, isNotNull);
    });

    test('words, crossAyah and names: every vector byte for byte, the surah and ayah passed as given', () async {
      final r = await reference();
      for (final (surah, ayah, bytes) in referenceVectors) {
        native.on('referenceWords', (args) {
          expect(args, [surah, ayah]);
          return wire(bytes).$1;
        });
        native.on('referenceCrossAyah', (args) {
          expect(args, [surah, ayah]);
          return wire(bytes).$2;
        });
        final words = await r.words(surah, ayah);
        final cross = await r.crossAyah(surah, ayah);
        expect('${referenceAyahJson(surah, ayah, words, cross)}\n', bytes, reason: '$surah:$ayah');
      }
      native.on('referenceNames', (_) => referenceNames);
      expect(await r.names(), referenceNames);
      // the records are the app's own copy: no list of them can be changed
      native.on('referenceWords', (_) => wire(referenceVectors.first.$3).$1);
      final words = await r.words(1, 1);
      expect(() => words.first.units.add(1), throwsUnsupportedError);
      expect(() => words.add(words.first), throwsUnsupportedError);
    });

    test('43.7: the native errors reach Dart as they are: pack_download before fetch(), pack_mismatch, invalid_argument',
        () async {
      final r = await reference();
      native.on('referenceWords', (_) => throw sdkError('reference_missing', 'The reference data is not on this device.',
          'Call model.reference.fetch() once, with a connection.',
          cause: ErrorCauseMessage(stage: 'verify', reason: 'missing', errorCode: 'pack_download')));
      final e1 = await r.words(1, 1).then<Object>((_) => 'none', onError: (Object e) => e);
      expect(e1, isA<TajweedError>().having((e) => e.code, 'code', TajweedErrorCode.referenceMissing));
      expect((e1 as TajweedError).cause,
          const TajweedErrorCause(stage: 'verify', reason: 'missing', errorCode: 'pack_download'));

      native.on('referenceFetch', (_) => throw sdkError('reference_missing', 'The reference data is not on this device.',
          'Call model.reference.fetch() again later.',
          cause: ErrorCauseMessage(stage: 'download', reason: 'hash', errorCode: 'pack_mismatch')));
      final e2 = await r.fetch().then<Object>((_) => 'none', onError: (Object e) => e);
      expect((e2 as TajweedError).cause?.errorCode, 'pack_mismatch');
      expect(e2.cause?.reason, 'hash');

      native.on('referenceCrossAyah',
          (_) => throw sdkError('invalid_argument', 'Invalid argument: surah, ayah: 2:287 is not in the Quran.', 'Pass an ayah.'));
      await expectLater(r.crossAyah(2, 287),
          throwsA(isA<TajweedError>().having((e) => e.code, 'code', TajweedErrorCode.invalidArgument)));
      expect(native.calls.where((c) => c.$1 == 'referenceCrossAyah').single.$2, [2, 287]);
    });

    test('units() is unchanged: the same call and message as 4.1.0', () async {
      final r = await reference();
      native.on('referenceUnits', (args) => UnitsMessage(units: Int32List.fromList([3, 1, 5]), wordStarts: Int32List.fromList([0, 2])));
      final u = await r.units(1, 1);
      expect(u.units, [3, 1, 5]);
      expect(u.wordStarts, [0, 2]);
      expect(native.calls.last.$1, 'referenceUnits');
      expect(native.calls.last.$2, [1, 1]);
    });
  });
}
