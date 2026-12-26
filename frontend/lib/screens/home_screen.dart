import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';
import '../widgets/rufi_widgets.dart';
import 'sms_import_screen.dart';
import 'transactions_screen.dart';

class HomeScreen extends StatelessWidget {
  final void Function(int tabIndex) onNavigateTab;

  const HomeScreen({super.key, required this.onNavigateTab});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final user = state.user;
    final theme = state.activeTheme;
    final startColor = AppTheme.hexToColor(theme?.bannerGradientStart ?? '#31105E');
    final endColor = AppTheme.hexToColor(theme?.bannerGradientEnd ?? '#0E7490');
    final summary = state.budgetSummary;
    final primary = Theme.of(context).colorScheme.primary;

    ImageProvider? bannerImage;
    if (user?.bannerUrl != null && user!.bannerUrl!.isNotEmpty) {
      final url = user.bannerUrl!.startsWith('http')
          ? user.bannerUrl!
          : '${state.api.serverOrigin}${user.bannerUrl}';
      bannerImage = NetworkImage(url);
    }

    return RefreshIndicator(
      onRefresh: state.refreshAll,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 40, 16, 100),
        children: [
          // Full-bleed Anime Hero Card
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                colors: [startColor, endColor],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              image: bannerImage != null
                  ? DecorationImage(
                      image: bannerImage,
                      fit: BoxFit.cover,
                      colorFilter: ColorFilter.mode(
                        Colors.black.withValues(alpha: 0.45),
                        BlendMode.darken,
                      ),
                    )
                  : null,
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AnimeAvatar(
                      displayName: user?.displayName ?? 'User',
                      avatarUrl: user?.avatarUrl,
                      accentHex: user?.accentColor ?? '#7C3AED',
                      serverOrigin: state.api.serverOrigin,
                      radius: 28,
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
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              StatusPill(
                                label: theme?.badgeLabel ?? 'SHINOBI',
                                color: Colors.white,
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '@${user?.username ?? ''} • ${theme?.name ?? 'Cyber Shinobi'}',
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text(
                  'NET BALANCE ACROSS ACCOUNTS',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  formatInr(state.totalBalance),
                  style: AppTheme.moneyBase.copyWith(fontSize: 32, color: Colors.white),
                ),
                if (summary != null) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      StatusPill(
                        label: 'INCOME ${formatInr(summary.monthlyIncome)}',
                        color: Colors.white,
                      ),
                      StatusPill(
                        label: 'SPENT ${formatInr(summary.totalPersonalSpent)}',
                        color: Colors.white,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Quick Actions Grid
          GridView.count(
            crossAxisCount: MediaQuery.of(context).size.width >= 600 ? 4 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.35,
            children: [
              _QuickActionTile(
                icon: Icons.sms_rounded,
                label: 'Scan SMS',
                color: const Color(0xFF22D3EE),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SmsImportScreen()),
                ),
              ),
              _QuickActionTile(
                icon: Icons.swap_horiz_rounded,
                label: 'Transfer',
                color: AppTheme.positive,
                onTap: () => TransactionsScreen.showTransferSheet(context),
              ),
              _QuickActionTile(
                icon: Icons.groups_rounded,
                label: 'Squads',
                color: primary,
                onTap: () => onNavigateTab(2),
              ),
              _QuickActionTile(
                icon: Icons.auto_fix_high_rounded,
                label: 'Demo Squad',
                color: AppTheme.warning,
                onTap: () async {
                  try {
                    await state.seedDemoSquad();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Demo squad & sample accounts loaded (DEMO)')),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Failed seeding demo: $e')),
                      );
                    }
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Bank Accounts Debit-Card Carousel
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Your Accounts', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              TextButton(onPressed: () => onNavigateTab(4), child: const Text('Manage')),
            ],
          ),
          const SizedBox(height: 8),
          if (state.accounts.isEmpty)
            RuFiCard(
              onTap: () => onNavigateTab(4),
              child: const Text(
                'No bank accounts yet. Tap to add your Salary, Savings, or Cash wallet.',
                style: TextStyle(color: AppTheme.textMuted),
              ),
            )
          else
            SizedBox(
              height: 132,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: state.accounts.length,
                itemBuilder: (_, idx) {
                  final a = state.accounts[idx];
                  return Container(
                    width: 224,
                    margin: const EdgeInsets.only(right: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: LinearGradient(
                        colors: [
                          Theme.of(context).colorScheme.surface,
                          a.isPrimary
                              ? primary.withValues(alpha: 0.24)
                              : Colors.white.withValues(alpha: 0.04),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      border: Border.all(
                        color: a.isPrimary
                            ? primary.withValues(alpha: 0.5)
                            : Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                a.bankName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                            ),
                            if (a.isPrimary)
                              const Icon(Icons.star_rounded, color: AppTheme.warning, size: 18),
                          ],
                        ),
                        Text(
                          formatInr(a.currentBalance),
                          style: AppTheme.moneyBase.copyWith(fontSize: 20),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              a.maskedAccount.isEmpty ? a.accountType.toUpperCase() : '•••• ${a.maskedAccount.replaceAll(RegExp(r'[^0-9]'), '')}',
                              style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
                            ),
                            if (a.isDemo) const StatusPill(label: 'DEMO', color: AppTheme.warning),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

          const SizedBox(height: 20),
          // Monthly Pulse & Squad Standing
          if (summary != null)
            RuFiCard(
              onTap: () => onNavigateTab(3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Monthly Pulse (${summary.month})',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppTheme.textMuted),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: summary.monthlyIncome > 0
                          ? (summary.totalPersonalSpent / summary.monthlyIncome).clamp(0.0, 1.0)
                          : 0.0,
                      minHeight: 10,
                      color: summary.totalRemainingFromIncome < 0 ? AppTheme.negative : primary,
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _StatCol(label: 'Remaining', value: formatInr(summary.totalRemainingFromIncome), color: AppTheme.positive),
                      _StatCol(label: 'For Friends', value: formatInr(summary.totalSharedReceivable), color: AppTheme.warning),
                      _StatCol(label: 'Squads', value: '${state.groups.length} active', color: primary),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return RuFiCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCol extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatCol({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
        const SizedBox(height: 2),
        Text(value, style: AppTheme.moneyBase.copyWith(fontSize: 14, color: color)),
      ],
    );
  }
}
