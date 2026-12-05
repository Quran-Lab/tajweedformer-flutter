// The web SDK under the plugin before it is published: the plugin in a browser page over the web SDK's local test
// bundle (its loader, frame and Worker built with test seams, the contract's test keys), against its stand-in API and
// CDN, which serve a protected test build and name the reference pack. A harness serves it and drives a browser; it
// puts the loader on the page before Flutter starts, and nothing reaches Quran Lab. The inputs come from the page's origin:
// e2e/key (the stand-in's key), e2e/flags.json and e2e/reference_vectors/ (the contract's vectors). Each step is
// appended to `window.__e2e` (JSON lines); `window.__e2eDone` is set at the end.
//
//   flutter build web --release --no-web-resources-cdn -t lib/e2e_web_local.dart
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:quranlab_tajweedformer/quranlab_tajweedformer.dart';
import 'package:web/web.dart' as web;

import 'e2e/reference.dart';

Future<String> _text(String path) async {
  final r = await web.window.fetch(path.toJS).toDart;
  if (r.status != 200) throw StateError('$path: ${r.status}');
  return (await r.text().toDart).toDart;
}

final _lines = <String>[];

void report(String step, Map<String, Object?> data) {
  _lines.add(jsonEncode({'step': step, 'platform': 'web', ...data}));
  globalContext.setProperty('__e2e'.toJS, _lines.join('\n').toJS);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Directionality(textDirection: TextDirection.ltr, child: Center(child: Text('E2E'))));
  try {
    await run();
  } catch (e) {
    report('failed', {'error': e is TajweedError ? '${e.code} ${e.message} ${e.cause}' : '$e'});
  }
  globalContext.setProperty('__e2eDone'.toJS, true.toJS);
}

Future<void> run() async {
  final key = (await _text('e2e/key')).trim();
  final flags = jsonDecode(await _text('e2e/flags.json')) as Map<String, Object?>;
  final client = await TajweedClient.create(key);
  final model = await client.model();
  final d = await client.diagnose();
  report('open', {'version': model.version, 'build': model.build, 'sdk': d.sdkVersion, 'reference': model.reference != null});

  // contract 43.8 through the plugin on the web SDK 4.1.0: every vector byte for byte, units(), names(), the errors
  final index = jsonDecode(await _text('e2e/reference_vectors/index.json')) as Map<String, Object?>;
  final vectors = <(int, int, String)>[
    for (final v in (index['vectors']! as List).cast<Map<String, Object?>>())
      (v['surah']! as int, v['ayah']! as int, await _text('e2e/reference_vectors/${v['file']}')),
  ];
  report(
      'reference',
      await referenceCheck(model,
          vectors: vectors,
          names: (index['names']! as List).cast<String>(),
          allAyahs: flags['allAyahs'] == true ? (index['all_ayahs']! as Map).cast<String, Object?>() : null));

  // contract 22.8: a take reported during the take, and again after its end before the next take; the plugin hands
  // both to the web SDK as they are
  final pcm = Float32List(16000 * 2);
  for (var i = 0; i < pcm.length; i++) {
    pcm[i] = 0.02 * math.sin(i / 7);
  }
  final s = await model.session();
  final drained = s.chunks.length;
  await s.push(Float32List.sublistView(pcm, 0, 16000));
  final during = await s.reportRecited(surah: 112, ayahFrom: 1, ayahTo: 4).then((_) => 'ok', onError: (Object e) => '$e');
  await s.push(Float32List.sublistView(pcm, 16000));
  await s.finish();
  final chunks = await drained;
  final after = await s
      .reportRecited(surah: 112, ayahFrom: 1, ayahTo: 4, outcome: const TajweedRecitedOutcome.correct())
      .then((_) => 'ok', onError: (Object e) => '$e');
  report('report_recited', {'chunks': chunks, 'during': during, 'after': after});

  // 43.4.2, 43.8 step 5: removeModels() leaves the pack; the model downloaded again reads it, and fetch() asks nothing
  // (the harness counts the pack's requests)
  await client.removeModels();
  final again = await client.model();
  final ref = again.reference;
  final kept = {
    'downloaded': await ref?.isDownloaded(),
    'words_1_1': (await ref?.words(1, 1))?.length,
  };
  await ref?.fetch();
  report('reference_kept', kept);
  await again.close();
  await client.close();
  report('done', {});
}
