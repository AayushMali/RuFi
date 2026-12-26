import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _pickAndUploadImage(BuildContext context, AppStateProvider state, String kind) async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1024);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    await state.api.uploadImage('/profile/avatar', bytes, file.name, kind);
    await state.refreshAll();
  }

  Future<void> _editProfileDialog(BuildContext context, AppStateProvider state) async {
    final nameCtrl = TextEditingController(text: state.user?.displayName ?? '');
    final bioCtrl = TextEditingController(text: state.user?.bio ?? '');
    String themeId = state.user?.themeId ?? 'cyber-shinobi';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Customize Anime Profile'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Display Name'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bioCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Bio'),
                ),
                const SizedBox(height: 14),
                const Text('Anime Theme', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: state.themes.map((t) {
                    return ChoiceChip(
                      label: Text(t.name),
                      selected: t.id == themeId,
                      onSelected: (_) => setState(() => themeId = t.id),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final selectedTheme = state.themes.firstWhere(
                  (t) => t.id == themeId,
                  orElse: () => state.themes.first,
                );
                await state.api.patch('/profile', {
                  'display_name': nameCtrl.text.trim(),
                  'bio': bioCtrl.text.trim(),
                  'theme_id': themeId,
                  'accent_color': selectedTheme.primaryColor,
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

  Future<void> _accountDialog(BuildContext context, AppStateProvider state, {BankAccount? existing}) async {
    final bankCtrl = TextEditingController(text: existing?.bankName ?? '');
    final nickCtrl = TextEditingController(text: existing?.nickname ?? '');
    final maskedCtrl = TextEditingController(text: existing?.maskedAccount ?? '');
    final balCtrl = TextEditingController(
      text: existing != null ? existing.initialBalance.toStringAsFixed(2) : '0',
    );
    String type = existing?.accountType ?? 'salary';
    bool isPrimary = existing?.isPrimary ?? state.accounts.isEmpty;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Add Bank / Wallet Account' : 'Edit Bank Account'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: bankCtrl,
                  decoration: const InputDecoration(labelText: 'Bank Name (e.g. HDFC Bank)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nickCtrl,
                  decoration: const InputDecoration(labelText: 'Nickname (e.g. Salary Account)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: maskedCtrl,
                  decoration: const InputDecoration(labelText: 'Masked A/c (e.g. XX1234)'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(labelText: 'Account Type'),
                  items: const [
                    DropdownMenuItem(value: 'salary', child: Text('Salary')),
                    DropdownMenuItem(value: 'savings', child: Text('Savings')),
                    DropdownMenuItem(value: 'cash', child: Text('Cash Wallet')),
                    DropdownMenuItem(value: 'other', child: Text('Other')),
                  ],
                  onChanged: (v) => setState(() => type = v!),
                ),
                if (existing == null) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: balCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Initial Balance (₹)'),
                  ),
                  CheckboxListTile(
                    value: isPrimary,
                    title: const Text('Set as primary account'),
                    onChanged: (v) => setState(() => isPrimary = v ?? false),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (bankCtrl.text.trim().isEmpty || nickCtrl.text.trim().isEmpty) return;
                if (existing == null) {
                  final bal = double.tryParse(balCtrl.text) ?? 0.0;
                  await state.api.post('/accounts', {
                    'bank_name': bankCtrl.text.trim(),
                    'nickname': nickCtrl.text.trim(),
                    'masked_account': maskedCtrl.text.trim(),
                    'account_type': type,
                    'initial_balance': bal.toStringAsFixed(2),
                    'is_primary': isPrimary,
                  });
                } else {
                  await state.api.patch('/accounts/${existing.id}', {
                    'bank_name': bankCtrl.text.trim(),
                    'nickname': nickCtrl.text.trim(),
                    'masked_account': maskedCtrl.text.trim(),
                    'account_type': type,
                  });
                }
                await state.refreshAll();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(existing == null ? 'Add Account' : 'Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _reconcileDialog(
      BuildContext context, AppStateProvider state, BankAccount account) async {
    final balCtrl = TextEditingController(text: account.currentBalance.toStringAsFixed(2));
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Update Balance: ${account.nickname}'),
        content: TextField(
          controller: balCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Current Balance (₹)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final bal = double.tryParse(balCtrl.text);
              if (bal == null) return;
              await state.api.post('/accounts/${account.id}/reconcile', {
                'current_balance': bal.toStringAsFixed(2),
              });
              await state.refreshAll();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAccountHistory(
      BuildContext context, AppStateProvider state, BankAccount account) async {
    final data = await state.api.get('/accounts/${account.id}/transactions') as List<dynamic>;
    final txs = data.map((e) => TransactionModel.fromJson(e)).toList();
    if (!context.mounted) return;

    await showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.panelDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${account.bankName} — ${account.nickname}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            Text(
              'Balance: ${formatInr(account.currentBalance)}',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: txs.isEmpty
                  ? const Center(child: Text('No transactions for this account yet.'))
                  : ListView.builder(
                      itemCount: txs.length,
                      itemBuilder: (_, idx) {
                        final tx = txs[idx];
                        final isCredit = tx.direction == 'credit';
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(tx.description.isEmpty ? 'Transaction' : tx.description),
                          subtitle: Text(
                            DateFormat('dd MMM, hh:mm a').format(tx.occurredAt.toLocal()),
                            style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                          ),
                          trailing: Text(
                            '${isCredit ? '+' : '-'}${formatInr(tx.amount)}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: isCredit ? AppTheme.positive : AppTheme.negative,
                            ),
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final user = state.user;
    final theme = state.activeTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile & Accounts'),
        actions: [
          IconButton(
            tooltip: 'Logout',
            onPressed: state.logout,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => _pickAndUploadImage(context, state, 'avatar'),
                        child: AnimeAvatar(
                          displayName: user?.displayName ?? '',
                          avatarUrl: user?.avatarUrl,
                          accentHex: user?.accentColor ?? '#7C3AED',
                          radius: 32,
                          serverOrigin: state.api.serverOrigin,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user?.displayName ?? '',
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                            ),
                            Text(
                              '@${user?.username ?? ''} • ${theme?.name ?? ''}',
                              style: const TextStyle(color: AppTheme.textMuted, fontSize: 13),
                            ),
                            if (user != null && user.bio.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(user.bio, style: const TextStyle(fontSize: 13)),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _editProfileDialog(context, state),
                        icon: const Icon(Icons.palette_rounded, size: 18),
                        label: const Text('Theme & Bio'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _pickAndUploadImage(context, state, 'avatar'),
                        icon: const Icon(Icons.upload_rounded, size: 18),
                        label: const Text('Upload Avatar'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _pickAndUploadImage(context, state, 'banner'),
                        icon: const Icon(Icons.image_rounded, size: 18),
                        label: const Text('Upload Banner'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Bank & Wallet Accounts',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              FilledButton.icon(
                onPressed: () => _accountDialog(context, state),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Account'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...state.accounts.map(
            (a) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                onTap: () => _showAccountHistory(context, state, a),
                title: Text('${a.bankName} — ${a.nickname}'),
                subtitle: Text(
                  '${a.accountType} • ${a.maskedAccount} ${a.isPrimary ? '• PRIMARY' : ''}',
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (val) async {
                    if (val == 'history') {
                      await _showAccountHistory(context, state, a);
                    } else if (val == 'edit') {
                      await _accountDialog(context, state, existing: a);
                    } else if (val == 'reconcile') {
                      await _reconcileDialog(context, state, a);
                    } else if (val == 'primary') {
                      await state.api.post('/accounts/${a.id}/primary');
                      await state.refreshAll();
                    } else if (val == 'archive') {
                      await state.api.delete('/accounts/${a.id}');
                      await state.refreshAll();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'history', child: Text('View History')),
                    PopupMenuItem(value: 'edit', child: Text('Edit Details')),
                    PopupMenuItem(value: 'reconcile', child: Text('Update Balance')),
                    PopupMenuItem(value: 'primary', child: Text('Set Primary')),
                    PopupMenuItem(value: 'archive', child: Text('Archive Account')),
                  ],
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        formatInr(a.currentBalance),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.more_vert),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
