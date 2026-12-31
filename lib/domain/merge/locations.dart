/// A place in JW Library: a Bible chapter, a document, a video. Every note,
/// highlight and bookmark points at one, so matching them wrongly moves
/// people's notes somewhere else.
typedef Location = Map<String, Object?>;

/// JW Library's two sets of columns that are unique in Location. Version 16
/// adds Specialty and Edition to the first one.
const _documentKey = <String>[
  'KeySymbol',
  'IssueTagNumber',
  'MepsLanguage',
  'DocumentId',
  'Track',
  'Type',
];
const _chapterKey = <String>[
  'BookNumber',
  'ChapterNumber',
  'KeySymbol',
  'MepsLanguage',
  'Type',
];

Object? zeroToNull(Object? value) => value == 0 ? null : value;

/// JW Library's own index uses COALESCE(..., ''), so NULL and '' are one
/// value.
Object? _edition(Location l, String column) =>
    l[column] == '' ? null : l[column];

/// The same document can have several editions next to each other.
bool sameEdition(Location a, Location b) =>
    const ['Specialty', 'Edition'].every((column) =>
        _edition(a, column)?.toString() == _edition(b, column)?.toString());

/// Two rows that both name a chapter must name the same one.
bool _sameChapter(Location a, Location b) =>
    const ['BookNumber', 'ChapterNumber'].every((column) {
      final (x, y) = (zeroToNull(a[column]), zeroToNull(b[column]));
      return x == null || y == null || x == y;
    });

/// What makes two rows the same place. JW Library reads 0 as "none" for a
/// book, chapter or document, and backups use NULL and 0 interchangeably
/// there. Its UNIQUE rules don't catch the mix, so without this one
/// publication became two places, and a favorite on it showed up twice.
/// MepsLanguage 0 is English and Track 0 may be real, so those are compared
/// as they are.
String locationKey(Location l) => [
      zeroToNull(l['BookNumber']),
      zeroToNull(l['ChapterNumber']),
      zeroToNull(l['DocumentId']),
      l['Track'],
      zeroToNull(l['IssueTagNumber']),
      l['KeySymbol'],
      l['MepsLanguage'],
      l['Type'],
      _edition(l, 'Specialty'),
      _edition(l, 'Edition'),
    ].map((v) => v ?? '\u0000').join('\u0001');

/// Finds the places of the merged backup.
class LocationIndex {
  LocationIndex(Iterable<Location> locations) {
    locations.forEach(add);
  }

  final Map<String, Location> _exact = {};
  final Map<String, List<Location>> _byDocument = {};
  final Map<String, List<Location>> _byChapter = {};

  void add(Location l) {
    _exact.putIfAbsent(locationKey(l), () => l);
    for (final (index, columns) in [
      (_byDocument, _documentKey),
      (_byChapter, _chapterKey),
    ]) {
      (index[_join(l, columns)] ??= []).add(l);
    }
  }

  static String _join(Location l, List<String> columns) =>
      columns.map((c) => l[c] ?? '\u0000').join('\u0001');

  /// The same place, or the same document where one backup left out the
  /// chapter. With several candidates none is picked, because guessing could
  /// move notes to the wrong chapter.
  ({Location? match, bool ambiguous}) find(Location l) {
    final same = _exact[locationKey(l)];
    if (same != null || zeroToNull(l['DocumentId']) == null) {
      return (match: same, ambiguous: false);
    }
    final candidates = (_byDocument[_join(l, _documentKey)] ?? const [])
        .where((other) => sameEdition(other, l) && _sameChapter(other, l))
        .toList();
    return (
      match: candidates.length == 1 ? candidates.single : null,
      ambiguous: candidates.length > 1,
    );
  }

  /// The place that made inserting [l] fail, or null when no unique key
  /// explains it.
  ///
  /// SQLite never treats NULLs as equal in a unique key, so a key with a NULL
  /// column cannot be the cause and must not be searched: every Bible chapter
  /// has a NULL DocumentId and Track, so it would return an arbitrary chapter.
  Location? findConflict(Location l) {
    List<Location> matches(
            Map<String, List<Location>> index, List<String> columns) =>
        columns.any((c) => l[c] == null)
            ? const []
            : index[_join(l, columns)] ?? const [];
    final candidates = [
      ...matches(_byChapter, _chapterKey),
      ...matches(_byDocument, _documentKey),
    ].where((other) => _sameChapter(other, l)).toList();
    return candidates.where((other) => sameEdition(other, l)).firstOrNull ??
        candidates.firstOrNull;
  }
}
