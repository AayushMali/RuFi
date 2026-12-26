import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';

class SquadScreen extends StatefulWidget {
  const SquadScreen({super.key});

  @override
  State<SquadScreen> createState() => _SquadScreenState();
}

class _SquadScreenState extends State<SquadScreen> {
  String? _selectedGroupId;
  List<PublicUserProfile> _members = [];
  List<SharedExpenseModel> _expenses = [];
  SquadBalanceReportModel? _balances;
  List<SettlementModel> _settlements = [];
  bool _loadingGroup = false;

  Future<void> _loadGroup(String groupId) async {
    setState(() {
      _selectedGroupId = groupId;
      _loadingGroup = true;
    });
    final state = context.read<AppStateProvider>();
    try {
      final details = await state.api.get('/groups/$groupId') as Map<String, dynamic>;
      final expData = await state.api.get('/groups/$groupId/expenses') as List<dynamic>;
      final balData = await state.api.get('/groups/$groupId/balances') as Map<String, dynamic>;
      final stlData = await state.api.get('/groups/$groupId/settlements') as List<dynamic>;
      setState(() {
        _members = (details['members'] as List<dynamic>)
            .map((e) => PublicUserProfile.fromJson(e))
            .toList();
        _expenses = expData.map((e) => SharedExpenseModel.fromJson(e)).toList();
        _balances = SquadBalanceReportModel.fromJson(balData);
        _settlements = stlData.map((e) => SettlementModel.fromJson(e)).toList();
      });
    } finally {
      setState(() => _loadingGroup = false);
    }
  }

  PublicUserProfile? _findMember(String userId) {
    for (final m in _members) {
      if (m.id == userId) return m;
    }
    return null;
  }

  Future<void> _createGroupDialog() async {
    final nameCtrl = TextEditingController();
    final state = context.read<AppStateProvider>();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create New Squad'),
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(labelText: 'Squad Name (e.g. Night Owls)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              final created = await state.api.post('/groups', {'name': nameCtrl.text.trim()})
                  as Map<String, dynamic>;
              await state.fetchGroups();
              if (ctx.mounted) Navigator.pop(ctx);
              await _loadGroup(created['id']);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  Future<void> _addMemberDialog() async {
    if (_selectedGroupId == null) return;
    final state = context.read<AppStateProvider>();
    final searchCtrl = TextEditingController();
    List<PublicUserProfile> results = [];

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Invite Friend by Username'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: searchCtrl,
                  decoration: InputDecoration(
                    labelText: 'Search username or name',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.search),
                      onPressed: () async {
                        final data = await state.api.get(
                          '/users/search?q=${Uri.encodeComponent(searchCtrl.text)}',
                        ) as List<dynamic>;
                        setModalState(() {
                          results = data.map((e) => PublicUserProfile.fromJson(e)).toList();
                        });
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 200,
                  child: ListView.builder(
                    itemCount: results.length,
                    itemBuilder: (_, i) {
                      final u = results[i];
                      return ListTile(
                        leading: AnimeAvatar(
                          displayName: u.displayName,
                          avatarUrl: u.avatarUrl,
                          accentHex: u.accentColor,
                          radius: 18,
                          serverOrigin: state.api.serverOrigin,
                        ),
                        title: Text(u.displayName),
                        subtitle: Text('@${u.username}'),
                        trailing: FilledButton(
                          onPressed: () async {
                            await state.api.post('/groups/$_selectedGroupId/members', {
                              'user_id': u.id,
                            });
                            if (ctx.mounted) Navigator.pop(ctx);
                            await _loadGroup(_selectedGroupId!);
                          },
                          child: const Text('Add'),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        ),
      ),
    );
  }

  Future<void> _addSharedExpenseDialog() async {
    if (_selectedGroupId == null || _members.isEmpty) return;
    final state = context.read<AppStateProvider>();
    final descCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    String paidBy = state.user!.id;
    String? bankAccountId = state.accounts.isNotEmpty ? state.accounts.first.id : null;
    String splitMethod = 'equal';
    final selectedIds = _members.map((m) => m.id).toSet();
    final customCtrls = {for (final m in _members) m.id: TextEditingController()};

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Add Shared Expense'),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: descCtrl,
                    decoration: const InputDecoration(labelText: 'Description (e.g. Dinner)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amtCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Total Amount (₹)'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: paidBy,
                    decoration: const InputDecoration(labelText: 'Paid By'),
                    items: _members
                        .map((m) => DropdownMenuItem(value: m.id, child: Text(m.displayName)))
                        .toList(),
                    onChanged: (v) => setModalState(() => paidBy = v!),
                  ),
                  if (paidBy == state.user!.id && state.accounts.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: bankAccountId,
                      decoration: const InputDecoration(labelText: 'Source Bank Account'),
                      items: state.accounts
                          .map((a) => DropdownMenuItem(
                              value: a.id, child: Text('${a.bankName} - ${a.nickname}')))
                          .toList(),
                      onChanged: (v) => setModalState(() => bankAccountId = v),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'equal', label: Text('Equal Split')),
                      ButtonSegment(value: 'custom', label: Text('Custom Amounts')),
                    ],
                    selected: {splitMethod},
                    onSelectionChanged: (v) => setModalState(() => splitMethod = v.first),
                  ),
                  const SizedBox(height: 10),
                  ..._members.map((m) {
                    if (splitMethod == 'equal') {
                      return CheckboxListTile(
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
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        controller: customCtrls[m.id],
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: '${m.displayName} share (₹)'),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final total = double.tryParse(amtCtrl.text);
                if (total == null || total <= 0 || descCtrl.text.trim().isEmpty) return;

                final body = <String, dynamic>{
                  'paid_by_user_id': paidBy,
                  'bank_account_id': paidBy == state.user!.id ? bankAccountId : null,
                  'total_amount': total.toStringAsFixed(2),
                  'description': descCtrl.text.trim(),
                  'split_method': splitMethod,
                };
                if (splitMethod == 'equal') {
                  body['participant_ids'] = selectedIds.toList();
                } else {
                  body['custom_splits'] = _members
                      .map((m) => {
                            'user_id': m.id,
                            'share_amount':
                                (double.tryParse(customCtrls[m.id]!.text) ?? 0.0).toStringAsFixed(2),
                          })
                      .toList();
                }

                await state.api.post('/groups/$_selectedGroupId/expenses', body);
                await state.refreshAll();
                if (ctx.mounted) Navigator.pop(ctx);
                await _loadGroup(_selectedGroupId!);
              },
              child: const Text('Save Split'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _expenseActionsDialog(SharedExpenseModel exp) async {
    if (_selectedGroupId == null) return;
    final state = context.read<AppStateProvider>();
    final descCtrl = TextEditingController(text: exp.description);
    final amtCtrl = TextEditingController(text: exp.totalAmount.toStringAsFixed(2));

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Shared Expense'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: descCtrl,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: amtCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Total Amount (₹)'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await _showAuditHistory(exp.id);
              },
              icon: const Icon(Icons.history_rounded),
              label: const Text('View Audit History'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await state.api.delete('/groups/$_selectedGroupId/expenses/${exp.id}');
              if (ctx.mounted) Navigator.pop(ctx);
              await _loadGroup(_selectedGroupId!);
            },
            style: TextButton.styleFrom(foregroundColor: AppTheme.negative),
            child: const Text('Delete'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final amt = double.tryParse(amtCtrl.text);
              if (amt == null || amt <= 0 || descCtrl.text.trim().isEmpty) return;
              await state.api.patch('/groups/$_selectedGroupId/expenses/${exp.id}', {
                'description': descCtrl.text.trim(),
                'total_amount': amt.toStringAsFixed(2),
              });
              if (ctx.mounted) Navigator.pop(ctx);
              await _loadGroup(_selectedGroupId!);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAuditHistory(String expenseId) async {
    if (_selectedGroupId == null) return;
    final state = context.read<AppStateProvider>();
    final logs = await state.api.get('/groups/$_selectedGroupId/expenses/$expenseId/audit')
        as List<dynamic>;

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Expense Audit Trail'),
        content: SizedBox(
          width: 380,
          height: 260,
          child: logs.isEmpty
              ? const Center(child: Text('No audit entries recorded.'))
              : ListView.builder(
                  itemCount: logs.length,
                  itemBuilder: (_, idx) {
                    final log = logs[idx] as Map<String, dynamic>;
                    final actor = _findMember(log['actor_user_id'] ?? '');
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.history_edu_rounded, size: 20),
                      title: Text('${(log['action'] ?? '').toString().toUpperCase()} by ${actor?.displayName ?? 'Member'}'),
                      subtitle: Text(log['created_at']?.toString() ?? ''),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _recordSettlementDialog({String? fromId, String? toId, double? suggested}) async {
    if (_selectedGroupId == null || _members.length < 2) return;
    final state = context.read<AppStateProvider>();
    String payer = fromId ?? _members.first.id;
    String receiver = toId ?? _members.last.id;
    final amtCtrl = TextEditingController(
      text: suggested != null ? suggested.toStringAsFixed(2) : '',
    );
    final noteCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Record Repayment / Settlement'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: payer,
                decoration: const InputDecoration(labelText: 'From (Who Paid)'),
                items: _members
                    .map((m) => DropdownMenuItem(value: m.id, child: Text(m.displayName)))
                    .toList(),
                onChanged: (v) => setModalState(() => payer = v!),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: receiver,
                decoration: const InputDecoration(labelText: 'To (Who Received)'),
                items: _members
                    .map((m) => DropdownMenuItem(value: m.id, child: Text(m.displayName)))
                    .toList(),
                onChanged: (v) => setModalState(() => receiver = v!),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amtCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount (₹)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final amt = double.tryParse(amtCtrl.text);
                if (amt == null || amt <= 0 || payer == receiver) return;
                await state.api.post('/groups/$_selectedGroupId/settlements', {
                  'from_user_id': payer,
                  'to_user_id': receiver,
                  'amount': amt.toStringAsFixed(2),
                  'note': noteCtrl.text,
                });
                if (ctx.mounted) Navigator.pop(ctx);
                await _loadGroup(_selectedGroupId!);
              },
              child: const Text('Record'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    if (_selectedGroupId == null && state.groups.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedGroupId == null && state.groups.isNotEmpty) {
          _loadGroup(state.groups.first.id);
        }
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Squad Ledger'),
        actions: [
          IconButton(
            tooltip: 'Create Squad',
            onPressed: _createGroupDialog,
            icon: const Icon(Icons.group_add_rounded),
          ),
        ],
      ),
      body: state.groups.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'No squads yet. Create one or seed the 8-friend demo squad!',
                    style: TextStyle(color: AppTheme.textMuted),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _createGroupDialog,
                    icon: const Icon(Icons.add),
                    label: const Text('Create Squad'),
                  ),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: state.groups.map((g) {
                      final selected = g.id == _selectedGroupId;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(g.name),
                          selected: selected,
                          onSelected: (_) => _loadGroup(g.id),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 14),
                if (_loadingGroup)
                  const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
                else ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _addSharedExpenseDialog,
                        icon: const Icon(Icons.receipt_rounded, size: 18),
                        label: const Text('Split Expense'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _recordSettlementDialog(),
                        icon: const Icon(Icons.handshake_rounded, size: 18),
                        label: const Text('Settle Up'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _addMemberDialog,
                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                        label: const Text('Add Friend'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Squad Members',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 108,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _members.length,
                      itemBuilder: (_, idx) {
                        final m = _members[idx];
                        final bal = _balances?.memberBalances
                            .where((b) => b.userId == m.id)
                            .firstOrNull
                            ?.netBalance ??
                            0.0;
                        return Container(
                          width: 90,
                          margin: const EdgeInsets.only(right: 10),
                          child: Column(
                            children: [
                              AnimeAvatar(
                                displayName: m.displayName,
                                avatarUrl: m.avatarUrl,
                                accentHex: m.accentColor,
                                radius: 24,
                                serverOrigin: state.api.serverOrigin,
                              ),
                              const SizedBox(height: 5),
                              Text(
                                m.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                              Text(
                                bal >= 0 ? '+${formatInr(bal)}' : formatInr(bal),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: bal > 0
                                      ? AppTheme.positive
                                      : bal < 0
                                          ? AppTheme.negative
                                          : AppTheme.textMuted,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  if (_balances != null) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Who Owes Whom',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 10),
                            if (_balances!.simplifiedTransfers.isEmpty)
                              const Text(
                                'All settled up! Zero pending debts.',
                                style: TextStyle(color: AppTheme.positive),
                              )
                            else
                              ..._balances!.simplifiedTransfers.map((t) {
                                final from = _findMember(t.fromUserId);
                                final to = _findMember(t.toUserId);
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    '${from?.displayName ?? 'Member'} owes ${to?.displayName ?? 'Member'}',
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                  trailing: TextButton(
                                    onPressed: () => _recordSettlementDialog(
                                      fromId: t.fromUserId,
                                      toId: t.toUserId,
                                      suggested: t.amount,
                                    ),
                                    child: Text(
                                      '${formatInr(t.amount)} • Settle',
                                      style: const TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                );
                              }),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text(
                    'Shared Expenses (tap to edit or view audit)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  ..._expenses.map((exp) {
                    final payer = _findMember(exp.paidByUserId);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        onTap: () => _expenseActionsDialog(exp),
                        title: Text(exp.description, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          'Paid by ${payer?.displayName ?? 'Member'} • ${exp.splitMethod} • ${DateFormat('dd MMM').format(exp.occurredAt.toLocal())}',
                          style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                        ),
                        trailing: Text(
                          formatInr(exp.totalAmount),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    );
                  }),
                  if (_settlements.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Text(
                      'Settlement History',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    ..._settlements.map((s) {
                      final from = _findMember(s.fromUserId);
                      final to = _findMember(s.toUserId);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const Icon(Icons.check_circle_rounded, color: AppTheme.positive),
                          title: Text('${from?.displayName ?? 'Member'} paid ${to?.displayName ?? 'Member'}'),
                          subtitle: Text(
                            DateFormat('dd MMM, hh:mm a').format(s.settledAt.toLocal()),
                            style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                          ),
                          trailing: Text(
                            formatInr(s.amount),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.positive,
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              ],
            ),
    );
  }
}
