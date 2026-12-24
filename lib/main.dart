import 'package:flutter/material.dart';
import 'core/database/app_database.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = AppDatabase();
  runApp(LedgerApp(db: db));
}

class LedgerApp extends StatelessWidget {
  final AppDatabase db;
  const LedgerApp({super.key, required this.db});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'دفتر الحسابات',
      theme: ThemeData(
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: LedgerHomePage(db: db),
      ),
    );
  }
}

class LedgerHomePage extends StatelessWidget {
  final AppDatabase db;
  const LedgerHomePage({super.key, required this.db});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('دفتر الحسابات'),
        actions: [
          IconButton(
            tooltip: 'إضافة عميل',
            icon: const Icon(Icons.person_add),
            onPressed: () => _showAddPartyDialog(context),
          ),
        ],
      ),
      body: StreamBuilder<List<PartyBalance>>(
        stream: db.watchAllPartyBalances(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snapshot.data ?? [];
          if (items.isEmpty) {
            return const Center(
              child: Text('لا يوجد عملاء بعد. اضغط على أيقونة الإضافة بالأسفل.'),
            );
          }

          int totalCredit = 0;
          int totalDebit = 0;
          for (final item in items) {
            totalCredit += item.creditTotalMinor;
            totalDebit += item.debitTotalMinor;
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _SummaryTile(label: 'إجمالي له', value: totalCredit, color: Colors.green),
                        _SummaryTile(label: 'إجمالي عليه', value: totalDebit, color: Colors.red),
                        _SummaryTile(label: 'الصافي', value: totalCredit - totalDebit, color: Colors.blueGrey),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final item = items[i];
                    final isPositive = item.balanceMinor >= 0;
                    return ListTile(
                      title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(
                        'له: ${item.creditTotalMinor} | عليه: ${item.debitTotalMinor} (${item.currency})',
                      ),
                      trailing: Text(
                        '${item.balanceMinor}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isPositive ? Colors.green[700] : Colors.red[700],
                        ),
                      ),
                      onTap: () => _showAddEntryDialog(context, item),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddPartyDialog(context),
        icon: const Icon(Icons.add),
        label: const Text('عميل جديد'),
      ),
    );
  }

  Future<void> _showAddPartyDialog(BuildContext context) async {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final currencyController = TextEditingController(text: 'YER');
    PartyType selectedType = PartyType.customer;

    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, setState) => AlertDialog(
            title: const Text('إضافة عميل / مورد'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(labelText: 'الاسم'),
                  ),
                  TextField(
                    controller: phoneController,
                    decoration: const InputDecoration(labelText: 'رقم الهاتف (اختياري)'),
                    keyboardType: TextInputType.phone,
                  ),
                  TextField(
                    controller: currencyController,
                    decoration: const InputDecoration(labelText: 'رمز العملة (مثل YER أو SAR)'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButton<PartyType>(
                    value: selectedType,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: PartyType.customer, child: Text('عميل')),
                      DropdownMenuItem(value: PartyType.supplier, child: Text('مورد')),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => selectedType = val);
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
              FilledButton(
                onPressed: () async {
                  final name = nameController.text.trim();
                  if (name.isEmpty) return;
                  await db.insertParty(
                    name: name,
                    phone: phoneController.text.trim().isEmpty ? null : phoneController.text.trim(),
                    type: selectedType,
                    currency: currencyController.text.trim().isEmpty
                        ? 'YER'
                        : currencyController.text.trim().toUpperCase(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAddEntryDialog(BuildContext context, PartyBalance party) async {
    final amountController = TextEditingController();
    final noteController = TextEditingController();
    EntryDirection direction = EntryDirection.credit;

    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, setState) => AlertDialog(
            title: Text('قيد جديد: ${party.name}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: amountController,
                    decoration: const InputDecoration(labelText: 'المبلغ'),
                    keyboardType: TextInputType.number,
                  ),
                  TextField(
                    controller: noteController,
                    decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButton<EntryDirection>(
                    value: direction,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: EntryDirection.credit, child: Text('له (دائن)')),
                      DropdownMenuItem(value: EntryDirection.debit, child: Text('عليه (مدين)')),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => direction = val);
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
              FilledButton(
                onPressed: () async {
                  final amount = int.tryParse(amountController.text.trim());
                  if (amount == null || amount <= 0) return;
                  await db.insertEntry(
                    partyId: party.partyId,
                    amountMinor: amount,
                    direction: direction,
                    note: noteController.text.trim().isEmpty ? null : noteController.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('إضافة'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _SummaryTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 4),
        Text(
          '$value',
          style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 16),
        ),
      ],
    );
  }
}
