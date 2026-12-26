import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';
import '../widgets/rufi_widgets.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _pickAndUploadImage(BuildContext context, AppStateProvider state, String kind) async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1024);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      await state.api.uploadImage('/profile/avatar', bytes, file.name, kind);
      await state.refreshAll();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Image upload failed: $e')),
        );
      }
    }
  }

  Future<void> _editProfileSheet(BuildContext context, AppStateProvider state) async {
    final nameCtrl = TextEditingController(text: state.user?.displayName ?? '');
    final bioCtrl = TextEditingController(text: state.user?.bio ?? '');
    String? error;

    await showRuFiSheet(
      context: context,
      title: 'Edit Profile',
      subtitle: 'Update your display name and squad bio',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Display Name')),
            const SizedBox(height: 12),
            TextField(controller: bioCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Bio')),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) {
                  setModalState(() => error = 'Display name cannot be empty');
                  return;
                }
                try {
                  await state.api.patch('/profile', {
                    'display_name': nameCtrl.text.trim(),
                    'bio': bioCtrl.text.trim(),
                  });
                  await state.refreshAll();
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  setModalState(() => error = e.toString());
                }
              },
              child: const Text('Save Profile'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _accountSheet(BuildContext context, AppStateProvider state, {BankAccount? existing}) async {
    final bankCtrl = TextEditingController(text: existing?.bankName ?? '');
    final nickCtrl = TextEditingController(text: existing?.nickname ?? '');
    final maskedCtrl = TextEditingController(text: existing?.maskedAccount ?? '');
    final balCtrl = TextEditingController(
      text: existing != null ? existing.initialBalance.toStringAsFixed(2) : '0',
    );
    String type = existing?.accountType ?? 'salary';
    bool isPrimary = existing?.isPrimary ?? state.accounts.isEmpty;
    String? error;

    await showRuFiSheet(
      context: context,
      title: existing == null ? 'Add Bank / Wallet Account' : 'Edit Bank Account',
      subtitle: 'Track balances locally without linking banking credentials',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(controller: bankCtrl, decoration: const InputDecoration(labelText: 'Bank Name (e.g. HDFC Bank)')),
            const SizedBox(height: 10),
            TextField(controller: nickCtrl, decoration: const InputDecoration(labelText: 'Nickname (e.g. Salary Account)')),
            const SizedBox(height: 10),
            TextField(controller: maskedCtrl, decoration: const InputDecoration(labelText: 'Masked A/c (e.g. XX1234)')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: type,
              decoration: const InputDecoration(labelText: 'Account Type'),
              items: const [
                DropdownMenuItem(value: 'salary', child: Text('Salary')),
                DropdownMenuItem(value: 'savings', child: Text('Savings')),
                DropdownMenuItem(value: 'cash', child: Text('Cash Wallet')),
                DropdownMenuItem(value: 'other', child: Text('Other')),
              ],
              onChanged: (v) => setModalState(() => type = v!),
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
                onChanged: (v) => setModalState(() => isPrimary = v ?? false),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                if (bankCtrl.text.trim().isEmpty || nickCtrl.text.trim().isEmpty) {
                  setModalState(() => error = 'Bank name and nickname are required');
                  return;
                }
                try {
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
                } catch (e) {
                  setModalState(() => error = e.toString());
                }
              },
              child: Text(existing == null ? 'Add Account' : 'Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _reconcileSheet(
      BuildContext context, AppStateProvider state, BankAccount account) async {
    final balCtrl = TextEditingController(text: account.currentBalance.toStringAsFixed(2));
    String? error;
    await showRuFiSheet(
      context: context,
      title: 'Reconcile ${account.nickname}',
      subtitle: 'Update current balance to match your bank statement',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: balCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Verified Balance (₹)'),
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                final bal = double.tryParse(balCtrl.text);
                if (bal == null) {
                  setModalState(() => error = 'Enter a valid numeric balance');
                  return;
                }
                try {
                  await state.api.post('/accounts/${account.id}/reconcile', {
                    'current_balance': bal.toStringAsFixed(2),
                  });
                  await state.refreshAll();
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  setModalState(() => error = e.toString());
                }
              },
              child: const Text('Update Balance'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAccountHistory(
      BuildContext context, AppStateProvider state, BankAccount account) async {
    final data = await state.api.get('/accounts/${account.id}/transactions') as List<dynamic>;
    final txs = data.map((e) => TransactionModel.fromJson(e)).toList();
    if (!context.mounted) return;

    await showRuFiSheet(
      context: context,
      title: '${account.bankName} — ${account.nickname}',
      subtitle: 'Current balance: ${formatInr(account.currentBalance)}',
      builder: (_) => txs.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No transactions for this account yet.'),
            )
          : Column(
              children: txs.map((tx) {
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
                    style: AppTheme.moneyBase.copyWith(
                      color: isCredit ? AppTheme.positive : AppTheme.negative,
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final user = state.user;
    final theme = state.activeTheme;
    final gradStart = AppTheme.hexToColor(theme?.bannerGradientStart ?? '#31105E');
    final gradEnd = AppTheme.hexToColor(theme?.bannerGradientEnd ?? '#0E7490');

    ImageProvider? bannerImage;
    if (user?.bannerUrl != null && user!.bannerUrl!.isNotEmpty) {
      final url = user.bannerUrl!.startsWith('http')
          ? user.bannerUrl!
          : '${state.api.serverOrigin}${user.bannerUrl}';
      bannerImage = NetworkImage(url);
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: RuFiPageContainer(
          maxWidth: 1100,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 100),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Profile & Accounts',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                  ),
                  OutlinedButton(
                    onPressed: state.logout,
                    child: const Text('Logout'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Compact Discord-style Banner + Inline Avatar Row
              RuFiCard(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 108,
                      decoration: BoxDecoration(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                        gradient: LinearGradient(colors: [gradStart, gradEnd]),
                        image: bannerImage != null
                            ? DecorationImage(image: bannerImage, fit: BoxFit.cover)
                            : null,
                      ),
                      child: Align(
                        alignment: Alignment.topRight,
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: IconButton(
                            onPressed: () => _pickAndUploadImage(context, state, 'banner'),
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black.withValues(alpha: 0.48),
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(Icons.photo_camera_rounded, size: 17),
                            tooltip: 'Upload Banner',
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          GestureDetector(
                            onTap: () => _pickAndUploadImage(context, state, 'avatar'),
                            child: AnimeAvatar(
                              displayName: user?.displayName ?? '',
                              avatarUrl: user?.avatarUrl,
                              accentHex: user?.accentColor ?? '#7C3AED',
                              radius: 28,
                              serverOrigin: state.api.serverOrigin,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        user?.displayName ?? '',
                                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    StatusPill(
                                      label: theme?.badgeLabel ?? 'SHINOBI',
                                      neutral: true,
                                    ),
                                  ],
                                ),
                                Text(
                                  '@${user?.username ?? ''} • ${theme?.name ?? ''}',
                                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                                ),
                                if (user != null && user.bio.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(user.bio, style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton(
                                onPressed: () => _editProfileSheet(context, state),
                                child: const Text('Edit Profile'),
                              ),
                              OutlinedButton(
                                onPressed: () => _pickAndUploadImage(context, state, 'avatar'),
                                child: const Text('Avatar'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

          const SizedBox(height: 20),
          const Text('Anime Theme Gallery', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          SizedBox(
            height: 98,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: state.themes.length,
              itemBuilder: (_, idx) {
                final t = state.themes[idx];
                final selected = t.id == user?.themeId;
                final s = AppTheme.hexToColor(t.bannerGradientStart);
                final e = AppTheme.hexToColor(t.bannerGradientEnd);
                return GestureDetector(
                  onTap: () => state.switchTheme(t),
                  child: Container(
                    width: 158,
                    margin: const EdgeInsets.only(right: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [s, e]),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: selected ? Colors.white : Colors.white.withValues(alpha: 0.14),
                        width: selected ? 2.2 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        StatusPill(label: t.badgeLabel, color: Colors.white),
                        Text(
                          t.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Bank & Wallet Accounts', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              FilledButton.icon(
                onPressed: () => _accountSheet(context, state),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...state.accounts.map(
            (a) => RuFiCard(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              onTap: () => _showAccountHistory(context, state, a),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('${a.bankName} — ${a.nickname}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            if (a.isPrimary) ...[
                              const SizedBox(width: 6),
                              const StatusPill(label: 'PRIMARY', neutral: true),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          a.maskedAccount.trim().isEmpty
                              ? a.accountType
                              : '${a.accountType} • ${a.maskedAccount}',
                          style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Text(formatInr(a.currentBalance), style: AppTheme.moneyBase.copyWith(fontSize: 15)),
                  PopupMenuButton<String>(
                    onSelected: (val) async {
                      if (val == 'history') {
                        await _showAccountHistory(context, state, a);
                      } else if (val == 'edit') {
                        await _accountSheet(context, state, existing: a);
                      } else if (val == 'reconcile') {
                        await _reconcileSheet(context, state, a);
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
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
      ),
    );
  }
}
