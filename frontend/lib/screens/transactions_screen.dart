import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';
import '../widgets/rufi_widgets.dart';
import 'sms_import_screen.dart';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  static Future<void> showAddTransactionSheet(BuildContext context) async {
    final state = context.read<AppStateProvider>();
    if (state.accounts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add a bank account first in Profile.')),
      );
      return;
    }

    String accountId = state.accounts.first.id;
    String? categoryId = state.categories.isNotEmpty ? state.categories.first.id : null;
    String direction = 'debit';
    String kind = 'personal';
    final amtCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String? error;

    await showRuFiSheet(
      context: context,
      title: 'Log Transaction',
      subtitle: 'Record a manual debit or credit',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: accountId,
              decoration: const InputDecoration(labelText: 'Account'),
              items: state.accounts
                  .map((a) => DropdownMenuItem(value: a.id, child: Text('${a.bankName} - ${a.nickname}')))
                  .toList(),
              onChanged: (v) => setModalState(() => accountId = v!),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amtCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount (₹)'),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'debit', label: Text('Debit (Spent)')),
                ButtonSegment(value: 'credit', label: Text('Credit (In)')),
              ],
              selected: {direction},
              onSelectionChanged: (v) => setModalState(() => direction = v.first),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: kind,
              decoration: const InputDecoration(labelText: 'Classification'),
              items: const [
                DropdownMenuItem(value: 'personal', child: Text('Personal')),
                DropdownMenuItem(value: 'shared_receivable', child: Text('Paid for Friend')),
                DropdownMenuItem(value: 'transfer', child: Text('Transfer')),
              ],
              onChanged: (v) => setModalState(() => kind = v!),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: categoryId,
              decoration: const InputDecoration(labelText: 'Category'),
              items: state.categories
                  .map((c) => DropdownMenuItem(value: c.id, child: Text('${c.name} (${c.bucket})')))
                  .toList(),
              onChanged: (v) => setModalState(() => categoryId = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descCtrl,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(error!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () async {
                final amount = double.tryParse(amtCtrl.text);
                if (amount == null || amount <= 0) {
                  setModalState(() => error = 'Enter a valid positive amount');
                  return;
                }
                try {
                  await state.api.post('/transactions', {
                    'bank_account_id': accountId,
                    'category_id': categoryId,
                    'amount': amount.toStringAsFixed(2),
                    'direction': direction,
                    'kind': kind,
                    'description': descCtrl.text.trim(),
                  });
                  await state.refreshAll();
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  setModalState(() => error = e.toString());
                }
              },
              child: const Text('Save Transaction'),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> showTransferSheet(BuildContext context) async {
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

    await showRuFiSheet(
      context: context,
      title: 'Self Transfer',
      subtitle: 'Atomically move funds between two of your accounts',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: fromId,
              decoration: const InputDecoration(labelText: 'From Account'),
              items: state.accounts
                  .map((a) => DropdownMenuItem(value: a.id, child: Text('${a.bankName} - ${a.nickname}')))
                  .toList(),
              onChanged: (v) => setModalState(() => fromId = v!),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: toId,
              decoration: const InputDecoration(labelText: 'To Account'),
              items: state.accounts
                  .map((a) => DropdownMenuItem(value: a.id, child: Text('${a.bankName} - ${a.nickname}')))
                  .toList(),
              onChanged: (v) => setModalState(() => toId = v!),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amtCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount (₹)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descCtrl,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(error!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
            ],
            const SizedBox(height: 18),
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
              child: const Text('Execute Transfer'),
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
  String _searchQuery = '';

  String _dateHeader(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(local.year, local.month, local.day);
    if (target == today) return 'Today';
    if (target == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return DateFormat('dd MMM yyyy').format(local);
  }

  Future<void> _showTransactionSheet(TransactionModel tx) async {
    final state = context.read<AppStateProvider>();
    String? categoryId = tx.categoryId;
    String kind = tx.kind;
    final descCtrl = TextEditingController(text: tx.description);
    final cpCtrl = TextEditingController(text: tx.counterparty ?? '');

    await showRuFiSheet(
      context: context,
      title: 'Transaction • ${formatInr(tx.amount)}',
      subtitle: '${DateFormat('dd MMM yyyy, hh:mm a').format(tx.occurredAt.toLocal())} • ${tx.source}',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: state.categories.any((c) => c.id == categoryId) ? categoryId : null,
              decoration: const InputDecoration(labelText: 'Category'),
              items: state.categories
                  .map((c) => DropdownMenuItem(value: c.id, child: Text('${c.name} (${c.bucket})')))
                  .toList(),
              onChanged: (v) => setModalState(() => categoryId = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: kind,
              decoration: const InputDecoration(labelText: 'Classification'),
              items: const [
                DropdownMenuItem(value: 'personal', child: Text('Personal')),
                DropdownMenuItem(value: 'shared_receivable', child: Text('Paid for Friend')),
                DropdownMenuItem(value: 'settlement', child: Text('Settlement')),
                DropdownMenuItem(value: 'transfer', child: Text('Self Transfer')),
              ],
              onChanged: (v) => setModalState(() => kind = v!),
            ),
            const SizedBox(height: 12),
            TextField(controller: cpCtrl, decoration: const InputDecoration(labelText: 'Counterparty')),
            const SizedBox(height: 12),
            TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Description')),
            if (tx.direction == 'debit' && state.groups.isNotEmpty) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _linkToSquadSheet(tx);
                },
                icon: const Icon(Icons.groups_rounded),
                label: const Text('Split This with Squad'),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      await state.api.delete('/transactions/${tx.id}');
                      await state.refreshAll();
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    style: OutlinedButton.styleFrom(foregroundColor: AppTheme.negative),
                    child: const Text('Delete'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton(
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
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _linkToSquadSheet(TransactionModel tx) async {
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

    await showRuFiSheet(
      context: context,
      title: 'Split ${formatInr(tx.amount)} with Squad',
      subtitle: 'Select squad members to split equally',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          if (members.isEmpty) {
            loadMembers(groupId, setModalState);
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue: groupId,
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
              const SizedBox(height: 14),
              FilledButton(
                onPressed: selectedIds.isEmpty
                    ? null
                    : () async {
                        final messenger = ScaffoldMessenger.of(context);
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
                          messenger.showSnackBar(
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final filtered = state.transactions.where((t) {
      if (_selectedKind != null && t.kind != _selectedKind) return false;
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final desc = t.description.toLowerCase();
        final cp = (t.counterparty ?? '').toLowerCase();
        if (!desc.contains(q) && !cp.contains(q)) return false;
      }
      return true;
    }).toList();

    // Group by date header
    final grouped = <String, List<TransactionModel>>{};
    for (final tx in filtered) {
      final key = _dateHeader(tx.occurredAt);
      grouped.putIfAbsent(key, () => []).add(tx);
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: RuFiPageContainer(
          maxWidth: 1100,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Transactions',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                    ),
                    Row(
                      children: [
                        OutlinedButton(
                          onPressed: () => TransactionsScreen.showTransferSheet(context),
                          child: const Text('Transfer'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const SmsImportScreen()),
                          ),
                          child: const Text('Import SMS'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search merchant or description...',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
            ),
          ),
          if (state.accounts.isNotEmpty)
            SizedBox(
              height: 42,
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
                  (null, 'All'),
                  ('personal', 'Personal'),
                  ('shared_receivable', 'Squad'),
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
            child: filtered.isEmpty
                ? EmptyStateView(
                    icon: Icons.receipt_long_rounded,
                    title: 'No Transactions Found',
                    subtitle: 'Paste bank SMS alerts or tap Quick Add to log your first transaction.',
                    actionLabel: 'Paste Bank SMS',
                    onAction: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SmsImportScreen()),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                    children: [
                      for (final entry in grouped.entries) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                          child: Text(
                            entry.key.toUpperCase(),
                            style: const TextStyle(
                              color: AppTheme.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        ...entry.value.map((tx) {
                          final isCredit = tx.direction == 'credit';
                          final cat = state.categories
                              .where((c) => c.id == tx.categoryId)
                              .map((c) => c.name)
                              .firstOrNull;
                          return RuFiCard(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            onTap: () => _showTransactionSheet(tx),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: (isCredit ? AppTheme.positive : AppTheme.negative)
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    isCredit ? Icons.south_west_rounded : Icons.north_east_rounded,
                                    color: isCredit ? AppTheme.positive : AppTheme.negative,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tx.description.isEmpty
                                            ? (tx.counterparty ?? 'Transaction')
                                            : tx.description,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                      ),
                                      const SizedBox(height: 4),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            DateFormat('hh:mm a').format(tx.occurredAt.toLocal()),
                                            style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
                                          ),
                                          if (cat != null)
                                            StatusPill(label: cat.toUpperCase(), color: Theme.of(context).colorScheme.primary),
                                          if (tx.source == 'sms_import')
                                            const StatusPill(label: 'SMS', color: Color(0xFF22D3EE)),
                                          if (tx.kind == 'shared_receivable')
                                            const StatusPill(label: 'SQUAD', color: AppTheme.warning),
                                          if (tx.kind == 'transfer')
                                            const StatusPill(label: 'TRANSFER', color: AppTheme.positive),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${isCredit ? '+' : '-'}${formatInr(tx.amount)}',
                                  style: AppTheme.moneyBase.copyWith(
                                    fontSize: 14,
                                    color: isCredit ? AppTheme.positive : AppTheme.negative,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
          ),
        ],
      ),
      ),
      ),
    );
  }
}
