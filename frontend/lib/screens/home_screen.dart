import 'dart:math' as math;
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
    final isWide = MediaQuery.of(context).size.width >= 900;

    return RefreshIndicator(
      onRefresh: state.refreshAll,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, isWide ? 24 : 40, 20, 100),
        child: RuFiPageContainer(
          maxWidth: 1180,
          child: isWide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 7,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _HeroBalanceCard(state: state),
                          const SizedBox(height: 16),
                          _QuickActionsGrid(state: state, onNavigateTab: onNavigateTab),
                          const SizedBox(height: 20),
                          _AccountsCarousel(state: state, onNavigateTab: onNavigateTab),
                        ],
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _MonthlyPulseCard(state: state, onNavigateTab: onNavigateTab),
                          const SizedBox(height: 16),
                          _SquadStandingCard(state: state, onNavigateTab: onNavigateTab),
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HeroBalanceCard(state: state),
                    const SizedBox(height: 16),
                    _QuickActionsGrid(state: state, onNavigateTab: onNavigateTab),
                    const SizedBox(height: 20),
                    _AccountsCarousel(state: state, onNavigateTab: onNavigateTab),
                    const SizedBox(height: 18),
                    _MonthlyPulseCard(state: state, onNavigateTab: onNavigateTab),
                    const SizedBox(height: 16),
                    _SquadStandingCard(state: state, onNavigateTab: onNavigateTab),
                  ],
                ),
        ),
      ),
    );
  }
}

class _HeroBalanceCard extends StatelessWidget {
  final AppStateProvider state;

  const _HeroBalanceCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final user = state.user;
    final theme = state.activeTheme;
    final startColor = AppTheme.hexToColor(theme?.bannerGradientStart ?? '#31105E');
    final endColor = AppTheme.hexToColor(theme?.bannerGradientEnd ?? '#0E7490');
    final primary = Theme.of(context).colorScheme.primary;
    final summary = state.budgetSummary;

    ImageProvider? bannerImage;
    if (user?.bannerUrl != null && user!.bannerUrl!.isNotEmpty) {
      final url = user.bannerUrl!.startsWith('http')
          ? user.bannerUrl!
          : '${state.api.serverOrigin}${user.bannerUrl}';
      bannerImage = NetworkImage(url);
    }

    return Container(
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
                colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: 0.45), BlendMode.darken),
              )
            : null,
        border: Border.all(color: primary.withValues(alpha: 0.5), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: 0.25),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: CustomPaint(
        painter: _HeroGridPainter(color: Colors.white.withValues(alpha: 0.06)),
        child: Padding(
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
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusPill(label: theme?.badgeLabel ?? 'SHINOBI', color: Colors.white),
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
              const SizedBox(height: 22),
              const Text(
                'NET BALANCE ACROSS ACCOUNTS',
                style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.0),
              ),
              const SizedBox(height: 4),
              Text(
                formatInr(state.totalBalance),
                style: AppTheme.moneyBase.copyWith(fontSize: 34, color: Colors.white),
              ),
              if (summary != null) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    StatusPill(label: 'INCOME ${formatInr(summary.monthlyIncome)}', color: Colors.white),
                    StatusPill(label: 'PERSONAL ${formatInr(summary.totalPersonalSpent)}', color: Colors.white),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroGridPainter extends CustomPainter {
  final Color color;

  _HeroGridPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    const step = 28.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _HeroGridPainter oldDelegate) => false;
}

class _QuickActionsGrid extends StatelessWidget {
  final AppStateProvider state;
  final void Function(int) onNavigateTab;

  const _QuickActionsGrid({required this.state, required this.onNavigateTab});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;
    final cols = MediaQuery.of(context).size.width >= 550 ? 4 : 2;
    return GridView.count(
      crossAxisCount: cols,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: cols == 4 ? 2.1 : 2.5,
      children: [
        _QuickActionTile(
          icon: Icons.sms_rounded,
          label: 'Scan SMS',
          color: secondary,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SmsImportScreen())),
        ),
        _QuickActionTile(
          icon: Icons.swap_horiz_rounded,
          label: 'Transfer',
          color: AppTheme.positive,
          onTap: () => TransactionsScreen.showTransferSheet(context),
        ),
        _QuickActionTile(
          icon: Icons.groups_rounded,
          label: 'Split Bill',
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
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
              }
            }
          },
        ),
      ],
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      accentBorder: color.withValues(alpha: 0.35),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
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

class _AccountsCarousel extends StatelessWidget {
  final AppStateProvider state;
  final void Function(int) onNavigateTab;

  const _AccountsCarousel({required this.state, required this.onNavigateTab});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
            height: 144,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: state.accounts.length,
              itemBuilder: (_, idx) {
                final a = state.accounts[idx];
                final digits = a.maskedAccount.replaceAll(RegExp(r'[^0-9]'), '');
                return Container(
                  width: 236,
                  margin: const EdgeInsets.only(right: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: LinearGradient(
                      colors: [
                        Theme.of(context).colorScheme.surface,
                        a.isPrimary
                            ? primary.withValues(alpha: 0.28)
                            : primary.withValues(alpha: 0.08),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    border: Border.all(
                      color: a.isPrimary
                          ? primary.withValues(alpha: 0.6)
                          : primary.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.sim_card_rounded, size: 18, color: primary),
                              const SizedBox(width: 6),
                              Text(a.bankName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            ],
                          ),
                          if (a.isPrimary) const Icon(Icons.star_rounded, color: AppTheme.warning, size: 18),
                        ],
                      ),
                      Text(
                        formatInr(a.currentBalance),
                        style: AppTheme.moneyBase.copyWith(fontSize: 22),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            digits.isEmpty ? a.nickname : '${a.nickname} •••• $digits',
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
      ],
    );
  }
}

class _MonthlyPulseCard extends StatelessWidget {
  final AppStateProvider state;
  final void Function(int) onNavigateTab;

  const _MonthlyPulseCard({required this.state, required this.onNavigateTab});

  @override
  Widget build(BuildContext context) {
    final summary = state.budgetSummary;
    final primary = Theme.of(context).colorScheme.primary;
    if (summary == null) return const SizedBox.shrink();

    final pct = summary.monthlyIncome > 0
        ? (summary.totalPersonalSpent / summary.monthlyIncome).clamp(0.0, 1.5)
        : 0.0;

    final prev = summary.previousMonthSpent;
    String? momLabel;
    Color momColor = AppTheme.positive;
    if (prev > 0) {
      final deltaPct = ((summary.totalPersonalSpent - prev) / prev) * 100;
      momLabel = deltaPct >= 0
          ? '▲ ${deltaPct.toStringAsFixed(0)}% vs last mo'
          : '▼ ${(-deltaPct).toStringAsFixed(0)}% vs last mo';
      momColor = deltaPct > 0 ? AppTheme.negative : AppTheme.positive;
    }

    return RuFiCard(
      hudCorners: true,
      glow: true,
      onTap: () => onNavigateTab(3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Monthly Pulse (${summary.month})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              if (momLabel != null) StatusPill(label: momLabel, color: momColor),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              SizedBox(
                width: 84,
                height: 84,
                child: CustomPaint(
                  painter: _PulseRingPainter(
                    ratio: pct.clamp(0.0, 1.0),
                    color: summary.totalRemainingFromIncome < 0 ? AppTheme.negative : primary,
                  ),
                  child: Center(
                    child: Text(
                      '${(pct * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _PulseRow(label: 'Remaining', value: formatInr(summary.totalRemainingFromIncome), color: AppTheme.positive),
                    const SizedBox(height: 6),
                    _PulseRow(label: 'Personal Spent', value: formatInr(summary.totalPersonalSpent), color: Colors.white),
                    const SizedBox(height: 6),
                    _PulseRow(label: 'For Friends', value: formatInr(summary.totalSharedReceivable), color: AppTheme.warning),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PulseRow extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _PulseRow({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
        Text(value, style: AppTheme.moneyBase.copyWith(fontSize: 13, color: color)),
      ],
    );
  }
}

class _PulseRingPainter extends CustomPainter {
  final double ratio;
  final Color color;

  _PulseRingPainter({required this.ratio, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(5, 5, size.width - 10, size.height - 10);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.09)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9,
    );
    if (ratio > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * ratio,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PulseRingPainter oldDelegate) => oldDelegate.ratio != ratio || oldDelegate.color != color;
}

class _SquadStandingCard extends StatelessWidget {
  final AppStateProvider state;
  final void Function(int) onNavigateTab;

  const _SquadStandingCard({required this.state, required this.onNavigateTab});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return RuFiCard(
      onTap: () => onNavigateTab(2),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.groups_rounded, color: primary, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Squad Ledger', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  state.groups.isEmpty
                      ? 'Create a squad or seed the 8-friend demo'
                      : '${state.groups.length} active squad${state.groups.length == 1 ? '' : 's'} • Tap to view balances & settle up',
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppTheme.textMuted),
        ],
      ),
    );
  }
}
