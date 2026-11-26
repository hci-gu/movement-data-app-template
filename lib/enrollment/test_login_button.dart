import 'package:flutter/cupertino.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../ui/theme.dart';
import 'test_login_controller.dart';

// Temporary, visible App Review entry point. Remove with /api/test-login.
class TestLoginButton extends ConsumerWidget {
  final bool enabled;
  const TestLoginButton({super.key, this.enabled = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(testLoginProvider);
    return Column(
      children: [
        CupertinoButton(
          key: const ValueKey('test-login'),
          onPressed: !enabled || state.isLoading
              ? null
              : ref.read(testLoginProvider.notifier).start,
          child: state.isLoading
              ? const CupertinoActivityIndicator()
              : const Text('Test login'),
        ),
        const Text(
          'För appgranskning. Skapa ett nytt testkonto utan BankID.',
          style: AppTheme.bodyMuted,
          textAlign: TextAlign.center,
        ),
        if (state.hasError) ...[
          const SizedBox(height: 12),
          const Text(
            'Testinloggningen kunde inte slutföras. Kontrollera anslutningen och försök igen.',
            style: AppTheme.body,
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}
