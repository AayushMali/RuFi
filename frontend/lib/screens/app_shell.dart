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

  void _openThemeSwitcherSheet(BuildContext context, AppStateProvider state) {
    showRuFiSheet(
      context: context,
      title: 'Switch Anime Theme',
      subtitle: 'Instantly re-skin the entire RuFi interface',
      builder: (ctx) => Column(
        children: state.themes.map((t) {
          final selected = t.id == state.user?.themeId;
          final s = AppTheme.hexToColor(t.bannerGradientStart);
          final e = AppTheme.hexToColor(t.bannerGradientEnd);
          return GestureDetector(
            onTap: () async {
              Navigator.pop(ctx);
              await state.switchTheme(t);
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [s, e]),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected ? Colors.white : Colors.white.withValues(alpha: 0.14),
                  width: selected ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.name, style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white)),
                        Text(t.tagline, style: const TextStyle(fontSize: 11, color: Colors.white70)),
                      ],
                    ),
                  ),
                  StatusPill(label: t.badgeLabel, color: Colors.white),
                ],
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
    final isDesktop = MediaQuery.of(context).size.width >= 840;
    final theme = state.activeTheme;
    final gradStart = AppTheme.hexToColor(theme?.bannerGradientStart ?? '#31105E');
    final gradEnd = AppTheme.hexToColor(theme?.bannerGradientEnd ?? '#0E7490');
    final primary = Theme.of(context).colorScheme.primary;

    final pages = [
      HomeScreen(onNavigateTab: (i) => setState(() => _selectedIndex = i)),
      const TransactionsScreen(),
      const SquadScreen(),
      const BudgetsScreen(),
      const ProfileScreen(),
    ];

    if (isDesktop) {
      return Scaffold(
        body: RuFiAmbientBackground(
          child: Row(
            children: [
              Container(
                width: 264,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.9),
                  border: Border(right: BorderSide(color: primary.withValues(alpha: 0.2))),
                ),
                child: Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.all(14),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [gradStart, gradEnd]),
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: primary.withValues(alpha: 0.25),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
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
                          return Container(
                            margin: const EdgeInsets.only(bottom: 4),
                            decoration: BoxDecoration(
                              color: selected ? primary.withValues(alpha: 0.18) : Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                              border: selected
                                  ? Border.all(color: primary.withValues(alpha: 0.4))
                                  : null,
                            ),
                            child: ListTile(
                              leading: Icon(item.icon, color: selected ? primary : AppTheme.textMuted),
                              title: Text(
                                item.label,
                                style: TextStyle(
                                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                                  color: selected ? Colors.white : AppTheme.textMuted,
                                ),
                              ),
                              onTap: () => setState(() => _selectedIndex = idx),
                            ),
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: OutlinedButton.icon(
                        onPressed: () => _openThemeSwitcherSheet(context, state),
                        icon: Icon(Icons.palette_rounded, size: 18, color: primary),
                        label: Text(theme?.name ?? 'Switch Theme', overflow: TextOverflow.ellipsis),
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(42)),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: pages[_selectedIndex]),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: RuFiAmbientBackground(child: pages[_selectedIndex]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openQuickAddSheet(context),
        backgroundColor: primary,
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
