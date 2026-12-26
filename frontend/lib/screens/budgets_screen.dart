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

  Future<void> _changeMonth(AppStateProvider state, int deltaMonths) async {
    final parsed = DateTime.tryParse('${state.selectedMonth}-01') ?? DateTime.now();
    final next = DateTime(parsed.year, parsed.month + deltaMonths, 1);
    state.selectedMonth = DateFormat('yyyy-MM').format(next);
    await state.fetchBudgetSummary();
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Budgets & Rules'),
        actions: [
          IconButton(
            tooltip: 'Add Category',
            onPressed: () => _createCategorySheet(context, state),
            icon: const Icon(Icons.label_outline_rounded),
          ),
          IconButton(
            tooltip: 'Create Custom Rule',
            onPressed: () => _ruleSheet(context, state),
            icon: const Icon(Icons.add_chart_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          RuFiCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed: () => _changeMonth(state, -1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Text(state.selectedMonth, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                IconButton(
                  onPressed: () => _changeMonth(state, 1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          RuFiCard(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('MONTHLY SALARY', style: TextStyle(color: AppTheme.textMuted, fontSize: 11, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(
                        formatInr(summary?.monthlyIncome ?? 0),
                        style: AppTheme.moneyBase.copyWith(fontSize: 24),
                      ),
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
          const SizedBox(height: 16),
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
                          ? primary.withValues(alpha: 0.18)
                          : Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: rule.isSelected ? primary : Colors.white.withValues(alpha: 0.08),
                        width: rule.isSelected ? 1.6 : 1,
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
          const SizedBox(height: 18),
          if (summary != null) ...[
            if (summary.buckets.isNotEmpty)
              RuFiCard(
                margin: const EdgeInsets.only(bottom: 14),
                child: Row(
                  children: [
                    SizedBox(
                      width: 96,
                      height: 96,
                      child: CustomPaint(
                        painter: _AllocationRingPainter(
                          buckets: summary.buckets,
                          primary: primary,
                        ),
                        child: Center(
                          child: Text(
                            summary.monthlyIncome > 0
                                ? '${((summary.totalPersonalSpent / summary.monthlyIncome) * 100).clamp(0, 999).toStringAsFixed(0)}%'
                                : '0%',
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
                          const Text('SPENDING PACE', style: TextStyle(color: AppTheme.textMuted, fontSize: 11, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(
                            '${formatInr(summary.totalPersonalSpent)} spent',
                            style: AppTheme.moneyBase.copyWith(fontSize: 18),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Last month (${summary.previousMonth}): ${formatInr(summary.previousMonthSpent)}',
                            style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ...summary.buckets.map((b) {
              final ratio = b.allocatedAmount > 0
                  ? (b.utilizedAmount / b.allocatedAmount).clamp(0.0, 1.0)
                  : (b.utilizedAmount > 0 ? 1.0 : 0.0);
              final over = b.remainingAmount < 0;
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
                        color: over ? AppTheme.negative : primary,
                        backgroundColor: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      over
                          ? 'Over by ${formatInr(-b.remainingAmount)}'
                          : 'Remaining: ${formatInr(b.remainingAmount)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: over ? AppTheme.negative : AppTheme.positive,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
          const SizedBox(height: 14),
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
      ),
    );
  }
}

class _AllocationRingPainter extends CustomPainter {
  final List<BucketProgressModel> buckets;
  final Color primary;

  _AllocationRingPainter({required this.buckets, required this.primary});

  @override
  void paint(Canvas canvas, Size size) {
    final total = buckets.fold<double>(0.0, (s, b) => s + b.percentage);
    final rect = Rect.fromLTWH(6, 6, size.width - 12, size.height - 12);
    final bgPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10;
    canvas.drawArc(rect, 0, math.pi * 2, false, bgPaint);

    if (total <= 0) return;
    final palette = [primary, const Color(0xFF22D3EE), AppTheme.positive, AppTheme.warning];
    double start = -math.pi / 2;
    for (int i = 0; i < buckets.length; i++) {
      final sweep = (buckets[i].percentage / total) * math.pi * 2;
      if (sweep <= 0) continue;
      final paint = Paint()
        ..color = palette[i % palette.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, start, sweep - 0.04, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _AllocationRingPainter oldDelegate) => true;
}
