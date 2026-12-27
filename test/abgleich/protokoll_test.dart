import 'package:flutter_test/flutter_test.dart';
import 'package:stoppapp/abgleich/abgleich_dienst.dart';
import 'package:stoppapp/abgleich/abgleicher.dart';
import 'package:stoppapp/abgleich/protokoll.dart';
import 'package:stoppapp/domain/domain.dart';
import 'package:stoppapp/ui/abgleich_bereich.dart';

void main() {
  Future<Object?> problem(RohAntwort a, {bool senden = false}) async {
    final netz = ServerNetz((_, _) async => a);
    try {
      return senden
          ? await netz.senden(konto: 'k', geraet: 'g', epoche: 'e', nummer: 0, sendung: const Sendung(kennung: 'x', saetze: []))
          : (await netz.holen(seit: 0)).nummer;
    } on AbgleichFehler catch (e) {
      return e.problem;
    }
  }

  test('jede Antwort des Servers wird eingeordnet, eine Anmeldeseite nie für Daten gehalten', () async {
    const gut = '{"konto":"k","epoche":"e","nummer":3,"mehr":false,"zeit":1,"saetze":[]}';
    expect(await problem(const RohAntwort(200, gut)), 3);
    expect(await problem(const RohAntwort(0, '', umgeleitet: true)), AbgleichProblem.anmelden);
    expect(await problem(const RohAntwort(401, '')), AbgleichProblem.anmelden);
    expect(await problem(const RohAntwort(403, '{"fehler":"anmelden"}')), AbgleichProblem.anmelden);
    expect(await problem(const RohAntwort(403, '{"fehler":"herkunft"}')), AbgleichProblem.fehler);
    expect(await problem(const RohAntwort(200, '<html>Anmelden</html>')), AbgleichProblem.fehler);
    expect(await problem(const RohAntwort(200, '{"nummer":"3"}')), AbgleichProblem.fehler);
    expect(await problem(const RohAntwort(503, '{"fehler":"spaeter"}')), AbgleichProblem.spaeter);
    expect(await problem(const RohAntwort(503, '<html>Störung</html>')), AbgleichProblem.fehler);
    expect(await problem(const RohAntwort(429, '')), AbgleichProblem.fehler);
    expect(await problem(const RohAntwort(426, '')), AbgleichProblem.veraltet);
    expect(await problem(const RohAntwort(409, '{"fehler":"stand"}'), senden: true), isNull);
    expect(await problem(const RohAntwort(409, '{"fehler":"konto"}'), senden: true), AbgleichProblem.anderesKonto);
    expect(await problem(const RohAntwort(200, '{"nummer":7}'), senden: true), 7);
    final ohneNetz = ServerNetz((_, _) async => throw StateError('kein Netz'));
    await expectLater(ohneNetz.holen(seit: 0),
        throwsA(isA<AbgleichFehler>().having((e) => e.problem, 'problem', AbgleichProblem.offline)));
  });

  test('angemeldete Geräte holen und abmelden', () async {
    final anfragen = <(String, String?)>[];
    var antwort = const RohAntwort(200, '{"geraete":[{"kennung":"a1","name":"Handy","angelegt":4,"zuletzt":5,"dieses":true}]}');
    final netz = ServerNetz((pfad, inhalt) async {
      anfragen.add((pfad, inhalt));
      return antwort;
    });
    final g = (await netz.geraete()).single;
    expect((g.kennung, g.name, g.zuletzt.millisecondsSinceEpoch, g.dieses), ('a1', 'Handy', 5, true));
    antwort = const RohAntwort(200, '{"abgemeldet":true}');
    await netz.abmelden('a1');
    await netz.ueberallAbmelden();
    expect(anfragen, [
      ('api/geraete', null),
      ('api/abmelden', '{"kennung":"a1"}'),
      ('api/abmelden', '{"alle":true}'),
    ]);
    antwort = const RohAntwort(200, '{"geraete":[{}]}');
    await expectLater(netz.geraete(), throwsA(isA<AbgleichFehler>()));
  });

  test('Zustand in Worten', () {
    final jetzt = DateTime(2026, 11, 6, 12);
    String text(AbgleichZustand z, {bool offen = false}) => abgleichText(z, offen: offen, jetzt: jetzt);
    final vor5 = jetzt.subtract(const Duration(minutes: 5));
    expect(text(const AbgleichZustand()), 'Wird abgeglichen …');
    expect(text(AbgleichZustand(zuletzt: vor5)), 'Abgeglichen: vor 5 Min.');
    expect(text(AbgleichZustand(zuletzt: vor5, problem: AbgleichProblem.offline), offen: true),
        allOf(startsWith('Offline.'), contains('auf diesem Gerät gespeichert'), endsWith('vor 5 Min.')));
    expect(vorWieLange(const Duration(hours: 30)), 'vor 1 Tag');
  });
}
