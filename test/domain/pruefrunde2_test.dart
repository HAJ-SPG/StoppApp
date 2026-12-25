import 'package:flutter_test/flutter_test.dart';
import 'package:stoppapp/domain/domain.dart';

import 'hilfen.dart';

const samstag = Tag(2026, 11, 7);

/// Fehler aus Prüfrunde 2. Jeder Test schlug vor der Korrektur fehl.
void main() {
  test('„Danach“ nennt nach „Nächstes wählen“ den ersten offenen Schritt', () {
    final d = beispielDaten();
    final (s, uhr, _) =
        dienst(daten: d.kopie(ketten: {...d.ketten, 1: d.ketten[1]!.kopie(schritte: [1, 2, 3, 4])}));
    s.naechstesWaehlen(2);
    final angekuendigt = s.heuteZustand.danachEreignisId;
    s.starten();
    uhr.vor(const Duration(minutes: 5));
    s.stoppen();
    expect(angekuendigt, 1);
    expect(s.heuteZustand.naechstesEreignisId, 1);
  });

  group('Tageswechsel verstellt und zurückgestellt', () {
    test('eine Ausnahme für morgen gilt trotzdem', () {
      final (s, uhr, _) = dienst(jetzt: um(1, 0, tag: samstag));
      s.tagesSicherstellen();
      s.tageswechselSetzen(0);
      s.tageswechselSetzen(240);
      s.ketteFuerTageSetzen([samstag], 1);
      uhr.stellen(um(8, 0, tag: samstag));
      s.tagesSicherstellen();
      expect(s.heuteZustand.ketteName, 'Arbeitstag');
    });

    test('ein neuer Schritt kommt morgen an', () {
      final (s, uhr, _) = dienst(jetzt: um(1, 0, tag: samstag));
      s.tageswechselSetzen(0);
      s.tageswechselSetzen(240);
      s.schrittHinzufuegen(2, 1);
      final erwartet = s.daten.ketten[2]!.schritte.length;
      uhr.stellen(um(8, 0, tag: samstag));
      s.tagesSicherstellen();
      expect(s.heuteZustand.anzahlSchritte, erwartet);
    });
  });

  test('Ø-Start springt nach geändertem Tageswechsel nicht über Mitternacht', () {
    const so = Tag(2026, 11, 8);
    final ms = [
      Messung(id: 1, ereignisId: 1, start: um(1, 0), stopp: um(1, 5), tag: freitag),
      Messung(id: 2, ereignisId: 1, start: um(1, 0, tag: so), stopp: um(1, 5, tag: so), tag: samstag),
    ];
    expect(uhrzeitAusMinuten(uhrzeiten(ms, 240).durchschnitt!, 240), '01:00');
  });

  group('Uhr zurückgestellt: Stopp endet spätestens am Start der nächsten Messung', () {
    final m = Messung(id: 1, ereignisId: 4, start: um(8, 0), stopp: um(8, 30), tag: freitag);
    test('stoppen', () {
      final (s, uhr, _) = dienst(daten: beispielDaten().kopie(messungen: {1: m}), jetzt: um(7, 50));
      s.starten();
      uhr.stellen(um(8, 10));
      s.stoppen();
      expect(s.daten.messungen[2]!.stopp!.isAtSameMomentAs(m.start), isTrue);
    });
    test('gestoppt vor', () {
      final (s, uhr, _) = dienst(daten: beispielDaten().kopie(messungen: {1: m}), jetzt: um(7, 50));
      s.starten();
      uhr.stellen(um(8, 10));
      s.gestopptVor(const Duration(minutes: 5));
      expect(s.daten.messungen[2]!.stopp!.isAtSameMomentAs(m.start), isTrue);
    });
  });

  test('„Wochenregel verwenden“ lässt heute in Ruhe, wenn heute keine Ausnahme hat', () {
    final (s, _, _) = dienst();
    s.ueberspringen();
    s.wochenregelSetzen({5: 2});
    s.ketteFuerTageSetzen([samstag], 1);
    s.wochenregelVerwenden([freitag, samstag]);
    expect(s.daten.tageslaeufe[freitag]!.ketteName, 'Arbeitstag');
    expect(s.daten.tageslaeufe[freitag]!.uebersprungen, isNotEmpty);
  });

  test('Duplizieren bleibt bei höchstens 100 Zeichen und eindeutig', () {
    final (s, _, _) = dienst();
    final (_, k) = s.ketteAnlegen('😀' * 100, 0);
    final (_, k2) = s.ketteDuplizieren(k);
    final (_, k3) = s.ketteDuplizieren(k);
    expect(s.daten.ketten[k2]!.name.runes.length, 100);
    expect(s.daten.ketten[k3]!.name.runes.length, 100);
    expect(s.daten.ketten[k2]!.name, endsWith('😀 (Kopie)'));
    expect(s.daten.ketten[k3]!.name, endsWith('😀 (Kopie 2)'));
  });

  test('Start im Widget vor einer schon gemessenen Zeit wird verworfen', () {
    final m = Messung(id: 1, ereignisId: 4, start: um(6, 30), stopp: um(6, 40), tag: freitag);
    final (s, _, _) = dienst(daten: beispielDaten().kopie(messungen: {1: m}));
    final angewendet = s.fernAusfuehren(FernAktion(
        id: 'x', art: FernArt.start, zeitpunkt: um(6, 20).toUtc(), quelle: 'widget', schrittPosition: 0));
    expect(angewendet, isFalse);
    expect(s.daten.laufendeMessung, isNull);
  });

  test('Bearbeiten mit unbekanntem Ereignis scheitert', () {
    final m = Messung(id: 1, ereignisId: 4, start: um(6, 30), stopp: um(6, 40), tag: freitag);
    final (s, _, _) = dienst(daten: beispielDaten().kopie(messungen: {1: m}));
    expect(() => s.messungBearbeiten(id: 1, ereignisId: 99, start: m.start, stopp: m.stopp!),
        throwsA(isA<FachFehler>()));
  });

  group('Kettenwechsel am selben Tag', () {
    Datenbestand daten() {
      final d = beispielDaten();
      return d.kopie(ketten: {
        1: d.ketten[1]!.kopie(schritte: [1, 2]),
        2: d.ketten[2]!.kopie(schritte: [3, 2, 4]),
      });
    }

    test('nur wirklich Gemessenes gilt als erledigt', () {
      final (s, uhr, _) = dienst(daten: daten());
      s.starten();
      uhr.vor(const Duration(minutes: 1));
      s.stoppen();
      s.starten();
      final a = s.ketteFuerTageSetzen([freitag], 2);
      uhr.vor(const Duration(minutes: 1));
      expect(s.heuteZustand.laufend!.schrittPosition, 1);
      expect(s.rueckgaengig(a), isTrue);
      expect(s.heuteZustand.erledigt, 1);
      s.ketteFuerTageSetzen([freitag], 2);
      s.stoppen();
      expect(s.heuteZustand.erledigt, 1);
      expect(s.heuteZustand.naechstesEreignisId, 3);
    });

    test('zurück zur ersten Kette: der Fortschritt ist wieder da', () {
      final (s, uhr, _) = dienst(daten: daten());
      s.starten();
      uhr.vor(const Duration(minutes: 1));
      s.stoppen();
      s.ketteFuerTageSetzen([freitag], 2);
      s.ketteFuerTageSetzen([freitag], 1);
      expect(s.heuteZustand.naechstesEreignisId, 2);
      expect(s.heuteZustand.erledigt, 1);
    });
  });

  test('Namen nur aus unsichtbaren Zeichen gibt es nicht, zusammengesetzte Emojis schon', () {
    expect(nameNormal('\u200e\u00ad\u200d'), isEmpty);
    expect(nameNormal('👨‍👩‍👧'), '👨‍👩‍👧');
  });
}
