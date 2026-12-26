import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';
import 'sms_import_screen.dart';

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

    return RefreshIndicator(
      onRefresh: state.refreshAll,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 44, 16, 96),
        children: [
          // Anime Discord-style hero banner
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                colors: [startColor, endColor],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(color: Colors.white12),
            ),
            padding: const EdgeInsets.all(20),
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
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.black38,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  theme?.badgeLabel ?? 'SHINOBI',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.0,
                                  ),
                                ),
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
                const SizedBox(height: 18),
                const Text(
                  'Total Across Accounts',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  formatInr(state.totalBalance),
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Quick Actions Row
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ActionChip(
                avatar: const Icon(Icons.sms_rounded, size: 18),
                label: const Text('Paste Bank SMS'),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SmsImportScreen()),
                  );
                },
              ),
              ActionChip(
                avatar: const Icon(Icons.groups_rounded, size: 18),
                label: const Text('Open Squad'),
                onPressed: () => onNavigateTab(2),
              ),
              ActionChip(
                avatar: const Icon(Icons.auto_fix_high_rounded, size: 18),
                label: const Text('Seed 8-Friend Demo'),
                onPressed: () async {
                  await state.seedDemoSquad();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Demo squad & sample data loaded (tagged DEMO)')),
                    );
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Budget Utilization Overview
          if (summary != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Monthly Budget (${summary.month})',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                        TextButton(
                          onPressed: () => onNavigateTab(3),
                          child: const Text('Manage'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _MetricTile(
                            label: 'Income',
                            value: formatInr(summary.monthlyIncome),
                            color: AppTheme.positive,
                          ),
                        ),
                        Expanded(
                          child: _MetricTile(
                            label: 'Personal Spent',
                            value: formatInr(summary.totalPersonalSpent),
                            color: AppTheme.negative,
                          ),
                        ),
                        Expanded(
                          child: _MetricTile(
                            label: 'Remaining',
                            value: formatInr(summary.totalRemainingFromIncome),
                            color: state.activeAccentColor,
                          ),
                        ),
                      ],
                    ),
                    if (summary.totalSharedReceivable > 0) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Paid for friends (excluded from personal spend): ${formatInr(summary.totalSharedReceivable)}',
                        style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ),

          const SizedBox(height: 16),
          // Bank Accounts Preview
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Your Accounts',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      TextButton(
                        onPressed: () => onNavigateTab(4),
                        child: const Text('Manage'),
                      ),
                    ],
                  ),
                  if (state.accounts.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'No bank accounts added yet. Add one in Profile -> Bank Accounts.',
                        style: TextStyle(color: AppTheme.textMuted),
                      ),
                    )
                  else
                    ...state.accounts.map(
                      (a) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: AppTheme.panelElevated,
                          child: Icon(
                            a.isPrimary ? Icons.star_rounded : Icons.account_balance_rounded,
                            color: a.isPrimary ? AppTheme.warning : state.activeAccentColor,
                          ),
                        ),
                        title: Row(
                          children: [
                            Text('${a.bankName} — ${a.nickname}'),
                            if (a.isDemo)
                              Container(
                                margin: const EdgeInsets.only(left: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppTheme.warning.withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'DEMO',
                                  style: TextStyle(fontSize: 9, color: AppTheme.warning),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Text(
                          a.maskedAccount.isEmpty ? a.accountType : '${a.accountType} • ${a.maskedAccount}',
                          style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                        ),
                        trailing: Text(
                          formatInr(a.currentBalance),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: color),
        ),
      ],
    );
  }
}
