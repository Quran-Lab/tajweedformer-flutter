import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:quranlab_tajweedformer/quranlab_tajweedformer.dart';
import 'package:quranlab_tajweedformer_record/quranlab_tajweedformer_record.dart';

Uint8List le(List<int> samples) {
  final b = ByteData(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    b.setInt16(i * 2, samples[i], Endian.little);
  }
  return b.buffer.asUint8List();
}

void main() {
  test('pieces with odd byte counts keep their order and their samples', () async {
    final all = le([1, -2, 300, -32768, 32767, 7]);
    // 3 + 4 + 5 bytes: every split falls inside a sample at least once
    final pieces = [all.sublist(0, 3), all.sublist(3, 7), all.sublist(7, 12)];
    final got = <int>[];
    await pumpPcm16(Stream.fromIterable(pieces), (s) async => got.addAll(s));
    expect(got, [1, -2, 300, -32768, 32767, 7]);
  });

  test('a take that ended stops the pump without an error', () async {
    var pushes = 0;
    await pumpPcm16(Stream.fromIterable([le([1]), le([2]), le([3])]), (s) async {
      pushes++;
      if (pushes == 2) {
        throw const TajweedError(TajweedErrorCode.sessionClosed, 'over');
      }
    });
    expect(pushes, 2);
  });

  test('another failure reaches the caller', () async {
    await expectLater(
        pumpPcm16(Stream.fromIterable([le([1])]), (s) async => throw const TajweedError(TajweedErrorCode.engineFailed, 'x')),
        throwsA(isA<TajweedError>()));
  });

  test('a push that waits for a slow engine loses no captured audio', () async {
    // The record package's stream is a broadcast stream fed by the platform's own capture thread, which never waits for
    // Dart. While a push waits (an engine that stalls for seconds on a busy phone), the pieces that keep coming must
    // wait in the pump's subscription, not be dropped.
    final capture = StreamController<Uint8List>.broadcast();
    var next = 0;
    const pieces = 200; // 20 ms each at 16 kHz: 4 s of audio
    final got = <int>[];
    final pump = pumpPcm16(capture.stream, (s) async {
      got.addAll(s);
      // two stalls of 600 ms each
      if (got.length == 320 * 20 || got.length == 320 * 120) await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    final timer = Timer.periodic(const Duration(milliseconds: 2), (t) {
      if (next == pieces) {
        t.cancel();
        capture.close();
        return;
      }
      capture.add(le(List<int>.generate(320, (i) => (next * 320 + i) % 32768)));
      next++;
    });
    await pump;
    timer.cancel();
    expect(got.length, pieces * 320, reason: 'every captured sample reached the take');
    for (var i = 0; i < got.length; i++) {
      if (got[i] != i % 32768) fail('sample $i is ${got[i]}: audio was lost or reordered');
    }
  });

  test('the capture is the model\'s own rate, mono, 16-bit', () {
    expect(TajweedRecorder.config.sampleRate, 16000);
    expect(TajweedRecorder.config.numChannels, 1);
  });
}
