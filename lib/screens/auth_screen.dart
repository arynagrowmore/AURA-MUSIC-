import 'package:flutter/material.dart';
import '../services/supabase_service.dart';
import '../theme/aura_theme.dart';

class AuthScreen extends StatefulWidget {
  final SupabaseService supabase;
  final VoidCallback onAuthenticated;

  const AuthScreen({
    super.key,
    required this.supabase,
    required this.onAuthenticated,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isSignUp = false;
  bool _obscurePassword = true;
  bool _loading = false;
  String? _error;

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailCtrl.text.trim();
    final pass = _passwordCtrl.text;
    final name = _nameCtrl.text.trim();

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Please enter a valid email address');
      return;
    }
    if (pass.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters');
      return;
    }
    if (_isSignUp && name.isEmpty) {
      setState(() => _error = 'Please enter your name');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    final err = _isSignUp
        ? await widget.supabase.signUp(email: email, password: pass, username: name)
        : await widget.supabase.signIn(email: email, password: pass);

    if (!mounted) return;
    setState(() => _loading = false);

    if (err != null) {
      setState(() => _error = err);
    } else {
      widget.onAuthenticated();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AuraColors.isDark(context);
    final textCol = AuraColors.text(context);
    final subCol = AuraColors.subtext(context);
    final cardCol = AuraColors.card(context);

    return Scaffold(
      backgroundColor: AuraColors.bg(context),
      body: Stack(
        children: [
          // Top-left & bottom-right fiery aura ambient orbs
          Positioned(
            top: -110,
            left: -70,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AuraColors.accentOrange.withValues(alpha: isDark ? 0.34 : 0.18),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -120,
            right: -80,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AuraColors.accentAmber.withValues(alpha: isDark ? 0.24 : 0.14),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Glowing AURA Logo with outer gradient ring
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
                          gradient: const LinearGradient(
                            colors: [AuraColors.accentOrange, AuraColors.accentAmber],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AuraColors.accentOrange.withValues(alpha: 0.45),
                              blurRadius: 32,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(25),
                          child: Image.asset('assets/aura_logo.png', width: 92, height: 92, fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(height: 16),
                      ShaderMask(
                        shaderCallback: (bounds) => const LinearGradient(
                          colors: [AuraColors.accentOrange, AuraColors.accentAmber],
                        ).createShader(bounds),
                        child: const Text(
                          'AURA',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 38,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Pure Sound • Cloud Sync Across All Devices',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: subCol, fontSize: 13, fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 26),

                      // Gradient-bordered Glassmorphic Auth Card
                      Container(
                        padding: const EdgeInsets.all(1.5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(26),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              AuraColors.accentOrange.withValues(alpha: 0.75),
                              AuraColors.border(context),
                              AuraColors.accentAmber.withValues(alpha: 0.45),
                            ],
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: cardCol.withValues(alpha: isDark ? 0.96 : 1.0),
                            borderRadius: BorderRadius.circular(24.5),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Custom Pill Tab Switcher
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: AuraColors.bg(context),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: AuraColors.border(context)),
                                ),
                                child: Row(
                                  children: [
                                    _modePill('Sign In', !_isSignUp, () {
                                      setState(() {
                                        _isSignUp = false;
                                        _error = null;
                                      });
                                    }, textCol),
                                    _modePill('Create Account', _isSignUp, () {
                                      setState(() {
                                        _isSignUp = true;
                                        _error = null;
                                      });
                                    }, textCol),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 20),

                              if (_isSignUp) ...[
                                _styledInput(
                                  controller: _nameCtrl,
                                  label: 'Your Name',
                                  icon: Icons.person_outline_rounded,
                                  textCol: textCol,
                                  subCol: subCol,
                                ),
                                const SizedBox(height: 12),
                              ],

                              _styledInput(
                                controller: _emailCtrl,
                                label: 'Email Address',
                                icon: Icons.email_outlined,
                                keyboardType: TextInputType.emailAddress,
                                textCol: textCol,
                                subCol: subCol,
                              ),
                              const SizedBox(height: 12),

                              _styledInput(
                                controller: _passwordCtrl,
                                label: 'Password',
                                icon: Icons.lock_outline_rounded,
                                obscureText: _obscurePassword,
                                textCol: textCol,
                                subCol: subCol,
                                onSubmitted: (_) => _submit(),
                                suffix: IconButton(
                                  icon: Icon(
                                    _obscurePassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                                    color: subCol,
                                    size: 20,
                                  ),
                                  onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                ),
                              ),

                              if (_error != null) ...[
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFF4D4D).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: const Color(0xFFFF4D4D).withValues(alpha: 0.4)),
                                  ),
                                  child: Text(
                                    _error!,
                                    style: const TextStyle(color: Color(0xFFFF7A7A), fontSize: 12),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ],

                              const SizedBox(height: 20),
                              Container(
                                height: 52,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(26),
                                  gradient: const LinearGradient(
                                    colors: [AuraColors.accentOrange, AuraColors.accentAmber],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AuraColors.accentOrange.withValues(alpha: 0.4),
                                      blurRadius: 18,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: FilledButton(
                                  onPressed: _loading ? null : _submit,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    shadowColor: Colors.transparent,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                                  ),
                                  child: _loading
                                      ? const SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.black),
                                        )
                                      : Text(
                                          _isSignUp ? 'Create Account & Sync' : 'Sign In & Sync',
                                          style: const TextStyle(
                                            color: Colors.black,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                            letterSpacing: 0.4,
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextButton.icon(
                        onPressed: () async {
                          await widget.supabase.continueAsGuest();
                          widget.onAuthenticated();
                        },
                        icon: Icon(Icons.headphones_rounded, size: 18, color: subCol),
                        label: Text(
                          'Continue as Guest (Offline / Local)',
                          style: TextStyle(color: subCol, fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: AuraColors.accentOrange.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AuraColors.accentOrange.withValues(alpha: 0.30)),
                        ),
                        child: const Text(
                          'Made by Aryan Patel',
                          style: TextStyle(
                            color: AuraColors.accentOrange,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _modePill(String label, bool active, VoidCallback onTap, Color textCol) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: active
                ? const LinearGradient(colors: [AuraColors.accentOrange, AuraColors.accentAmber])
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: active ? Colors.black : textCol.withValues(alpha: 0.7),
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }

  Widget _styledInput({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required Color textCol,
    required Color subCol,
    TextInputType? keyboardType,
    bool obscureText = false,
    Widget? suffix,
    void Function(String)? onSubmitted,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      style: TextStyle(color: textCol, fontSize: 14),
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: subCol, fontSize: 13),
        prefixIcon: Icon(icon, color: AuraColors.accentOrange, size: 20),
        suffixIcon: suffix,
        filled: true,
        fillColor: AuraColors.bg(context).withValues(alpha: 0.65),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AuraColors.border(context)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AuraColors.accentOrange, width: 1.5),
        ),
      ),
    );
  }
}
