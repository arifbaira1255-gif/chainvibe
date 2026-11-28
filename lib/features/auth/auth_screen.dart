import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/cv_repository.dart';
import '../../core/providers/providers.dart';
import '../../core/theme/cv_colors.dart';
import '../../core/theme/cv_typography.dart';

/// Sign in / sign up.
///
/// Email + password against our own API. There is no OAuth here because the
/// server has no OAuth provider configured — a button that opens a flow the
/// backend cannot complete is worse than no button, so it is absent rather
/// than decorative.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.startOnSignUp = false});

  final bool startOnSignUp;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _displayName = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  late bool _isSignUp = widget.startOnSignUp;
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _displayName.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    final repo = ref.read(repositoryProvider);
    try {
      if (_isSignUp) {
        await repo.signUp(
          email: _email.text.trim(),
          password: _password.text,
          displayName: _displayName.text,
        );
      } else {
        await repo.signIn(
          email: _email.text.trim(),
          password: _password.text,
        );
      }

      // Haptics on success: the tap did something, and the user should feel it
      // before the screen changes.
      await HapticFeedback.mediumImpact();

      ref.read(authRevisionProvider.notifier).bump();
      if (mounted) context.go('/feed');
    } on CvApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = 'Could not reach the server. Is it running? ($e)');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final demo = ref.watch(isDemoModeProvider);

    return Scaffold(
      backgroundColor: CvColors.obsidian,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Compact mark.
                    Center(
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          gradient: CvColors.brandGradient,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: CvShadows.glow(CvColors.violet, strength: 0.4),
                        ),
                        child: const Icon(Icons.hub_rounded, color: Colors.white, size: 28),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      _isSignUp ? 'Claim your handle' : 'Welcome back',
                      textAlign: TextAlign.center,
                      style: CvTypography.displayMd,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _isSignUp
                          ? 'Your Sparks are waiting to be chained.'
                          : 'Pick up the chain where you left it.',
                      textAlign: TextAlign.center,
                      style: CvTypography.muted,
                    ),

                    if (demo) ...[
                      const SizedBox(height: 20),
                      const _Banner(
                        text: 'Demo mode — no API URL was compiled in. You can '
                            'explore everything, but nothing is saved and any '
                            'credentials are accepted.',
                        color: CvColors.warning,
                        icon: Icons.science_outlined,
                      ),
                    ],

                    const SizedBox(height: 28),

                    if (_isSignUp) ...[
                      TextFormField(
                        controller: _displayName,
                        textCapitalization: TextCapitalization.words,
                        style: CvTypography.bodyMd,
                        decoration: const InputDecoration(
                          hintText: 'Display name',
                          prefixIcon: Icon(Icons.person_outline_rounded, size: 19),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      style: CvTypography.bodyMd,
                      decoration: const InputDecoration(
                        hintText: 'you@example.com',
                        prefixIcon: Icon(Icons.alternate_email_rounded, size: 19),
                      ),
                      validator: (v) {
                        final value = (v ?? '').trim();
                        if (value.isEmpty) return 'Enter your email';
                        if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value)) {
                          return 'That does not look like an email';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      obscureText: _obscure,
                      autofillHints: const [AutofillHints.password],
                      style: CvTypography.bodyMd,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        hintText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                            size: 19,
                          ),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      validator: (v) {
                        if ((v ?? '').isEmpty) return 'Enter your password';
                        // The server enforces 8; matching it here means the
                        // user is told before a round trip, not after.
                        if (_isSignUp && (v ?? '').length < 8) {
                          return 'At least 8 characters';
                        }
                        return null;
                      },
                    ),

                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      _Banner(
                        text: _error!,
                        color: CvColors.danger,
                        icon: Icons.error_outline_rounded,
                      ),
                    ],

                    const SizedBox(height: 22),

                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(_isSignUp ? 'Create account' : 'Sign in'),
                      ),
                    ),

                    const SizedBox(height: 12),

                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _isSignUp = !_isSignUp;
                                _error = null;
                              }),
                      child: Text(
                        _isSignUp
                            ? 'Already have an account? Sign in'
                            : 'New here? Create an account',
                      ),
                    ),

                    const SizedBox(height: 20),

                    TextButton(
                      onPressed: _busy ? null : () => context.go('/feed'),
                      child: const Text('Continue without an account'),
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
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.color, required this.icon});

  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(CvRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 17),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: CvTypography.mutedSm.copyWith(color: CvColors.textPrimary, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}
