/// Kleiner CSV-Leser (RFC 4180): Anführungszeichen, verdoppelte "" und
/// Zeilenumbrüche in Feldern. Trennzeichen `,`, `;` oder Tab wird erkannt.
List<List<String>> parseCsv(String text) {
  var s = text;
  if (s.startsWith('\uFEFF')) s = s.substring(1); // BOM (Excel)
  final sep = _guessSeparator(s);
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  var i = 0;
  void endField() {
    row.add(field.toString());
    field.clear();
  }

  void endRow() {
    endField();
    if (!(row.length == 1 && row.first.isEmpty)) rows.add(row);
    row = <String>[];
  }

  while (i < s.length) {
    final ch = s[i];
    if (quoted) {
      if (ch == '"') {
        if (i + 1 < s.length && s[i + 1] == '"') {
          field.write('"');
          i += 2;
          continue;
        }
        quoted = false;
      } else {
        field.write(ch);
      }
      i++;
      continue;
    }
    if (ch == '"' && field.isEmpty) {
      quoted = true;
    } else if (ch == sep) {
      endField();
    } else if (ch == '\r') {
      if (i + 1 < s.length && s[i + 1] == '\n') i++;
      endRow();
    } else if (ch == '\n') {
      endRow();
    } else {
      field.write(ch);
    }
    i++;
  }
  if (field.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

String _guessSeparator(String s) {
  // Erste Zeile ausserhalb von Anführungszeichen zählen.
  final counts = {',': 0, ';': 0, '\t': 0};
  var quoted = false;
  for (var i = 0; i < s.length; i++) {
    final ch = s[i];
    if (ch == '"') quoted = !quoted;
    if (quoted) continue;
    if (ch == '\n' || ch == '\r') break;
    if (counts.containsKey(ch)) counts[ch] = counts[ch]! + 1;
  }
  final best = counts.entries.reduce((a, b) => b.value > a.value ? b : a);
  return best.value == 0 ? ',' : best.key;
}
