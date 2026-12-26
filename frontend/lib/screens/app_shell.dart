import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';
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
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.panelDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Quick Action',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            ListTile(
              leading: const Icon(Icons.sms_rounded),
              title: const Text('Import Bank SMS Batch'),
              subtitle: const Text('Paste one or multiple bank alerts'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SmsImportScreen()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.add_card_rounded),
              title: const Text('Log Manual Transaction'),
              subtitle: const Text('Debit or credit on any bank account'),
              onTap: () {
                Navigator.pop(context);
                setState(() => _selectedIndex = 1);
                TransactionsScreen.showAddTransactionDialog(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.group_add_rounded),
              title: const Text('Split Squad Expense'),
              subtitle: const Text('Jump to Squad to log a shared bill'),
              onTap: () {
                Navigator.pop(context);
                setState(() => _selectedIndex = 2);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final isDesktop = MediaQuery.of(context).size.width >= 840;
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
              width: 240,
              decoration: const BoxDecoration(
                color: AppTheme.panelDark,
                border: Border(right: BorderSide(color: AppTheme.borderSubtle)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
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
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                '@${state.user?.username ?? ''}',
                                style: const TextStyle(
                                  color: AppTheme.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: FilledButton.icon(
                      onPressed: () => _openQuickAddSheet(context),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Quick Add'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.builder(
                      itemCount: _destinations.length,
                      itemBuilder: (context, idx) {
                        final item = _destinations[idx];
                        final selected = idx == _selectedIndex;
                        return ListTile(
                          selected: selected,
                          selectedTileColor: state.activeAccentColor.withOpacity(0.14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          leading: Icon(item.icon),
                          title: Text(item.label),
                          onTap: () => setState(() => _selectedIndex = idx),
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
        icon: const Icon(Icons.add_rounded),
        label: const Text('Quick Add'),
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
