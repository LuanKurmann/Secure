import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../app.dart';
import '../../core/files/file_port.dart';
import '../../core/vault/vault_files.dart';
import '../../theme/minta_colors.dart';
import '../../theme/minta_icons.dart';
import 'kinds.dart';
import 'vault_nav.dart';
import 'widgets.dart';

/// Entschlüsselte Dateien eines Bildschirms. Wird beim Schließen geleert
/// und überschrieben – Klartexte bleiben nicht länger als nötig im Speicher.
final class DecryptedCache {
  final _done = <String, Uint8List>{};
  final _loading = <String, Future<Uint8List>>{};

  Future<Uint8List> load(BuildContext context, FileRef ref) {
    final hit = _done[ref.id];
    if (hit != null) return Future.value(hit);
    final contents = MintaScope.of(context).lock.contents;
    if (contents == null) return Future.error(StateError('Tresor ist gesperrt.'));
    return _loading[ref.id] ??= contents.files.get(ref).then((b) {
      _done[ref.id] = b;
      _loading.remove(ref.id);
      return b;
    });
  }

  void wipe() {
    for (final b in _done.values) {
      b.fillRange(0, b.length, 0);
    }
    _done.clear();
    _loading.clear();
  }
}

/// Bild aus dem Tresor (entschlüsselt erst beim Anzeigen).
class VaultImage extends StatelessWidget {
  const VaultImage({super.key, required this.file, required this.cache, this.fit = BoxFit.cover});

  final FileRef file;
  final DecryptedCache cache;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    return FutureBuilder<Uint8List>(
      future: cache.load(context, file),
      builder: (context, snap) {
        if (snap.hasError) {
          return ColoredBox(
            color: c.dangerBg,
            child: Center(child: Icon(MintaIcons.imageOff, color: c.dangerText)),
          );
        }
        final data = snap.data;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: data == null
              ? ColoredBox(
                  key: const ValueKey('loading'),
                  color: c.mintTint,
                  child: const Center(
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              : Image.memory(data, key: ValueKey(file.id), fit: fit, gaplessPlayback: true),
        );
      },
    );
  }
}

/// Ein Anhang im Formular: schon im Tresor oder neu (noch nicht gespeichert).
sealed class Attachment {
  const Attachment();
  String get name;
  String get mime;
  int get size;
  bool get isImage => mime.startsWith('image/');
}

final class StoredAttachment extends Attachment {
  const StoredAttachment(this.ref);
  final FileRef ref;
  @override
  String get name => ref.name;
  @override
  String get mime => ref.mime;
  @override
  int get size => ref.size;
}

final class NewAttachment extends Attachment {
  NewAttachment(this.file);
  final PickedFile file;
  @override
  String get name => file.name;
  @override
  String get mime => file.mime;
  @override
  int get size => file.data.length;
  void wipe() => file.data.fillRange(0, file.data.length, 0);
}

/// Vorschau eines Anhangs (Bild) oder ein Symbol.
class AttachmentThumb extends StatelessWidget {
  const AttachmentThumb({super.key, required this.item, required this.cache});

  final Attachment item;
  final DecryptedCache cache;

  @override
  Widget build(BuildContext context) {
    final c = MintaColors.of(context);
    if (item.isImage) {
      return switch (item) {
        StoredAttachment(:final ref) => VaultImage(file: ref, cache: cache),
        NewAttachment(:final file) => Image.memory(
          file.data,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        ),
      };
    }
    return ColoredBox(
      color: c.mintTint,
      child: Center(child: Icon(fileIcon(item.mime), color: c.accentText, size: 28)),
    );
  }
}

IconData fileIcon(String mime) => switch (mime) {
  'application/pdf' => MintaIcons.document,
  _ when mime.startsWith('image/') => MintaIcons.photo,
  _ when mime.startsWith('text/') => MintaIcons.text,
  _ when mime.startsWith('audio/') => MintaIcons.audio,
  _ when mime.startsWith('video/') => MintaIcons.video,
  _ => MintaIcons.file,
};

/// Speichert neue Anhänge verschlüsselt und liefert die Liste in Reihenfolge.
/// Schlägt etwas fehl, werden die bereits geschriebenen neuen Dateien entfernt.
Future<List<FileRef>> storeAttachments(BuildContext context, List<Attachment> items) async {
  final services = MintaScope.of(context);
  final contents = services.lock.contents;
  final stick = services.lock.stick;
  if (contents == null || stick == null) throw StateError('Tresor ist gesperrt.');
  // Genug Platz? (verschlüsselt + aufgefüllt, dazu 1 MiB Reserve für den Index)
  final need = items.whereType<NewAttachment>().fold(
    1 << 20,
    (a, n) => a + VaultFiles.paddedSize(n.size + 8) + 64,
  );
  if (need > 1 << 20) {
    final space = await services.repository.storage.space(stick);
    if (space != null && space.free < need) {
      throw StateError(
        'Auf dem Stick ist nicht genug Platz (${formatBytes(space.free)} frei, '
        '${formatBytes(need)} nötig).',
      );
    }
  }
  final written = <FileRef>[];
  try {
    return [
      for (final a in items)
        switch (a) {
          StoredAttachment(:final ref) => ref,
          NewAttachment(:final file) =>
            await contents.files
                .put(file.name, file.mime, file.data)
                .then((r) => (written..add(r)).last),
        },
    ];
  } on Object {
    await contents.files.remove(written.map((r) => r.id));
    rethrow;
  }
}

/// Unverschlüsselt hinausgeben – erst nach ausdrücklicher Bestätigung.
Future<void> exportPlain(
  BuildContext context, {
  required String name,
  required String mime,
  required Future<Uint8List> Function() bytes,
}) async {
  final ok = await showDialog<bool>(
    context: VaultNav.fullContext(context),
    useRootNavigator: false,
    builder: (context) => AlertDialog(
      title: const Text('Unverschlüsselt exportieren?'),
      content: Text(
        '„$name“ wird ohne Verschlüsselung dort gespeichert, wo du es gleich auswählst '
        '(z. B. Downloads). Wer Zugriff auf diesen Ort hat, kann die Datei lesen.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Abbrechen')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Exportieren')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final services = MintaScope.of(context);
  try {
    final data = await bytes();
    final saved = await services.lock.whileExternal(() => services.files.save(name, mime, data));
    if (context.mounted && saved) showToast(context, 'Exportiert');
  } on Object catch (e) {
    if (context.mounted) showToast(context, 'Export fehlgeschlagen: $e', error: true);
  }
}

/// Dateien vom Handy auswählen (pausiert die Sperre beim Verlassen kurz).
Future<List<NewAttachment>> pickAttachments(BuildContext context, {bool imagesOnly = false}) async {
  final services = MintaScope.of(context);
  try {
    final r = await services.lock.whileExternal(services.files.pick);
    final ok = <NewAttachment>[];
    final rejected = <String>[...r.skipped.map((n) => '$n (zu groß)')];
    for (final f in r.files) {
      if (imagesOnly && !f.mime.startsWith('image/')) {
        rejected.add('${f.name} (kein Bild)');
        f.data.fillRange(0, f.data.length, 0);
      } else {
        ok.add(NewAttachment(f));
      }
    }
    if (rejected.isNotEmpty && context.mounted) {
      showToast(context, 'Übersprungen: ${rejected.join(', ')}', error: true);
    }
    return ok;
  } on Object catch (e) {
    if (context.mounted) showToast(context, 'Auswahl fehlgeschlagen: $e', error: true);
    return const [];
  }
}

/// Kurzinfo: Typ · Größe
String describeAttachment(Attachment a) => formatBytes(a.size);
