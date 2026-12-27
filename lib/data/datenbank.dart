import 'package:drift/drift.dart';

part 'datenbank.g.dart';

@DataClassName('EreignisZeile')
class Ereignisse extends Table {
  IntColumn get id => integer()();
  TextColumn get name => text().customConstraint('NOT NULL UNIQUE COLLATE NOCASE')();
  BoolColumn get archiviert => boolean().withDefault(const Constant(false))();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('KetteZeile')
class Ketten extends Table {
  IntColumn get id => integer()();
  TextColumn get name => text().customConstraint('NOT NULL UNIQUE COLLATE NOCASE')();
  IntColumn get farbe => integer()();
  IntColumn get sortierung => integer()();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SchrittZeile')
class Schritte extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get ketteId => integer().references(Ketten, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  IntColumn get ereignisId => integer().references(Ereignisse, #id)();
}

@DataClassName('WochenregelZeile')
class Wochenregel extends Table {
  IntColumn get wochentag => integer()();
  IntColumn get ketteId => integer().nullable()();
  @override
  Set<Column> get primaryKey => {wochentag};
}

@DataClassName('TagesausnahmeZeile')
class Tagesausnahmen extends Table {
  TextColumn get tag => text()();
  IntColumn get ketteId => integer().nullable()();
  @override
  Set<Column> get primaryKey => {tag};
}

@DataClassName('MessungZeile')
class Messungen extends Table {
  IntColumn get id => integer()();
  IntColumn get ereignisId => integer()();

  /// UTC-Millisekunden.
  IntColumn get start => integer()();
  IntColumn get stopp => integer().nullable()();
  TextColumn get tag => text()();
  TextColumn get ketteName => text().nullable()();
  IntColumn get schrittPosition => integer().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('TageslaufZeile')
class Tageslaeufe extends Table {
  TextColumn get tag => text()();
  IntColumn get ketteId => integer().nullable()();
  TextColumn get ketteName => text()();

  /// JSON-Liste von `ereignis_id`.
  TextColumn get schritte => text()();
  IntColumn get naechster => integer().nullable()();
  @override
  Set<Column> get primaryKey => {tag};
}

@DataClassName('UebersprungenZeile')
class Uebersprungen extends Table {
  TextColumn get tag => text()();
  IntColumn get position => integer()();
  @override
  Set<Column> get primaryKey => {tag, position};
}

@DataClassName('EinstellungZeile')
class Einstellungen extends Table {
  TextColumn get schluessel => text()();
  TextColumn get wert => text()();
  @override
  Set<Column> get primaryKey => {schluessel};
}

/// Fortschritt des Abgleichs (ADR 0004): `geraet`, `konto`, `epoche`, `nummer`,
/// `unterwegs`. Leer, solange der Abgleich ausgeschaltet ist.
@DataClassName('AbgleichZeile')
class Abgleich extends Table {
  TextColumn get schluessel => text()();
  TextColumn get wert => text()();
  @override
  Set<Column> get primaryKey => {schluessel};
}

/// Datensätze, die vom zuletzt abgeglichenen Stand abweichen, mit ihrem Inhalt
/// dort als JSON. `null` = gab es dort nicht.
@DataClassName('AbgleichOffenZeile')
class AbgleichOffen extends Table {
  TextColumn get art => text()();
  TextColumn get schluessel => text()();
  TextColumn get basis => text().nullable()();
  @override
  Set<Column> get primaryKey => {art, schluessel};
}

/// Fassung je Datensatz, siehe `AbgleichStand.fassungen`.
@DataClassName('AbgleichFassungZeile')
class AbgleichFassungen extends Table {
  TextColumn get art => text()();
  TextColumn get schluessel => text()();
  IntColumn get fassung => integer()();

  /// Der Server hat sie seit einem Zurücksetzen nicht mehr.
  BoolColumn get fehlt => boolean()();

  /// Fassung einer Löschung, die der Server vergessen hat.
  IntColumn get geloescht => integer().nullable()();
  @override
  Set<Column> get primaryKey => {art, schluessel};
}

@DriftDatabase(tables: [
  Ereignisse,
  Ketten,
  Schritte,
  Wochenregel,
  Tagesausnahmen,
  Messungen,
  Tageslaeufe,
  Uebersprungen,
  Einstellungen,
  Abgleich,
  AbgleichOffen,
  AbgleichFassungen,
])
class StoppDatenbank extends _$StoppDatenbank {
  StoppDatenbank(super.e);

  /// Nur im Browser: beendet den Worker, der allein zu dieser Verbindung gehört.
  /// Bekommt `false`, wenn er das Schließen nicht bestätigt hat.
  void Function(bool sauber)? beenden;

  /// Nur im Browser ohne gemeinsamen Worker: Schreiben beginnt oder ist fertig.
  void Function(bool an)? schreibt;

  Future<void>? _schliessen;

  /// Schließt auch dann, wenn der Worker nicht mehr antwortet.
  Future<void> schliessen() => _schliessen ??= () async {
        var sauber = false;
        try {
          await close().timeout(const Duration(seconds: 2));
          sauber = true;
        } catch (_) {}
        beenden?.call(sauber);
      }();

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          // Bricht das mittendrin ab, beginnt der nächste Start von vorn. Alles muss dann noch einmal gehen.
          await m.createAll();
          await customStatement('CREATE INDEX IF NOT EXISTS messungen_tag ON messungen (tag)');
          // höchstens eine laufende Messung
          await customStatement(
              'CREATE UNIQUE INDEX IF NOT EXISTS messungen_eine_laufende ON messungen ((stopp IS NULL)) WHERE stopp IS NULL');
        },
        onUpgrade: (m, von, bis) async {
          // Nur zusätzliche Tabellen, vorhandene Daten bleiben unberührt.
          if (von < 2) {
            await m.createTable(abgleich);
            await m.createTable(abgleichOffen);
            await m.createTable(abgleichFassungen);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
