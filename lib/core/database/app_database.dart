import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

enum PartyType { customer, supplier }

enum EntryDirection { credit, debit } // credit = له, debit = عليه

class Parties extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get phone => text().nullable()();
  TextColumn get type => textEnum<PartyType>()();
  TextColumn get currency => text().withDefault(const Constant('YER'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@TableIndex(name: 'idx_entries_party_date', columns: {#partyId, #entryDate})
class Entries extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get partyId =>
      integer().references(Parties, #id, onDelete: KeyAction.restrict)();
  IntColumn get amountMinor => integer()();
  TextColumn get direction => textEnum<EntryDirection>()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get entryDate => dateTime().withDefault(currentDateAndTime)();
}

class PartyBalance {
  final int partyId;
  final String name;
  final String currency;
  final int creditTotalMinor;
  final int debitTotalMinor;
  final int balanceMinor;

  PartyBalance({
    required this.partyId,
    required this.name,
    required this.currency,
    required this.creditTotalMinor,
    required this.debitTotalMinor,
    required this.balanceMinor,
  });
}

@DriftDatabase(tables: [Parties, Entries])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  Future<int> insertParty({
    required String name,
    String? phone,
    PartyType type = PartyType.customer,
    String currency = 'YER',
  }) {
    return into(parties).insert(
      PartiesCompanion.insert(
        name: name.trim(),
        phone: Value(phone?.trim()),
        type: type,
        currency: Value(currency),
      ),
    );
  }

  Future<int> insertEntry({
    required int partyId,
    required int amountMinor,
    required EntryDirection direction,
    String? note,
    DateTime? entryDate,
  }) {
    return into(entries).insert(
      EntriesCompanion.insert(
        partyId: partyId,
        amountMinor: amountMinor.abs(),
        direction: direction,
        note: Value(note?.trim()),
        entryDate: Value(entryDate ?? DateTime.now()),
      ),
    );
  }

  Future<PartyBalance> getPartyBalance(int partyId) async {
    final party = await (select(parties)..where((p) => p.id.equals(partyId)))
        .getSingle();

    final rows =
        await (select(entries)..where((e) => e.partyId.equals(partyId))).get();

    int credit = 0;
    int debit = 0;

    for (final row in rows) {
      if (row.direction == EntryDirection.credit) {
        credit += row.amountMinor;
      } else {
        debit += row.amountMinor;
      }
    }

    return PartyBalance(
      partyId: party.id,
      name: party.name,
      currency: party.currency,
      creditTotalMinor: credit,
      debitTotalMinor: debit,
      balanceMinor: credit - debit,
    );
  }

  Stream<List<PartyBalance>> watchAllPartyBalances() {
    final creditSum = entries.amountMinor.sum(
      filter: entries.direction.equals(EntryDirection.credit.name),
    );
    final debitSum = entries.amountMinor.sum(
      filter: entries.direction.equals(EntryDirection.debit.name),
    );

    final query = select(parties).join([
      leftOuterJoin(entries, entries.partyId.equalsExp(parties.id)),
    ])
      ..addColumns([creditSum, debitSum])
      ..groupBy([parties.id])
      ..orderBy([OrderingTerm.asc(parties.name)]);

    return query.watch().map((rows) {
      return rows.map((row) {
        final party = row.readTable(parties);
        final credit = row.read(creditSum) ?? 0;
        final debit = row.read(debitSum) ?? 0;

        return PartyBalance(
          partyId: party.id,
          name: party.name,
          currency: party.currency,
          creditTotalMinor: credit,
          debitTotalMinor: debit,
          balanceMinor: credit - debit,
        );
      }).toList();
    });
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'ledger_book.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
