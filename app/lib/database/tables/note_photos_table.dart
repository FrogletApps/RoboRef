import 'package:drift/drift.dart';

class NotePhotos extends Table {
  TextColumn get id => text()(); // UUID v4
  TextColumn get noteId => text()();
  TextColumn get sku => text()();
  TextColumn get mimeType => text().withDefault(const Constant('image/jpeg'))();
  BlobColumn get bytes => blob().nullable()();
  IntColumn get sizeBytes => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  BoolColumn get serverExpired => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}
