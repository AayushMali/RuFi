import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';
import '../widgets/rufi_widgets.dart';

class SquadScreen extends StatefulWidget {
  const SquadScreen({super.key});

  @override
  State<SquadScreen> createState() => _SquadScreenState();
}

class _SquadScreenState extends State<SquadScreen> {
  String? _selectedGroupId;
  int _sectionTab = 0; // 0 = Expenses, 1 = Balances, 2 = Settlements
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
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load squad: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingGroup = false);
    }
  }

  PublicUserProfile? _findMember(String userId) {
    for (final m in _members) {
      if (m.id == userId) return m;
    }
    return null;
  }

  Future<void> _createGroupSheet() async {
    final nameCtrl = TextEditingController();
    final state = context.read<AppStateProvider>();
    String? error;
    await showRuFiSheet(
      context: context,
      title: 'Create New Squad',
      subtitle: 'Start a private Discord-style expense group',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Squad Name (e.g. Night Owls)'),
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) {
                  setModalState(() => error = 'Squad name is required');
                  return;
                }
                try {
                  final created = await state.api.post('/groups', {'name': nameCtrl.text.trim()})
                      as Map<String, dynamic>;
                  await state.fetchGroups();
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _loadGroup(created['id']);
                } catch (e) {
                  setModalState(() => error = e.toString());
                }
              },
              child: const Text('Create Squad'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addMemberSheet() async {
    if (_selectedGroupId == null) return;
    final state = context.read<AppStateProvider>();
    final searchCtrl = TextEditingController();
    List<PublicUserProfile> results = [];
    String? searchError;

    Future<void> runSearch(void Function(void Function()) setModalState) async {
      try {
        setModalState(() => searchError = null);
        final data = await state.api.get(
          '/users/search?q=${Uri.encodeComponent(searchCtrl.text)}',
        ) as List<dynamic>;
        setModalState(() {
          results = data.map((e) => PublicUserProfile.fromJson(e)).toList();
        });
      } catch (e) {
        setModalState(() => searchError = e.toString());
      }
    }

    await showRuFiSheet(
      context: context,
      title: 'Invite Friend',
      subtitle: 'Search by username or display name',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: searchCtrl,
              onSubmitted: (_) => runSearch(setModalState),
              decoration: InputDecoration(
                labelText: 'Search username',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () => runSearch(setModalState),
                ),
              ),
            ),
            if (searchError != null) ...[
              const SizedBox(height: 8),
              Text(searchError!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
            ],
            const SizedBox(height: 12),
            SizedBox(
              height: 220,
              child: results.isEmpty
                  ? const Center(child: Text('Search to find registered friends', style: TextStyle(color: AppTheme.textMuted)))
                  : ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (_, i) {
                        final u = results[i];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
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
    );
  }

  Future<void> _addSharedExpenseSheet() async {
    if (_selectedGroupId == null || _members.isEmpty) return;
    final state = context.read<AppStateProvider>();
    final descCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    String paidBy = state.user!.id;
    String? bankAccountId = state.accounts.isNotEmpty ? state.accounts.first.id : null;
    String splitMethod = 'equal';
    final selectedIds = _members.map((m) => m.id).toSet();
    final customCtrls = {for (final m in _members) m.id: TextEditingController()};
    String? error;

    await showRuFiSheet(
      context: context,
      title: 'Split Squad Expense',
      subtitle: 'Divide a bill equally or with custom amounts',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: descCtrl,
              decoration: const InputDecoration(labelText: 'Description (e.g. Ramen Night)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: amtCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Total Amount (₹)'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: paidBy,
              decoration: const InputDecoration(labelText: 'Paid By'),
              items: _members
                  .map((m) => DropdownMenuItem(value: m.id, child: Text(m.displayName)))
                  .toList(),
              onChanged: (v) => setModalState(() => paidBy = v!),
            ),
            if (paidBy == state.user!.id && state.accounts.isNotEmpty) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: bankAccountId,
                decoration: const InputDecoration(labelText: 'Source Bank Account'),
                items: state.accounts
                    .map((a) => DropdownMenuItem(value: a.id, child: Text('${a.bankName} - ${a.nickname}')))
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
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () async {
                final total = double.tryParse(amtCtrl.text);
                if (total == null || total <= 0 || descCtrl.text.trim().isEmpty) {
                  setModalState(() => error = 'Enter a valid description and positive amount');
                  return;
                }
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
                try {
                  await state.api.post('/groups/$_selectedGroupId/expenses', body);
                  await state.refreshAll();
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _loadGroup(_selectedGroupId!);
                } catch (e) {
                  setModalState(() => error = e.toString());
                }
              },
              child: const Text('Save Split'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _expenseSheet(SharedExpenseModel exp) async {
    if (_selectedGroupId == null) return;
    final state = context.read<AppStateProvider>();
    final descCtrl = TextEditingController(text: exp.description);
    final amtCtrl = TextEditingController(text: exp.totalAmount.toStringAsFixed(2));
    String? error;

    await showRuFiSheet(
      context: context,
      title: 'Shared Expense',
      subtitle: 'Edit details, delete, or inspect audit history',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Description')),
            const SizedBox(height: 10),
            TextField(
              controller: amtCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Total Amount (₹)'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _showAuditHistorySheet(exp.id);
              },
              icon: const Icon(Icons.history_rounded),
              label: const Text('View Audit Timeline'),
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      try {
                        await state.api.delete('/groups/$_selectedGroupId/expenses/${exp.id}');
                        await state.refreshAll();
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadGroup(_selectedGroupId!);
                      } catch (e) {
                        setModalState(() => error = e.toString());
                      }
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
                      final amt = double.tryParse(amtCtrl.text);
                      if (amt == null || amt <= 0 || descCtrl.text.trim().isEmpty) {
                        setModalState(() => error = 'Enter valid description and positive amount');
                        return;
                      }
                      try {
                        await state.api.patch('/groups/$_selectedGroupId/expenses/${exp.id}', {
                          'description': descCtrl.text.trim(),
                          'total_amount': amt.toStringAsFixed(2),
                        });
                        await state.refreshAll();
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadGroup(_selectedGroupId!);
                      } catch (e) {
                        setModalState(() => error = e.toString());
                      }
                    },
                    child: const Text('Save Changes'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAuditHistorySheet(String expenseId) async {
    if (_selectedGroupId == null) return;
    final state = context.read<AppStateProvider>();
    final logs = await state.api.get('/groups/$_selectedGroupId/expenses/$expenseId/audit')
        as List<dynamic>;
    if (!mounted) return;
    await showRuFiSheet(
      context: context,
      title: 'Audit Timeline',
      subtitle: 'Immutable log of creates, edits, and deletes',
      builder: (_) => logs.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No audit entries recorded.'),
            )
          : Column(
              children: logs.map((item) {
                final log = item as Map<String, dynamic>;
                final actor = _findMember(log['actor_user_id'] ?? '');
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.history_edu_rounded),
                  title: Text('${(log['action'] ?? '').toString().toUpperCase()} by ${actor?.displayName ?? 'Member'}'),
                  subtitle: Text(log['created_at']?.toString() ?? ''),
                );
              }).toList(),
            ),
    );
  }

  Future<void> _recordSettlementSheet({String? fromId, String? toId, double? suggested}) async {
    if (_selectedGroupId == null || _members.length < 2) return;
    final state = context.read<AppStateProvider>();
    String payer = fromId ?? state.user!.id;
    String receiver = toId ?? _members.firstWhere((m) => m.id != payer).id;
    final amtCtrl = TextEditingController(
      text: suggested != null ? suggested.toStringAsFixed(2) : '',
    );
    final noteCtrl = TextEditingController();
    String? error;

    await showRuFiSheet(
      context: context,
      title: 'Record Settlement',
      subtitle: 'Repayments reduce squad debt without inflating income/expense budgets',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: payer,
              decoration: const InputDecoration(labelText: 'From (Who Paid)'),
              items: _members
                  .map((m) => DropdownMenuItem(value: m.id, child: Text(m.displayName)))
                  .toList(),
              onChanged: (v) => setModalState(() => payer = v!),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: receiver,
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
            TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'Note (optional)')),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                final amt = double.tryParse(amtCtrl.text);
                if (amt == null || amt <= 0 || payer == receiver) {
                  setModalState(() => error = 'Select two different members and a positive amount');
                  return;
                }
                try {
                  await state.api.post('/groups/$_selectedGroupId/settlements', {
                    'from_user_id': payer,
                    'to_user_id': receiver,
                    'amount': amt.toStringAsFixed(2),
                    'note': noteCtrl.text,
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _loadGroup(_selectedGroupId!);
                } catch (e) {
                  setModalState(() => error = e.toString());
                }
              },
              child: const Text('Record Settlement'),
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

    final myBalance = _balances?.memberBalances
            .where((b) => b.userId == state.user?.id)
            .firstOrNull
            ?.netBalance ??
        0.0;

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
                      'Squad Ledger',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                    ),
                    FilledButton(
                      onPressed: _createGroupSheet,
                      child: const Text('+ New Squad'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: state.groups.isEmpty
                    ? EmptyStateView(
                        icon: Icons.groups_rounded,
                        title: 'No Squads Yet',
                        subtitle: 'Create a private group or load the 8-friend demo squad from Home.',
                        actionLabel: 'Create Squad',
                        onAction: _createGroupSheet,
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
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
                  const Center(child: Padding(padding: EdgeInsets.all(28), child: CircularProgressIndicator()))
                else ...[
                  // Discord-style Guild Header & Net Standing
                  RuFiCard(
                    hudCorners: true,
                    glow: true,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'YOUR NET STANDING',
                                  style: TextStyle(color: AppTheme.textMuted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.8),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  myBalance > 0
                                      ? 'Owed to you ${formatInr(myBalance)}'
                                      : myBalance < 0
                                          ? 'You owe ${formatInr(-myBalance)}'
                                          : 'All settled up',
                                  style: AppTheme.moneyBase.copyWith(
                                    fontSize: 20,
                                    color: myBalance > 0
                                        ? AppTheme.positive
                                        : myBalance < 0
                                            ? AppTheme.negative
                                            : Colors.white,
                                  ),
                                ),
                              ],
                            ),
                            IconButton.filledTonal(
                              onPressed: _addMemberSheet,
                              icon: const Icon(Icons.person_add_alt_1_rounded),
                              tooltip: 'Invite Friend',
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          height: 48,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: _members.length,
                            itemBuilder: (_, idx) {
                              final m = _members[idx];
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Tooltip(
                                  message: '${m.displayName} (@${m.username})',
                                  child: AnimeAvatar(
                                    displayName: m.displayName,
                                    avatarUrl: m.avatarUrl,
                                    accentHex: m.accentColor,
                                    radius: 20,
                                    serverOrigin: state.api.serverOrigin,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _addSharedExpenseSheet,
                                icon: const Icon(Icons.receipt_rounded, size: 18),
                                label: const Text('Split Bill'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _recordSettlementSheet(),
                                icon: const Icon(Icons.handshake_rounded, size: 18),
                                label: const Text('Settle Up'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 0, label: Text('Expenses')),
                      ButtonSegment(value: 1, label: Text('Balances')),
                      ButtonSegment(value: 2, label: Text('Settlements')),
                    ],
                    selected: {_sectionTab},
                    onSelectionChanged: (v) => setState(() => _sectionTab = v.first),
                  ),
                  const SizedBox(height: 14),

                  if (_sectionTab == 0) ...[
                    if (_expenses.isEmpty)
                      const EmptyStateView(
                        icon: Icons.receipt_rounded,
                        title: 'No Shared Expenses',
                        subtitle: 'Tap Split Bill to log a group expense.',
                      )
                    else
                      ..._expenses.map((exp) {
                        final payer = _findMember(exp.paidByUserId);
                        return RuFiCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          onTap: () => _expenseSheet(exp),
                          child: Row(
                            children: [
                              AnimeAvatar(
                                displayName: payer?.displayName ?? 'M',
                                avatarUrl: payer?.avatarUrl,
                                accentHex: payer?.accentColor ?? '#7C3AED',
                                radius: 20,
                                serverOrigin: state.api.serverOrigin,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(exp.description, style: const TextStyle(fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Paid by ${payer?.displayName ?? 'Member'} • ${exp.splitMethod} • ${DateFormat('dd MMM').format(exp.occurredAt.toLocal())}',
                                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                formatInr(exp.totalAmount),
                                style: AppTheme.moneyBase.copyWith(fontSize: 15),
                              ),
                            ],
                          ),
                        );
                      }),
                  ] else if (_sectionTab == 1) ...[
                    if (_balances == null || _balances!.simplifiedTransfers.isEmpty)
                      const EmptyStateView(
                        icon: Icons.check_circle_outline_rounded,
                        title: 'All Settled Up',
                        subtitle: 'Zero pending debts in this squad.',
                      )
                    else
                      ..._balances!.simplifiedTransfers.map((t) {
                        final from = _findMember(t.fromUserId);
                        final to = _findMember(t.toUserId);
                        final canSettle = t.fromUserId == state.user?.id || t.toUserId == state.user?.id;
                        return RuFiCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${from?.displayName ?? 'Member'} → ${to?.displayName ?? 'Member'}',
                                      style: const TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      formatInr(t.amount),
                                      style: AppTheme.moneyBase.copyWith(color: AppTheme.warning, fontSize: 16),
                                    ),
                                  ],
                                ),
                              ),
                              if (canSettle)
                                FilledButton(
                                  onPressed: () => _recordSettlementSheet(
                                    fromId: t.fromUserId,
                                    toId: t.toUserId,
                                    suggested: t.amount,
                                  ),
                                  child: const Text('Settle'),
                                ),
                            ],
                          ),
                        );
                      }),
                  ] else ...[
                    if (_settlements.isEmpty)
                      const EmptyStateView(
                        icon: Icons.handshake_rounded,
                        title: 'No Settlements Yet',
                        subtitle: 'Recorded repayments appear here.',
                      )
                    else
                      ..._settlements.map((s) {
                        final from = _findMember(s.fromUserId);
                        final to = _findMember(s.toUserId);
                        return RuFiCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle_rounded, color: AppTheme.positive),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${from?.displayName ?? 'Member'} paid ${to?.displayName ?? 'Member'}',
                                      style: const TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                    Text(
                                      DateFormat('dd MMM, hh:mm a').format(s.settledAt.toLocal()),
                                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                formatInr(s.amount),
                                style: AppTheme.moneyBase.copyWith(color: AppTheme.positive, fontSize: 15),
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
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
