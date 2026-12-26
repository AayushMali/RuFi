import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';
import 'sms_import_screen.dart';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  static Future<void> showAddTransactionDialog(BuildContext context) async {
    final state = context.read<AppStateProvider>();
    if (state.accounts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add a bank account first in Profile.')),
      );
      return;
    }

    String accountId = state.accounts.first.id;
    String? categoryId = state.categories.isNotEmpty ? state.categories.first.id : null;
    String direction = 'debit';
    String kind = 'personal';
    final amtCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Add Transaction'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: accountId,
                  decoration: const InputDecoration(labelText: 'Account'),
                  items: state.accounts
                      .map((a) => DropdownMenuItem(value: a.id, child: Text('${a.bankName} - ${a.nickname}')))
                      .toList(),
                  onChanged: (v) => setState(() => accountId = v!),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amtCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Amount (₹)'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: direction,
                  decoration: const InputDecoration(labelText: 'Direction'),
                  items: const [
                    DropdownMenuItem(value: 'debit', child: Text('Debit (Spent)')),
                    DropdownMenuItem(value: 'credit', child: Text('Credit (Received)')),
                  ],
                  onChanged: (v) => setState(() => direction = v!),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: kind,
                  decoration: const InputDecoration(labelText: 'Classification'),
                  items: const [
                    DropdownMenuItem(value: 'personal', child: Text('Personal')),
                    DropdownMenuItem(value: 'shared_receivable', child: Text('Paid for Friend')),
                    DropdownMenuItem(value: 'transfer', child: Text('Self Transfer')),
                  ],
                  onChanged: (v) => setState(() => kind = v!),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: categoryId,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: state.categories
                      .map((c) => DropdownMenuItem(value: c.id, child: Text('${c.name} (${c.bucket})')))
                      .toList(),
                  onChanged: (v) => setState(() => categoryId = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final amount = double.tryParse(amtCtrl.text);
                if (amount == null || amount <= 0) return;
                await state.api.post('/transactions', {
                  'bank_account_id': accountId,
                  'category_id': categoryId,
                  'amount': amount.toStringAsFixed(2),
                  'direction': direction,
                  'kind': kind,
                  'description': descCtrl.text,
                });
                await state.refreshAll();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  String? _selectedAccountId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transactions'),
        actions: [
          IconButton(
            tooltip: 'Import SMS',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SmsImportScreen()),
              );
            },
            icon: const Icon(Icons.sms_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          if (state.accounts.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('All Accounts'),
                      selected: _selectedAccountId == null,
                      onSelected: (_) {
                        setState(() => _selectedAccountId = null);
                        state.fetchTransactions();
                      },
                    ),
                  ),
                  ...state.accounts.map(
                    (a) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(a.nickname),
                        selected: _selectedAccountId == a.id,
                        onSelected: (_) {
                          setState(() => _selectedAccountId = a.id);
                          state.fetchTransactions(accountId: a.id);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: state.transactions.isEmpty
                ? const Center(
                    child: Text(
                      'No transactions yet. Tap Quick Add or Paste Bank SMS.',
                      style: TextStyle(color: AppTheme.textMuted),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: state.transactions.length,
                    itemBuilder: (context, idx) {
                      final tx = state.transactions[idx];
                      final isCredit = tx.direction == 'credit';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: (isCredit ? AppTheme.positive : AppTheme.negative)
                                .withOpacity(0.15),
                            child: Icon(
                              isCredit ? Icons.south_west_rounded : Icons.north_east_rounded,
                              color: isCredit ? AppTheme.positive : AppTheme.negative,
                            ),
                          ),
                          title: Text(
                            tx.description.isEmpty ? (tx.counterparty ?? 'Transaction') : tx.description,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${DateFormat('dd MMM, hh:mm a').format(tx.occurredAt.toLocal())} • ${tx.source == 'sms_import' ? 'SMS' : 'Manual'} • ${tx.kind}',
                            style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                          ),
                          trailing: Text(
                            '${isCredit ? '+' : '-'}${formatInr(tx.amount)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: isCredit ? AppTheme.positive : AppTheme.negative,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
