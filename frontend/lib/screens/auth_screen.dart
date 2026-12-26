import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../providers/app_state.dart';
import '../widgets/rufi_widgets.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool isRegister = false;
  final _emailCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _displayCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  String _selectedThemeId = 'cyber-shinobi';
  String? _error;

  @override
  void initState() {
    super.initState();
    const devLogin = kDebugMode || bool.fromEnvironment('DEV_LOGIN', defaultValue: false);
    if (devLogin) {
      // TODO(pre-release): remove hardcoded debug credentials before shipping
      _emailCtrl.text = 'aayushmali737@gmail.com';
      _passwordCtrl.text = 'Aayushmali@1234';
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _usernameCtrl.dispose();
    _displayCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    final state = context.read<AppStateProvider>();
    try {
      if (isRegister) {
        await state.register(
          email: _emailCtrl.text,
          username: _usernameCtrl.text,
          displayName: _displayCtrl.text,
          password: _passwordCtrl.text,
          themeId: _selectedThemeId,
        );
      } else {
        await state.login(_emailCtrl.text, _passwordCtrl.text);
      }
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final selectedTheme = state.themes.where((t) => t.id == _selectedThemeId).firstOrNull;
    final gradStart = AppTheme.hexToColor(selectedTheme?.bannerGradientStart ?? '#31105E');
    final gradEnd = AppTheme.hexToColor(selectedTheme?.bannerGradientEnd ?? '#0E7490');

    return Scaffold(
      body: RuFiAmbientBackground(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: RuFiCard(
                padding: const EdgeInsets.all(26),
                child: AutofillGroup(
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [gradStart, gradEnd]),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(Icons.auto_awesome, color: Colors.white, size: 24),
                        ),
                        const SizedBox(width: 14),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'RuFi',
                              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5),
                            ),
                            Text(
                              'Rusty Finance • Anime Squad Ledger',
                              style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Sign In')),
                        ButtonSegment(value: true, label: Text('Create Account')),
                      ],
                      selected: {isRegister},
                      onSelectionChanged: (v) => setState(() {
                        isRegister = v.first;
                        _error = null;
                      }),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.email_outlined)),
                    ),
                    if (isRegister) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _usernameCtrl,
                        autofillHints: const [AutofillHints.username],
                        decoration: const InputDecoration(
                          labelText: 'Username (e.g. cyber_renji)',
                          prefixIcon: Icon(Icons.alternate_email),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _displayCtrl,
                        autofillHints: const [AutofillHints.name],
                        decoration: const InputDecoration(
                          labelText: 'Display Name',
                          prefixIcon: Icon(Icons.badge_outlined),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passwordCtrl,
                      obscureText: true,
                      autofillHints: const [AutofillHints.password],
                      decoration: const InputDecoration(
                        labelText: 'Password (min 8 chars)',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                    ),
                    if (isRegister && state.themes.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      const Text(
                        'Choose Your Anime Persona Theme',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 92,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: state.themes.length,
                          itemBuilder: (_, idx) {
                            final t = state.themes[idx];
                            final selected = t.id == _selectedThemeId;
                            final s = AppTheme.hexToColor(t.bannerGradientStart);
                            final e = AppTheme.hexToColor(t.bannerGradientEnd);
                            return GestureDetector(
                              onTap: () => setState(() => _selectedThemeId = t.id),
                              child: Container(
                                width: 148,
                                margin: const EdgeInsets.only(right: 10),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(colors: [s, e]),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: selected ? Colors.white : Colors.white.withValues(alpha: 0.14),
                                    width: selected ? 2 : 1,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    StatusPill(label: t.badgeLabel, color: Colors.white),
                                    Text(
                                      t.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.negative.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: AppTheme.negative, fontSize: 13),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: state.loading ? null : _submit,
                      child: state.loading
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(isRegister ? 'Join Squad' : 'Enter Dashboard'),
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () => _showServerSheet(context, state),
                      child: Text(
                        'API: ${state.api.baseUrl}',
                        style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                      ),
                    ),
                  ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showServerSheet(BuildContext context, AppStateProvider state) {
    final ctrl = TextEditingController(text: state.api.baseUrl);
    showRuFiSheet(
      context: context,
      title: 'Backend API URL',
      subtitle: 'Point to your local or LAN RuFi Rust server',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Base URL')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              state.setBaseUrl(ctrl.text);
              Navigator.pop(ctx);
            },
            child: const Text('Save Endpoint'),
          ),
        ],
      ),
    );
  }
}
