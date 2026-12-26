import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../providers/app_state.dart';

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
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: state.activeAccentColor.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(Icons.auto_awesome, color: state.activeAccentColor),
                        ),
                        const SizedBox(width: 12),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'RuFi',
                              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                            ),
                            Text(
                              'Anime Finance & Squad Ledger',
                              style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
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
                      decoration: const InputDecoration(labelText: 'Email'),
                    ),
                    if (isRegister) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _usernameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Username (e.g. cyber_renji)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _displayCtrl,
                        decoration: const InputDecoration(labelText: 'Display Name'),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passwordCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Password (min 8 chars)'),
                    ),
                    if (isRegister && state.themes.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      const Text(
                        'Pick Your Anime Theme',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: state.themes.map((t) {
                          final selected = t.id == _selectedThemeId;
                          final color = AppTheme.hexToColor(t.primaryColor);
                          return ChoiceChip(
                            label: Text(t.name),
                            selected: selected,
                            selectedColor: color.withOpacity(0.28),
                            side: BorderSide(color: selected ? color : AppTheme.borderSubtle),
                            onSelected: (_) => setState(() => _selectedThemeId = t.id),
                          );
                        }).toList(),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: const TextStyle(color: AppTheme.negative, fontSize: 13),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: state.loading ? null : _submit,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: state.loading
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(isRegister ? 'Join Squad' : 'Enter Dashboard'),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => _showServerDialog(context, state),
                      child: Text(
                        'Backend URL: ${state.api.baseUrl}',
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
    );
  }

  void _showServerDialog(BuildContext context, AppStateProvider state) {
    final ctrl = TextEditingController(text: state.api.baseUrl);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Backend API URL'),
        content: TextField(controller: ctrl),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              state.setBaseUrl(ctrl.text);
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
