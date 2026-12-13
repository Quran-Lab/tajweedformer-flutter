// The model() and prefetch() calls of the hosts written in Dart (Windows and Linux on the C SDK, the web on the hosted
// loader), as `client.cancelDownload()` ends them (plugin 4.2.2). The C SDK 4.1.0 and the web SDK 4.1.0 have no way to
// stop a download short of closing the client, so a cancelled call's future ends at once with `cancelled` while the
// native work goes on to its end; a later call finds the download complete, or joins it while it still runs. A step
// the call has not started yet (the open after the download) is not started. Internal.
import 'dart:async';

import 'errors.dart';

/// The error a cancelled call ends with, the same words as the Android and iOS plugins'.
const downloadCancelled = TajweedError(TajweedErrorCode.cancelled, "The model's download was cancelled.",
    fix: 'Call client.model() or client.prefetch() again: the download resumes where it stopped.');

/// One running call: [check] between its steps, so a cancelled call starts no further step.
class DownloadCall {
  final Completer<Never> _cancelled = Completer<Never>();

  bool get cancelled => _cancelled.isCompleted;

  /// Throws `cancelled` once the call was cancelled.
  void check() {
    if (cancelled) throw downloadCancelled;
  }
}

class DownloadCalls {
  final Set<DownloadCall> _running = {};

  /// The calls running now (tests).
  int get running => _running.length;

  /// [body] as a call [cancelAll] can end: its result, or `cancelled` as soon as it is cancelled.
  Future<T> run<T>(Future<T> Function(DownloadCall call) body) async {
    final call = DownloadCall();
    _running.add(call);
    final work = Future<T>.sync(() => body(call));
    // the work goes on after a cancel: its later failure is nobody's to report
    unawaited(work.then<void>((_) {}, onError: (Object _) {}));
    try {
      return await Future.any<T>([work, call._cancelled.future]);
    } finally {
      _running.remove(call);
    }
  }

  /// Ends every call running now with `cancelled`.
  void cancelAll() {
    for (final c in _running.toList()) {
      if (!c._cancelled.isCompleted) c._cancelled.completeError(downloadCancelled);
    }
  }
}
