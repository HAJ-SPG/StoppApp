import '../domain/domain.dart';
import 'aussen_ziel.dart';

/// Ersatz für Plattformen ohne Widget, Live Activity und Notification (Web).
class Aussen {
  Aussen._();

  static Future<void> anmelden() async {}
  static void abmelden() {}
  static Future<void> starten(StoppDienst dienst) async {}
  static Future<void> fortsetzen(StoppDienst dienst) async {}
  static Future<AussenZiel?> startZiel() async => null;
  static Stream<AussenZiel?> get ziele => const Stream.empty();
}
