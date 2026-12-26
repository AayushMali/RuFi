import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';
import '../widgets/rufi_widgets.dart';

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key});

  Future<void> _changeMonth(BuildContext context, AppStateProvider state, int deltaMonths) async {
    final parsed = DateTime.tryParse('${state.selectedMonth}-01') ?? DateTime.now();
    final next = DateTime(parsed.year, parsed.month + deltaMonths, 1);
    state.selectedMonth = DateFormat('yyyy-MM').format(next);
    try {
      await state.fetchBudgetSummary();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load month summary: $e')),
        );
      }
    }
  }

  Future<void> _setMonthlyIncomeSheet(BuildContext context, AppStateProvider state) async {
    final ctrl = TextEditingController(
      text: state.budgetSummary?.monthlyIncome.toStringAsFixed(2) ?? '',
    );
    String? error;
    await showRuFiSheet(
      context: context,
      title: 'Monthly Salary (${state.selectedMonth})',
      subtitle: 'Set your income to calculate bucket allocations',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: ctrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Monthly Income (₹)'),
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                final amt = double.tryParse(ctrl.text);
                if (amt == null || amt < 0) {
                  setModalState(() => error = 'Enter a non-negative amount');
                  return;
                }
                try {
                  await state.api.post('/budgets/income', {
                    'month': state.selectedMonth,
                    'amount': amt.toStringAsFixed(2),
                  });
                  await state.fetchBudgetSummary();
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  setModalState(() => error = e.toString());
                }
              },
              child: const Text('Save Income'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _ruleSheet(BuildContext context, AppStateProvider state, {BudgetRuleModel? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final needs = existing?.allocations.where((a) => a.bucket == 'Needs').firstOrNull?.percentage ?? 50;
    final wants = existing?.allocations.where((a) => a.bucket == 'Wants').firstOrNull?.percentage ?? 30;
    final savings = existing?.allocations.where((a) => a.bucket == 'Savings').firstOrNull?.percentage ?? 20;

    final needsCtrl = TextEditingController(text: needs.toStringAsFixed(0));
    final wantsCtrl = TextEditingController(text: wants.toStringAsFixed(0));
    final savingsCtrl = TextEditingController(text: savings.toStringAsFixed(0));
    String? error;

    await showRuFiSheet(
      context: context,
      title: existing == null ? 'Create Budget Rule' : 'Edit Budget Rule',
      subtitle: 'Allocations across Needs, Wants, and Savings must sum to 100%',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Rule Name (e.g. 40/20/40)'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: needsCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Needs %'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: wantsCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Wants %'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: savingsCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Savings %'),
                  ),
                ),
              ],
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                final n = double.tryParse(needsCtrl.text) ?? -1;
                final w = double.tryParse(wantsCtrl.text) ?? -1;
                final s = double.tryParse(savingsCtrl.text) ?? -1;
                if (n < 0 || w < 0 || s < 0 || n > 100 || w > 100 || s > 100) {
                  setModalState(() => error = 'Each bucket must be between 0% and 100%');
                  return;
                }
                if ((n + w + s - 100).abs() > 0.01) {
                  setModalState(() => error = 'Percentages must add up to 100%');
                  return;
                }
                if (nameCtrl.text.trim().isEmpty) {
                  setModalState(() => error = 'Rule name is required');
                  return;
                }
                final payload = {
                  'name': nameCtrl.text.trim(),
                  'is_selected': true,
                  'allocations': [
                    {'bucket': 'Needs', 'percentage': n.toStringAsFixed(2)},
                    {'bucket': 'Wants', 'percentage': w.toStringAsFixed(2)},
                    {'bucket': 'Savings', 'percentage': s.toStringAsFixed(2)},
                  ],
                };
                try {
                  if (existing == null) {
                    await state.api.post('/budgets/rules', payload);
                  } else {
                    await state.api.patch('/budgets/rules/${existing.id}', payload);
                  }
                  await state.fetchBudgetRules();
                  await state.fetchBudgetSummary();
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  setModalState(() => error = e.toString());
                }
              },
              child: Text(existing == null ? 'Create & Apply' : 'Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createCategorySheet(BuildContext context, AppStateProvider state) async {
    final nameCtrl = TextEditingController();
    String bucket = 'Wants';
    String? error;
    await showRuFiSheet(
      context: context,
      title: 'Add Custom Category',
      subtitle: 'Map spending to Needs, Wants, or Savings',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Category Name (e.g. Manga & Gear)'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: bucket,
              decoration: const InputDecoration(labelText: 'Budget Bucket'),
              items: const [
                DropdownMenuItem(value: 'Needs', child: Text('Needs')),
                DropdownMenuItem(value: 'Wants', child: Text('Wants')),
                DropdownMenuItem(value: 'Savings', child: Text('Savings')),
              ],
              onChanged: (v) => setModalState(() => bucket = v!),
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) {
                  setModalState(() => error = 'Category name is required');
                  return;
                }
                try {
                  await state.api.post('/budgets/categories', {
                    'name': nameCtrl.text.trim(),
                    'bucket': bucket,
                  });
                  await state.fetchCategories();
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  setModalState(() => error = e.toString());
                }
              },
              child: const Text('Add Category'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final summary = state.budgetSummary;
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;
    final isWide = MediaQuery.of(context).size.width >= 900;

    final prev = summary?.previousMonthSpent ?? 0.0;
    String? momLabel;
    Color momColor = AppTheme.positive;
    if (summary != null && prev > 0) {
      final deltaPct = ((summary.totalPersonalSpent - prev) / prev) * 100;
      momLabel = deltaPct >= 0
          ? '▲ ${deltaPct.toStringAsFixed(0)}% vs ${summary.previousMonth}'
          : '▼ ${(-deltaPct).toStringAsFixed(0)}% vs ${summary.previousMonth}';
      momColor = deltaPct > 0 ? AppTheme.negative : AppTheme.positive;
    }

    final palette = [primary, secondary, AppTheme.positive, AppTheme.warning];

    Widget leftPane = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RuFiCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(onPressed: () => _changeMonth(context, state, -1), icon: const Icon(Icons.chevron_left_rounded)),
              Text(state.selectedMonth, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              IconButton(onPressed: () => _changeMonth(context, state, 1), icon: const Icon(Icons.chevron_right_rounded)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        RuFiCard(
          hudCorners: true,
          glow: true,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('MONTHLY SALARY', style: TextStyle(color: AppTheme.textMuted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
                    const SizedBox(height: 4),
                    Text(formatInr(summary?.monthlyIncome ?? 0), style: AppTheme.moneyBase.copyWith(fontSize: 26)),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: () => _setMonthlyIncomeSheet(context, state),
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: const Text('Edit'),
              ),
            ],
          ),
        ),
        if (summary != null && summary.buckets.isNotEmpty) ...[
          const SizedBox(height: 14),
          RuFiCard(
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Allocation Breakdown', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    if (momLabel != null) StatusPill(label: momLabel, color: momColor),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    SizedBox(
                      width: 136,
                      height: 136,
                      child: CustomPaint(
                        painter: _AllocationRingPainter(buckets: summary.buckets, palette: palette),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                summary.monthlyIncome > 0
                                    ? '${((summary.totalPersonalSpent / summary.monthlyIncome) * 100).clamp(0, 999).toStringAsFixed(0)}%'
                                    : '0%',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22),
                              ),
                              const Text('UTILIZED', style: TextStyle(color: AppTheme.textMuted, fontSize: 10, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (int i = 0; i < summary.buckets.length; i++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: palette[i % palette.length],
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${summary.buckets[i].bucket} (${summary.buckets[i].percentage.toStringAsFixed(0)}%)',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );

    Widget rightPane = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Budgeting Rules', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            if (summary?.activeRule != null)
              TextButton.icon(
                onPressed: () => _ruleSheet(context, state, existing: summary!.activeRule),
                icon: const Icon(Icons.edit_rounded, size: 16),
                label: const Text('Edit Active'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 82,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: state.budgetRules.length,
            itemBuilder: (_, idx) {
              final rule = state.budgetRules[idx];
              return GestureDetector(
                onTap: () async {
                  try {
                    await state.api.post('/budgets/rules/${rule.id}/select');
                    await state.fetchBudgetRules();
                    await state.fetchBudgetSummary();
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                    }
                  }
                },
                child: Container(
                  width: 196,
                  margin: const EdgeInsets.only(right: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: rule.isSelected
                        ? primary.withValues(alpha: 0.22)
                        : Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: rule.isSelected ? primary : primary.withValues(alpha: 0.2),
                      width: rule.isSelected ? 1.8 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        rule.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      Text(
                        rule.allocations.map((a) => '${a.bucket} ${a.percentage.toStringAsFixed(0)}%').join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        if (summary != null)
          ...List.generate(summary.buckets.length, (i) {
            final b = summary.buckets[i];
            final ratio = b.allocatedAmount > 0
                ? (b.utilizedAmount / b.allocatedAmount).clamp(0.0, 1.0)
                : (b.utilizedAmount > 0 ? 1.0 : 0.0);
            final over = b.remainingAmount < 0;
            final barColor = over ? AppTheme.negative : palette[i % palette.length];
            return RuFiCard(
              margin: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${b.bucket} (${b.percentage.toStringAsFixed(0)}%)',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                      Text(
                        '${formatInr(b.utilizedAmount)} / ${formatInr(b.allocatedAmount)}',
                        style: AppTheme.moneyBase.copyWith(fontSize: 13, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 8,
                      color: barColor,
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    over ? 'Over by ${formatInr(-b.remainingAmount)}' : 'Remaining: ${formatInr(b.remainingAmount)}',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: over ? AppTheme.negative : AppTheme.positive),
                  ),
                ],
              ),
            );
          }),
        const SizedBox(height: 10),
        const Text('Categories', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: state.categories
              .map((c) => StatusPill(label: '${c.name} • ${c.bucket}', color: primary))
              .toList(),
        ),
      ],
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 100),
          child: RuFiPageContainer(
            maxWidth: 1100,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Budgets & Rules',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                    ),
                    Row(
                      children: [
                        OutlinedButton(
                          onPressed: () => _createCategorySheet(context, state),
                          child: const Text('+ Category'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => _ruleSheet(context, state),
                          child: const Text('+ Rule'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: leftPane),
                          const SizedBox(width: 20),
                          Expanded(flex: 7, child: rightPane),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          leftPane,
                          const SizedBox(height: 18),
                          rightPane,
                        ],
                      ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AllocationRingPainter extends CustomPainter {
  final List<BucketProgressModel> buckets;
  final List<Color> palette;

  _AllocationRingPainter({required this.buckets, required this.palette});

  @override
  void paint(Canvas canvas, Size size) {
    final total = buckets.fold<double>(0.0, (s, b) => s + b.percentage);
    final rect = Rect.fromLTWH(8, 8, size.width - 16, size.height - 16);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.08)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14,
    );

    if (total <= 0) return;
    double start = -math.pi / 2;
    for (int i = 0; i < buckets.length; i++) {
      final sweep = (buckets[i].percentage / total) * math.pi * 2;
      if (sweep <= 0) continue;
      canvas.drawArc(
        rect,
        start,
        sweep - 0.05,
        false,
        Paint()
          ..color = palette[i % palette.length]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14
          ..strokeCap = StrokeCap.round,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _AllocationRingPainter oldDelegate) => true;
}
