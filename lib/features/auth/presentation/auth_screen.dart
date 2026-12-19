import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/errors/app_error_messages.dart';
import '../../../core/localization/app_localizations.dart';

enum AuthMode { signIn, signUp, reset, updatePassword }

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.initialMode = AuthMode.signIn});

  final AuthMode initialMode;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _displayNameController = TextEditingController();

  late AuthMode _mode;
  bool _submitting = false;
  bool _obscurePassword = true;
  String? _feedback;
  String? _error;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _displayNameController.dispose();
    super.dispose();
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _submitting = true;
      _error = null;
      _feedback = ref
          .read(appLocalizationsProvider)
          .translate('google_browser_feedback');
    });
    try {
      await ref.read(authControllerProvider.notifier).signInWithGoogle();
    } catch (error) {
      if (mounted) setState(() => _error = describeAppError(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submit() async {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) {
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
      _feedback = null;
    });

    final authController = ref.read(authControllerProvider.notifier);
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    try {
      if (_mode == AuthMode.signIn) {
        await authController.signInWithPassword(
          email: email,
          password: password,
        );
      } else if (_mode == AuthMode.signUp) {
        await authController.signUpWithPassword(
          email: email,
          password: password,
          metadata: <String, dynamic>{
            if (_displayNameController.text.trim().isNotEmpty)
              'full_name': _displayNameController.text.trim(),
          },
        );
        final session = ref.read(authControllerProvider).valueOrNull;
        if (session == null) {
          setState(() {
            _feedback = ref
                .read(appLocalizationsProvider)
                .translate('confirm_account_notice');
          });
        }
      } else if (_mode == AuthMode.reset) {
        await authController.sendPasswordReset(
          email: email,
          redirectTo: 'cinetrekker://auth/reset',
        );
        setState(() {
          _feedback = ref
              .read(appLocalizationsProvider)
              .translate('reset_email_sent');
        });
      } else {
        await authController.updatePassword(password);
        if (mounted) context.go('/');
      }
    } catch (error) {
      setState(() {
        _error = describeAppError(error);
      });
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = ref.watch(appLocalizationsProvider);
    final isDark = theme.brightness == Brightness.dark;
    final authState = ref.watch(authControllerProvider);
    final busy = _submitting || authState.isLoading;

    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 32,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(15),
                            child: Image.asset(
                              'assets/images/logo.png',
                              width: 56,
                              height: 56,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'CineTrekker',
                                  style: GoogleFonts.spaceGrotesk(
                                    fontSize: 27,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -1,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                                Text(
                                  l10n.translate('auth_tagline'),
                                  style: GoogleFonts.dmSans(
                                    fontSize: 14,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),

                      // Auth Card
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color:
                              theme.cardTheme.color ??
                              theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: theme.colorScheme.outlineVariant,
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: isDark ? 0.25 : 0.05,
                              ),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Tab toggle (Sign in / Register / Reset)
                              if (_mode != AuthMode.updatePassword)
                                Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.secondary,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: theme.colorScheme.outlineVariant,
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    children:
                                        [
                                          AuthMode.signIn,
                                          AuthMode.signUp,
                                          AuthMode.reset,
                                        ].map((m) {
                                          final isActive = _mode == m;
                                          final label = switch (m) {
                                            AuthMode.signIn => l10n.translate(
                                              'sign_in',
                                            ),
                                            AuthMode.signUp => l10n.translate(
                                              'register',
                                            ),
                                            AuthMode.reset => l10n.translate(
                                              'reset',
                                            ),
                                            AuthMode.updatePassword =>
                                              l10n.translate('update_password'),
                                          };
                                          return Expanded(
                                            child: GestureDetector(
                                              onTap: () {
                                                setState(() {
                                                  _mode = m;
                                                  _error = null;
                                                  _feedback = null;
                                                });
                                              },
                                              child: AnimatedContainer(
                                                duration: const Duration(
                                                  milliseconds: 180,
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      vertical: 9,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: isActive
                                                      ? theme
                                                            .colorScheme
                                                            .primary
                                                            .withValues(
                                                              alpha: 0.16,
                                                            )
                                                      : Colors.transparent,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  boxShadow: isActive
                                                      ? [
                                                          BoxShadow(
                                                            color: theme
                                                                .colorScheme
                                                                .onSurface
                                                                .withValues(
                                                                  alpha: 0.08,
                                                                ),
                                                            blurRadius: 2,
                                                            offset:
                                                                const Offset(
                                                                  0,
                                                                  1,
                                                                ),
                                                          ),
                                                        ]
                                                      : null,
                                                ),
                                                child: Center(
                                                  child: Text(
                                                    label,
                                                    style: GoogleFonts.dmSans(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: isActive
                                                          ? theme
                                                                .colorScheme
                                                                .onSurface
                                                          : theme
                                                                .colorScheme
                                                                .onSurface
                                                                .withValues(
                                                                  alpha: 0.55,
                                                                ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                  ),
                                ),
                              const SizedBox(height: 20),

                              if (_mode != AuthMode.updatePassword) ...[
                                TextFormField(
                                  controller: _emailController,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  style: GoogleFonts.dmSans(
                                    color: theme.colorScheme.onSurface,
                                  ),
                                  decoration: InputDecoration(
                                    labelText: l10n.translate('email'),
                                    labelStyle: GoogleFonts.dmSans(
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.55),
                                    ),
                                    prefixIcon: Icon(
                                      Icons.email_outlined,
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.5),
                                    ),
                                  ),
                                  validator: (value) {
                                    if (_mode == AuthMode.updatePassword) {
                                      return null;
                                    }
                                    final email = value?.trim() ?? '';
                                    if (email.isEmpty) {
                                      return l10n.translate('enter_your_email');
                                    }
                                    if (!email.contains('@')) {
                                      return l10n.translate('valid_email');
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 14),
                              ],

                              if (_mode == AuthMode.signUp) ...[
                                TextFormField(
                                  controller: _displayNameController,
                                  textInputAction: TextInputAction.next,
                                  style: GoogleFonts.dmSans(
                                    color: theme.colorScheme.onSurface,
                                  ),
                                  decoration: InputDecoration(
                                    labelText: l10n.translate('display_name'),
                                    labelStyle: GoogleFonts.dmSans(
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.55),
                                    ),
                                    prefixIcon: Icon(
                                      Icons.person_outline,
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.5),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],

                              if (_mode != AuthMode.reset) ...[
                                TextFormField(
                                  controller: _passwordController,
                                  obscureText: _obscurePassword,
                                  textInputAction: TextInputAction.done,
                                  style: GoogleFonts.dmSans(
                                    color: theme.colorScheme.onSurface,
                                  ),
                                  decoration: InputDecoration(
                                    labelText: l10n.translate('password'),
                                    labelStyle: GoogleFonts.dmSans(
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.55),
                                    ),
                                    prefixIcon: Icon(
                                      Icons.lock_outline_rounded,
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.5),
                                    ),
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                        color: theme.colorScheme.onSurface
                                            .withValues(alpha: 0.5),
                                      ),
                                      onPressed: () => setState(
                                        () => _obscurePassword =
                                            !_obscurePassword,
                                      ),
                                    ),
                                  ),
                                  validator: (value) {
                                    if (_mode == AuthMode.reset) {
                                      return null;
                                    }
                                    if ((value ?? '').length < 6) {
                                      return l10n.translate('password_min_6');
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 10),
                              ],

                              if (_mode == AuthMode.signIn)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: () =>
                                        setState(() => _mode = AuthMode.reset),
                                    child: Text(
                                      l10n.translate('forgot_password'),
                                      style: GoogleFonts.dmSans(
                                        fontSize: 13,
                                        color: theme.colorScheme.primary,
                                      ),
                                    ),
                                  ),
                                ),

                              if (_error != null) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.error.withValues(
                                      alpha: 0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: theme.colorScheme.error.withValues(
                                        alpha: 0.3,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    _error!,
                                    style: GoogleFonts.dmSans(
                                      fontSize: 13,
                                      color: theme.colorScheme.error,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                              ],

                              if (_feedback != null) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary.withValues(
                                      alpha: 0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: Text(
                                    _feedback!,
                                    style: GoogleFonts.dmSans(
                                      fontSize: 13,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                              ],

                              const SizedBox(height: 8),
                              FilledButton(
                                onPressed: busy ? null : _submit,
                                style: FilledButton.styleFrom(
                                  backgroundColor: theme.colorScheme.primary,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(0, 48),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: busy
                                    ? const SizedBox(
                                        height: 18,
                                        width: 18,
                                        child:
                                            CircularProgressIndicator.adaptive(
                                              strokeWidth: 2,
                                            ),
                                      )
                                    : Text(
                                        switch (_mode) {
                                          AuthMode.signIn => l10n.translate(
                                            'sign_in',
                                          ),
                                          AuthMode.signUp => l10n.translate(
                                            'create_account',
                                          ),
                                          AuthMode.reset => l10n.translate(
                                            'send_reset_email',
                                          ),
                                          AuthMode.updatePassword =>
                                            l10n.translate('update_password'),
                                        },
                                        style: GoogleFonts.dmSans(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 15,
                                        ),
                                      ),
                              ),

                              if (_mode == AuthMode.signIn) ...[
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: busy ? null : _signInWithGoogle,
                                  icon: const Icon(
                                    Icons.login_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    l10n.translate('continue_google'),
                                    style: GoogleFonts.dmSans(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 48),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ],

                              const SizedBox(height: 16),
                              Text(
                                switch (_mode) {
                                  AuthMode.reset => l10n.translate(
                                    'reset_email_help',
                                  ),
                                  AuthMode.updatePassword => l10n.translate(
                                    'choose_new_password_help',
                                  ),
                                  _ => l10n.translate('accounts_shared_help'),
                                },
                                style: GoogleFonts.dmSans(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.72,
                                  ),
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Back button overlay — visible when route can be popped (e.g. guest tapped from another screen)
          if (Navigator.of(context).canPop())
            SafeArea(
              child: Align(
                alignment: Alignment.topLeft,
                child: IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: l10n.translate('back'),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
