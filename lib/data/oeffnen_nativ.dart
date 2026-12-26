import 'package:drift_flutter/drift_flutter.dart';

import 'datenbank.dart';

/// Öffnet die Datenbank unter Android und iOS, in der App und im Hintergrund.
/// Schreibt gerade die andere Seite, wartet SQLite kurz, statt zu scheitern.
StoppDatenbank nativOeffnen() => StoppDatenbank(driftDatabase(name: 'stoppapp', native: nativeOptionen));

const nativeOptionen = DriftNativeOptions(setup: _einrichten);

// Läuft in einem eigenen Isolat, deshalb keine Closure.
void _einrichten(dynamic db) => db.execute('PRAGMA busy_timeout = 5000');

