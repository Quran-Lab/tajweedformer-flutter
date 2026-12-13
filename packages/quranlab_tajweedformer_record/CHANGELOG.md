## 4.2.2 (not released)

With `quranlab_tajweedformer` 4.2.2, over the native SDKs 4.1.2 (Android), 4.1.1 (iOS, Windows and Linux) and the
web SDK 4.1.2. No change to the microphone helper.

## 4.2.1 (2026-12-09)

With `quranlab_tajweedformer` 4.2.1: on Android the plugin's own `model.listen()` no longer loses audio while the
engine is slow (the Android SDK 4.1.1). No change to the microphone helper: the `record` package keeps reading the
microphone while a push waits for the engine, so none of its audio is lost, and `stop()` lets every captured sample in
before it finishes the take.

## 4.2.0 (2026-12-05)

With `quranlab_tajweedformer` 4.2.0, over the native SDKs 4.1.0: the whole reference data of each ayah, updates of the
model that never stop a working app, and one ayah search per take (a take your app reports with `reportRecited` during
the take, or within 30 seconds after it ends, is counted from your app's range). No change to the microphone helper.

## 4.1.0 (2026-11-28)

With `quranlab_tajweedformer` 4.1.0, which adds Windows, Linux and the web. The helper runs there through `record`'s
own implementations (Media Foundation on Windows, `parecord` on Linux, the browser's microphone on the web); on Windows
and Linux it is the plugin's microphone, since `model.listen()` is `runtime_unsupported` there. No change to its API.
It needs Flutter 3.44 or later, as `record` 7.2 does; the plugin itself runs from Flutter 3.41.

## 4.0.4

With `quranlab_tajweedformer` 4.0.4, which now builds on Android in apps on an Android Gradle Plugin older than 9.2. No
change to the microphone helper.

- Licence: the SDK and the model are now under the Quran-Lab No-Profit License 1.3 (NPL-1.3), which replaces
  NPL-1.2. NPL-1.3 forbids using the model or its outputs to train other models without Quran Lab's written
  permission, and TajweedFormer V4 and later models are used only through the SDK. The licence's Changes paragraph
  lists the rest.

## 4.0.3 (2026-11-22)

With `quranlab_tajweedformer` 4.0.3. No change to the microphone helper.

## 4.0.2 (2026-11-22)

With `quranlab_tajweedformer` 4.0.2, where nothing waits for Wi-Fi (the `unmeteredOnly` option of `prefetch()` is
gone, with no shim: downloads and uploads use any network) and errors carry their `cause`. No change to the
microphone helper.

## 4.0.1

With `quranlab_tajweedformer` 4.0.1. No change to the microphone helper.

## 4.0.0

The first release on pub.dev (2026-11-19), with `quranlab_tajweedformer` 4.0.0.

- `TajweedRecorder` captures 16 kHz mono 16-bit PCM with `record` 7 and pushes it into a TajweedFormer take. Apps
  that use the SDK's own microphone (`model.listen()`) do not need it.

History: a 1.0.0 was built with the plugin's 1.0.0 and never published.
