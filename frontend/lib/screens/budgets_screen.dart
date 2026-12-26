import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key});

  Future<void> _changeMonth(AppStateProvider state, int deltaMonths) async {
    final parsed = DateTime.tryParse('${state.selectedMonth}-01') ?? DateTime.now();
    final next = DateTime(parsed.year, parsed.month + deltaMonths, 1);
    state.selectedMonth = DateFormat('yyyy-MM').format(next);
    await state.fetchBudgetSummary();
  }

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

  Future<void> _ruleDialog(BuildContext context, AppStateProvider state, {BudgetRuleModel? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final needs = existing?.allocations.where((a) => a.bucket == 'Needs').firstOrNull?.percentage ?? 50;
    final wants = existing?.allocations.where((a) => a.bucket == 'Wants').firstOrNull?.percentage ?? 30;
    final savings = existing?.allocations.where((a) => a.bucket == 'Savings').firstOrNull?.percentage ?? 20;

    final needsCtrl = TextEditingController(text: needs.toStringAsFixed(0));
    final wantsCtrl = TextEditingController(text: wants.toStringAsFixed(0));
    final savingsCtrl = TextEditingController(text: savings.toStringAsFixed(0));
    String? error;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'Create Custom Budget Rule' : 'Edit Budget Rule'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Rule Name (e.g. 40/20/40)'),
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
                final n = double.tryParse(needsCtrl.text) ?? -1;
                final w = double.tryParse(wantsCtrl.text) ?? -1;
                final s = double.tryParse(savingsCtrl.text) ?? -1;
                if (n < 0 || w < 0 || s < 0 || n > 100 || w > 100 || s > 100) {
                  setState(() => error = 'Each bucket must be between 0% and 100%');
                  return;
                }
                if ((n + w + s - 100).abs() > 0.01) {
                  setState(() => error = 'Percentages must add up to 100%');
                  return;
                }
                if (nameCtrl.text.trim().isEmpty) {
                  setState(() => error = 'Rule name is required');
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
                if (existing == null) {
                  await state.api.post('/budgets/rules', payload);
                } else {
                  await state.api.patch('/budgets/rules/${existing.id}', payload);
                }
                await state.fetchBudgetRules();
                await state.fetchBudgetSummary();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(existing == null ? 'Create & Apply' : 'Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createCategoryDialog(BuildContext context, AppStateProvider state) async {
    final nameCtrl = TextEditingController();
    String bucket = 'Wants';
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Add Custom Category'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Category Name (e.g. Manga & Collectibles)'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: bucket,
                decoration: const InputDecoration(labelText: 'Budget Bucket'),
                items: const [
                  DropdownMenuItem(value: 'Needs', child: Text('Needs')),
                  DropdownMenuItem(value: 'Wants', child: Text('Wants')),
                  DropdownMenuItem(value: 'Savings', child: Text('Savings')),
                ],
                onChanged: (v) => setState(() => bucket = v!),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                await state.api.post('/budgets/categories', {
                  'name': nameCtrl.text.trim(),
                  'bucket': bucket,
                });
                await state.fetchCategories();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Add'),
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
            tooltip: 'Add Category',
            onPressed: () => _createCategoryDialog(context, state),
            icon: const Icon(Icons.label_outline_rounded),
          ),
          IconButton(
            tooltip: 'Create Custom Rule',
            onPressed: () => _ruleDialog(context, state),
            icon: const Icon(Icons.add_chart_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          // Month Switcher
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: () => _changeMonth(state, -1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Text(
                state.selectedMonth,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              IconButton(
                onPressed: () => _changeMonth(state, 1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Select Budgeting Rule',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              if (summary?.activeRule != null)
                TextButton.icon(
                  onPressed: () => _ruleDialog(context, state, existing: summary!.activeRule),
                  icon: const Icon(Icons.edit_rounded, size: 16),
                  label: const Text('Edit Active'),
                ),
            ],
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
          const SizedBox(height: 16),
          const Text(
            'Categories',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: state.categories
                .map((c) => Chip(label: Text('${c.name} (${c.bucket})')))
                .toList(),
          ),
        ],
      ),
    );
  }
}
