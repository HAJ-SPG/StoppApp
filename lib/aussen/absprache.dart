import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

/// Spricht ab, wer die Datenbank benutzt: die App oder der Hintergrund nach
/// einem Tipp im Widget. Beide laufen im selben Prozess, aber in getrennten
/// Isolaten, und halten den ganzen Bestand im Speicher. Arbeiteten sie
/// gleichzeitig, überschriebe einer die Messung des anderen.
///
/// Jede Seite meldet zuerst ihren Namen an und fragt dann die andere. Auf eine
/// Frage kommt sofort `da` und später `fertig`.
class Absprache {
  Absprache._(this._name, this._port);

  static const app = 'stoppapp.haupt';
  static const hintergrund = 'stoppapp.hintergrund';

  /// So lange darf ein lebendes Isolat für `da` brauchen. Danach gilt es als
  /// beendet: Ein Name bleibt angemeldet, wenn sein Isolat ohne Abmelden endet.
  static const geduld = Duration(seconds: 2);
  static const arbeitszeit = Duration(seconds: 10);

  final String _name;
  final ReceivePort _port;

  /// Meldet [name] an. [arbeit] läuft bei jeder Frage, danach folgt `fertig`.
  static Absprache anmelden(String name, Future<void> Function() arbeit) {
    final port = ReceivePort();
    IsolateNameServer.removePortNameMapping(name);
    IsolateNameServer.registerPortWithName(port.sendPort, name);
    port.listen((frage) async {
      if (frage is! SendPort) return;
      frage.send('da');
      try {
        await arbeit();
      } finally {
        frage.send('fertig');
      }
    });
    return Absprache._(name, port);
  }

  void abmelden() {
    // Nur den eigenen Eintrag, nicht den eines Nachfolgers.
    if (IsolateNameServer.lookupPortByName(_name) == _port.sendPort) {
      IsolateNameServer.removePortNameMapping(_name);
    }
    _port.close();
  }

  /// Fragt [name]. `null`, wenn dort niemand lebt, sonst das Ende der Arbeit
  /// (spätestens nach [arbeitszeit]).
  static Future<Future<void> Function()?> fragen(String name) async {
    final ziel = IsolateNameServer.lookupPortByName(name);
    if (ziel == null) return null;
    final da = Completer<bool>();
    final fertig = Completer<void>();
    final antwort = ReceivePort();
    antwort.listen((a) {
      if (!da.isCompleted) da.complete(true);
      if (a == 'fertig' && !fertig.isCompleted) fertig.complete();
    });
    ziel.send(antwort.sendPort);
    final lebt = await da.future.timeout(geduld, onTimeout: () => false);
    if (!lebt) {
      antwort.close();
      return null;
    }
    return () async {
      await fertig.future.timeout(arbeitszeit, onTimeout: () {});
      antwort.close();
    };
  }
}
