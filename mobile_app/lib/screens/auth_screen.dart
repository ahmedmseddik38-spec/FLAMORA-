import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_localizations.dart';
import '../core/theme/app_theme.dart';
import '../providers/app_state.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isRegister = false;
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('app_name')),
        actions: [
          TextButton(
            onPressed: () => state.setLanguage(l.isArabic ? 'en' : 'ar'),
            child: Text(l.isArabic ? 'EN' : 'عربي', style: const TextStyle(color: AppTheme.infoBlue)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.asset(
                    'assets/images/flamora_logo.png',
                    width: 100,
                    height: 100,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _isRegister ? l.t('register') : l.t('login'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 24),
              if (_isRegister) ...[
                TextFormField(
                  controller: _nameCtrl,
                  decoration: InputDecoration(labelText: l.t('full_name')),
                  validator: (v) => (v == null || v.trim().length < 2) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(labelText: l.t('phone')),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(labelText: l.t('email')),
                validator: (v) => (v == null || !v.contains('@')) ? 'Invalid email' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _passCtrl,
                obscureText: true,
                decoration: InputDecoration(labelText: l.t('password')),
                validator: (v) => (v == null || v.length < 8) ? 'Min 8 characters' : null,
              ),
              if (state.errorMessage != null) ...[
                const SizedBox(height: 12),
                Text(state.errorMessage!, style: const TextStyle(color: AppTheme.fireRed, fontSize: 13)),
              ],
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: state.isLoading
                    ? null
                    : () async {
                        if (!_formKey.currentState!.validate()) return;
                        if (_isRegister) {
                          await state.register(
                            email: _emailCtrl.text.trim(),
                            password: _passCtrl.text,
                            fullName: _nameCtrl.text.trim(),
                            phone: _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
                          );
                        } else {
                          await state.login(_emailCtrl.text.trim(), _passCtrl.text);
                        }
                      },
                child: state.isLoading
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(_isRegister ? l.t('register') : l.t('login')),
              ),
              const SizedBox(height: 12),
              if (!_isRegister)
                TextButton(
                  onPressed: () async {
                    if (_emailCtrl.text.contains('@')) {
                      await state.api.forgotPassword(_emailCtrl.text.trim());
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(l.t('recovery_sent'))));
                      }
                    }
                  },
                  child: Text(l.t('forgot_password')),
                ),
              TextButton(
                onPressed: () => setState(() => _isRegister = !_isRegister),
                child: Text(_isRegister ? l.t('login') : l.t('register')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
