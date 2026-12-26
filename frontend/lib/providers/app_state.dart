import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/models.dart';

class AppStateProvider extends ChangeNotifier {
  final ApiClient api = ApiClient();

  bool initializing = true;
  bool loading = false;
  String? errorMessage;

  UserProfile? user;
  List<AnimeThemeModel> themes = [];
  List<BankAccount> accounts = [];
  List<CategoryModel> categories = [];
  List<TransactionModel> transactions = [];
  List<BudgetRuleModel> budgetRules = [];
  BudgetSummaryModel? budgetSummary;
  List<SquadGroupModel> groups = [];

  String selectedMonth = DateFormat('yyyy-MM').format(DateTime.now());

  AnimeThemeModel? get activeTheme {
    if (themes.isEmpty) return null;
    final id = user?.themeId ?? 'cyber-shinobi';
    return themes.firstWhere((t) => t.id == id, orElse: () => themes.first);
  }

  Color get activeAccentColor {
    if (user != null) {
      return AppTheme.hexToColor(user!.accentColor);
    }
    return const Color(0xFF7C3AED);
  }

  double get totalBalance =>
      accounts.fold<double>(0.0, (sum, a) => sum + a.currentBalance);

  Future<void> init() async {
    initializing = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString('api_base_url');
      if (savedUrl != null && savedUrl.isNotEmpty) {
        api.baseUrl = savedUrl;
      }
      final savedToken = prefs.getString('auth_token');
      if (savedToken != null && savedToken.isNotEmpty) {
        api.token = savedToken;
        await loadThemes();
        await refreshAll();
      } else {
        await loadThemes();
      }
    } catch (_) {
      api.token = null;
      user = null;
    } finally {
      initializing = false;
      notifyListeners();
    }
  }

  Future<void> setBaseUrl(String url) async {
    api.baseUrl = url.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('api_base_url', api.baseUrl);
    notifyListeners();
  }

  Future<void> loadThemes() async {
    try {
      final data = await api.get('/themes') as List<dynamic>;
      themes = data.map((e) => AnimeThemeModel.fromJson(e)).toList();
    } catch (_) {}
  }

  Future<void> login(String email, String password) async {
    loading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final res = await api.post('/auth/login', {
        'email': email.trim(),
        'password': password,
      }) as Map<String, dynamic>;
      await _saveAuth(res);
      await refreshAll();
    } catch (e) {
      errorMessage = e.toString();
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> register({
    required String email,
    required String username,
    required String displayName,
    required String password,
    required String themeId,
  }) async {
    loading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final res = await api.post('/auth/register', {
        'email': email.trim(),
        'username': username.trim(),
        'display_name': displayName.trim(),
        'password': password,
        'theme_id': themeId,
      }) as Map<String, dynamic>;
      await _saveAuth(res);
      await refreshAll();
    } catch (e) {
      errorMessage = e.toString();
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> _saveAuth(Map<String, dynamic> res) async {
    api.token = res['token'];
    user = UserProfile.fromJson(res['user']);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_token', api.token!);
  }

  Future<void> logout() async {
    api.token = null;
    user = null;
    accounts = [];
    transactions = [];
    groups = [];
    budgetSummary = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    notifyListeners();
  }

  Future<void> refreshAll() async {
    if (api.token == null) return;
    final meJson = await api.get('/auth/me');
    user = UserProfile.fromJson(meJson);
    await Future.wait([
      loadThemes(),
      fetchAccounts(),
      fetchCategories(),
      fetchTransactions(),
      fetchBudgetRules(),
      fetchBudgetSummary(),
      fetchGroups(),
    ]);
    notifyListeners();
  }

  Future<void> fetchAccounts() async {
    final data = await api.get('/accounts') as List<dynamic>;
    accounts = data.map((e) => BankAccount.fromJson(e)).toList();
    notifyListeners();
  }

  Future<void> fetchCategories() async {
    final data = await api.get('/budgets/categories') as List<dynamic>;
    categories = data.map((e) => CategoryModel.fromJson(e)).toList();
  }

  Future<void> fetchTransactions({String? accountId}) async {
    final query = accountId != null ? '?account_id=$accountId' : '';
    final data = await api.get('/transactions$query') as List<dynamic>;
    transactions = data.map((e) => TransactionModel.fromJson(e)).toList();
    notifyListeners();
  }

  Future<void> fetchBudgetRules() async {
    final data = await api.get('/budgets/rules') as List<dynamic>;
    budgetRules = data.map((e) => BudgetRuleModel.fromJson(e)).toList();
    notifyListeners();
  }

  Future<void> fetchBudgetSummary() async {
    final data = await api.get('/budgets/summary?month=$selectedMonth');
    budgetSummary = BudgetSummaryModel.fromJson(data);
    notifyListeners();
  }

  Future<void> fetchGroups() async {
    final data = await api.get('/groups') as List<dynamic>;
    groups = data.map((e) => SquadGroupModel.fromJson(e)).toList();
    notifyListeners();
  }

  Future<void> seedDemoSquad() async {
    await api.post('/demo/seed');
    await refreshAll();
  }

  Future<void> switchTheme(AnimeThemeModel theme) async {
    if (user != null) {
      user = UserProfile(
        id: user!.id,
        email: user!.email,
        username: user!.username,
        displayName: user!.displayName,
        avatarUrl: user!.avatarUrl,
        bannerUrl: user!.bannerUrl,
        themeId: theme.id,
        accentColor: theme.primaryColor,
        bio: user!.bio,
      );
      notifyListeners();
    }
    final res = await api.patch('/profile', {
      'theme_id': theme.id,
      'accent_color': theme.primaryColor,
    });
    user = UserProfile.fromJson(res);
    notifyListeners();
  }
}
