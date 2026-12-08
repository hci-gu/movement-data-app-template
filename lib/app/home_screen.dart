import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../enrollment/guardians_sheet.dart';
import '../session/controller.dart';
import '../session/participant_sheet.dart';
import '../steps/upload_sheet.dart';
import '../questionnaires/controller.dart';
import '../ui/theme.dart';
import '../ui/sheet.dart';
import 'home_state.dart';
import 'participant_actions.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(homeStateProvider);
    return AppScaffold(
      title: 'Your checklist',
      noBackButton: true,
      trailing: const ParticipantMenu(),
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 24),
        children: [
          const Text(
            'Complete these tasks in whichever order works for you.',
            style: AppTheme.body,
          ),
          const SizedBox(height: 24),
          if (!state.eligible)
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Guardian approval', style: AppTheme.cardTitle),
                  const SizedBox(height: 12),
                  const Text(
                    'Your guardian must approve participation before you can begin the tasks.',
                    style: AppTheme.body,
                  ),
                  const SizedBox(height: 16),
                  CupertinoButton.filled(
                    key: const ValueKey('show-guardians'),
                    onPressed: () async {
                      await showAppSheet(
                        context,
                        const ParticipantSheet(child: GuardiansSheet()),
                      );
                      if (context.mounted) {
                        await ref.read(sessionProvider.notifier).refresh();
                      }
                    },
                    child: const Text('Manage guardian approval'),
                  ),
                ],
              ),
            )
          else ...[
            state.questionnaires.when(
              skipLoadingOnRefresh: false,
              loading: () => const AppCard(
                child: Row(
                  children: [
                    CupertinoActivityIndicator(),
                    SizedBox(width: 12),
                    Expanded(child: Text('Loading questionnaires…')),
                  ],
                ),
              ),
              error: (_, _) => AppCard(
                child: Column(
                  children: [
                    const Text(
                      'Questionnaires could not be loaded. Please try again.',
                    ),
                    const SizedBox(height: 16),
                    CupertinoButton(
                      onPressed: () =>
                          ref.invalidate(questionnaireListProvider),
                      child: const Text('Retry questionnaires'),
                    ),
                  ],
                ),
              ),
              data: (entries) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (entries.length > 1)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text(
                        '1. Questionnaires',
                        style: AppTheme.cardTitle,
                      ),
                    ),
                  for (final entry in entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _ChecklistCard(
                        actionKey: ValueKey(
                          'open-questionnaire-${entry.summary.id}',
                        ),
                        number: entries.length == 1 ? 1 : null,
                        title: entry.summary.name,
                        completed:
                            entry.completed &&
                            entry.summary.occurrence == 'once',
                        detail: entry.summary.occurrence != 'once'
                            ? 'This questionnaire is not supported by this app. Please contact the study team.'
                            : null,
                        onPressed: entry.summary.occurrence != 'once'
                            ? null
                            : () async {
                                await context.pushNamed(
                                  'questionnaire',
                                  pathParameters: {'id': entry.summary.id},
                                );
                                if (context.mounted) {
                                  ref.invalidate(questionnaireListProvider);
                                }
                              },
                      ),
                    ),
                ],
              ),
            ),
            if (state.questionnaires.isLoading || state.questionnaires.hasError)
              const SizedBox(height: 16),
            _ChecklistCard(
              actionKey: const ValueKey('show-step-upload'),
              number: state.questionnaires.asData?.value.isEmpty == true
                  ? 1
                  : 2,
              title: 'Share step data',
              detail: state.stepsCompleted
                  ? null
                  : 'Review and upload your step history.',
              completed: state.stepsCompleted,
              onPressed: () => showAppSheet(
                context,
                const ParticipantSheet(child: StepUploadSheet()),
              ),
            ),
          ],
          const SizedBox(height: 28),
          CupertinoButton.filled(
            onPressed: state.canFinish
                ? () {
                    if (ref.read(homeStateProvider).canFinish) {
                      context.goNamed('done');
                    }
                  }
                : null,
            child: const Text('Finish'),
          ),
          const SizedBox(height: 12),
          Text(
            state.canFinish
                ? 'All tasks are complete. You can finish or review your answers.'
                : 'Finish becomes available when every task is complete.',
            style: AppTheme.bodyMuted,
          ),
        ],
      ),
    );
  }
}

class _ChecklistCard extends StatelessWidget {
  final Key actionKey;
  final int? number;
  final String title;
  final String? detail;
  final bool completed;
  final VoidCallback? onPressed;

  const _ChecklistCard({
    required this.actionKey,
    this.number,
    required this.title,
    this.detail,
    required this.completed,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final card = AppCard(
      backgroundColor: completed
          ? AppTheme.completedBackground
          : CupertinoColors.white,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (number != null) ...[
            Text('$number.', style: AppTheme.cardTitle),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTheme.cardTitle),
                if (detail != null) ...[
                  const SizedBox(height: 6),
                  Text(detail!, style: AppTheme.body),
                ],
              ],
            ),
          ),
          if (completed) ...[
            const SizedBox(width: 8),
            const Icon(
              CupertinoIcons.check_mark_circled_solid,
              color: AppTheme.completedCheck,
              semanticLabel: 'Completed',
            ),
          ] else if (onPressed != null) ...[
            const SizedBox(width: 8),
            const Icon(CupertinoIcons.chevron_right, color: AppTheme.ocean),
          ],
        ],
      ),
    );
    if (onPressed == null) return card;
    return CupertinoButton(
      key: actionKey,
      padding: EdgeInsets.zero,
      onPressed: onPressed,
      child: card,
    );
  }
}
