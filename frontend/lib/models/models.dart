double parseMoney(dynamic value) {
  if (value == null) return 0.0;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? 0.0;
}

class AnimeThemeModel {
  final String id;
  final String name;
  final String tagline;
  final String primaryColor;
  final String accentColor;
  final String surfaceColor;
  final String bannerGradientStart;
  final String bannerGradientEnd;
  final String badgeLabel;

  AnimeThemeModel({
    required this.id,
    required this.name,
    required this.tagline,
    required this.primaryColor,
    required this.accentColor,
    required this.surfaceColor,
    required this.bannerGradientStart,
    required this.bannerGradientEnd,
    required this.badgeLabel,
  });

  factory AnimeThemeModel.fromJson(Map<String, dynamic> json) => AnimeThemeModel(
        id: json['id'],
        name: json['name'],
        tagline: json['tagline'],
        primaryColor: json['primary_color'],
        accentColor: json['accent_color'],
        surfaceColor: json['surface_color'],
        bannerGradientStart: json['banner_gradient_start'],
        bannerGradientEnd: json['banner_gradient_end'],
        badgeLabel: json['badge_label'],
      );
}

class UserProfile {
  final String id;
  final String email;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final String? bannerUrl;
  final String themeId;
  final String accentColor;
  final String bio;

  UserProfile({
    required this.id,
    required this.email,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.bannerUrl,
    required this.themeId,
    required this.accentColor,
    required this.bio,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: json['id'],
        email: json['email'] ?? '',
        username: json['username'],
        displayName: json['display_name'],
        avatarUrl: json['avatar_url'],
        bannerUrl: json['banner_url'],
        themeId: json['theme_id'] ?? 'cyber-shinobi',
        accentColor: json['accent_color'] ?? '#7C3AED',
        bio: json['bio'] ?? '',
      );
}

class PublicUserProfile {
  final String id;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final String? bannerUrl;
  final String themeId;
  final String accentColor;
  final String bio;

  PublicUserProfile({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.bannerUrl,
    required this.themeId,
    required this.accentColor,
    required this.bio,
  });

  factory PublicUserProfile.fromJson(Map<String, dynamic> json) => PublicUserProfile(
        id: json['id'],
        username: json['username'],
        displayName: json['display_name'],
        avatarUrl: json['avatar_url'],
        bannerUrl: json['banner_url'],
        themeId: json['theme_id'] ?? 'cyber-shinobi',
        accentColor: json['accent_color'] ?? '#7C3AED',
        bio: json['bio'] ?? '',
      );
}

class BankAccount {
  final String id;
  final String bankName;
  final String nickname;
  final String maskedAccount;
  final String accountType;
  final double initialBalance;
  final double currentBalance;
  final String status;
  final bool isPrimary;
  final bool isDemo;

  BankAccount({
    required this.id,
    required this.bankName,
    required this.nickname,
    required this.maskedAccount,
    required this.accountType,
    required this.initialBalance,
    required this.currentBalance,
    required this.status,
    required this.isPrimary,
    required this.isDemo,
  });

  factory BankAccount.fromJson(Map<String, dynamic> json) => BankAccount(
        id: json['id'],
        bankName: json['bank_name'],
        nickname: json['nickname'],
        maskedAccount: json['masked_account'] ?? '',
        accountType: json['account_type'] ?? 'savings',
        initialBalance: parseMoney(json['initial_balance']),
        currentBalance: parseMoney(json['current_balance']),
        status: json['status'] ?? 'active',
        isPrimary: json['is_primary'] ?? false,
        isDemo: json['is_demo'] ?? false,
      );
}

class CategoryModel {
  final String id;
  final String name;
  final String bucket;
  final String icon;
  final String color;

  CategoryModel({
    required this.id,
    required this.name,
    required this.bucket,
    required this.icon,
    required this.color,
  });

  factory CategoryModel.fromJson(Map<String, dynamic> json) => CategoryModel(
        id: json['id'],
        name: json['name'],
        bucket: json['bucket'],
        icon: json['icon'] ?? 'category',
        color: json['color'] ?? '#7C3AED',
      );
}

class TransactionModel {
  final String id;
  final String bankAccountId;
  final String? categoryId;
  final double amount;
  final String direction;
  final String kind;
  final String? counterparty;
  final String description;
  final String? referenceId;
  final DateTime occurredAt;
  final String source;
  final bool isDemo;

  TransactionModel({
    required this.id,
    required this.bankAccountId,
    this.categoryId,
    required this.amount,
    required this.direction,
    required this.kind,
    this.counterparty,
    required this.description,
    this.referenceId,
    required this.occurredAt,
    required this.source,
    required this.isDemo,
  });

  factory TransactionModel.fromJson(Map<String, dynamic> json) => TransactionModel(
        id: json['id'],
        bankAccountId: json['bank_account_id'],
        categoryId: json['category_id'],
        amount: parseMoney(json['amount']),
        direction: json['direction'],
        kind: json['kind'] ?? 'personal',
        counterparty: json['counterparty'],
        description: json['description'] ?? '',
        referenceId: json['reference_id'],
        occurredAt: DateTime.parse(json['occurred_at']),
        source: json['source'] ?? 'manual',
        isDemo: json['is_demo'] ?? false,
      );
}

class ParsedSmsCandidate {
  final int index;
  final String rawText;
  final String rawSmsHash;
  final String status;
  double? amount;
  String? direction;
  String? bankName;
  String? maskedAccount;
  String? counterparty;
  String? transactionDate;
  String? transactionTime;
  DateTime? occurredAt;
  String? referenceId;
  double? availableBalance;
  String description;
  final List<String> warnings;
  String? matchedAccountId;
  String? selectedCategoryId;
  String kind;
  final bool isDuplicate;
  final String? duplicateReason;
  bool includeInImport;

  ParsedSmsCandidate({
    required this.index,
    required this.rawText,
    required this.rawSmsHash,
    required this.status,
    this.amount,
    this.direction,
    this.bankName,
    this.maskedAccount,
    this.counterparty,
    this.transactionDate,
    this.transactionTime,
    this.occurredAt,
    this.referenceId,
    this.availableBalance,
    required this.description,
    required this.warnings,
    this.matchedAccountId,
    this.selectedCategoryId,
    this.kind = 'personal',
    required this.isDuplicate,
    this.duplicateReason,
    required this.includeInImport,
  });

  factory ParsedSmsCandidate.fromJson(Map<String, dynamic> json) {
    final isDup = json['is_duplicate'] == true;
    final status = json['status'] ?? 'unrecognized';
    return ParsedSmsCandidate(
      index: json['index'],
      rawText: json['raw_text'],
      rawSmsHash: json['raw_sms_hash'],
      status: status,
      amount: json['amount'] != null ? parseMoney(json['amount']) : null,
      direction: json['direction'],
      bankName: json['bank_name'],
      maskedAccount: json['masked_account'],
      counterparty: json['counterparty'],
      transactionDate: json['transaction_date'],
      transactionTime: json['transaction_time'],
      occurredAt: json['occurred_at'] != null ? DateTime.tryParse(json['occurred_at']) : null,
      referenceId: json['reference_id'],
      availableBalance: json['available_balance'] != null ? parseMoney(json['available_balance']) : null,
      description: json['description'] ?? '',
      warnings: List<String>.from(json['warnings'] ?? []),
      matchedAccountId: json['matched_account_id'],
      isDuplicate: isDup,
      duplicateReason: json['duplicate_reason'],
      includeInImport: !isDup && status != 'unrecognized',
    );
  }
}

class BudgetAllocationModel {
  final String bucket;
  final double percentage;

  BudgetAllocationModel({required this.bucket, required this.percentage});

  factory BudgetAllocationModel.fromJson(Map<String, dynamic> json) => BudgetAllocationModel(
        bucket: json['bucket'],
        percentage: parseMoney(json['percentage']),
      );

  Map<String, dynamic> toJson() => {
        'bucket': bucket,
        'percentage': percentage.toStringAsFixed(2),
      };
}

class BudgetRuleModel {
  final String id;
  final String name;
  final List<BudgetAllocationModel> allocations;
  final bool isSelected;

  BudgetRuleModel({
    required this.id,
    required this.name,
    required this.allocations,
    required this.isSelected,
  });

  factory BudgetRuleModel.fromJson(Map<String, dynamic> json) => BudgetRuleModel(
        id: json['id'],
        name: json['name'],
        allocations: (json['allocations'] as List<dynamic>)
            .map((e) => BudgetAllocationModel.fromJson(e))
            .toList(),
        isSelected: json['is_selected'] ?? false,
      );
}

class BucketProgressModel {
  final String bucket;
  final double percentage;
  final double allocatedAmount;
  final double utilizedAmount;
  final double remainingAmount;

  BucketProgressModel({
    required this.bucket,
    required this.percentage,
    required this.allocatedAmount,
    required this.utilizedAmount,
    required this.remainingAmount,
  });

  factory BucketProgressModel.fromJson(Map<String, dynamic> json) => BucketProgressModel(
        bucket: json['bucket'],
        percentage: parseMoney(json['percentage']),
        allocatedAmount: parseMoney(json['allocated_amount']),
        utilizedAmount: parseMoney(json['utilized_amount']),
        remainingAmount: parseMoney(json['remaining_amount']),
      );
}

class BudgetSummaryModel {
  final String month;
  final double monthlyIncome;
  final BudgetRuleModel? activeRule;
  final double totalPersonalSpent;
  final double totalSharedReceivable;
  final double totalRemainingFromIncome;
  final String previousMonth;
  final double previousMonthSpent;
  final List<BucketProgressModel> buckets;

  BudgetSummaryModel({
    required this.month,
    required this.monthlyIncome,
    this.activeRule,
    required this.totalPersonalSpent,
    required this.totalSharedReceivable,
    required this.totalRemainingFromIncome,
    required this.previousMonth,
    required this.previousMonthSpent,
    required this.buckets,
  });

  factory BudgetSummaryModel.fromJson(Map<String, dynamic> json) => BudgetSummaryModel(
        month: json['month'],
        monthlyIncome: parseMoney(json['monthly_income']),
        activeRule: json['active_rule'] != null ? BudgetRuleModel.fromJson(json['active_rule']) : null,
        totalPersonalSpent: parseMoney(json['total_personal_spent']),
        totalSharedReceivable: parseMoney(json['total_shared_receivable']),
        totalRemainingFromIncome: parseMoney(json['total_remaining_from_income']),
        previousMonth: json['previous_month'] ?? '',
        previousMonthSpent: parseMoney(json['previous_month_spent']),
        buckets: (json['buckets'] as List<dynamic>)
            .map((e) => BucketProgressModel.fromJson(e))
            .toList(),
      );
}

class SquadGroupModel {
  final String id;
  final String name;
  final String bannerColor;
  final bool isDemo;

  SquadGroupModel({
    required this.id,
    required this.name,
    required this.bannerColor,
    required this.isDemo,
  });

  factory SquadGroupModel.fromJson(Map<String, dynamic> json) => SquadGroupModel(
        id: json['id'],
        name: json['name'],
        bannerColor: json['banner_color'] ?? '#7C3AED',
        isDemo: json['is_demo'] ?? false,
      );
}

class SharedExpenseSplitModel {
  final String userId;
  final double shareAmount;

  SharedExpenseSplitModel({required this.userId, required this.shareAmount});

  factory SharedExpenseSplitModel.fromJson(Map<String, dynamic> json) => SharedExpenseSplitModel(
        userId: json['user_id'],
        shareAmount: parseMoney(json['share_amount']),
      );
}

class SharedExpenseModel {
  final String id;
  final String paidByUserId;
  final double totalAmount;
  final String description;
  final String splitMethod;
  final DateTime occurredAt;
  final bool isDemo;
  final List<SharedExpenseSplitModel> splits;

  SharedExpenseModel({
    required this.id,
    required this.paidByUserId,
    required this.totalAmount,
    required this.description,
    required this.splitMethod,
    required this.occurredAt,
    required this.isDemo,
    required this.splits,
  });

  factory SharedExpenseModel.fromJson(Map<String, dynamic> json) => SharedExpenseModel(
        id: json['id'],
        paidByUserId: json['paid_by_user_id'],
        totalAmount: parseMoney(json['total_amount']),
        description: json['description'],
        splitMethod: json['split_method'],
        occurredAt: DateTime.parse(json['occurred_at']),
        isDemo: json['is_demo'] ?? false,
        splits: (json['splits'] as List<dynamic>? ?? [])
            .map((e) => SharedExpenseSplitModel.fromJson(e))
            .toList(),
      );
}

class MemberNetBalanceModel {
  final String userId;
  final double netBalance;

  MemberNetBalanceModel({required this.userId, required this.netBalance});

  factory MemberNetBalanceModel.fromJson(Map<String, dynamic> json) => MemberNetBalanceModel(
        userId: json['user_id'],
        netBalance: parseMoney(json['net_balance']),
      );
}

class SimplifiedTransferModel {
  final String fromUserId;
  final String toUserId;
  final double amount;

  SimplifiedTransferModel({
    required this.fromUserId,
    required this.toUserId,
    required this.amount,
  });

  factory SimplifiedTransferModel.fromJson(Map<String, dynamic> json) => SimplifiedTransferModel(
        fromUserId: json['from_user_id'],
        toUserId: json['to_user_id'],
        amount: parseMoney(json['amount']),
      );
}

class SquadBalanceReportModel {
  final List<MemberNetBalanceModel> memberBalances;
  final List<SimplifiedTransferModel> simplifiedTransfers;

  SquadBalanceReportModel({
    required this.memberBalances,
    required this.simplifiedTransfers,
  });

  factory SquadBalanceReportModel.fromJson(Map<String, dynamic> json) => SquadBalanceReportModel(
        memberBalances: (json['member_balances'] as List<dynamic>)
            .map((e) => MemberNetBalanceModel.fromJson(e))
            .toList(),
        simplifiedTransfers: (json['simplified_transfers'] as List<dynamic>)
            .map((e) => SimplifiedTransferModel.fromJson(e))
            .toList(),
      );
}

class SettlementModel {
  final String id;
  final String fromUserId;
  final String toUserId;
  final double amount;
  final String note;
  final DateTime settledAt;

  SettlementModel({
    required this.id,
    required this.fromUserId,
    required this.toUserId,
    required this.amount,
    required this.note,
    required this.settledAt,
  });

  factory SettlementModel.fromJson(Map<String, dynamic> json) => SettlementModel(
        id: json['id'],
        fromUserId: json['from_user_id'],
        toUserId: json['to_user_id'],
        amount: parseMoney(json['amount']),
        note: json['note'] ?? '',
        settledAt: DateTime.parse(json['settled_at']),
      );
}
