import 'package:flutter_test/flutter_test.dart';
import 'package:rufi_app/models/models.dart';

void main() {
  test('ParsedSmsCandidate parses JSON and flags duplicates', () {
    final c = ParsedSmsCandidate.fromJson({
      'index': 0,
      'raw_text': 'Your A/c XX1234 is debited by Rs.450.00 towards UPI payment to Rahul.',
      'raw_sms_hash': 'abc123',
      'status': 'parsed',
      'amount': '450.00',
      'direction': 'debit',
      'masked_account': 'XX1234',
      'counterparty': 'Rahul',
      'description': 'Payment to Rahul',
      'warnings': [],
      'is_duplicate': false,
    });

    expect(c.amount, 450.0);
    expect(c.direction, 'debit');
    expect(c.includeInImport, true);
  });

  test('SquadBalanceReportModel parses simplified transfers', () {
    final report = SquadBalanceReportModel.fromJson({
      'member_balances': [
        {'user_id': 'u1', 'net_balance': '900.00'},
        {'user_id': 'u2', 'net_balance': '-900.00'},
      ],
      'simplified_transfers': [
        {'from_user_id': 'u2', 'to_user_id': 'u1', 'amount': '900.00'},
      ],
    });

    expect(report.memberBalances.length, 2);
    expect(report.simplifiedTransfers.first.amount, 900.0);
  });
}
