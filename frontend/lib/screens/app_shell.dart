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
            color: Theme.of(context).colorScheme.secondary,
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
      subtitle: 'Instantly re-skin 100% of the RuFi viewport',
      builder: (ctx) => Column(
        children: state.themes.map((t) {
          final selected = t.id == state.user?.themeId;
          final spec = AppTheme.specFor(t.id);
          return GestureDetector(
            onTap: () async {
              Navigator.pop(ctx);
              await state.switchTheme(t);
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [spec.bgTop, spec.cardSurface]),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected ? Colors.white : spec.primary.withValues(alpha: 0.45),
                  width: selected ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 32,
                    decoration: BoxDecoration(
                      color: spec.primary,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.name, style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white)),
                        Text(t.tagline, style: const TextStyle(fontSize: 11, color: Colors.white70)),
                      ],
                    ),
                  ),
                  StatusPill(label: t.badgeLabel, color: spec.secondary),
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
    final isDesktop = MediaQuery.of(context).size.width >= 860;
    final theme = state.activeTheme;
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;
    final surface = Theme.of(context).colorScheme.surface;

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
          child: Column(
            children: [
              // Top Glass Command Bar (replaces heavy admin sidebar)
              Container(
                margin: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(
                  color: surface.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: primary.withValues(alpha: 0.3)),
                  boxShadow: [
                    BoxShadow(
                      color: primary.withValues(alpha: 0.14),
                      blurRadius: 20,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: RuFiPageContainer(
                  maxWidth: 1240,
                  child: Row(
                    children: [
                      // Brand Logo
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [primary, secondary]),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.auto_awesome, color: Colors.white, size: 18),
                          ),
                          const SizedBox(width: 10),
                          const Text('RuFi', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
                        ],
                      ),
                      const SizedBox(width: 24),

                      // Centered Floating Navigation Pills
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: List.generate(_destinations.length, (idx) {
                              final item = _destinations[idx];
                              final selected = idx == _selectedIndex;
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => setState(() => _selectedIndex = idx),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: selected ? primary.withValues(alpha: 0.24) : Colors.transparent,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: selected ? primary.withValues(alpha: 0.55) : Colors.transparent,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(item.icon, size: 17, color: selected ? Colors.white : AppTheme.textMuted),
                                        const SizedBox(width: 7),
                                        Text(
                                          item.label,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                                            color: selected ? Colors.white : AppTheme.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                      ),

                      // Right Command Actions: Theme Pill, Month Badge, Quick Action, Avatar
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _openThemeSwitcherSheet(context, state),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: primary.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: primary.withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.palette_rounded, size: 15, color: secondary),
                              const SizedBox(width: 6),
                              Text(
                                theme?.name ?? 'Theme',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      StatusPill(label: state.selectedMonth, color: secondary),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        onPressed: () => _openQuickAddSheet(context),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Quick Action'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        ),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: () => setState(() => _selectedIndex = 4),
                        child: AnimeAvatar(
                          displayName: state.user?.displayName ?? 'User',
                          avatarUrl: state.user?.avatarUrl,
                          accentHex: state.user?.accentColor ?? '#7C3AED',
                          serverOrigin: state.api.serverOrigin,
                          radius: 17,
                        ),
                      ),
                    ],
                  ),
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
