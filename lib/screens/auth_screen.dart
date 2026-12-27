import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../services/supabase_service.dart';
import '../services/web_media_session_stub.dart' if (dart.library.js_interop) '../services/web_media_session_web.dart';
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

class _AuthScreenState extends State<AuthScreen> with SingleTickerProviderStateMixin {
  bool _isSignUp = false;
  bool _obscurePassword = true;
  bool _loading = false;
  String? _error;

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  late final AnimationController _animCtrl;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _animCtrl.dispose();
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
    final isWide = MediaQuery.sizeOf(context).width >= 840;

    return Scaffold(
      backgroundColor: AuraColors.bg(context),
      body: Stack(
        children: [
          // Animated Ambient Mesh Glow Orbs
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: _animCtrl,
              builder: (_, __) {
                final t = _animCtrl.value;
                return Stack(
                  children: [
                    Positioned(
                      top: -120 + (t * 40),
                      left: -80 + (t * 30),
                      child: _glowOrb(
                        340,
                        AuraColors.accentOrange.withValues(alpha: isDark ? 0.36 : 0.18),
                      ),
                    ),
                    Positioned(
                      bottom: -130 + ((1 - t) * 40),
                      right: -90 + ((1 - t) * 35),
                      child: _glowOrb(
                        320,
                        AuraColors.accentAmber.withValues(alpha: isDark ? 0.28 : 0.14),
                      ),
                    ),
                    Positioned(
                      top: MediaQuery.sizeOf(context).height * 0.38,
                      right: -110 + (t * 25),
                      child: _glowOrb(
                        220,
                        const Color(0xFFFF2E63).withValues(alpha: isDark ? 0.14 : 0.08),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),

          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: isWide ? 940 : 430),
                  child: isWide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(child: _buildBrandHero(textCol, subCol, alignLeft: true)),
                            const SizedBox(width: 48),
                            SizedBox(width: 420, child: _buildAuthCard(context, isDark, textCol, subCol)),
                          ],
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildBrandHero(textCol, subCol, alignLeft: false),
                            const SizedBox(height: 24),
                            _buildAuthCard(context, isDark, textCol, subCol),
                            if (kIsWeb) ...[
                              const SizedBox(height: 14),
                              _buildDownloadApkButton(context),
                            ],
                            const SizedBox(height: 18),
                            _buildCreditBadge(),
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

  Widget _glowOrb(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, Colors.transparent]),
      ),
    );
  }

  Widget _buildBrandHero(Color textCol, Color subCol, {required bool alignLeft}) {
    final cross = alignLeft ? CrossAxisAlignment.start : CrossAxisAlignment.center;
    return Column(
      crossAxisAlignment: cross,
      children: [
        Row(
          mainAxisSize: alignLeft ? MainAxisSize.max : MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: const LinearGradient(
                  colors: [AuraColors.accentOrange, AuraColors.accentAmber],
                ),
                boxShadow: [
                  BoxShadow(
                    color: AuraColors.accentOrange.withValues(alpha: 0.45),
                    blurRadius: 28,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(21),
                child: Image.asset('assets/aura_logo.png', width: alignLeft ? 84 : 78, height: alignLeft ? 84 : 78, fit: BoxFit.cover),
              ),
            ),
            if (alignLeft) ...[
              const SizedBox(width: 18),
              _buildWaveVisualizer(),
            ],
          ],
        ),
        const SizedBox(height: 16),
        if (!alignLeft) ...[
          _buildWaveVisualizer(),
          const SizedBox(height: 10),
        ],
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            colors: [AuraColors.accentOrange, AuraColors.accentAmber, Color(0xFFFFB86C)],
          ).createShader(bounds),
          child: Text(
            'AURA',
            style: TextStyle(
              color: Colors.white,
              fontSize: alignLeft ? 48 : 38,
              fontWeight: FontWeight.w900,
              letterSpacing: 5,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Feel Every Beat • Synced Across All Devices',
          textAlign: alignLeft ? TextAlign.left : TextAlign.center,
          style: TextStyle(color: subCol, fontSize: 13.5, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: alignLeft ? WrapAlignment.start : WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            _featurePill(Icons.graphic_eq_rounded, '320 kbps HD', textCol),
            _featurePill(Icons.cloud_done_rounded, 'Cloud Playlists', textCol),
            _featurePill(Icons.devices_rounded, 'iOS • Android • Web', textCol),
          ],
        ),
        if (alignLeft) ...[
          if (kIsWeb) ...[
            const SizedBox(height: 18),
            _buildDownloadApkButton(context),
          ],
          const SizedBox(height: 18),
          _buildCreditBadge(),
        ],
      ],
    );
  }

  Widget _buildDownloadApkButton(BuildContext context) {
    final accentCol = AuraColors.accent(context);
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 10,
      children: [
        OutlinedButton.icon(
          onPressed: () {
            openExternalUrl('https://github.com/arynagrowmore/AURA-MUSIC-/releases/download/latest/AURA-Synced.apk');
          },
          style: OutlinedButton.styleFrom(
            foregroundColor: accentCol,
            side: BorderSide(color: accentCol.withValues(alpha: 0.6)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          ),
          icon: const Icon(Icons.android_rounded, size: 18),
          label: const Text('Download APK', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
        ),
        OutlinedButton.icon(
          onPressed: () {
            openExternalUrl('https://aura-music-aryan.vercel.app/guide.html');
          },
          style: OutlinedButton.styleFrom(
            foregroundColor: AuraColors.text(context),
            side: BorderSide(color: AuraColors.border(context)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          ),
          icon: Icon(Icons.menu_book_rounded, size: 18, color: accentCol),
          label: const Text('Install & Use Guide', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
        ),
      ],
    );
  }

  Widget _buildWaveVisualizer() {
    return AnimatedBuilder(
      animation: _animCtrl,
      builder: (_, __) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: List.generate(7, (i) {
            final phase = (_animCtrl.value * 2 * math.pi) + (i * 0.7);
            final h = 8.0 + ((math.sin(phase) + 1) / 2) * 18.0;
            return Container(
              width: 3.5,
              height: h,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: const LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [AuraColors.accentOrange, AuraColors.accentAmber],
                ),
              ),
            );
          }),
        );
      },
    );
  }

  Widget _featurePill(IconData icon, String label, Color textCol) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AuraColors.card(context).withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuraColors.border(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AuraColors.accentOrange),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(color: textCol.withValues(alpha: 0.9), fontSize: 11.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildAuthCard(BuildContext context, bool isDark, Color textCol, Color subCol) {
    return Container(
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AuraColors.accentOrange.withValues(alpha: 0.8),
            AuraColors.border(context),
            AuraColors.accentAmber.withValues(alpha: 0.5),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.08),
            blurRadius: 32,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26.5),
        child: kIsWeb
            ? Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AuraColors.card(context).withValues(alpha: isDark ? 0.92 : 0.98),
                  borderRadius: BorderRadius.circular(26.5),
                ),
                child: _buildAuthFormContent(context, textCol, subCol),
              )
            : BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AuraColors.card(context).withValues(alpha: isDark ? 0.82 : 0.94),
                    borderRadius: BorderRadius.circular(26.5),
                  ),
                  child: _buildAuthFormContent(context, textCol, subCol),
                ),
              ),
      ),
    );
  }

  Widget _buildAuthFormContent(BuildContext context, Color textCol, Color subCol) {
    return AnimatedSize(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _isSignUp ? 'Create Your Account' : 'Welcome Back',
                    style: TextStyle(color: textCol, fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isSignUp
                        ? 'Save your playlists & favorites permanently in the cloud'
                        : 'Sign in to access your synced playlists & favorites',
                    style: TextStyle(color: subCol, fontSize: 12.5),
                  ),
                  const SizedBox(height: 18),

                  // Custom Pill Tab Switcher
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AuraColors.bg(context).withValues(alpha: 0.85),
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
                  const SizedBox(height: 18),

                  if (_isSignUp) ...[
                    _styledInput(
                      controller: _nameCtrl,
                      label: 'Your Name',
                      icon: Icons.person_outline_rounded,
                      textCol: textCol,
                      subCol: subCol,
                      textInputAction: TextInputAction.next,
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
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),

                  _styledInput(
                    controller: _passwordCtrl,
                    label: 'Password',
                    icon: Icons.lock_outline_rounded,
                    obscureText: _obscurePassword,
                    textCol: textCol,
                    subCol: subCol,
                    textInputAction: TextInputAction.done,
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
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF4D4D).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFF4D4D).withValues(alpha: 0.45)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline_rounded, color: Color(0xFFFF7A7A), size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _error!,
                              style: const TextStyle(color: Color(0xFFFF7A7A), fontSize: 12),
                            ),
                          ),
                        ],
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
                          color: AuraColors.accentOrange.withValues(alpha: 0.45),
                          blurRadius: 20,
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
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  _isSignUp ? 'Create Account & Sync' : 'Sign In & Sync',
                                  style: const TextStyle(
                                    color: Colors.black,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(Icons.arrow_forward_rounded, color: Colors.black, size: 19),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            );
  }

  Widget _buildCreditBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: AuraColors.accentOrange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuraColors.accentOrange.withValues(alpha: 0.35)),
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
    );
  }

  Widget _modePill(String label, bool active, VoidCallback onTap, Color textCol) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 11),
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
    TextInputAction? textInputAction,
    bool obscureText = false,
    Widget? suffix,
    void Function(String)? onSubmitted,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      obscureText: obscureText,
      style: TextStyle(color: textCol, fontSize: 14.5),
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: subCol, fontSize: 13),
        prefixIcon: Icon(icon, color: AuraColors.accentOrange, size: 20),
        suffixIcon: suffix,
        filled: true,
        fillColor: AuraColors.bg(context).withValues(alpha: 0.72),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AuraColors.border(context)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AuraColors.accentOrange, width: 1.6),
        ),
      ),
    );
  }
}
