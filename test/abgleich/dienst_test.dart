import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stoppapp/abgleich/abgleich_dienst.dart';
import 'package:stoppapp/abgleich/abgleicher.dart';
import 'package:stoppapp/domain/domain.dart';

import '../domain/hilfen.dart';
import 'testserver.dart';

class _Haengt implements AbgleichNetz {
  int gesendet = 0;
  final antwort = Completer<Abholung>();
  @override
  Future<Abholung> holen({required int seit}) => antwort.future;
  @override
  Future<int?> senden(
      {required String konto,
      required String geraet,
      required String epoche,
      required int nummer,
      required Sendung sendung}) async {
    gesendet++;
    return nummer + sendung.saetze.length;
  }
}

void main() {
  test('Änderungen gehen von selbst hinaus, offline wartet er und holt es nach', () {
    fakeAsync((zeit) {
      final server = TestServer();
      final d = StoppDienst(daten: abgleichEinschalten(beispielDaten()), uhr: FesteUhr(um(7, 0)))..tagesSicherstellen();
      final netz = TestNetz(server);
      final a = AbgleichDienst(dienst: d, netz: netz);
      zeit.elapse(const Duration(seconds: 1));
      expect(a.offeneAenderungen, isFalse);
      expect(a.zustand.problem, isNull);
      final n = server.nummer;
      expect(n, greaterThan(0));

      d.starten();
      expect(a.offeneAenderungen, isTrue);
      zeit.elapse(const Duration(seconds: 2));
      expect(server.nummer, greaterThan(n));

      netz.offline = true;
      final m = server.nummer;
      d.verwerfen();
      zeit.elapse(const Duration(seconds: 5));
      expect(a.zustand.problem, AbgleichProblem.offline);
      expect(server.nummer, m);
      expect(d.daten.messungen, isEmpty);
      netz.offline = false;
      a.wiederDa();
      zeit.elapse(const Duration(seconds: 1));
      expect(a.zustand.problem, isNull);
      expect(a.offeneAenderungen, isFalse);
      a.beenden();
      expect(zeit.pendingTimers, isEmpty);
    });
  });

  test('ein hängender Abgleich blockiert Start und Stopp nicht, geschlossen sendet er nichts mehr', () async {
    final uhr = FesteUhr(um(7, 0));
    final d = StoppDienst(daten: abgleichEinschalten(beispielDaten()), uhr: uhr)..tagesSicherstellen();
    final netz = _Haengt();
    final a = AbgleichDienst(dienst: d, netz: netz);
    d.starten();
    uhr.vor(const Duration(minutes: 1));
    d.stoppen();
    expect(d.daten.messungen, hasLength(1));
    d.schliessen();
    a.beenden();
    netz.antwort.complete(const Abholung(konto: 'k', epoche: 'e', nummer: 0, saetze: [], mehr: false));
    await a.jetzt().timeout(const Duration(seconds: 5));
    expect(netz.gesendet, 0);
  });

  test('während eines Abgleichs Geändertes geht danach hinaus', () async {
    final server = TestServer();
    final d = StoppDienst(daten: abgleichEinschalten(beispielDaten()), uhr: FesteUhr(um(7, 0)))..tagesSicherstellen();
    final a = AbgleichDienst(dienst: d, netz: TestNetz(server));
    d.starten();
    await a.jetzt();
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(a.offeneAenderungen, isFalse);
    a.beenden();
  });
}
