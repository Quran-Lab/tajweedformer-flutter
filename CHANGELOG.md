# Changelog

## 4.2.2

`quranlab_tajweedformer` 4.2.2 and `quranlab_tajweedformer_record` 4.2.2.

Over TajweedFormer for Android 4.1.2, TajweedFormer for iOS 4.1.1 and, on Windows and Linux, TajweedFormer for Windows
and Linux (the C SDK) 4.1.1, each at exactly that version; on the web over the web SDK 4.1.2, which Quran Lab serves at
the same address. No change is needed in an app: `accelerator` and `cancelDownload()` are additions.

- **The engine keeps pace on a busy device.** Android, iOS, Windows and Linux run the Quran Lab Core 4.1.1-c4 (the
  native SDKs 4.1.2, 4.1.1 and 4.1.1). Up to 4.2.1 every step of a chunk waited for the slowest of the engine's
  threads to get a CPU core, so on a busy device a chunk could take seconds where it needs milliseconds (one take on a
  Galaxy S22 stalled for 22.7 seconds). Now a step ends as soon as its work is done. The output is the same bit for
  bit.
- **Each developer key opens only its own builds.** An app whose debug build uses its development key and whose release
  build uses its production key shares one storage folder on a device. Every native SDK now keeps the stored config
  and the model in use per key, so the release build never opens a build that only the development key's config named
  (a beta build on a stable key). Model files stay shared, so a build both keys use is downloaded once.
- **Android: phones whose key store cannot attest get the model.** Up to 4.2.1 such a phone (a Redmi Note 9 on Android
  10) never got its install key, so the model never came, with `storage_failed`. The Android SDK 4.1.2 now makes the key
  without the attestation challenge there, and StrongBox falls back to the TEE on any failure.
- **`TajweedClientOptions(accelerator: false)` keeps the Neural Engine off on iOS.** The plugin passes it to the Apple
  SDK 4.1.1, which then never downloads, compiles or tests the Neural Engine's build, never loads one prepared
  earlier, and runs every take on the CPU engine; `backend` reads `cpu`. It is for an app whose takes all run on the
  CPU engine: `backend: 'cpu'` alone keeps a take there but still lets the SDK prepare the accelerator in the
  background. The default (`true`) is unchanged. Android has no such switch (its NPU runs only with the app's own
  LiteRT), and Windows, Linux and the web have no accelerator, so there the option changes nothing. The iOS side now
  builds on the Apple SDK 4.1.1.
- **Android: `cancel()` no longer ends the app's process while the take's streams are listened to.** The Android
  SDK ends a take's chunk stream with an error: `cancelled` after `cancel()`, and the take's own error when the take
  fails. Up to 4.2.1 the plugin let that error escape its stream listener, and Android ended the app's process with
  `FATAL EXCEPTION: DefaultDispatcher-worker` right after `cancel()` had returned to Dart. Now the take's `chunks` and
  `events` streams close as they do on iOS, and the process can start the next take. A take's error still reaches
  Dart from `finish()`. Reported in tajweedformer-flutter#1.
- **`client.model(onProgress: ...)` downloads only when there is something to download.** Up to 4.2.1 a call with
  `onProgress` ran `prefetch()` first on every platform, also with the model already open or on the device. On
  Android, Windows, Linux and the web that prefetch asked Quran Lab for the config or a lease and, when Quran Lab named
  a newer build, downloaded that whole build before `model()` returned. Now a model that is open comes back at once,
  and a build the native SDK has on the device (one that `client.storage()` lists) opens with no download ahead of
  it; the native SDK keeps updating it in the background as before. `onProgress` is called only while bytes
  download, on every platform: for a model that is open or on the device it is not called at all. A download that
  was cut before it ended leaves its build in `storage()`, so `model()` completes it without progress (except on iOS,
  where `storage()` lists only whole builds): call `prefetch(onProgress: ...)` to show the rest.
- **`client.cancelDownload()` stops the model's download.** The `model()` and `prefetch()` calls running end with
  `cancelled`, and what was downloaded stays on the device: the next `model()` or `prefetch()` resumes from there. An
  open model and its take are not touched. Until now an app had to close the client to stop a download. How far the
  stop reaches is the native SDK's:
  - Android: the transfer stops at once (the Android SDK's coroutine cancellation).
  - iOS: a `model()` download stops. A `prefetch()` download, also the one `model(onProgress: ...)` runs, goes on to
    its end in the background, as the Apple SDK 4.1.1 carries every prefetch to its end.
  - Windows, Linux and the web: the C SDK 4.1.1 and the web SDK 4.1.2 cannot stop a download short of closing the
    client. The calls end at once and the download goes on to its end; a `model()` or `prefetch()` called meanwhile
    joins it, with its own progress, instead of waiting behind it.
- **Windows and Linux: `client.storage()` answers during a download.** The C SDK's storage call waits for the
  client's lock, which a download holds to its end (and `model()` through the model's open). While the plugin runs a
  download, `storage()` now reads the C SDK's storage folder itself, by the C SDK 4.1.1's own rules, and answers at
  once; otherwise the C SDK answers as before. On the web, `storage()` still waits for a running download.
- `onProgress` reports bytes only. Phases of a cold start (connecting, a switch to a backup server, verifying,
  opening) are not reported yet: no native SDK reports them so far.

**`quranlab_tajweedformer_record` 4.2.2:** With `quranlab_tajweedformer` 4.2.2, over the native SDKs 4.1.2 (Android), 4.1.1 (iOS, Windows and Linux) and the web SDK 4.1.2. No change to the microphone helper.

## 4.2.1

`quranlab_tajweedformer` 4.2.1 and `quranlab_tajweedformer_record` 4.2.1.

Over TajweedFormer for Android 4.1.1, TajweedFormer for iOS 4.1.0 and, on Windows and Linux, TajweedFormer for Windows
and Linux (the C SDK) 4.1.0, each at exactly that version; on the web over the web SDK 4.1.0, which Quran Lab serves at
the same address. No change is needed in an app.

- **Android: `model.listen()` no longer loses audio while the engine is slow.** The Android SDK 4.1.1 reads the
  microphone on its own, and the engine takes the audio from there as fast as it can. Up to 4.2.0 a take on Android
  waited for the engine before it read more audio, so when a chunk took longer than about 80 ms (a busy phone, a slow
  one), the audio that arrived meanwhile was lost and the take's timeline stayed behind the learner for good. Now
  every captured sample is kept until the engine takes it (up to 60 seconds of audio), and `finish()` runs what still
  waits, so the take covers the recitation up to the moment it was called. iOS, Windows, Linux and the web are
  unchanged.

**`quranlab_tajweedformer_record` 4.2.1:** With `quranlab_tajweedformer` 4.2.1: on Android the plugin's own
`model.listen()` no longer loses audio while the engine is slow (the Android SDK 4.1.1). No change to the microphone
helper: the `record` package keeps reading the microphone while a push waits for the engine, so none of its audio is
lost, and `stop()` lets every captured sample in before it finishes the take.

## 4.2.0

`quranlab_tajweedformer` 4.2.0 and `quranlab_tajweedformer_record` 4.2.0.

Over TajweedFormer for Android 4.1.0, TajweedFormer for iOS 4.1.0 and, on Windows and Linux, TajweedFormer for Windows
and Linux (the C SDK) 4.1.0, each at exactly that version; on the web over the web SDK 4.1.0, which Quran Lab serves at
the same address. The whole reference data of each ayah, and updates of the model that never stop a working app. No
change is needed in an app: the reference data's calls and types are additions.

- **The whole reference data.** `model.reference.words(surah, ayah)` gives the ayah's phonetic words, in order: each
  word's units in the canonical reading, what the reference expects at each unit (`TajweedReferenceUnitFlags`: shadda,
  the qalqalah site and its class, ghunna, tafkheem, each class the index of the head of the same name), its madd
  entries (`TajweedReferenceMadd`: the class, fixed or free, the counts the rules allow, the counts a judge accepts and
  the count of the canonical reading), every legal form of the word at waqf and in wasl (`TajweedReferenceForm`: rawm
  and sukun included, each with its khilaf wajh), and whether a stop may follow it.
  `model.reference.crossAyah(surah, ayah)` gives the forms read in wasl across the ayah's two boundaries
  (`TajweedReferenceCrossAyah`), and `model.reference.names()` the wajh names. The enums are `TajweedMaddClass`,
  `TajweedMaddKind`, `TajweedFormStart`, `TajweedFormEnd` and `TajweedFormMode`. `units()` is unchanged.
  - The records come from quran-g2p and the quran-tajweed-phonetics dataset, which gives each ruling's sources. They
    are read from Quran Lab's public reference pack, which `model.reference.fetch()` downloads once per install (about
    1 MB) and `client.removeModels()` keeps. The first of the three calls reads the pack (about 9 MB held until the
    model closes); later calls are lookups.
  - The SDK never judges, aligns or compares with these records: your app's judge does.
  - `model.reference` is non-null whenever Quran Lab names a pack for the model. Under the native SDKs 4.0 it was null
    for a model build that ships no reference table of its own.
  - A missing or bad pack is `reference_missing`, with `error.cause.errorCode` `pack_download` (the pack is not on the
    device yet: call `fetch()`, or its download failed) or `pack_mismatch` (its bytes did not check, or it is for
    another model). A surah or ayah the Quran does not have is `invalid_argument`.
- **An update never stops a working app.** A newer build of the model downloads beside the one in use while the
  learner goes on reciting. It becomes the build `client.model()` opens only after it has opened in a trial on the
  device, and only at a later `client.model()` (after `model.close()` or at the next start), with no request on the
  learner's path. A build that fails its trial is not used, and the one in use stays until Quran Lab names another;
  anything else (no network, a take, little memory or storage) only puts the update off. No outcome of a trial reaches
  your app. The plugin keeps no model of its own: `client.model()` asks the native SDK whenever no model is open.
- **One ayah search per take.** A take reported with `session.reportRecited(...)` during the take, or within 30 seconds
  after it ends (before the next take starts and before the client is closed), is counted from the range your app
  reports, and the SDK runs no ayah search of its own for it. A take with no report by then is searched once. Report a
  take as soon as your app knows where the learner recited. The plugin hands the report to the native SDK as it is.
- The anonymous daily totals now say how many times each ayah was recited, per app and day, from the takes the SDK
  searched itself (never from `reportRecited`). No audio, and no user or device identifier, is sent. Nothing to do in
  Dart.
- **Windows and Linux** over the C SDK 4.1.0 and its Core 4.1.0-c4, whose clock follows Quran Lab's signed time: a
  machine whose clock runs ahead or behind no longer has a fresh model key refused as expired.
  `model.reference.fetch()` while a take runs returns without an error: the build's own table downloads then and is
  installed when the take ends.
- **The web**: on a page whose loader is older than the web SDK 4.1.0, `words()`, `crossAyah()` and `names()` are
  `runtime_unsupported`. Quran Lab updates the loader at its address; a reload takes the new one.

**`quranlab_tajweedformer_record` 4.2.0:** With `quranlab_tajweedformer` 4.2.0, over the native SDKs 4.1.0: the whole reference data of each ayah, updates of the
model that never stop a working app, and one ayah search per take (a take your app reports with `reportRecited` during
the take, or within 30 seconds after it ends, is counted from your app's range). No change to the microphone helper.

## 4.1.0

`quranlab_tajweedformer` 4.1.0 and `quranlab_tajweedformer_record` 4.1.0: Windows, Linux and the web, with the same
Dart API as on Android and iOS: the same calls, the same messages, the same catalogue of errors. What a platform cannot
do answers with that catalogue's error, never a silent difference. iOS moves to TajweedFormer for iOS 4.0.5 and Android
to TajweedFormer for Android 4.0.5. A new platform is a new minor version of the plugin, so 4.1.0 runs over SDKs 4.0.x.

- **Windows** (x64) and **Linux** (x86-64) over TajweedFormer for Windows and Linux (the C SDK) 4.0.3, through
  `dart:ffi`. Windows bundles the C SDK's release beside the program, checked by SHA-256; Linux builds it from its
  public source at the release tag (the build machine needs git and the libcurl and OpenSSL 3 development files).
  Takes, downloads and every call that waits for the network run on the plugin's own isolates, never on the UI's.
  Use a desktop key; a Windows app without a package identity passes `TajweedClientOptions(appId: ...)`. The model
  runs on the Core's CPU engine: no Neural Engine, NPU or hardware-verified install there.
  - `model.listen()` is `runtime_unsupported`: the C SDK has no microphone. `quranlab_tajweedformer_record` is the
    microphone there, or push your own audio into `model.session()`.
  - The sharing sheet, its re-ask card and its settings are drawn by the plugin in the app's `Overlay`, from the C
    SDK's copy deck, in the design every SDK shares; the C SDK's rules decide when an ask comes, and a learner who
    said yes is never asked again.
  - `listenFrom(clip)` runs the clip to its end at the clip's pace (`cancel()` and the model's other calls wait until
    it has ended); `sharing.items()` carries no duration or size; `diagnose().microphone` is `none`.
- **The web** over Quran Lab's hosted loader, the same one the npm package `@quran-lab/tajweedformer` loads: the model,
  its lease and its storage live in Quran Lab's frame, exactly as with the web SDK, and the model runs on its CPU
  engine in WebAssembly. Use a web key that lists your site's origins, and add the web SDK's Content-Security-Policy
  lines when your site sends one. `TajweedClientOptions.storage` is the web SDK's storage name; a take from
  `model.listen()` ends with `hidden` when the page is hidden; `client.sharing.ask()` resolves once the learner has
  answered.
- **iOS** over TajweedFormer for iOS 4.0.5 (exactly that version):
  - `model.sampleClips` are the model build's own clips, also without the Neural Engine's build.
  - A moment without a network, or App Attest not answering, no longer leaves an install unattested for hours, and a
    model refused with `lease_attestation_required` is asked for again once the install is attested.
  - An answer from Quran Lab that fails the SDK's checks is `download_failed`, never `needs_connection`, with the
    check in `error.cause.errorCode` (`cause.reason` `invalid_answer`). `client.diagnose()` adds the install's
    attestation and the last failure of the model's access.
  - `model.reference.units()` no longer waits while the Neural Engine's build is prepared; called on the main thread
    in 4.0.3, it could freeze the app.
  - Locking the iPhone or switching apps while the Neural Engine's build is prepared is no longer counted as a failure
    of the build.
  - A shared recording made at 8 to 24 kHz keeps its last moments.
- **Android** over TajweedFormer for Android 4.0.5 (exactly that version):
  - Learners on slow mobile networks get their model. A Quran Lab server that is slow to connect is no longer given
    up for being slow: the SDK tries another beside it and goes on with whichever connects first, and a request has
    30 seconds. Offline, a call still fails at once. When no server connected in time, `TajweedError.cause.reason`
    is `connect_timeout` (apart from `network`).
  - A download that was cut goes on at the next start, and the attestation holds up on a flaky network.
  - A client closed while its `model()` call was still opening the model no longer leaves that model open, and the
    next client on the same storage opens it (4.0.2 could fail with `engine_failed`, `busy`). While another client's
    model is still closing, `model()` waits up to 3 seconds, off the main thread, and fails with `session_open` if it
    is still open then.
- **Flutter 3.41 or later.** The Android build now works in an app made by Flutter 3.41's template (AGP 8.11.1 with
  the Kotlin Gradle plugin 2.2.20, Gradle 8.14). 4.0.0 to 4.0.4 stopped there with `Unresolved reference: kotlin` in
  the plugin's `android/build.gradle.kts`, and 4.0.4 asked for Flutter 3.44 (its note that apps on 3.41 keep 4.0.3 was
  wrong: 4.0.3 stopped the same way). The plugin applies the Kotlin plugin itself only when the app's setup gives it
  no Kotlin, and builds as before with AGP 9 and its built-in Kotlin.
- `TajweedClient.create` with a string that is not a Quran Lab key is `invalid_argument` before anything is sent.
- `quranlab_tajweedformer_record`: runs on Windows, Linux and the web through `record`'s own implementations, and
  needs `quranlab_tajweedformer` 4.1.0. It needs Flutter 3.44, as `record` 7.2 does.

## 4.0.4

`quranlab_tajweedformer` 4.0.4 and `quranlab_tajweedformer_record` 4.0.4, over TajweedFormer for Android 4.0.2 and
TajweedFormer for iOS and macOS 4.0.3, as 4.0.3. No change is needed in an app.

- Android: the plugin now builds in apps on an Android Gradle Plugin older than 9.2: AGP 8, and the 9.0 and 9.1
  that Flutter 3.44 and 3.47 create apps with. With 4.0.0 to 4.0.3 such a build stopped while Gradle configured the
  plugin, with `DefaultAndroidSourceSet_Decorated cannot be cast to ... AndroidLibrarySourceSet` at line 63 of the
  plugin's `android/build.gradle.kts`. The plugin's Kotlin code is unchanged.
- Flutter 3.44 or later. With Flutter 3.41 the plugin never built on Android (that Flutter does not apply the Kotlin
  plugin to a plugin's Android project); pub now says so. Apps on 3.41 keep 4.0.3.
- Licence: the SDK and the model are now under the Quran-Lab No-Profit License 1.3 (NPL-1.3), which replaces
  NPL-1.2. NPL-1.3 forbids using the model or its outputs to train other models without Quran Lab's written
  permission, and TajweedFormer V4 and later models are used only through the SDK. The licence's Changes paragraph
  lists the rest.
- `quranlab_tajweedformer_record`: no change of its own.

## 4.0.3

`quranlab_tajweedformer` 4.0.3 and `quranlab_tajweedformer_record` 4.0.3, over TajweedFormer for Android 4.0.2 and
TajweedFormer for iOS and macOS 4.0.3.

- On iOS, opening the model with a new `TajweedClient` or right after `model.reference.fetch()` no longer fails with
  `engine_failed` (`busy`) or `reference_missing`.
- `quranlab_tajweedformer_record`: no change of its own.

## 4.0.2

`quranlab_tajweedformer` 4.0.2 and `quranlab_tajweedformer_record` 4.0.2, over TajweedFormer for Android 4.0.2 and
TajweedFormer for iOS and macOS 4.0.2.

- **Nothing waits for Wi-Fi.** The `unmeteredOnly` option of `client.prefetch()` is gone, with no replacement and no
  compatibility shim: an app that passed it removes the argument. `client.prefetch()` and every download and upload
  of the native SDKs (the model, its updates, another context's files, the accelerator's build, shared recordings)
  use whatever network the device has, mobile data included. The system may still hold a request by its own settings
  (Low Data Mode, Data Saver); the SDK adds no wait of its own. `client.diagnose().connection` still reports the
  network, for support.
- **A session on another context** than the one `prefetch()` installed downloads that context's files on mobile data
  too. With the iOS SDK 4.0.1 it failed with `model_missing` at every retry until the device was on Wi-Fi.
- **New `TajweedError.cause`** (`TajweedErrorCause`): where a failure the native SDK reports happened and why
  (`stage`, `reason`, and `httpStatus`, `errorName` and `errorCode` when there are any), the same words as the report
  the SDK sends Quran Lab, to log or to send with a support request. On `needs_connection`, `cause.needs` is `model`
  (the model files are not on the device yet: connect to download them) or `lease` (the model is on the device and
  needs Quran Lab's answer to open: connect to continue). The five codes that only say the API was used wrongly carry
  none. It also reaches a take's `TajweedEnded(error)`.
- `quranlab_tajweedformer_record`: no change of its own.

## 4.0.1

`quranlab_tajweedformer` 4.0.1 and `quranlab_tajweedformer_record` 4.0.1, over TajweedFormer for Android 4.0.1 and
TajweedFormer for iOS and macOS 4.0.1. No change is needed in an app.

- If Quran Lab's main servers can't be reached, the SDK uses backup servers automatically. Nothing to set;
  `client.diagnose().endpoints` says which servers it is using.
- A faster first launch: the model's files download several at a time and are checked as they arrive.
- The native SDKs send the app's version and build number with their config request, so Quran Lab can serve an
  app's older releases the model they were built with. Nothing to set: they read them from the app.
- A `client.model()` call cancelled while the model was opening no longer leaves the model open.
- The Apple SDK is now pinned to exactly 4.0.1, as the Android SDK is pinned to 4.0.1 (4.0.0 accepted any later 4.x
  on iOS).
- Working offline, in plain words: the first run needs a connection; after that the model works offline, and the SDK
  keeps itself up to date in the background when the device is online.

## 4.0.0

The first release on pub.dev (2026-11-19): `quranlab_tajweedformer` 4.0.0, one Flutter plugin for Android and iOS
over TajweedFormer for Android 4.0 (Maven Central) and TajweedFormer for iOS and macOS 4.0 (Swift package), through
their public API only, and `quranlab_tajweedformer_record` 4.0.0, an optional microphone. The plugin's version
follows the SDKs it wraps. Moving an app from the native 3.x SDKs: [docs/migrating-to-4.md](docs/migrating-to-4.md).

- **The model is protected.** It is encrypted from Quran Lab's server to the device and runs only inside the Quran
  Lab Core, under a lease for each install. The first run needs a connection; after that the model works offline.
- **The Dart API of the native SDKs:** `TajweedClient`, `TajweedModel`, `TajweedSession`, `TajweedHeads`,
  `TajweedBackend`, the decoded layer, the events, and one error type, `TajweedError`, with the SDKs' codes.
- **Three ways to feed a take:** the SDK's own microphone (`model.listen()`), the app's audio (`model.session()`
  and `push` or `pushInt16`), and the model's sample clips. `quranlab_tajweedformer_record` captures the microphone
  with the `record` plugin.
- **Every learner is asked** and the choice is theirs: Not now, stop, or delete at any time. Every app shows the same
  sharing sheet; there is no `audience` option and no switch for the app.
- **Android: add your app's signing certificates** on your Android key's page at sdk.quranlab.ai for
  hardware-verified installs. At launch every Android phone runs the CPU engine.
- **iOS: add the App Attest capability** for hardware-verified installs, the Neural Engine and sharing uploads.
  Without it the SDK still runs, on the CPU engine only. The plugin needs Flutter's Swift Package Manager
  integration. The model downloads when the app calls `client.model()` or `client.prefetch()`.
- **Error codes and reports.** `needsConnection` only when no request got an answer. Every error your app gets, and
  every failure the SDKs go on from, reaches Quran Lab as a small anonymous report on your app's Problems page.
- **The anonymous analytics are always on**, with no option.
- **Model versions.** From V4.1 on, new model versions are published only encrypted, for SDK 4.0.

History: a 1.0.0 over the 3.x SDKs was built and never published; its API is the one above.
