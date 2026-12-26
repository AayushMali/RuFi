import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../providers/app_state.dart';
import '../widgets/anime_avatar.dart';
import '../widgets/rufi_widgets.dart';

class SmsImportScreen extends StatefulWidget {
  final String? initialText;

  const SmsImportScreen({super.key, this.initialText});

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
  void initState() {
    super.initState();
    if (widget.initialText != null && widget.initialText!.trim().isNotEmpty) {
      _smsController.text = widget.initialText!;
      WidgetsBinding.instance.addPostFrameCallback((_) => _parseSms());
    }
  }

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
    final readyCount = _candidates.where((c) => !c.isDuplicate && c.status == 'parsed').length;
    final dupCount = _candidates.where((c) => c.isDuplicate).length;
    final reviewCount = _candidates.length - readyCount - dupCount;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Import Bank SMS'),
        actions: [
          TextButton.icon(
            onPressed: () {
              setState(() {
                _smsController.text =
                    'HDFC Bank: INR 1,250.50 debited from A/c XX1234 on 01-12-2026 14:30:00 to Zomato. UPI Ref No 635241897654. Avl Bal INR 18,749.50.\n'
                    'Dear SBI User, your A/c XX5678 is credited by Rs.5,000.00 on 02/12/2026 by NEFT from ACME CORP. Ref: UTR99887766.\n'
                    'Axis Bank: INR 799.00 debited from A/c XX9001 on 03-Dec-26. UPI:998811223344.';
              });
            },
            icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
            label: const Text('Sample'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          RuFiCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Paste Bank SMS Alerts',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text(
                  'RuFi parses each alert independently, preserves the SMS date, and flags duplicates before saving.',
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _smsController,
                  maxLines: 5,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Paste one or multiple bank SMS alerts here...',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${_smsController.text.length} chars',
                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
                    ),
                    FilledButton.icon(
                      onPressed: _parsing ? null : _parseSms,
                      icon: const Icon(Icons.document_scanner_rounded, size: 18),
                      label: Text(_parsing ? 'Parsing...' : 'Parse Messages'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 12),
            RuFiCard(
              accentBorder: AppTheme.warning,
              padding: const EdgeInsets.all(12),
              child: Text(_statusMessage!, style: const TextStyle(color: AppTheme.warning, fontSize: 13)),
            ),
          ],
          if (_candidates.isNotEmpty) ...[
            const SizedBox(height: 18),
            RuFiCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        StatusPill(label: '$readyCount READY', color: AppTheme.positive),
                        StatusPill(label: '$dupCount DUPLICATES', color: AppTheme.warning),
                        StatusPill(label: '$reviewCount REVIEW', color: const Color(0xFF22D3EE)),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: _importing ? null : _confirmImport,
                    child: Text(_importing ? 'Saving...' : 'Confirm Import'),
                  ),
                ],
              ),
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

class _CandidateCard extends StatefulWidget {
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
  State<_CandidateCard> createState() => _CandidateCardState();
}

class _CandidateCardState extends State<_CandidateCard> {
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _expanded = widget.candidate.status != 'parsed' || widget.candidate.isDuplicate;
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.candidate;
    final badgeColor = c.isDuplicate
        ? AppTheme.warning
        : c.status == 'parsed'
            ? AppTheme.positive
            : c.status == 'partial'
                ? AppTheme.warning
                : AppTheme.negative;

    final matchedAccount = widget.accounts.where((a) => a.id == c.matchedAccountId).firstOrNull;

    return RuFiCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Checkbox(
                value: c.includeInImport,
                onChanged: (v) {
                  c.includeInImport = v ?? false;
                  widget.onChanged();
                },
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.description,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    Text(
                      '${c.amount != null ? formatInr(c.amount!) : '?'} • ${c.occurredAt != null ? DateFormat('dd MMM yy').format(c.occurredAt!.toLocal()) : 'Today'}',
                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              StatusPill(
                label: c.isDuplicate ? 'DUPLICATE' : c.status.toUpperCase(),
                color: badgeColor,
              ),
              IconButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                icon: Icon(_expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded),
              ),
            ],
          ),
          if (c.availableBalance != null && matchedAccount != null) ...[
            const SizedBox(height: 4),
            Text(
              'SMS Avl Bal: ${formatInr(c.availableBalance!)} (App Bal: ${formatInr(matchedAccount.currentBalance)})',
              style: const TextStyle(color: Color(0xFF22D3EE), fontSize: 11),
            ),
          ],
          if (_expanded) ...[
            const Divider(height: 18),
            Text(
              c.rawText,
              style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
            ),
            if (c.duplicateReason != null) ...[
              const SizedBox(height: 6),
              Text(c.duplicateReason!, style: const TextStyle(color: AppTheme.warning, fontSize: 12)),
            ],
            if (c.warnings.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(c.warnings.join(' • '), style: const TextStyle(color: AppTheme.warning, fontSize: 11)),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: c.amount?.toStringAsFixed(2) ?? '',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Amount (₹)'),
                    onChanged: (v) => c.amount = double.tryParse(v),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: c.direction,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: const [
                      DropdownMenuItem(value: 'debit', child: Text('Debit')),
                      DropdownMenuItem(value: 'credit', child: Text('Credit')),
                    ],
                    onChanged: (v) {
                      c.direction = v;
                      widget.onChanged();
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
                    initialValue: widget.accounts.any((a) => a.id == c.matchedAccountId)
                        ? c.matchedAccountId
                        : null,
                    decoration: const InputDecoration(labelText: 'Account'),
                    items: widget.accounts
                        .map((a) => DropdownMenuItem(
                              value: a.id,
                              child: Text('${a.bankName} (${a.maskedAccount})'),
                            ))
                        .toList(),
                    onChanged: (v) {
                      c.matchedAccountId = v;
                      widget.onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: c.selectedCategoryId,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: widget.categories
                        .map((cat) => DropdownMenuItem(
                              value: cat.id,
                              child: Text('${cat.name} (${cat.bucket})'),
                            ))
                        .toList(),
                    onChanged: (v) {
                      c.selectedCategoryId = v;
                      widget.onChanged();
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
                    initialValue: c.description,
                    decoration: const InputDecoration(labelText: 'Description'),
                    onChanged: (v) => c.description = v,
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final initial = c.occurredAt?.toLocal() ?? DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: initial,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2030),
                    );
                    if (picked != null) {
                      c.occurredAt = DateTime(
                        picked.year,
                        picked.month,
                        picked.day,
                        initial.hour,
                        initial.minute,
                      ).toUtc();
                      widget.onChanged();
                    }
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: Text(
                    c.occurredAt != null
                        ? DateFormat('dd MMM yy').format(c.occurredAt!.toLocal())
                        : (c.transactionDate ?? 'Today'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
