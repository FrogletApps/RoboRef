import 'package:drift/drift.dart';

class RefereeNames extends Table {
  /// Stable UUID identifying the referee's device (matches IncidentNotes.deviceId
  /// and NoteEditEntry.editedByDeviceId).
  TextColumn get deviceId => text()();

  /// Latest known display name for this referee UUID.
  TextColumn get refereeName => text()();

  /// Millisecond timestamp of when this name was recorded/observed.
  IntColumn get updatedAt => integer()();

  /// True when sourced from an authoritative channel (local settings or
  /// server share session participants), false when inferred from historical
  /// notes or edit history snapshots.
  BoolColumn get isAuthoritative => boolean().withDefault(const Constant(false))();

  /// Share session join timestamp (milliseconds since epoch) when known,
  /// used to keep duplicate-name numbering stable offline and across devices.
  IntColumn get joinedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {deviceId};
}
