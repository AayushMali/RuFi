import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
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
  String? _selectedKind;

  Future<void> _showTransactionActions(TransactionModel tx) async {
    final state = context.read<AppStateProvider>();
    String? categoryId = tx.categoryId;
    String kind = tx.kind;
    final descCtrl = TextEditingController(text: tx.description);
    final cpCtrl = TextEditingController(text: tx.counterparty ?? '');

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Transaction • ${formatInr(tx.amount)}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: state.categories.any((c) => c.id == categoryId) ? categoryId : null,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: state.categories
                      .map((c) => DropdownMenuItem(value: c.id, child: Text('${c.name} (${c.bucket})')))
                      .toList(),
                  onChanged: (v) => setModalState(() => categoryId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: kind,
                  decoration: const InputDecoration(labelText: 'Classification'),
                  items: const [
                    DropdownMenuItem(value: 'personal', child: Text('Personal')),
                    DropdownMenuItem(value: 'shared_receivable', child: Text('Paid for Friend')),
                    DropdownMenuItem(value: 'settlement', child: Text('Settlement')),
                    DropdownMenuItem(value: 'transfer', child: Text('Self Transfer')),
                  ],
                  onChanged: (v) => setModalState(() => kind = v!),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: cpCtrl,
                  decoration: const InputDecoration(labelText: 'Counterparty / Merchant'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                if (tx.direction == 'debit' && state.groups.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await _linkToSquadDialog(tx);
                    },
                    icon: const Icon(Icons.groups_rounded),
                    label: const Text('Split This with Squad'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await state.api.delete('/transactions/${tx.id}');
                await state.refreshAll();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              style: TextButton.styleFrom(foregroundColor: AppTheme.negative),
              child: const Text('Delete'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                await state.api.patch('/transactions/${tx.id}', {
                  'category_id': categoryId,
                  'kind': kind,
                  'counterparty': cpCtrl.text.trim().isEmpty ? null : cpCtrl.text.trim(),
                  'description': descCtrl.text.trim(),
                });
                await state.refreshAll();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _linkToSquadDialog(TransactionModel tx) async {
    final state = context.read<AppStateProvider>();
    if (state.groups.isEmpty) return;

    String groupId = state.groups.first.id;
    List<PublicUserProfile> members = [];
    Set<String> selectedIds = {};

    Future<void> loadMembers(String gid, void Function(void Function()) setModalState) async {
      final details = await state.api.get('/groups/$gid') as Map<String, dynamic>;
      final list = (details['members'] as List<dynamic>)
          .map((e) => PublicUserProfile.fromJson(e))
          .toList();
      setModalState(() {
        members = list;
        selectedIds = list.map((m) => m.id).toSet();
      });
    }

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          if (members.isEmpty) {
            loadMembers(groupId, setModalState);
          }
          return AlertDialog(
            title: Text('Split ${formatInr(tx.amount)} with Squad'),
            content: SizedBox(
              width: 380,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      value: groupId,
                      decoration: const InputDecoration(labelText: 'Squad'),
                      items: state.groups
                          .map((g) => DropdownMenuItem(value: g.id, child: Text(g.name)))
                          .toList(),
                      onChanged: (v) {
                        setModalState(() {
                          groupId = v!;
                          members = [];
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    ...members.map(
                      (m) => CheckboxListTile(
                        dense: true,
                        title: Text(m.displayName),
                        value: selectedIds.contains(m.id),
                        onChanged: (checked) {
                          setModalState(() {
                            if (checked == true) {
                              selectedIds.add(m.id);
                            } else {
                              selectedIds.remove(m.id);
                            }
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: selectedIds.isEmpty
                    ? null
                    : () async {
                        await state.api.post('/groups/$groupId/expenses', {
                          'paid_by_user_id': state.user!.id,
                          'bank_account_id': tx.bankAccountId,
                          'linked_transaction_id': tx.id,
                          'total_amount': tx.amount.toStringAsFixed(2),
                          'description': tx.description.isEmpty
                              ? (tx.counterparty ?? 'Shared expense')
                              : tx.description,
                          'split_method': 'equal',
                          'participant_ids': selectedIds.toList(),
                        });
                        await state.refreshAll();
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Linked to squad & split equally!')),
                          );
                        }
                      },
                child: const Text('Split Equally'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showTransferDialog(BuildContext context) async {
    final state = context.read<AppStateProvider>();
    if (state.accounts.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least 2 bank accounts to transfer between them.')),
      );
      return;
    }
    String fromId = state.accounts[0].id;
    String toId = state.accounts[1].id;
    final amtCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String? error;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Self Transfer'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: fromId,
                  decoration: const InputDecoration(labelText: 'From Account'),
                  items: state.accounts
                      .map((a) => DropdownMenuItem(value: a.id, child: Text('${a.bankName} - ${a.nickname}')))
                      .toList(),
                  onChanged: (v) => setModalState(() => fromId = v!),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: toId,
                  decoration: const InputDecoration(labelText: 'To Account'),
                  items: state.accounts
                      .map((a) => DropdownMenuItem(value: a.id, child: Text('${a.bankName} - ${a.nickname}')))
                      .toList(),
                  onChanged: (v) => setModalState(() => toId = v!),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amtCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Amount (₹)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(labelText: 'Note (optional)'),
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(error!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final amt = double.tryParse(amtCtrl.text);
                if (fromId == toId) {
                  setModalState(() => error = 'Choose two different accounts');
                  return;
                }
                if (amt == null || amt <= 0) {
                  setModalState(() => error = 'Enter a valid positive amount');
                  return;
                }
                try {
                  await state.api.post('/transactions/transfer', {
                    'from_account_id': fromId,
                    'to_account_id': toId,
                    'amount': amt.toStringAsFixed(2),
                    'description': descCtrl.text.trim(),
                  });
                  await state.refreshAll();
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  setModalState(() => error = e.toString());
                }
              },
              child: const Text('Transfer'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final visibleTx = _selectedKind == null
        ? state.transactions
        : state.transactions.where((t) => t.kind == _selectedKind).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transactions'),
        actions: [
          IconButton(
            tooltip: 'Self Transfer',
            onPressed: () => _showTransferDialog(context),
            icon: const Icon(Icons.swap_horiz_rounded),
          ),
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
              height: 44,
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
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final item in const [
                  (null, 'All Types'),
                  ('personal', 'Personal'),
                  ('shared_receivable', 'For Friends'),
                  ('transfer', 'Transfers'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(item.$2),
                      selected: _selectedKind == item.$1,
                      onSelected: (_) => setState(() => _selectedKind = item.$1),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: visibleTx.isEmpty
                ? const Center(
                    child: Text(
                      'No transactions match. Tap Quick Add or Paste Bank SMS.',
                      style: TextStyle(color: AppTheme.textMuted),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: visibleTx.length,
                    itemBuilder: (context, idx) {
                      final tx = visibleTx[idx];
                      final isCredit = tx.direction == 'credit';
                      final cat = state.categories
                          .where((c) => c.id == tx.categoryId)
                          .map((c) => c.name)
                          .firstOrNull;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          onTap: () => _showTransactionActions(tx),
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
                            '${DateFormat('dd MMM, hh:mm a').format(tx.occurredAt.toLocal())} • ${tx.source == 'sms_import' ? 'SMS' : 'Manual'}${cat != null ? ' • $cat' : ''} • ${tx.kind}',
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
