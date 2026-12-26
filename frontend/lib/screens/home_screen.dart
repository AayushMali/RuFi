import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';
import '../widgets/rufi_widgets.dart';
import 'sms_import_screen.dart';
import 'transactions_screen.dart';

class HomeScreen extends StatefulWidget {
  final void Function(int tabIndex) onNavigateTab;

  const HomeScreen({super.key, required this.onNavigateTab});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _inlineSmsCtrl = TextEditingController();

  @override
  void dispose() {
    _inlineSmsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final isWide = MediaQuery.of(context).size.width >= 920;

    return RefreshIndicator(
      onRefresh: state.refreshAll,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, isWide ? 14 : 40, 20, 100),
        child: RuFiPageContainer(
          maxWidth: 1240,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // TIER 1: Top Hero Strip (Split: Anime Identity & Net Worth | Income vs Spend Sparkline)
              _TopHeroStrip(state: state, isWide: isWide),
              const SizedBox(height: 18),

              // TIER 2: Middle Row (Bank Account Cards | Budget Donut Pulse | Squad Net Standing)
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: _AccountsSection(state: state, onNavigateTab: widget.onNavigateTab)),
                    const SizedBox(width: 16),
                    Expanded(flex: 4, child: _MonthlyPulseCard(state: state, onNavigateTab: widget.onNavigateTab)),
                    const SizedBox(width: 16),
                    Expanded(flex: 3, child: _SquadStandingCard(state: state, onNavigateTab: widget.onNavigateTab)),
                  ],
                )
              else ...[
                _AccountsSection(state: state, onNavigateTab: widget.onNavigateTab),
                const SizedBox(height: 14),
                _MonthlyPulseCard(state: state, onNavigateTab: widget.onNavigateTab),
                const SizedBox(height: 14),
                _SquadStandingCard(state: state, onNavigateTab: widget.onNavigateTab),
              ],
              const SizedBox(height: 18),

              // TIER 3: Bottom Row (Recent Activity Feed | Inline Quick SMS Paste Box)
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 7, child: _RecentActivityFeed(state: state, onNavigateTab: widget.onNavigateTab)),
                    const SizedBox(width: 16),
                    Expanded(flex: 5, child: _InlineSmsPasteCard(controller: _inlineSmsCtrl, state: state)),
                  ],
                )
              else ...[
                _InlineSmsPasteCard(controller: _inlineSmsCtrl, state: state),
                const SizedBox(height: 14),
                _RecentActivityFeed(state: state, onNavigateTab: widget.onNavigateTab),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TopHeroStrip extends StatelessWidget {
  final AppStateProvider state;
  final bool isWide;

  const _TopHeroStrip({required this.state, required this.isWide});

  @override
  Widget build(BuildContext context) {
    final user = state.user;
    final theme = state.activeTheme;
    final spec = AppTheme.specFor(user?.themeId);
    final summary = state.budgetSummary;

    ImageProvider? bannerImage;
    if (user?.bannerUrl != null && user!.bannerUrl!.isNotEmpty) {
      final url = user.bannerUrl!.startsWith('http')
          ? user.bannerUrl!
          : '${state.api.serverOrigin}${user.bannerUrl}';
      bannerImage = NetworkImage(url);
    }

    final identityPane = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AnimeAvatar(
              displayName: user?.displayName ?? 'User',
              avatarUrl: user?.avatarUrl,
              accentHex: user?.accentColor ?? '#7C3AED',
              serverOrigin: state.api.serverOrigin,
              radius: 26,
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
                      StatusPill(label: theme?.badgeLabel ?? 'SHINOBI', color: spec.secondary),
                    ],
                  ),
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
              StatusPill(label: 'IN ${formatInr(summary.monthlyIncome)}', color: AppTheme.positive),
              StatusPill(label: 'OUT ${formatInr(summary.totalPersonalSpent)}', color: spec.secondary),
            ],
          ),
        ],
      ],
    );

    final sparklinePane = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('CASHFLOW SPARKLINE', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
            StatusPill(label: '${state.transactions.length} TXNS', color: spec.secondary),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 88,
          width: double.infinity,
          child: CustomPaint(
            painter: _CashflowSparklinePainter(
              transactions: state.transactions.take(12).toList(),
              lineColor: spec.secondary,
              fillColor: spec.primary,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Remaining: ${formatInr(summary?.totalRemainingFromIncome ?? 0)}',
              style: AppTheme.moneyBase.copyWith(fontSize: 12, color: AppTheme.positive),
            ),
            Text(
              'For Friends: ${formatInr(summary?.totalSharedReceivable ?? 0)}',
              style: AppTheme.moneyBase.copyWith(fontSize: 12, color: AppTheme.warning),
            ),
          ],
        ),
      ],
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [spec.bgTop, spec.cardSurface],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        image: bannerImage != null
            ? DecorationImage(
                image: bannerImage,
                fit: BoxFit.cover,
                colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: 0.55), BlendMode.darken),
              )
            : null,
        border: Border.all(color: spec.primary.withValues(alpha: 0.55), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: spec.primary.withValues(alpha: 0.24),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      padding: const EdgeInsets.all(22),
      child: isWide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 6, child: identityPane),
                Container(
                  width: 1,
                  height: 140,
                  margin: const EdgeInsets.symmetric(horizontal: 24),
                  color: spec.primary.withValues(alpha: 0.3),
                ),
                Expanded(flex: 5, child: sparklinePane),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                identityPane,
                const SizedBox(height: 18),
                sparklinePane,
              ],
            ),
    );
  }
}

class _CashflowSparklinePainter extends CustomPainter {
  final List<TransactionModel> transactions;
  final Color lineColor;
  final Color fillColor;

  _CashflowSparklinePainter({
    required this.transactions,
    required this.lineColor,
    required this.fillColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final values = transactions.isEmpty
        ? [100.0, 240.0, 180.0, 320.0, 280.0, 410.0]
        : transactions.reversed
            .map((t) => t.direction == 'credit' ? t.amount : -t.amount * 0.6)
            .toList();

    // Build cumulative curve
    final points = <double>[];
    double acc = 0;
    for (final v in values) {
      acc += v;
      points.add(acc);
    }
    if (points.length == 1) points.add(points.first);

    final minV = points.reduce(math.min);
    final maxV = points.reduce(math.max);
    final span = (maxV - minV).abs() < 1e-6 ? 1.0 : (maxV - minV);

    final path = Path();
    final fillPath = Path();
    for (int i = 0; i < points.length; i++) {
      final x = (i / (points.length - 1)) * size.width;
      final norm = (points[i] - minV) / span;
      final y = size.height - (norm * (size.height - 14) + 7);
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }
    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [fillColor.withValues(alpha: 0.35), Colors.transparent],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _CashflowSparklinePainter oldDelegate) => true;
}

class _AccountsSection extends StatelessWidget {
  final AppStateProvider state;
  final void Function(int) onNavigateTab;

  const _AccountsSection({required this.state, required this.onNavigateTab});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;
    return RuFiCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Bank Accounts', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Self Transfer',
                    onPressed: () => TransactionsScreen.showTransferSheet(context),
                    icon: Icon(Icons.swap_horiz_rounded, size: 19, color: secondary),
                  ),
                  TextButton(onPressed: () => onNavigateTab(4), child: const Text('Manage')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (state.accounts.isEmpty)
            OutlinedButton.icon(
              onPressed: () => onNavigateTab(4),
              icon: const Icon(Icons.add),
              label: const Text('Add Bank Account'),
            )
          else
            SizedBox(
              height: 132,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: state.accounts.length,
                itemBuilder: (_, idx) {
                  final a = state.accounts[idx];
                  final digits = a.maskedAccount.replaceAll(RegExp(r'[^0-9]'), '');
                  return Container(
                    width: 214,
                    margin: const EdgeInsets.only(right: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: LinearGradient(
                        colors: [
                          primary.withValues(alpha: a.isPrimary ? 0.34 : 0.16),
                          Theme.of(context).colorScheme.surface,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      border: Border.all(
                        color: a.isPrimary ? primary : primary.withValues(alpha: 0.28),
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
                                Icon(Icons.sim_card_rounded, size: 16, color: secondary),
                                const SizedBox(width: 6),
                                Text(a.bankName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                              ],
                            ),
                            if (a.isPrimary) const Icon(Icons.star_rounded, color: AppTheme.warning, size: 16),
                          ],
                        ),
                        Text(formatInr(a.currentBalance), style: AppTheme.moneyBase.copyWith(fontSize: 20)),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              digits.isEmpty ? a.nickname : '•••• $digits',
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
      ),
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
    final secondary = Theme.of(context).colorScheme.secondary;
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
          ? '▲ ${deltaPct.toStringAsFixed(0)}%'
          : '▼ ${(-deltaPct).toStringAsFixed(0)}%';
      momColor = deltaPct > 0 ? AppTheme.negative : AppTheme.positive;
    }

    return RuFiCard(
      hudCorners: true,
      onTap: () => onNavigateTab(3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Budget Pulse', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              if (momLabel != null) StatusPill(label: momLabel, color: momColor),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              SizedBox(
                width: 82,
                height: 82,
                child: CustomPaint(
                  painter: _PulseRingPainter(
                    ratio: pct.clamp(0.0, 1.0),
                    color: summary.totalRemainingFromIncome < 0 ? AppTheme.negative : secondary,
                  ),
                  child: Center(
                    child: Text(
                      '${(pct * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Remaining', style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                    Text(formatInr(summary.totalRemainingFromIncome), style: AppTheme.moneyBase.copyWith(fontSize: 16, color: AppTheme.positive)),
                    const SizedBox(height: 6),
                    Text('Spent: ${formatInr(summary.totalPersonalSpent)}', style: TextStyle(fontSize: 12, color: primary)),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Squads', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              StatusPill(label: '${state.groups.length} ACTIVE', color: primary),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            state.groups.isEmpty
                ? 'Start a squad or seed the 8-friend anime demo.'
                : state.groups.map((g) => '• ${g.name}').take(3).join('\n'),
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 12, height: 1.5),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => onNavigateTab(2),
                  child: const Text('Open'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () async {
                  await state.seedDemoSquad();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Demo squad loaded (DEMO)')),
                    );
                  }
                },
                child: const Text('Demo'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecentActivityFeed extends StatelessWidget {
  final AppStateProvider state;
  final void Function(int) onNavigateTab;

  const _RecentActivityFeed({required this.state, required this.onNavigateTab});

  @override
  Widget build(BuildContext context) {
    final recent = state.transactions.take(5).toList();
    return RuFiCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Recent Activity', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              TextButton(onPressed: () => onNavigateTab(1), child: const Text('View All')),
            ],
          ),
          if (recent.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text('No transactions yet. Paste a bank SMS on the right!', style: TextStyle(color: AppTheme.textMuted)),
            )
          else
            ...recent.map((tx) {
              final isCredit = tx.direction == 'credit';
              return ListTile(
                contentPadding: EdgeInsets.zero,
                onTap: () => onNavigateTab(1),
                leading: CircleAvatar(
                  backgroundColor: (isCredit ? AppTheme.positive : AppTheme.negative).withValues(alpha: 0.16),
                  child: Icon(
                    isCredit ? Icons.south_west_rounded : Icons.north_east_rounded,
                    color: isCredit ? AppTheme.positive : AppTheme.negative,
                    size: 18,
                  ),
                ),
                title: Text(
                  tx.description.isEmpty ? (tx.counterparty ?? 'Transaction') : tx.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  '${DateFormat('dd MMM, hh:mm a').format(tx.occurredAt.toLocal())} • ${tx.kind}',
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
                ),
                trailing: Text(
                  '${isCredit ? '+' : '-'}${formatInr(tx.amount)}',
                  style: AppTheme.moneyBase.copyWith(
                    fontSize: 14,
                    color: isCredit ? AppTheme.positive : AppTheme.negative,
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _InlineSmsPasteCard extends StatelessWidget {
  final TextEditingController controller;
  final AppStateProvider state;

  const _InlineSmsPasteCard({required this.controller, required this.state});

  @override
  Widget build(BuildContext context) {
    final secondary = Theme.of(context).colorScheme.secondary;
    return RuFiCard(
      hudCorners: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.sms_rounded, color: secondary, size: 18),
              const SizedBox(width: 8),
              const Text('Quick SMS Import', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Paste any bank SMS alert here to parse and log immediately.',
            style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            maxLines: 4,
            decoration: const InputDecoration(
              hintText: 'e.g. Your A/c XX1234 is debited by Rs.450.00 towards UPI payment to Rahul.',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () {
              final text = controller.text.trim();
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SmsImportScreen(initialText: text)),
              );
            },
            icon: const Icon(Icons.document_scanner_rounded, size: 18),
            label: const Text('Parse & Review'),
          ),
        ],
      ),
    );
  }
}
