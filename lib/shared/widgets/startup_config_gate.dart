import 'package:flutter/material.dart';

import '../../core/constants/environment.dart';

class StartupConfigGate extends StatelessWidget {
  const StartupConfigGate({
    super.key,
    required this.child,
    @visibleForTesting this.isConfiguredOverride,
    @visibleForTesting this.missingKeysOverride,
  });

  final Widget child;
  final bool? isConfiguredOverride;
  final List<String>? missingKeysOverride;

  @override
  Widget build(BuildContext context) {
    final isConfigured =
        isConfiguredOverride ?? Environment.hasRequiredRuntimeConfig;

    if (isConfigured) {
      return child;
    }

    final missing = missingKeysOverride ?? Environment.missingRuntimeConfigKeys;

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CineTrekker is not configured yet',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Configure valid Supabase and CineTrekker API values before running the app. Empty values and reserved placeholder hosts such as example.com or .invalid are treated as missing.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Missing values',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      ...missing.map(
                        (value) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text('• $value'),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Copy .env.example to .env, fill in the values, then run with --dart-define-from-file=.env (config is not bundled into the APK).',
                        style: Theme.of(context).textTheme.bodySmall,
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
}
