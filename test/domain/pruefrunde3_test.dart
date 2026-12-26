import 'package:flutter_test/flutter_test.dart';
import 'package:stoppapp/domain/domain.dart';

import 'hilfen.dart';

/// Fehler aus Prüfrunde 3. Jeder Test schlug vor der Korrektur fehl.
void main() {
  const samstag = Tag(2026, 11, 7);

  group('schon Gemessenes zählt, wenn heute danach eine Kette bekommt', () {
    (StoppDienst, FesteUhr) gemessen() {
      final (s, u, _) = dienst(daten: beispielDaten().kopie(wochenregel: {}));
      s.einschieben(1);
      u.vor(const Duration(minutes: 5));
      s.stoppen();
      return (s, u);
    }

    test('über die Wochenregel', () {
      final (s, _) = gemessen();
      final a = s.wochenregelSetzen({5: 1});
      expect(s.heuteZustand.naechstesEreignisId, 2);
      expect(s.rueckgaengig(a), isTrue);
      expect(s.daten.messungen.values.single.schrittPosition, isNull);
    });
    test('über eine anfangs leere Kette', () {
      final (s, _) = gemessen();
      final (_, k) = s.ketteAnlegen('Neu', 0);
      s.ketteFuerTageSetzen([freitag], k);
      s.schrittHinzufuegen(k, 1);
      s.schrittHinzufuegen(k, 2);
      expect(s.heuteZustand.naechstesEreignisId, 2);
      s.schrittHinzufuegen(k, 3);
      expect(s.heuteZustand.anzahlSchritte, 3);
    });
  });

  test('„Begonnen vor“ nach zurückgestellter Uhr überschneidet sich nicht', () {
    final m = Messung(id: 1, ereignisId: 4, start: um(8, 0), stopp: um(8, 30), tag: freitag);
    final (s, u, _) = dienst(daten: beispielDaten().kopie(messungen: {1: m}), jetzt: um(7, 50));
    s.starten();
    u.stellen(um(8, 10));
    s.begonnenVor(const Duration(minutes: 5));
    u.stellen(um(8, 40));
    s.stoppen();
    expect(s.daten.messungen[2]!.start.isBefore(m.stopp!), isFalse);
  });

  test('Ausnahme für morgen gilt, auch wenn morgen schon eine Messung hat', () {
    final (s, u, _) = dienst(jetzt: um(1, 0, tag: samstag));
    s.tageswechselSetzen(0);
    s.einschieben(3);
    u.vor(const Duration(minutes: 5));
    s.stoppen();
    s.tageswechselSetzen(240);
    s.ketteFuerTageSetzen([samstag], 1);
    u.stellen(um(8, 0, tag: samstag));
    s.tagesSicherstellen();
    expect(s.heuteZustand.ketteName, 'Arbeitstag');
  });
}
