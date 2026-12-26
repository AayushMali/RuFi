import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';

class SmsImportScreen extends StatefulWidget {
  const SmsImportScreen({super.key});

  @override
  State<SmsImportScreen> createState() => _SmsImportScreenState();
}

class _SmsImportScreenState extends State<SmsImportScreen> {
  final _smsController = TextEditingController();
  List<ParsedSmsCandidate> _candidates = [];
  bool _parsing = false;
  bool _importing = false;
  String? _statusMessage;

  @override
  void dispose() {
    _smsController.dispose();
    super.dispose();
  }

  Future<void> _parseSms() async {
    if (_smsController.text.trim().isEmpty) return;
    setState(() {
      _parsing = true;
      _statusMessage = null;
    });
    final state = context.read<AppStateProvider>();
    try {
      final res = await state.api.post('/sms/parse', {
        'raw_text': _smsController.text,
      }) as Map<String, dynamic>;
      final list = (res['candidates'] as List<dynamic>)
          .map((e) => ParsedSmsCandidate.fromJson(e))
          .toList();
      // Default unmatched accounts to primary account if available
      final primaryId = state.accounts.isNotEmpty ? state.accounts.first.id : null;
      for (final c in list) {
        c.matchedAccountId ??= primaryId;
      }
      setState(() => _candidates = list);
    } catch (e) {
      setState(() => _statusMessage = 'Parse error: $e');
    } finally {
      setState(() => _parsing = false);
    }
  }

  Future<void> _confirmImport() async {
    final selected = _candidates.where((c) => c.includeInImport).toList();
    if (selected.isEmpty) {
      setState(() => _statusMessage = 'Select at least one valid SMS to import.');
      return;
    }

    for (final c in selected) {
      if (c.matchedAccountId == null || c.amount == null || c.direction == null) {
        setState(() => _statusMessage =
            'Item #${c.index + 1} is missing amount, direction, or bank account.');
        return;
      }
    }

    setState(() {
      _importing = true;
      _statusMessage = null;
    });
    final state = context.read<AppStateProvider>();
    try {
      final payload = {
        'items': selected
            .map((c) => {
                  'index': c.index,
                  'bank_account_id': c.matchedAccountId,
                  'category_id': c.selectedCategoryId,
                  'amount': c.amount!.toStringAsFixed(2),
                  'direction': c.direction,
                  'kind': c.kind,
                  'counterparty': c.counterparty,
                  'description': c.description,
                  'reference_id': c.referenceId,
                  'occurred_at': c.occurredAt?.toUtc().toIso8601String(),
                  'raw_sms_hash': c.rawSmsHash,
                  'raw_text': c.rawText,
                  'available_balance_after': c.availableBalance?.toStringAsFixed(2),
                })
            .toList(),
      };
      final res = await state.api.post('/sms/confirm', payload) as Map<String, dynamic>;
      await state.refreshAll();
      final importedCount = res['imported_count'] ?? 0;
      final skippedCount = res['skipped_count'] ?? 0;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Imported $importedCount transactions ($skippedCount skipped).'),
          ),
        );
        if (skippedCount == 0) {
          Navigator.pop(context);
        } else {
          setState(() {
            _statusMessage =
                'Imported $importedCount, skipped $skippedCount (duplicates or invalid).';
          });
        }
      }
    } catch (e) {
      setState(() => _statusMessage = 'Import failed: $e');
    } finally {
      setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Import Bank SMS'),
        actions: [
          TextButton(
            onPressed: () {
              _smsController.text =
                  'Your A/c XX1234 is debited by Rs.450.00 towards UPI payment to Rahul.\n'
                  'Your A/c XX5678 is credited with Rs.5000.00 through NEFT.\n'
                  'Your A/c XX1234 is debited by Rs.120.00 towards UPI payment.';
            },
            child: const Text('Load Sample'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Paste one or multiple bank SMS messages below. RuFi parses each message independently and lets you review before saving.',
            style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _smsController,
            maxLines: 6,
            decoration: const InputDecoration(
              hintText: 'Paste bank SMS alerts here...',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _parsing ? null : _parseSms,
            icon: const Icon(Icons.document_scanner_rounded),
            label: Text(_parsing ? 'Parsing...' : 'Parse Messages'),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _statusMessage!,
              style: const TextStyle(color: AppTheme.warning, fontSize: 13),
            ),
          ],
          if (_candidates.isNotEmpty) ...[
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Review Extracted (${_candidates.length})',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                FilledButton(
                  onPressed: _importing ? null : _confirmImport,
                  child: Text(_importing ? 'Saving...' : 'Confirm Import'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ..._candidates.map((c) => _CandidateCard(
                  candidate: c,
                  accounts: state.accounts,
                  categories: state.categories,
                  onChanged: () => setState(() {}),
                )),
          ],
        ],
      ),
    );
  }
}

class _CandidateCard extends StatelessWidget {
  final ParsedSmsCandidate candidate;
  final List<BankAccount> accounts;
  final List<CategoryModel> categories;
  final VoidCallback onChanged;

  const _CandidateCard({
    required this.candidate,
    required this.accounts,
    required this.categories,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final badgeColor = candidate.isDuplicate
        ? AppTheme.warning
        : candidate.status == 'parsed'
            ? AppTheme.positive
            : candidate.status == 'partial'
                ? AppTheme.warning
                : AppTheme.negative;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Checkbox(
                  value: candidate.includeInImport,
                  onChanged: (v) {
                    candidate.includeInImport = v ?? false;
                    onChanged();
                  },
                ),
                Expanded(
                  child: Text(
                    candidate.rawText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: badgeColor.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    candidate.isDuplicate ? 'DUPLICATE' : candidate.status.toUpperCase(),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: badgeColor),
                  ),
                ),
              ],
            ),
            if (candidate.duplicateReason != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  candidate.duplicateReason!,
                  style: const TextStyle(color: AppTheme.warning, fontSize: 12),
                ),
              ),
            if (candidate.warnings.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  candidate.warnings.join(' • '),
                  style: const TextStyle(color: AppTheme.warning, fontSize: 11),
                ),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: candidate.amount?.toStringAsFixed(2) ?? '',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Amount (₹)'),
                    onChanged: (v) => candidate.amount = double.tryParse(v),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: candidate.direction,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: const [
                      DropdownMenuItem(value: 'debit', child: Text('Debit')),
                      DropdownMenuItem(value: 'credit', child: Text('Credit')),
                    ],
                    onChanged: (v) {
                      candidate.direction = v;
                      onChanged();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: accounts.any((a) => a.id == candidate.matchedAccountId)
                        ? candidate.matchedAccountId
                        : null,
                    decoration: const InputDecoration(labelText: 'Bank Account'),
                    items: accounts
                        .map((a) => DropdownMenuItem(
                              value: a.id,
                              child: Text('${a.bankName} (${a.maskedAccount})'),
                            ))
                        .toList(),
                    onChanged: (v) {
                      candidate.matchedAccountId = v;
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: candidate.selectedCategoryId,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: categories
                        .map((cat) => DropdownMenuItem(
                              value: cat.id,
                              child: Text('${cat.name} (${cat.bucket})'),
                            ))
                        .toList(),
                    onChanged: (v) {
                      candidate.selectedCategoryId = v;
                      onChanged();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: candidate.description,
                    decoration: const InputDecoration(labelText: 'Description'),
                    onChanged: (v) => candidate.description = v,
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final initial = candidate.occurredAt?.toLocal() ?? DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: initial,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2030),
                    );
                    if (picked != null) {
                      candidate.occurredAt = DateTime(
                        picked.year,
                        picked.month,
                        picked.day,
                        initial.hour,
                        initial.minute,
                      ).toUtc();
                      onChanged();
                    }
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: Text(
                    candidate.occurredAt != null
                        ? DateFormat('dd MMM yy').format(candidate.occurredAt!.toLocal())
                        : (candidate.transactionDate ?? 'Today'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
