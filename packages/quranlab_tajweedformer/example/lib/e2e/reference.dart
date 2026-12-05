// Contract section 43 (REFERENCE_FULL.md 43.8) through the plugin on a real SDK, the same on every platform: the
// reference vectors' records from `model.reference`, serialised back to their bytes (43.5.4) from the public API only,
// so this is also a check of the names the app sees (43.6). No dart:io here: the web run reads the vectors over HTTP,
// the others from files; each passes them in.
//
//   vectors          each vector's surah, ayah and bytes (the canonical record and one LF): the contract's
//                    reference_vectors, a copy of which is the plugin's test/fixtures/reference_vectors
//   names            index.json `names`
//   allAyahs         index.json `all_ayahs`: when given, every ayah of the pack in reading order, each record and one LF,
//                    against its size and FNV-1a 64 (step 6, optional in the contract; its basis is the Core gate's)
import 'dart:convert';
import 'dart:typed_data';

import 'package:quranlab_tajweedformer/quranlab_tajweedformer.dart';

import 'conformance.dart';

/// The Hafs ayah count of each surah (6,236 in all).
const ayahCounts = [
  7, 286, 200, 176, 120, 165, 206, 75, 129, 109, 123, 111, 43, 52, 99, 128, 111, 110, 98, 135, 112, 78, 118, 64, 77, 227,
  93, 88, 69, 60, 34, 30, 73, 54, 45, 83, 182, 88, 75, 85, 54, 53, 89, 59, 37, 35, 38, 29, 18, 45, 60, 49, 62, 55, 78, 96,
  29, 22, 24, 13, 14, 11, 11, 18, 12, 12, 30, 52, 52, 44, 28, 28, 20, 56, 40, 31, 50, 40, 46, 42, 29, 19, 36, 25, 22, 17,
  19, 26, 30, 20, 15, 21, 11, 8, 8, 19, 5, 8, 8, 11, 11, 8, 3, 9, 5, 4, 7, 3, 6, 3, 5, 4, 5, 6,
];

String _maddClass(TajweedMaddClass c) => switch (c) {
      TajweedMaddClass.fixed2 => 'fixed2',
      TajweedMaddClass.muttasil => 'muttasil',
      TajweedMaddClass.free => 'free',
      TajweedMaddClass.lazim => 'lazim',
      TajweedMaddClass.consonantLength => 'consonant_length',
    };

Map<String, Object?> _form(TajweedReferenceForm f) => {
      'start': f.start.name,
      'end': f.end.name,
      'mode': f.mode.name,
      'crossAyah': f.crossAyah,
      'wajh': f.wajh,
      'units': f.units,
    };

/// 43.5.4: an ayah's record as the app sees it, in the canonical JSON, with the vector file's LF.
String canonicalRecord(int surah, int ayah, List<TajweedReferenceWord> words, TajweedReferenceCrossAyah cross) =>
    '${jsonEncode({
      'surah': surah,
      'ayah': ayah,
      'words': [
        for (final w in words)
          {
            'index': w.index,
            'offset': w.offset,
            'units': w.units,
            'flags': [
              for (final f in w.flags)
                {
                  'geminate': f.geminate,
                  'qalqalahSite': f.qalqalahSite,
                  'qalqalah': f.qalqalah,
                  'ghunna': f.ghunna,
                  'tafkheem': f.tafkheem,
                },
            ],
            'madd': [
              for (final m in w.madd)
                {
                  'unit': m.unit,
                  'maddClass': _maddClass(m.maddClass),
                  'kind': m.kind.name,
                  'allowed': m.allowed,
                  'accepted': m.accepted,
                  'canonical': m.canonical,
                  'maddLetter': m.maddLetter,
                },
            ],
            'forms': [for (final f in w.forms) _form(f)],
            'stoppableAfter': w.stoppableAfter,
          },
      ],
      'crossAyah': {
        'previous': [for (final f in cross.previous) _form(f)],
        'next': [for (final f in cross.next) _form(f)],
      },
    })}\n';

Future<String> _codeOf(Future<Object?> f) =>
    f.then((_) => 'none', onError: (Object e) => e is TajweedError ? '${e.code}:${e.cause?.errorCode}' : '$e');

/// Steps 1 to 4 and 6 of 43.8 on [model]'s reference data. Fetches the pack when it is not on the device yet. The
/// report's `ok` is true when every check passed; the rest says what was seen.
Future<Map<String, Object?>> referenceCheck(TajweedModel model,
    {required List<(int, int, String)> vectors,
    required List<String> names,
    Map<String, Object?>? allAyahs}) async {
  final ref = model.reference;
  if (ref == null) return {'present': false, 'ok': false};
  final out = <String, Object?>{'present': true};
  final before = await ref.isDownloaded();
  out['downloaded_before'] = before;
  // before fetch(): the pack the config names is not here yet (pack_download), or none is named (pack_mismatch)
  if (!before) out['before_fetch'] = await _codeOf(ref.words(1, 1));
  var t = DateTime.now();
  await ref.fetch();
  out['fetch_ms'] = DateTime.now().difference(t).inMilliseconds;
  out['downloaded'] = await ref.isDownloaded();

  // steps 1 and 2: each vector's records byte for byte; units() is their units with the word bar between words
  final bar = model.tokens.wordBar;
  final differ = <String>[];
  var unitsSame = 0;
  t = DateTime.now();
  for (final (surah, ayah, bytes) in vectors) {
    final words = await ref.words(surah, ayah);
    final cross = await ref.crossAyah(surah, ayah);
    if (canonicalRecord(surah, ayah, words, cross) != bytes) differ.add('$surah:$ayah');
    final units = (await ref.units(surah, ayah)).units;
    final barred = [
      for (var i = 0; i < words.length; i++) ...[if (i > 0) ?bar, ...words[i].units],
    ];
    if ('$units' == '$barred') unitsSame++;
  }
  out['vectors'] = vectors.length;
  out['vectors_same'] = vectors.length - differ.length;
  if (differ.isNotEmpty) out['vectors_differ'] = differ;
  out['units_same'] = unitsSame;
  out['vectors_ms'] = DateTime.now().difference(t).inMilliseconds;

  // step 3: names(); 43.7: an ayah the Quran does not have is invalid_argument, checked before any read
  final got = await ref.names();
  out['names_same'] = '$got' == '$names';
  out['ayah_2_287'] = await _codeOf(ref.words(2, 287));
  out['surah_115'] = await _codeOf(ref.crossAyah(115, 1));

  var ok = out['downloaded'] == true &&
      differ.isEmpty &&
      unitsSame == vectors.length &&
      out['names_same'] == true &&
      '${out['ayah_2_287']}'.startsWith('invalid_argument') &&
      '${out['surah_115']}'.startsWith('invalid_argument');

  // step 6: every ayah of the pack against all_ayahs (its size and FNV-1a 64)
  if (allAyahs != null) {
    t = DateTime.now();
    // the contract's fnv1a64 (tools/reference_full.py) starts at 1469598103934665603, as the Core gate's tools do
    final fnv = Fnv64(Fnv64.gate);
    var size = 0;
    for (var s = 1; s <= 114; s++) {
      for (var a = 1; a <= ayahCounts[s - 1]; a++) {
        final b = Uint8List.fromList(utf8.encode(canonicalRecord(s, a, await ref.words(s, a), await ref.crossAyah(s, a))));
        fnv.add(b);
        size += b.length;
      }
    }
    out['all_ayahs'] = {'bytes': size, 'fnv1a64': fnv.hex, 'ms': DateTime.now().difference(t).inMilliseconds};
    ok = ok && size == allAyahs['bytes'] && fnv.hex == allAyahs['fnv1a64'];
  }
  out['ok'] = ok;
  return out;
}
