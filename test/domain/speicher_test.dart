import 'package:flutter_test/flutter_test.dart';
import 'package:stoppapp/domain/domain.dart';

import 'hilfen.dart';

class _WackligerSpeicher extends SpeicherImSpeicher {
  _WackligerSpeicher(super.stand);
  bool kaputt = false;
  final List<(Datenbestand, Datenbestand)> aufrufe = [];

  @override
  Future<void> speichern(Datenbestand alt, Datenbestand neu) async {
    if (kaputt) throw StateError('voll');
    aufrufe.add((alt, neu));
    await super.speichern(alt, neu);
  }
}

void main() {
  test('nach einem Schreibfehler fehlt beim nächsten Versuch nichts', () async {
    final speicher = _WackligerSpeicher(beispielDaten());
    final s = StoppDienst(daten: speicher.stand, uhr: FesteUhr(um(7, 0)), speicher: speicher);
    s.tagesSicherstellen();
    await s.gespeichert;
    final sicher = s.daten;
    var meldungen = 0;
    s.beobachten(() => meldungen++);

    speicher.kaputt = true;
    s.ereignisAnlegen('Lesen');
    await s.gespeichert;
    expect(s.speicherFehler, isNotNull);
    expect(meldungen, 2, reason: 'Änderung und Fehler');

    speicher.kaputt = false;
    s.ereignisAnlegen('Kochen');
    await s.gespeichert;
    expect(s.speicherFehler, isNull);
    expect(speicher.aufrufe.last.$1, same(sicher));
    expect(speicher.stand, same(s.daten));
  });

  test('ein Tipp im Widget bleibt in der Warteschlange, bis er gespeichert ist', () async {
    final speicher = _WackligerSpeicher(beispielDaten())..kaputt = true;
    final s = StoppDienst(daten: speicher.stand, uhr: FesteUhr(um(7, 0)), speicher: speicher);
    final tipp = FernAktion(
        id: 'a', art: FernArt.start, zeitpunkt: um(7, 0).toUtc(), quelle: 'widget', schrittPosition: 0);
    final schlange = FernWarteschlange(s);
    expect(await schlange.abarbeiten([tipp]), isEmpty);
    speicher.kaputt = false;
    s.verwerfen();
    expect(await schlange.abarbeiten([tipp]), {'a'});
    expect(speicher.stand.laufendeMessung, isNull, reason: 'nicht zweimal angewendet');
  });

  test('erneut speichern holt den fehlenden Stand nach', () async {
    final speicher = _WackligerSpeicher(beispielDaten())..kaputt = true;
    final s = StoppDienst(daten: speicher.stand, uhr: FesteUhr(um(7, 0)), speicher: speicher);
    s.ereignisAnlegen('Lesen');
    await s.gespeichert;
    speicher.kaputt = false;
    await s.erneutSpeichern();
    expect(s.speicherFehler, isNull);
    expect(speicher.stand, same(s.daten));
  });
}
