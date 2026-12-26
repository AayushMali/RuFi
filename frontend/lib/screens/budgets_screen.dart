import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key});

  Future<void> _setMonthlyIncomeDialog(BuildContext context, AppStateProvider state) async {
    final ctrl = TextEditingController(
      text: state.budgetSummary?.monthlyIncome.toStringAsFixed(2) ?? '',
    );
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Set Salary / Income (${state.selectedMonth})'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Monthly Income (₹)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final amt = double.tryParse(ctrl.text);
              if (amt == null || amt < 0) return;
              await state.api.post('/budgets/income', {
                'month': state.selectedMonth,
                'amount': amt.toStringAsFixed(2),
              });
              await state.fetchBudgetSummary();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _createCustomRuleDialog(BuildContext context, AppStateProvider state) async {
    final nameCtrl = TextEditingController();
    final needsCtrl = TextEditingController(text: '50');
    final wantsCtrl = TextEditingController(text: '30');
    final savingsCtrl = TextEditingController(text: '20');
    String? error;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Create Custom Budget Rule'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Rule Name (e.g. Aggressive 40/20/40)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: needsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Needs (%)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: wantsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Wants (%)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: savingsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Savings (%)'),
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(error!, style: const TextStyle(color: AppTheme.negative, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final n = double.tryParse(needsCtrl.text) ?? 0;
                final w = double.tryParse(wantsCtrl.text) ?? 0;
                final s = double.tryParse(savingsCtrl.text) ?? 0;
                if ((n + w + s - 100).abs() > 0.01) {
                  setState(() => error = 'Percentages must add up to 100%');
                  return;
                }
                if (nameCtrl.text.trim().isEmpty) {
                  setState(() => error = 'Rule name is required');
                  return;
                }
                await state.api.post('/budgets/rules', {
                  'name': nameCtrl.text.trim(),
                  'is_selected': true,
                  'allocations': [
                    {'bucket': 'Needs', 'percentage': n.toStringAsFixed(2)},
                    {'bucket': 'Wants', 'percentage': w.toStringAsFixed(2)},
                    {'bucket': 'Savings', 'percentage': s.toStringAsFixed(2)},
                  ],
                });
                await state.fetchBudgetRules();
                await state.fetchBudgetSummary();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Create & Apply'),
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Budgets & Rules'),
        actions: [
          IconButton(
            tooltip: 'Create Custom Rule',
            onPressed: () => _createCustomRuleDialog(context, state),
            icon: const Icon(Icons.add_chart_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Card(
            child: ListTile(
              title: Text('Monthly Salary (${summary?.month ?? state.selectedMonth})'),
              subtitle: Text(
                formatInr(summary?.monthlyIncome ?? 0),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              trailing: FilledButton(
                onPressed: () => _setMonthlyIncomeDialog(context, state),
                child: const Text('Edit'),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Select Budgeting Rule',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: state.budgetRules.map((rule) {
              return ChoiceChip(
                label: Text(rule.name),
                selected: rule.isSelected,
                onSelected: (_) async {
                  await state.api.post('/budgets/rules/${rule.id}/select');
                  await state.fetchBudgetRules();
                  await state.fetchBudgetSummary();
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          if (summary != null) ...[
            const Text(
              'Bucket Allocations',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            ...summary.buckets.map((b) {
              final ratio = b.allocatedAmount > 0
                  ? (b.utilizedAmount / b.allocatedAmount).clamp(0.0, 1.0)
                  : 0.0;
              final over = b.remainingAmount < 0;
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(16),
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
                            style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 8,
                          color: over ? AppTheme.negative : state.activeAccentColor,
                          backgroundColor: AppTheme.panelElevated,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        over
                            ? 'Over by ${formatInr(-b.remainingAmount)}'
                            : 'Remaining: ${formatInr(b.remainingAmount)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: over ? AppTheme.negative : AppTheme.positive,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.compare_arrows_rounded),
                title: Text('Previous Month (${summary.previousMonth})'),
                subtitle: Text('Personal Spent: ${formatInr(summary.previousMonthSpent)}'),
                trailing: Text(
                  'This Month: ${formatInr(summary.totalPersonalSpent)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
