import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';
import '../widgets/rufi_widgets.dart';
import 'budgets_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'sms_import_screen.dart';
import 'squad_screen.dart';
import 'transactions_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;

  static const _destinations = [
    (label: 'Home', icon: Icons.dashboard_rounded),
    (label: 'Transactions', icon: Icons.receipt_long_rounded),
    (label: 'Squad', icon: Icons.groups_rounded),
    (label: 'Budgets', icon: Icons.pie_chart_rounded),
    (label: 'Profile', icon: Icons.person_rounded),
  ];

  void _openQuickAddSheet(BuildContext context) {
    showRuFiSheet(
      context: context,
      title: 'Quick Action',
      subtitle: 'Log activity or import bank SMS alerts',
      builder: (ctx) => Column(
        children: [
          _QuickSheetTile(
            icon: Icons.sms_rounded,
            color: const Color(0xFF22D3EE),
            title: 'Import Bank SMS Batch',
            subtitle: 'Paste one or multiple bank alerts for review',
            onTap: () {
              Navigator.pop(ctx);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const SmsImportScreen()));
            },
          ),
          _QuickSheetTile(
            icon: Icons.add_card_rounded,
            color: Theme.of(context).colorScheme.primary,
            title: 'Log Manual Transaction',
            subtitle: 'Record a debit or credit on any account',
            onTap: () {
              Navigator.pop(ctx);
              setState(() => _selectedIndex = 1);
              TransactionsScreen.showAddTransactionSheet(context);
            },
          ),
          _QuickSheetTile(
            icon: Icons.swap_horiz_rounded,
            color: AppTheme.positive,
            title: 'Self Transfer',
            subtitle: 'Atomically move funds between your accounts',
            onTap: () {
              Navigator.pop(ctx);
              setState(() => _selectedIndex = 1);
              TransactionsScreen.showTransferSheet(context);
            },
          ),
          _QuickSheetTile(
            icon: Icons.group_add_rounded,
            color: AppTheme.warning,
            title: 'Split Squad Bill',
            subtitle: 'Open Squad Ledger to split an expense',
            onTap: () {
              Navigator.pop(ctx);
              setState(() => _selectedIndex = 2);
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final isDesktop = MediaQuery.of(context).size.width >= 840;
    final theme = state.activeTheme;
    final gradStart = AppTheme.hexToColor(theme?.bannerGradientStart ?? '#31105E');
    final gradEnd = AppTheme.hexToColor(theme?.bannerGradientEnd ?? '#0E7490');

    final pages = [
      HomeScreen(onNavigateTab: (i) => setState(() => _selectedIndex = i)),
      const TransactionsScreen(),
      const SquadScreen(),
      const BudgetsScreen(),
      const ProfileScreen(),
    ];

    if (isDesktop) {
      return Scaffold(
        body: Row(
          children: [
            Container(
              width: 256,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(right: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
              ),
              child: Column(
                children: [
                  Container(
                    margin: const EdgeInsets.all(14),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [gradStart, gradEnd]),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        AnimeAvatar(
                          displayName: state.user?.displayName ?? 'User',
                          avatarUrl: state.user?.avatarUrl,
                          accentHex: state.user?.accentColor ?? '#7C3AED',
                          serverOrigin: state.api.serverOrigin,
                          radius: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                state.user?.displayName ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
                              ),
                              const SizedBox(height: 2),
                              StatusPill(label: theme?.badgeLabel ?? 'SHINOBI', color: Colors.white),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: FilledButton.icon(
                      onPressed: () => _openQuickAddSheet(context),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Quick Action'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      itemCount: _destinations.length,
                      itemBuilder: (context, idx) {
                        final item = _destinations[idx];
                        final selected = idx == _selectedIndex;
                        final primary = Theme.of(context).colorScheme.primary;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 4),
                          decoration: BoxDecoration(
                            color: selected ? primary.withValues(alpha: 0.16) : Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: ListTile(
                            leading: Icon(item.icon, color: selected ? primary : AppTheme.textMuted),
                            title: Text(
                              item.label,
                              style: TextStyle(
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                color: selected ? Colors.white : AppTheme.textMuted,
                              ),
                            ),
                            onTap: () => setState(() => _selectedIndex = idx),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: pages[_selectedIndex]),
          ],
        ),
      );
    }

    return Scaffold(
      body: pages[_selectedIndex],
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openQuickAddSheet(context),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Quick Add', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (i) => setState(() => _selectedIndex = i),
        destinations: _destinations
            .map((d) => NavigationDestination(icon: Icon(d.icon), label: d.label))
            .toList(),
      ),
    );
  }
}

class _QuickSheetTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _QuickSheetTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return RuFiCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                Text(subtitle, style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
        ],
      ),
    );
  }
}
