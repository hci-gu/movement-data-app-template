import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'entry_gateway.dart';
import '../session/controller.dart';
import '../ui/theme.dart';
import 'bankid/gateway.dart';

class EnrollmentEntry extends HookConsumerWidget {
  final String? child;
  const EnrollmentEntry({super.key, this.child});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final patient = useTextEditingController();
    final first = useTextEditingController();
    final second = useTextEditingController();
    final count = useState(2);
    final returning = useState(false);
    final busy = useState(false);
    final error = useState<String?>(null);
    final links = useState(<String>[]);
    final credential = useRef('');
    final copied = useState<int?>(null);
    final waiting = links.value.isNotEmpty;
    Future<void> run(Future<void> Function() action) async {
      if (busy.value) return;
      busy.value = true;
      error.value = null;
      try {
        await action();
      } catch (e) {
        if (context.mounted) {
          error.value = e is DioException && e.response?.statusCode == 410
              ? 'Länkarna har gått ut. Börja om för att skapa nya.'
              : bankIdError(e);
        }
      } finally {
        if (context.mounted) busy.value = false;
      }
    }

    Widget field(String label, TextEditingController input) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: AppTheme.cardTitle),
          const SizedBox(height: 8),
          CupertinoTextField(
            controller: input,
            enabled: !busy.value,
            placeholder: 'ÅÅÅÅMMDD-XXXX',
            maxLength: 13,
            keyboardType: TextInputType.number,
            autocorrect: false,
          ),
        ],
      ),
    );
    return AppScaffold(
      title: child == null ? 'Ditt personnummer' : 'Vårdnadshavare',
      child: AppScrollBody(
        centerContent: true,
        children: [
          if (child == null) ...[
            field('Ange ditt personnummer', patient),
            CupertinoButton.filled(
              onPressed: busy.value
                  ? null
                  : () => run(() async {
                      final number = patient.text.trim();
                      final needsGuardian = await ref.read(
                        enrollmentRouteProvider,
                      )(number);
                      if (context.mounted) {
                        context.goNamed(
                          needsGuardian ? 'child' : 'login',
                          extra: number,
                        );
                      }
                    }),
              child: const Text('Fortsätt'),
            ),
          ] else if (!waiting) ...[
            Text(
              returning.value
                  ? 'En av dina registrerade vårdnadshavare behöver bekräfta inloggningen med BankID.'
                  : 'Alla dina vårdnadshavare behöver identifiera sig med BankID och samtycka innan du själv får välja om du vill delta.',
              style: AppTheme.body,
            ),
            const SizedBox(height: 16),
            if (!returning.value) ...[
              const Text('Antal vårdnadshavare'),
              CupertinoSlidingSegmentedControl<int>(
                groupValue: count.value,
                children: const {1: Text('En'), 2: Text('Två')},
                onValueChanged: (v) {
                  if (!busy.value && v != null) count.value = v;
                },
              ),
              const SizedBox(height: 16),
            ],
            field('Vårdnadshavare 1 · personnummer', first),
            if (!returning.value && count.value == 2)
              field('Vårdnadshavare 2 · personnummer', second),
            CupertinoButton.filled(
              key: const ValueKey('create-enrollment-links'),
              onPressed: busy.value
                  ? null
                  : () => run(() async {
                      final response = await ref
                          .read(enrollmentEntryGatewayProvider)
                          .invite(child!, [
                            first.text,
                            if (!returning.value && count.value == 2)
                              second.text,
                          ], returning: returning.value);
                      if (!context.mounted) return;
                      credential.value = response.credential;
                      links.value = response.links;
                    }),
              child: const Text('Skapa länkar'),
            ),
            CupertinoButton(
              key: const ValueKey('switch-returning'),
              onPressed: busy.value
                  ? null
                  : () {
                      returning.value = !returning.value;
                      error.value = null;
                    },
              child: Text(
                returning.value
                    ? 'Till ny registrering'
                    : 'Jag har redan deltagit · logga in igen',
              ),
            ),
          ] else ...[
            const Text(
              'Dela varje länk med rätt vårdnadshavare. Öppna länken på vårdnadshavarens enhet och återvänd hit när alla är klara.',
              style: AppTheme.body,
            ),
            for (var i = 0; i < links.value.length; i++)
              CupertinoButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: links.value[i]));
                  if (context.mounted) copied.value = i;
                },
                child: Text(
                  copied.value == i
                      ? 'Länk ${i + 1} kopierad'
                      : 'Kopiera länk till vårdnadshavare ${i + 1}',
                ),
              ),
            CupertinoButton.filled(
              onPressed: busy.value
                  ? null
                  : () => run(() async {
                      final grant = await ref
                          .read(enrollmentEntryGatewayProvider)
                          .session(credential.value);
                      if (!context.mounted) return;
                      if (grant == null) {
                        error.value = 'Väntar på vårdnadshavare.';
                        return;
                      }
                      await ref.read(sessionProvider.notifier).accept(grant);
                    }),
              child: const Text('Fortsätt'),
            ),
          ],
          if (child != null)
            CupertinoButton(
              onPressed: busy.value ? null : () => context.goNamed('enroll'),
              child: const Text('Börja om'),
            ),
          if (error.value != null)
            Semantics(
              liveRegion: true,
              child: Text(error.value!, style: AppTheme.body),
            ),
        ],
      ),
    );
  }
}
