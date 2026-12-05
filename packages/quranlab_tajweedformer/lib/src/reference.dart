// The whole reference data of an ayah: the records, their
// enums, and the canonical JSON (43.5.4) they travel as from every platform's host and serialise back to in the tests.
// Data for the app's own judge: the SDK never aligns these records with a take and never compares them with what was
// heard.
import 'dart:convert';

import 'errors.dart';

/// The class of a madd entry ([TajweedReferenceMadd.maddClass]).
enum TajweedMaddClass {
  /// Tabee'i, badal, ewad: 2 counts.
  fixed2,
  muttasil,

  /// Munfasil, aared, silah kubra.
  free,
  lazim,

  /// A leen or ghunna length riding on a consonant, not on the madd ladder.
  consonantLength,
}

/// Whether a madd entry's length is fixed or free ([TajweedReferenceMadd.kind]).
enum TajweedMaddKind { fixed, free }

/// How a form begins: after a stop or at the start ([ibtida]), or continuing a reading ([wasl]).
enum TajweedFormStart { ibtida, wasl }

/// How a form ends: a stop follows ([waqf]), or the reading goes on ([wasl]).
enum TajweedFormEnd { waqf, wasl }

/// A form's mode: [plain] exactly when it ends in wasl; at a stop [sukun], [rawm] or [ishmam].
enum TajweedFormMode { plain, sukun, rawm, ishmam }

/// What the reference expects at one unit of a word. Each class is the index of the head of the same name, so a judge
/// compares them with the heads directly.
class TajweedReferenceUnitFlags {
  const TajweedReferenceUnitFlags._(this.geminate, this.qalqalahSite, this.qalqalah, this.ghunna, this.tafkheem);

  /// A shadda: the unit is the single consonant, held.
  final bool geminate;

  /// A qalqalah site of the release check: b, j, d, T or q with no vowel after it.
  final bool qalqalahSite;

  /// `attr_qalqalah`: 0 none, 1 sughra, 2 kubra.
  final int qalqalah;

  /// `attr_ghunna`: 0 none, 1 plain, 2 mushaddadah, 3 ikhfa, 4 idgham with ghunna.
  final int ghunna;

  /// `attr_tafkheem`: 0 thin, 1 heavy, 2 low heavy.
  final int tafkheem;

  @override
  String toString() => 'TajweedReferenceUnitFlags(geminate: $geminate, qalqalahSite: $qalqalahSite, qalqalah: $qalqalah, '
      'ghunna: $ghunna, tafkheem: $tafkheem)';
}

/// One madd entry of a word: a long vowel, or a length riding on a consonant, and the counts it may have.
class TajweedReferenceMadd {
  const TajweedReferenceMadd._(
      this.unit, this.maddClass, this.kind, this.allowed, this.accepted, this.canonical, this.maddLetter);

  /// The index in the word's [TajweedReferenceWord.units].
  final int unit;
  final TajweedMaddClass maddClass;
  final TajweedMaddKind kind;

  /// The counts the rules allow, ascending, each 0 to 7.
  final List<int> allowed;

  /// The counts a judge accepts, ascending. It may hold counts [allowed] does not: a free length is accepted at 2 to 6
  /// where the rules choose 4 or 5.
  final List<int> accepted;

  /// The count of the canonical reading.
  final int canonical;

  /// The unit is a long vowel on a madd letter (alef, waw or yeh madd, alef imala): the madd ladder applies only to
  /// these.
  final bool maddLetter;

  @override
  String toString() =>
      'TajweedReferenceMadd(unit: $unit, maddClass: ${maddClass.name}, kind: ${kind.name}, canonical: $canonical)';
}

/// One legal form of a word: its units (no word bar) under its boundary states. A legal recitation of an ayah takes
/// one form per word, a word's [end] being [TajweedFormEnd.waqf] exactly when the next word's [start] is
/// [TajweedFormStart.ibtida].
class TajweedReferenceForm {
  const TajweedReferenceForm._(this.start, this.end, this.mode, this.crossAyah, this.wajh, this.units);

  final TajweedFormStart start;
  final TajweedFormEnd end;
  final TajweedFormMode mode;

  /// The form is read in wasl across the ayah's boundary. Only the first word (read on from the previous ayah) and the
  /// last (read on into the next) have such forms.
  final bool crossAyah;

  /// The khilaf reading the form belongs to, one of `reference.names()`, or null.
  final String? wajh;

  /// The form's units (`model.tokens` ids), no word bar.
  final List<int> units;

  @override
  String toString() => 'TajweedReferenceForm(${start.name}, ${end.name}, ${mode.name}, crossAyah: $crossAyah, '
      'wajh: $wajh, ${units.length} units)';
}

/// One phonetic word of an ayah, numbered as `reference.units()` numbers them.
class TajweedReferenceWord {
  const TajweedReferenceWord._(
      this.index, this.offset, this.units, this.flags, this.madd, this.forms, this.stoppableAfter);

  /// The 0-based word.
  final int index;

  /// The index in `units()` of the word's first unit.
  final int offset;

  /// The word's units in the canonical reading (`model.tokens` ids), no word bar. The bar after the word (all but the
  /// last) is `units()[offset + units.length]`.
  final List<int> units;

  /// What the reference expects at each unit, one per unit.
  final List<TajweedReferenceUnitFlags> flags;

  /// The word's madd entries, in unit order.
  final List<TajweedReferenceMadd> madd;

  /// Every legal form of the word, in the table's order (a path search keeps the earlier one on a tie), cross-ayah
  /// forms last.
  final List<TajweedReferenceForm> forms;

  /// A stop may follow this word. False between the letter names of a muqatta'at word.
  final bool stoppableAfter;

  @override
  String toString() =>
      'TajweedReferenceWord(index: $index, offset: $offset, ${units.length} units, ${forms.length} forms)';
}

/// The forms read in wasl across an ayah's two boundaries: the forms of `words()` whose `crossAyah` is true, in the
/// same order, by side. An ayah of one word has both sides on that word.
class TajweedReferenceCrossAyah {
  const TajweedReferenceCrossAyah._(this.previous, this.next);

  /// The first word's forms read on from the previous ayah (each starts in wasl). Empty for the first ayah of a surah.
  final List<TajweedReferenceForm> previous;

  /// The last word's forms read on into the next ayah (each ends in wasl). Empty for the last ayah of a surah.
  final List<TajweedReferenceForm> next;

  @override
  String toString() => 'TajweedReferenceCrossAyah(${previous.length} previous, ${next.length} next)';
}

// ---- the canonical JSON (43.5.4): the wire from every host, and what the tests compare with the vectors ----

const _maddClass = {
  'fixed2': TajweedMaddClass.fixed2,
  'muttasil': TajweedMaddClass.muttasil,
  'free': TajweedMaddClass.free,
  'lazim': TajweedMaddClass.lazim,
  'consonant_length': TajweedMaddClass.consonantLength,
};
const _maddKind = {'fixed': TajweedMaddKind.fixed, 'free': TajweedMaddKind.free};
const _start = {'ibtida': TajweedFormStart.ibtida, 'wasl': TajweedFormStart.wasl};
const _end = {'waqf': TajweedFormEnd.waqf, 'wasl': TajweedFormEnd.wasl};
const _mode = {
  'plain': TajweedFormMode.plain,
  'sukun': TajweedFormMode.sukun,
  'rawm': TajweedFormMode.rawm,
  'ishmam': TajweedFormMode.ishmam,
};

/// The JSON spelling of a madd class (43.5.4).
String maddClassJson(TajweedMaddClass c) => c == TajweedMaddClass.consonantLength ? 'consonant_length' : c.name;

/// A record the host sent that is not the canonical JSON: a fault of the plugin or of the SDK under it.
class _Bad implements Exception {
  _Bad(this.what);
  final String what;
}

T _of<T>(Object? v, String what) => v is T ? v : throw _Bad(what);

T _enum<T>(Map<String, T> spelling, Object? v, String what) => spelling[v] ?? (throw _Bad('$what: $v'));

List<int> _ints(Object? v, String what) => List.unmodifiable([for (final x in _of<List>(v, what)) _of<int>(x, what)]);

Map<String, Object?> _map(Object? v, String what) => _of<Map>(v, what).cast<String, Object?>();

TajweedReferenceForm _form(Object? v) {
  final f = _map(v, 'form');
  return TajweedReferenceForm._(
    _enum(_start, f['start'], 'start'),
    _enum(_end, f['end'], 'end'),
    _enum(_mode, f['mode'], 'mode'),
    _of<bool>(f['crossAyah'], 'crossAyah'),
    f['wajh'] == null ? null : _of<String>(f['wajh'], 'wajh'),
    _ints(f['units'], 'form units'),
  );
}

TajweedReferenceWord _word(Object? v) {
  final w = _map(v, 'word');
  return TajweedReferenceWord._(
    _of<int>(w['index'], 'index'),
    _of<int>(w['offset'], 'offset'),
    _ints(w['units'], 'units'),
    List.unmodifiable([
      for (final x in _of<List>(w['flags'], 'flags'))
        () {
          final f = _map(x, 'flags');
          return TajweedReferenceUnitFlags._(_of<bool>(f['geminate'], 'geminate'), _of<bool>(f['qalqalahSite'], 'qalqalahSite'),
              _of<int>(f['qalqalah'], 'qalqalah'), _of<int>(f['ghunna'], 'ghunna'), _of<int>(f['tafkheem'], 'tafkheem'));
        }(),
    ]),
    List.unmodifiable([
      for (final x in _of<List>(w['madd'], 'madd'))
        () {
          final m = _map(x, 'madd');
          return TajweedReferenceMadd._(
            _of<int>(m['unit'], 'unit'),
            _enum(_maddClass, m['maddClass'], 'maddClass'),
            _enum(_maddKind, m['kind'], 'kind'),
            _ints(m['allowed'], 'allowed'),
            _ints(m['accepted'], 'accepted'),
            _of<int>(m['canonical'], 'canonical'),
            _of<bool>(m['maddLetter'], 'maddLetter'),
          );
        }(),
    ]),
    List.unmodifiable([for (final x in _of<List>(w['forms'], 'forms')) _form(x)]),
    _of<bool>(w['stoppableAfter'], 'stoppableAfter'),
  );
}

TajweedError _unreadable(String what) => TajweedError(
    TajweedErrorCode.engineFailed, 'The plugin could not read the reference record ($what).',
    fix: 'Send client.diagnose() and this message with an issue to Quran Lab.');

/// `words()` from the canonical JSON of an ayah's words (a JSON array of 43.5.1's words).
List<TajweedReferenceWord> referenceWordsOf(String json) {
  try {
    return List.unmodifiable([for (final w in _of<List>(jsonDecode(json), 'words')) _word(w)]);
  } on _Bad catch (e) {
    throw _unreadable(e.what);
  } on FormatException catch (e) {
    throw _unreadable(e.message);
  }
}

/// `crossAyah()` from the canonical JSON of 43.5.2 (`{"previous":[...],"next":[...]}`).
TajweedReferenceCrossAyah referenceCrossAyahOf(String json) {
  try {
    final c = _map(jsonDecode(json), 'crossAyah');
    return TajweedReferenceCrossAyah._(
      List.unmodifiable([for (final f in _of<List>(c['previous'], 'previous')) _form(f)]),
      List.unmodifiable([for (final f in _of<List>(c['next'], 'next')) _form(f)]),
    );
  } on _Bad catch (e) {
    throw _unreadable(e.what);
  } on FormatException catch (e) {
    throw _unreadable(e.message);
  }
}

// The records as JSON values with their keys in the tables' order (43.5.4). dart:convert writes them with no
// whitespace, integers in decimal, true, false and null, and the ASCII the records hold unescaped: the canonical bytes.

Map<String, Object?> _formValue(TajweedReferenceForm f) => {
      'start': f.start.name,
      'end': f.end.name,
      'mode': f.mode.name,
      'crossAyah': f.crossAyah,
      'wajh': f.wajh,
      'units': f.units,
    };

Map<String, Object?> _wordValue(TajweedReferenceWord w) => {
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
            'maddClass': maddClassJson(m.maddClass),
            'kind': m.kind.name,
            'allowed': m.allowed,
            'accepted': m.accepted,
            'canonical': m.canonical,
            'maddLetter': m.maddLetter,
          },
      ],
      'forms': [for (final f in w.forms) _formValue(f)],
      'stoppableAfter': w.stoppableAfter,
    };

/// The canonical JSON of an ayah's words (the wire of `words()`).
String referenceWordsJson(List<TajweedReferenceWord> words) => jsonEncode([for (final w in words) _wordValue(w)]);

/// The canonical JSON of an ayah's cross-ayah forms (the wire of `crossAyah()`).
String referenceCrossAyahJson(TajweedReferenceCrossAyah c) => jsonEncode({
      'previous': [for (final f in c.previous) _formValue(f)],
      'next': [for (final f in c.next) _formValue(f)],
    });

/// The record of an ayah as 43.5.4 writes it, without the vector file's LF:
/// `{"surah":S,"ayah":A,"words":[...],"crossAyah":{"previous":[...],"next":[...]}}`.
String referenceAyahJson(int surah, int ayah, List<TajweedReferenceWord> words, TajweedReferenceCrossAyah crossAyah) =>
    '{"surah":$surah,"ayah":$ayah,"words":${referenceWordsJson(words)},"crossAyah":${referenceCrossAyahJson(crossAyah)}}';
