import 'package:sqflite/sqflite.dart';

typedef Row = Map<String, Object?>;

class Visits {
  final Database db;
  Visits(this.db);
  static Future<Visits> open(DatabaseFactory factory, String path) async {
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onUpgrade: (db, oldVersion, newVersion) async {
          await db.execute('ALTER TABLE visits ADD COLUMN photo TEXT');
        },
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE visits(id INTEGER PRIMARY KEY AUTOINCREMENT, shop TEXT NOT NULL, outcome TEXT NOT NULL, note TEXT NOT NULL, time INTEGER NOT NULL, photo TEXT, synced INTEGER NOT NULL DEFAULT 0)',
          );
          await db.execute(
            'CREATE TABLE receipts(id INTEGER PRIMARY KEY, payload TEXT NOT NULL)',
          );
        },
      ),
    );
    return Visits(db);
  }

  Future<int> save(
    String shop,
    String outcome,
    String note,
    DateTime time, {
    String? photo,
  }) => db.insert('visits', {
    'shop': shop,
    'photo': photo,
    'outcome': outcome,
    'note': note,
    'time': time.millisecondsSinceEpoch,
  });
  Future<List<Row>> today(DateTime now) => db.query(
    'visits',
    where: 'time >= ? AND time < ?',
    whereArgs: [
      DateTime(now.year, now.month, now.day).millisecondsSinceEpoch,
      DateTime(now.year, now.month, now.day + 1).millisecondsSinceEpoch,
    ],
    orderBy: 'time DESC,id DESC',
  );
  // Re-read the queue if another save arrives while a batch is in flight.
  bool _running = false, _again = false;
  Future<void> sync(Future<void> Function(Row) send) async {
    _again = true;
    if (_running) return;
    _running = true;
    try {
      do {
        _again = false;
        for (final visit in await db.query(
          'visits',
          where: 'synced=0',
          orderBy: 'id',
        )) {
          try {
            await send(visit);
          } on Exception {
            break;
          }
          await db.update(
            'visits',
            {'synced': 1},
            where: 'id=?',
            whereArgs: [visit['id']],
          );
        }
      } while (_again);
    } finally {
      _running = false;
    }
  }
}
