import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minta/core/import/csv.dart';
import 'package:minta/core/import/password_import.dart';
import 'package:minta/core/otp/totp.dart';
import 'package:minta/core/vault/entry.dart';

var _n = 0;
String _id() => 'id${_n++}';

ImportPreview _run(String csv, {List<VaultEntry> existing = const []}) =>
    previewCsvImport(Uint8List.fromList(utf8.encode(csv)), existing: existing, newId: _id);

void main() {
  group('CSV', () {
    test('Anführungszeichen, Kommas und Zeilenumbrüche im Feld', () {
      final rows = parseCsv('a,b,c\r\n"x, y","sagt ""hallo""","Zeile 1\nZeile 2"\n\n1,2,3');
      expect(rows, [
        ['a', 'b', 'c'],
        ['x, y', 'sagt "hallo"', 'Zeile 1\nZeile 2'],
        ['1', '2', '3'],
      ]);
    });

    test('Semikolon (Excel deutsch) und BOM', () {
      expect(parseCsv('\uFEFFname;password\nBank;geheim;'), [
        ['name', 'password'],
        ['Bank', 'geheim', ''],
      ]);
    });
  });

  test('Bitwarden mit 2FA, Notiz und Karte', () {
    final p = _run(
      'folder,favorite,type,name,notes,fields,reprompt,login_uri,login_username,login_password,login_totp\n'
      ',,login,Bank,,,0,https://bank.ch,anna,"pw, mit Komma",JBSWY3DPEHPK3PXP\n'
      ',,note,WLAN,Code 1234,,0,,,,\n'
      ',,card,Visa,,,0,,,,\n'
      ',,login,Mail,,,0,"https://mail.ch,https://webmail.ch",anna@mail.ch,x,otpauth://totp/Mail:anna?secret=JBSWY3DPEHPK3PXP\n',
    );
    expect(p.format, 'Bitwarden');
    expect(p.logins, 2);
    expect(p.notes, 1);
    expect(p.skipped, 1);
    expect(p.withOtp, 2);
    final bank = p.entries.firstWhere((e) => e.title == 'Bank');
    expect(bank.password, 'pw, mit Komma');
    expect(bank.username, 'anna');
    expect(TotpConfig.parse(bank.otp).secret, isNotEmpty);
    expect(p.entries.firstWhere((e) => e.title == 'Mail').url, 'https://mail.ch');
    expect(p.entries.firstWhere((e) => e.kind == EntryKind.note).notes, 'Code 1234');
  });

  test('Chrome', () {
    final p = _run('name,url,username,password,note\nbank.ch,https://bank.ch/,anna,geheim,\n');
    expect(p.format, 'Chrome / Google');
    expect(p.entries.single.title, 'bank.ch');
  });

  test('Firefox: Titel aus der Adresse', () {
    final p = _run(
      '"url","username","password","httpRealm","formActionOrigin","guid","timeCreated"\n'
      '"https://www.forum.net","anna","pw","","https://www.forum.net","{x}","1"\n',
    );
    expect(p.format, 'Firefox');
    expect(p.entries.single.title, 'forum.net');
  });

  test('KeePassXC mit unlesbarem 2FA → Notiz', () {
    final p = _run(
      '"Group","Title","Username","Password","URL","Notes","TOTP"\n'
      '"Root","Server","root","pw","","alt","kaputt!!"\n',
    );
    expect(p.format, 'KeePass');
    final e = p.entries.single;
    expect(e.otp, isEmpty);
    expect(e.notes, 'alt\n\n2FA: kaputt!!');
  });

  test('1Password', () {
    final p = _run(
      'Title,Url,Username,Password,OTPAuth,Favorite,Archived,Tags,Notes\nX,x.ch,u,p,,,,,\n',
    );
    expect(p.format, '1Password');
    expect(p.logins, 1);
  });

  test('Doppelte werden übersprungen (in der Datei und schon in Minta)', () {
    final now = DateTime.utc(2026);
    final existing = [
      VaultEntry(
        id: 'e',
        kind: EntryKind.password,
        title: 'Bank',
        username: 'anna',
        password: 'pw',
        url: 'https://www.bank.ch/login',
        created: now,
        updated: now,
      ),
    ];
    final p = _run(
      'name,url,username,password\nBank,bank.ch,Anna,pw\nNeu,neu.ch,a,b\nNeu,neu.ch,a,b\nNeu,neu.ch,a,anders\n',
      existing: existing,
    );
    expect(p.duplicates, 2);
    expect(p.entries.map((e) => e.password), ['b', 'anders']);
  });

  test('Passwörter werden nicht getrimmt, leere Zeilen übersprungen', () {
    final p = _run('name,url,username,password\nA,,u, mit Leerzeichen \n,,,\n');
    expect(p.entries.single.password, ' mit Leerzeichen ');
    expect(p.skipped, 1);
  });

  test('Latin-1 und fehlende Passwort-Spalte', () {
    final bytes = Uint8List.fromList(latin1.encode('name,password\nMüller,pw\n'));
    final p = previewCsvImport(bytes, existing: const [], newId: _id);
    expect(p.entries.single.title, 'Müller');
    expect(() => _run('a,b\n1,2\n'), throwsFormatException);
  });
}
