import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/files/file_port.dart';

void main() {
  test(
    'Gewählte Datei lässt sich nach Gebrauch überschreiben, auch bei schreibgeschütztem Puffer',
    () {
      // So liefert die Engine die Bytes auf dem Gerät.
      final readOnly = Uint8List.fromList([1, 2, 3]).asUnmodifiableView();
      final r = pickResultFromChannel([
        {'name': 'export.csv', 'mime': 'text/csv', 'data': readOnly, 'token': 7},
        {'name': 'riesig.pdf', 'data': null},
      ]);
      expect(r.files, hasLength(1));
      expect(r.skipped, ['riesig.pdf']);
      final f = r.files.single;
      expect(f.data, [1, 2, 3]);
      expect(f.token, 7);
      f.data.fillRange(0, f.data.length, 0);
      expect(f.data, [0, 0, 0]);
    },
  );
}
