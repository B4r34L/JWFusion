/// The technical reason behind an error, for "Show details" and for a
/// screenshot sent to support. Folder names are cut out, since they can hold
/// the person's name.
String errorDetails(Object error) {
  var text = error is FormatException ? error.message : '$error';
  text = text
      .replaceAll(RegExp(r'''(/[^/\n:"']+)+/'''), '')
      .replaceAll(RegExp(r'''[A-Za-z]:\\([^\\\n:"']+\\)*'''), '')
      .trim();
  return text.length > 220 ? '${text.substring(0, 217)}...' : text;
}
