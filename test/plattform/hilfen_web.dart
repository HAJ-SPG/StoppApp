import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:stoppapp/abgleich/abgleicher.dart';
import 'package:stoppapp/data/datenbank.dart';
import 'package:stoppapp/plattform/umgebung.dart';

/// Sperre, die mehrere „Tabs“ im selben Test teilen.
class GemeinsameSperre {
  FalscheSperre? halter;
  final List<(FalscheSperre, Completer<void>)> schlange = [];

  void weiter() {
    if (halter != null || schlange.isEmpty) return;
    final (s, c) = schlange.removeAt(0);
    halter = s;
    c.complete();
  }
}

class FalscheSperre implements TabSperre {
  FalscheSperre(this.gemeinsam);
  final GemeinsameSperre gemeinsam;
  Future<void> Function() anfrage = () async {};
  void Function() verlust = () {};

  /// Ein eingefrorener Tab antwortet nicht auf Anfragen.
  bool eingefroren = false;

  @override
  set beiAnfrage(Future<void> Function() f) => anfrage = f;
  @override
  set beiVerlust(void Function() f) => verlust = f;

  @override
  Future<bool> versuchen() async {
    if (gemeinsam.halter != null) return false;
    gemeinsam.halter = this;
    return true;
  }

  @override
  Future<void> warten() {
    final c = Completer<void>();
    gemeinsam.schlange.removeWhere((e) => e.$1 == this);
    gemeinsam.schlange.add((this, c));
    gemeinsam.weiter();
    return c.future;
  }

  @override
  Future<void> uebernehmen() async {
    gemeinsam.schlange.removeWhere((e) => e.$1 == this);
    final alt = gemeinsam.halter;
    if (alt != null && !alt.eingefroren) {
      await alt.anfrage();
      gemeinsam.halter = null;
    } else if (alt != null) {
      gemeinsam.halter = this;
      alt.verlust();
      return;
    }
    gemeinsam.halter = this;
  }

  @override
  void freigeben() {
    if (gemeinsam.halter == this) gemeinsam.halter = null;
    gemeinsam.weiter();
  }
}

class FalscheUmgebung implements WebUmgebung {
  FalscheUmgebung(this.oeffnen, {GemeinsameSperre? gemeinsam, this.dauerhaft = true})
      : sperre = FalscheSperre(gemeinsam ?? GemeinsameSperre());

  factory FalscheUmgebung.leer() => FalscheUmgebung(() => StoppDatenbank(NativeDatabase.memory()));

  final StoppDatenbank Function() oeffnen;
  final bool dauerhaft;
  int geladen = 0;
  int installiert = 0;
  int dauerhaftGefragt = 0;

  @override
  final FalscheSperre sperre;
  @override
  final ValueNotifier<InstallWeg> installWeg = ValueNotifier(InstallWeg.rechner);
  @override
  final ValueNotifier<bool> neueVersion = ValueNotifier(false);
  @override
  final ValueNotifier<EdgeInsets> sichereRaender = ValueNotifier(EdgeInsets.zero);

  @override
  AbgleichNetz? abgleichNetz;
  @override
  GeraeteNetz? geraeteNetz;
  void Function()? wiederDa;
  int angemeldet = 0;
  @override
  set beiWiederDa(void Function()? f) => wiederDa = f;
  @override
  bool get sichtbar => true;
  @override
  void anmelden() => angemeldet++;

  @override
  Future<GeoeffneteDatenbank> datenbankOeffnen() async => GeoeffneteDatenbank(oeffnen(), dauerhaft: dauerhaft);
  @override
  void oeffnenAbbrechen() {}
  @override
  Future<void> dauerhaftAnfragen() async => dauerhaftGefragt++;
  @override
  Future<void> installieren() async => installiert++;
  @override
  void neueVersionLaden() => geladen++;
}
