import 'package:flutter/services.dart';

/// Eine vom Handy ausgewählte Datei (Klartext, nur im Speicher).
final class PickedFile {
  const PickedFile({required this.name, required this.mime, required this.data});

  final String name;
  final String mime;
  final Uint8List data;
}

/// Datei hereinholen bzw. unverschlüsselt hinausgeben – bewusst nur über
/// die Android-Dateiauswahl, die der Mensch selbst bedient.
abstract interface class FilePort {
  /// Leere Liste bei Abbruch. Zu große Dateien werden übersprungen
  /// und in [PickResult.skipped] genannt.
  Future<PickResult> pick();

  /// `true`, wenn gespeichert; `false` bei Abbruch.
  Future<bool> save(String name, String mime, Uint8List data);
}

final class PickResult {
  const PickResult(this.files, [this.skipped = const []]);

  final List<PickedFile> files;
  final List<String> skipped;
}

/// Android: `ACTION_OPEN_DOCUMENT` / `ACTION_CREATE_DOCUMENT` (MainActivity.kt).
final class AndroidFilePort implements FilePort {
  static const _channel = MethodChannel('minta/files');

  @override
  Future<PickResult> pick() async {
    final list = await _channel.invokeListMethod<Map<Object?, Object?>>('pick') ?? const [];
    final files = <PickedFile>[];
    final skipped = <String>[];
    for (final m in list) {
      final name = m['name'] as String? ?? 'Datei';
      final data = m['data'] as Uint8List?;
      if (data == null) {
        skipped.add(name);
      } else {
        files.add(
          PickedFile(
            name: name,
            mime: m['mime'] as String? ?? 'application/octet-stream',
            data: data,
          ),
        );
      }
    }
    return PickResult(files, skipped);
  }

  @override
  Future<bool> save(String name, String mime, Uint8List data) async =>
      await _channel.invokeMethod<bool>('save', {'name': name, 'mime': mime, 'data': data}) ??
      false;
}

/// Für Tests und die Simulation.
final class FakeFilePort implements FilePort {
  final toPick = <PickedFile>[];
  final saved = <PickedFile>[];

  @override
  Future<PickResult> pick() async {
    final out = [...toPick];
    toPick.clear();
    return PickResult(out);
  }

  @override
  Future<bool> save(String name, String mime, Uint8List data) async {
    saved.add(PickedFile(name: name, mime: mime, data: Uint8List.fromList(data)));
    return true;
  }
}
