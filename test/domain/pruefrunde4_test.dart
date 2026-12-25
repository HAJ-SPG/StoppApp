import 'package:flutter_test/flutter_test.dart';
import 'package:stoppapp/domain/domain.dart';

import 'hilfen.dart';

/// Fehler aus Prüfrunde 4. Jeder Test schlug vor der Korrektur fehl.
void main() {
  const samstag = Tag(2026, 11, 7);

  group('„Begonnen vor“ über den Tageswechsel zählt zum neuen Starttag', () {
    test('nach vorne: Messung und Schritt gehören zu heute', () {
      final (s, u, _) = dienst(
          daten: beispielDaten().kopie(wochenregel: {5: 1, 6: 1}), jetzt: um(3, 50, tag: samstag));
      s.starten();
      final ereignis = s.daten.laufendeMessung!.ereignisId;
      u.stellen(um(7, 0, tag: samstag));
      s.begonnenVor(const Duration(minutes: 5));
      final m = s.daten.laufendeMessung!;
      expect(m.tag, samstag);
      expect(s.heuteZustand.schritte[m.schrittPosition!].ereignisId, ereignis);
      expect(s.heuteZustand.schritte[m.schrittPosition!].status, SchrittStatus.laeuft);
    });
    test('zurück: Messung gehört zu gestern', () {
      final (s, u, _) = dienst(jetzt: um(4, 2, tag: samstag));
      s.einschieben(3);
      u.stellen(um(4, 7, tag: samstag));
      final a = s.begonnenVor(const Duration(minutes: 10));
      expect(s.daten.laufendeMessung!.tag, freitag);
      expect(s.rueckgaengig(a), isTrue);
      expect(s.daten.laufendeMessung!.tag, samstag);
    });
  });

  test('anfangs leere Kette wächst nach dem Einschieben nicht mehr mit', () {
    final (s, u, _) = dienst(daten: beispielDaten().kopie(wochenregel: {}));
    final (_, k) = s.ketteAnlegen('Neu', 0);
    s.ketteFuerTageSetzen([freitag], k);
    s.schrittHinzufuegen(k, 1);
    s.einschieben(1);
    u.vor(const Duration(minutes: 5));
    s.stoppen();
    s.schrittHinzufuegen(k, 2);
    expect(s.heuteZustand.erledigt, 0);
    expect(s.heuteZustand.naechstesEreignisId, 1);
  });

  test('anfangs leere Kette wächst auch nach einer Nachtragung nicht mehr mit', () {
    final (s, _, _) = dienst(daten: beispielDaten().kopie(wochenregel: {}));
    final (_, k) = s.ketteAnlegen('Neu', 0);
    s.ketteFuerTageSetzen([freitag], k);
    s.schrittHinzufuegen(k, 1);
    s.messungNachtragen(tag: freitag, ereignisId: 2, start: um(5, 0), stopp: um(5, 10));
    s.schrittHinzufuegen(k, 2);
    expect(s.heuteZustand.schritte.length, 1);
  });
}
