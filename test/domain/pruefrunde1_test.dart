import 'package:flutter_test/flutter_test.dart';
import 'package:stoppapp/domain/domain.dart';

import 'hilfen.dart';

/// Fehler aus Prüfrunde 1 (docs/pwa-fortschritt.md, a1 bis a15).
void main() {
  group('Ereignis entfernen, das im heutigen Tageslauf steht', () {
    test('wird archiviert, der Schritt bleibt messbar', () {
      final (s, _, _) = dienst();
      s.tagesSicherstellen();
      expect(s.wirdArchiviert(1), isTrue);
      expect(s.ereignisEntfernen(1).$2, EntfernenErgebnis.archiviert);
      s.starten();
      expect(s.daten.ereignisName(s.daten.laufendeMessung!.ereignisId), 'Aufstehen');
    });
    test('eine ID, auf die noch etwas verweist, wird nicht neu vergeben', () {
      final m = Messung(id: 1, ereignisId: 9, start: um(5, 0), stopp: um(5, 1), tag: freitag);
      final (s, _, _) = dienst(daten: beispielDaten().kopie(messungen: {1: m}));
      expect(s.ereignisAnlegen('Steuer').$2, 10);
    });
  });

  test('gelöschte Kette: eine neue gilt nicht als die alte', () {
    final (s, _, _) = dienst(daten: beispielDaten().kopie(wochenregel: {5: 2}));
    s.tagesSicherstellen();
    s.ketteLoeschen(2);
    final (_, neu) = s.ketteAnlegen('Urlaub', 0);
    s.schrittHinzufuegen(neu, 3);
    expect(s.laeuftHeute(neu), isNull);
    expect(kalenderKette(s.daten, freitag, freitag.plusTage(1)).kette, isNull);
    s.ketteFuerTageSetzen([freitag], neu);
    expect(s.heuteZustand.ketteName, 'Urlaub');
    expect(s.heuteZustand.schritte.map((x) => x.ereignisId), [3]);
  });

  test('Wochenregel und Tageswechsel gelten sofort, wenn heute noch keine Kette hat', () {
    final (s, uhr, _) = dienst(daten: beispielDaten().kopie(wochenregel: {}));
    final a = s.wochenregelSetzen({5: 1});
    expect(s.heuteZustand.modus, HeuteModus.bereit);
    expect(s.rueckgaengig(a), isTrue);
    expect(s.heuteZustand.modus, HeuteModus.keineKette);

    s.wochenregelSetzen({5: 1, 6: 2});
    uhr.stellen(um(1, 0, tag: freitag.plusTage(1)));
    s.tageswechselSetzen(0);
    expect(s.heuteZustand.ketteName, 'Wochenende');
  });

  group('Kette ohne Schritte für heute', () {
    test('bekommt ihre Schritte noch heute, bis zur ersten Messung', () {
      final (s, uhr, _) = dienst(daten: beispielDaten().kopie(wochenregel: {}));
      final (_, k) = s.ketteAnlegen('Neu', 0);
      s.wochenregelSetzen({5: k});
      expect(s.heuteZustand.modus, HeuteModus.keineKette);
      s.schrittHinzufuegen(k, 1);
      s.schrittHinzufuegenNeu(k, 'Tee');
      expect(s.laeuftHeute(k), isNull, reason: 'kein Hinweis „ab morgen“');
      expect(s.heuteZustand.anzahlSchritte, 2);
      s.starten();
      uhr.vor(const Duration(minutes: 1));
      s.stoppen();
      s.schrittHinzufuegen(k, 3);
      expect(s.heuteZustand.anzahlSchritte, 2, reason: 'ab jetzt erst morgen');
      expect(s.laeuftHeute(k), (1, 2));
    });
    test('Überspringen zählt als Fortschritt', () {
      final (s, _, _) = dienst(daten: beispielDaten().kopie(wochenregel: {}));
      final (_, k) = s.ketteAnlegen('Neu', 0);
      s.ketteFuerTageSetzen([freitag], k);
      s.schrittHinzufuegen(k, 1);
      s.schrittHinzufuegen(k, 2);
      s.ueberspringen();
      s.schrittHinzufuegen(k, 3);
      expect(s.heuteZustand.anzahlSchritte, 2);
      expect(s.heuteZustand.naechster, 1);
    });
  });

  test('zurückgestellte Uhr erzeugt keine Überschneidung', () {
    final m = Messung(id: 1, ereignisId: 4, start: um(8, 0), stopp: um(8, 30), tag: freitag);
    final (s, uhr, _) = dienst(daten: beispielDaten().kopie(messungen: {1: m}), jetzt: um(8, 10));
    s.starten();
    uhr.vor(const Duration(minutes: 5));
    s.stoppen();
    final neu = s.daten.messungen[2]!;
    expect(neu.start.isBefore(m.stopp!), isFalse);
    expect(neu.stopp!.isAfter(neu.start), isTrue);
  });

  group('Ende der Sommerzeit', () {
    test('eine bearbeitete Zeit bleibt in ihrer der beiden Stunden ab 02:00', () {
      final bisher = DateTime.utc(2026, 10, 25, 1, 20).toLocal(); // Wien: 02:20 MEZ
      final neu = uhrzeitBearbeiten(const Tag(2026, 10, 24), bisher.hour, 25, 240, bisher);
      expect(neu.difference(bisher), const Duration(minutes: 5));
    });
    test('der Tag springt nicht zurück', () {
      for (final tw in [0, 60, 135, 150, 165, 240]) {
        Tag? vorher;
        for (var i = 0; i < 24 * 12; i++) {
          final t = tagFuer(DateTime.utc(2026, 10, 24, 12).add(Duration(minutes: 5 * i)), tw);
          expect(vorher == null || !t.istVor(vorher), isTrue, reason: 'Tageswechsel $tw');
          vorher = t;
        }
      }
    });
  });

  test('Verlauf pro Woche beginnt nicht vor dem Zeitraum', () {
    const tag = Tag(2027, 1, 2);
    final m = Messung(id: 1, ereignisId: 1, start: um(8, 0, tag: tag), stopp: um(8, 5, tag: tag), tag: tag);
    const f = StatistikFilter(von: Tag(2027, 1, 1), bis: Tag(2027, 12, 31));
    expect(verlauf([m], f).single.tag, f.von);
  });

  test('vergangener Tag: Protokoll nennt die Kette, die gelaufen ist', () {
    final (s, uhr, _) = dienst();
    s.tagesSicherstellen();
    s.wochenregelSetzen({5: 2});
    uhr.stellen(um(9, 0, tag: freitag.plusTage(1)));
    expect(tagesProtokoll(s.daten, freitag, uhr.jetzt()).kette.kette?.name, 'Arbeitstag');
  });

  group('Namen', () {
    test('ohne Steuerzeichen und halbe Emojis, ganze Emojis bleiben', () {
      expect(nameNormal(' a\u0000b\u202e\ud800 '), 'ab');
      expect(nameNormal('\u200b'), '');
      expect(nameNormal('Tee\tkochen 👩‍🍳☕'), 'Tee kochen 👩‍🍳☕');
      final (s, _, _) = dienst();
      s.ereignisAnlegen('x\ud800');
      expect(() => s.ereignisAnlegen('x\ud801'), throwsA(isA<FachFehler>()));
    });
    test('höchstens 100 Zeichen', () {
      final (s, _, _) = dienst();
      expect(() => s.ereignisAnlegen('a' * 101), throwsA(isA<FachFehler>()));
      s.ereignisAnlegen('a' * 100);
    });
  });

  test('neues Ereignis und Messung sind eine Änderung', () {
    final (s, _, _) = dienst();
    s.tagesSicherstellen();
    final vorher = s.daten;
    Aenderung nachtragen(DateTime stopp) => s.mitNeuemEreignis('Yoga',
        (id) => s.messungNachtragen(tag: freitag, ereignisId: id, start: um(6, 0), stopp: stopp));
    expect(() => nachtragen(um(5, 0)), throwsA(isA<FachFehler>()));
    expect(s.daten, same(vorher));
    final a = nachtragen(um(6, 30));
    expect(s.daten.messungen, hasLength(1));
    s.rueckgaengig(a);
    expect(s.daten.ereignisse, vorher.ereignisse);
    expect(s.daten.messungen, isEmpty);
  });
}
