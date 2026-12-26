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
          maxWidth: 1180,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TopHeroStrip(state: state, isWide: isWide),
              const SizedBox(height: 16),
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 7,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _AccountsSection(state: state, onNavigateTab: widget.onNavigateTab),
                          const SizedBox(height: 16),
                          _RecentActivityFeed(state: state, onNavigateTab: widget.onNavigateTab),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _MonthlyPulseCard(state: state, onNavigateTab: widget.onNavigateTab),
                          const SizedBox(height: 16),
                          _SquadStandingCard(state: state, onNavigateTab: widget.onNavigateTab),
                          const SizedBox(height: 16),
                          _InlineSmsPasteCard(controller: _inlineSmsCtrl, state: state),
                        ],
                      ),
                    ),
                  ],
                )
              else ...[
                _AccountsSection(state: state, onNavigateTab: widget.onNavigateTab),
                const SizedBox(height: 14),
                _MonthlyPulseCard(state: state, onNavigateTab: widget.onNavigateTab),
                const SizedBox(height: 14),
                _SquadStandingCard(state: state, onNavigateTab: widget.onNavigateTab),
                const SizedBox(height: 14),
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
                      StatusPill(label: theme?.badgeLabel ?? 'SHINOBI', neutral: true),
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
          const SizedBox(height: 14),
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('MONTHLY INCOME', style: TextStyle(color: Colors.white60, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
                  const SizedBox(height: 2),
                  Text(formatInr(summary.monthlyIncome), style: AppTheme.moneyBase.copyWith(fontSize: 15, color: AppTheme.positive)),
                ],
              ),
              const SizedBox(width: 28),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('PERSONAL SPENT', style: TextStyle(color: Colors.white60, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
                  const SizedBox(height: 2),
                  Text(formatInr(summary.totalPersonalSpent), style: AppTheme.moneyBase.copyWith(fontSize: 15, color: Colors.white)),
                ],
              ),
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
            StatusPill(label: '${state.transactions.length} TXNS', neutral: true),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 88,
          width: double.infinity,
          child: state.transactions.length < 2
              ? Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                  ),
                  child: const Text(
                    'Need 2+ transactions to plot cashflow trend',
                    style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
                  ),
                )
              : CustomPaint(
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
        borderRadius: BorderRadius.circular(20),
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
        border: Border.all(color: Colors.white.withValues(alpha: 0.14), width: 1),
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
                  color: Colors.white.withValues(alpha: 0.14),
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
    final values = transactions.reversed
        .map((t) => t.direction == 'credit' ? t.amount : -t.amount * 0.6)
        .toList();

    final points = <double>[];
    double acc = 0;
    for (final v in values) {
      acc += v;
      points.add(acc);
    }
    if (points.length < 2) return;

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
                  OutlinedButton(
                    onPressed: () => TransactionsScreen.showTransferSheet(context),
                    child: const Text('Transfer'),
                  ),
                  const SizedBox(width: 8),
                  TextButton(onPressed: () => onNavigateTab(4), child: const Text('Manage')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (state.accounts.isEmpty)
            OutlinedButton.icon(
              onPressed: () => onNavigateTab(4),
              icon: const Icon(Icons.add),
              label: const Text('Add Bank Account'),
            )
          else
            SizedBox(
              height: 128,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: state.accounts.length,
                itemBuilder: (_, idx) {
                  final a = state.accounts[idx];
                  final digits = a.maskedAccount.replaceAll(RegExp(r'[^0-9]'), '');
                  return Container(
                    width: 220,
                    margin: const EdgeInsets.only(right: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: LinearGradient(
                        colors: [
                          primary.withValues(alpha: a.isPrimary ? 0.28 : 0.12),
                          Theme.of(context).colorScheme.surface,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      border: Border.all(
                        color: a.isPrimary
                            ? primary.withValues(alpha: 0.6)
                            : Colors.white.withValues(alpha: 0.1),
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
                                Icon(Icons.sim_card_rounded, size: 15, color: secondary),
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
                              digits.isEmpty ? a.nickname : '${a.nickname} •••• $digits',
                              style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
                            ),
                            if (a.isDemo) const StatusPill(label: 'DEMO', neutral: true),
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
          const SizedBox(height: 14),
          Row(
            children: [
              SizedBox(
                width: 78,
                height: 78,
                child: CustomPaint(
                  painter: _PulseRingPainter(
                    ratio: pct.clamp(0.0, 1.0),
                    color: summary.totalRemainingFromIncome < 0 ? AppTheme.negative : secondary,
                  ),
                  child: Center(
                    child: Text(
                      '${(pct * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Remaining', style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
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
    return RuFiCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text('Squads', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              StatusPill(label: '${state.groups.length} ACTIVE', neutral: true),
              const Spacer(),
              TextButton(
                onPressed: () async {
                  await state.seedDemoSquad();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Demo squad loaded (DEMO)')),
                    );
                  }
                },
                child: const Text('Seed Demo', style: TextStyle(fontSize: 12)),
              ),
              const SizedBox(width: 4),
              FilledButton(
                onPressed: () => onNavigateTab(2),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
                child: const Text('Open'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            state.groups.isEmpty
                ? 'Start a squad or seed the 8-friend anime demo.'
                : state.groups.map((g) => '• ${g.name}').take(3).join('\n'),
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 12, height: 1.5),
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
                dense: true,
                onTap: () => onNavigateTab(1),
                leading: CircleAvatar(
                  radius: 17,
                  backgroundColor: (isCredit ? AppTheme.positive : AppTheme.negative).withValues(alpha: 0.16),
                  child: Icon(
                    isCredit ? Icons.south_west_rounded : Icons.north_east_rounded,
                    color: isCredit ? AppTheme.positive : AppTheme.negative,
                    size: 16,
                  ),
                ),
                title: Text(
                  tx.description.isEmpty ? (tx.counterparty ?? 'Transaction') : tx.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                subtitle: Text(
                  '${DateFormat('dd MMM, hh:mm a').format(tx.occurredAt.toLocal())} • ${tx.kind}',
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
                ),
                trailing: Text(
                  '${isCredit ? '+' : '-'}${formatInr(tx.amount)}',
                  style: AppTheme.moneyBase.copyWith(
                    fontSize: 13,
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
      padding: const EdgeInsets.all(18),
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
          const SizedBox(height: 10),
          TextField(
            controller: controller,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'e.g. Your A/c XX1234 is debited by Rs.450.00 towards UPI payment to Rahul.',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SmsImportScreen(initialText: text)),
              );
            },
            child: const Text('Parse & Review'),
          ),
        ],
      ),
    );
  }
}
