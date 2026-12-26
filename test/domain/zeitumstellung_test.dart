import 'package:flutter_test/flutter_test.dart';
import 'package:stoppapp/domain/domain.dart';

// Aussagekräftig mit TZ=Europe/Vienna (so läuft die CI). In UTC ohne Umstellung
// gelten dieselben Erwartungen.
void main() {
  test('Uhrzeit bleibt am Tag der Zeitumstellung die Uhrzeit', () {
    // 29. März 2026: 02:00 → 03:00. Tageswechsel 00:00 liegt davor.
    for (final tag in const [Tag(2026, 3, 29), Tag(2026, 10, 25)]) {
      final m = Messung(
        id: 1,
        ereignisId: 1,
        start: DateTime(tag.jahr, tag.monat, tag.tagImMonat, 7),
        stopp: DateTime(tag.jahr, tag.monat, tag.tagImMonat, 7, 10),
        tag: tag,
      );
      expect(uhrzeiten([m], 0).punkte.single.minutenSeitTageswechsel, 7 * 60);
      expect(uhrzeiten([m], 0).durchschnitt, 7 * 60);
    }
  });

  test('Dauer über die Umstellung zählt verstrichene Zeit', () {
    final start = DateTime.utc(2026, 3, 29, 0, 30);
    final m = Messung(
        id: 1, ereignisId: 1, start: start, stopp: start.add(const Duration(hours: 1)), tag: const Tag(2026, 3, 28));
    expect(m.dauer(start), const Duration(hours: 1));
  });

  test('ein Tag mit Umstellung beginnt und endet um 04:00', () {
    final b = tagesBeginn(const Tag(2026, 10, 24), 240);
    final e = tagesEnde(const Tag(2026, 10, 24), 240);
    expect((b.hour, e.hour, e.day), (4, 4, 25));
  });

  group('Uhrzeit einer Messung bearbeiten', () {
    const tag = Tag(2026, 11, 6);
    test('normal: vor dem Tageswechsel ist der Folgetag gemeint', () {
      expect(uhrzeitBearbeiten(tag, 1, 30, 240, null), DateTime(2026, 11, 7, 1, 30));
      expect(uhrzeitBearbeiten(tag, 9, 0, 240, DateTime(2026, 11, 6, 8)), DateTime(2026, 11, 6, 9));
    });
    test('Stopp nach dem Tageswechsel (03:50–04:10) bleibt am selben Datum', () {
      expect(uhrzeitBearbeiten(tag, 4, 15, 240, DateTime(2026, 11, 7, 4, 10)), DateTime(2026, 11, 7, 4, 15));
      expect(uhrzeitBearbeiten(tag, 3, 58, 240, DateTime(2026, 11, 7, 4, 10)), DateTime(2026, 11, 7, 3, 58));
    });
  });
}
