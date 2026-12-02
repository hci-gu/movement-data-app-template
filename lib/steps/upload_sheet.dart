import 'package:flutter/cupertino.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import '../ui/theme.dart';
import '../ui/formatting.dart';
import 'controller.dart';
import 'health_reader.dart';
import 'step_preview_chart.dart';
import 'summary.dart';

final openHealthSettingsProvider = Provider<Future<bool> Function()>(
  (ref) => openAppSettings,
);

final healthSourceNameProvider = Provider<String>((ref) => healthSourceName);

class StepUploadSheet extends ConsumerStatefulWidget {
  const StepUploadSheet({super.key});

  @override
  ConsumerState<StepUploadSheet> createState() => _StepUploadSheetState();
}

enum _AccessPanel { notice, instructions }

class _StepUploadSheetState extends ConsumerState<StepUploadSheet> {
  bool showDetails = false;
  _AccessPanel? accessPanel;
  final accessMessageKey = GlobalKey();

  void showAccessPanel(_AccessPanel panel) {
    setState(() => accessPanel = panel);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final message = accessMessageKey.currentContext;
      if (message != null) Scrollable.ensureVisible(message);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(stepsProvider);
    final controller = ref.read(stepsProvider.notifier);
    final showNotice =
        accessPanel == _AccessPanel.notice && state.limitedAccess;
    final showInstructions =
        accessPanel == _AccessPanel.instructions && state.limitedAccess;
    final coverage =
        state.samples.isNotEmpty &&
            (state.phase == StepsPhase.ready || state.completed || showDetails)
        ? state.summary
        : null;
    return AppScaffold(
      title: showDetails ? 'Step details' : 'Share step data',
      leading: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: showDetails
            ? () => setState(() => showDetails = false)
            : () => Navigator.pop(context),
        child: Text(showDetails ? 'Back' : 'Close'),
      ),
      child: showDetails
          ? _StepDetails(coverage ?? StepImportSummary.empty())
          : AppScrollBody(
              children: [
                if (state.completed) ...[
                  Text(
                    'Uploaded ${formatDateTime(state.completedAt)}',
                    style: AppTheme.body,
                  ),
                  if (coverage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Shared step data for ${_daysLabel(coverage)}.',
                      style: AppTheme.body,
                    ),
                    Text(_coverageDates(coverage), style: AppTheme.bodyMuted),
                  ],
                ] else if (state.busy)
                  Row(
                    children: [
                      const CupertinoActivityIndicator(),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(switch (state.phase) {
                          StepsPhase.reading => 'Reading step history…',
                          StepsPhase.uploading =>
                            'Uploading ${(state.progress * 100).round()}%…',
                          _ => 'Checking upload status…',
                        }, style: AppTheme.body),
                      ),
                    ],
                  )
                else ...[
                  Text(switch (state.phase) {
                    StepsPhase.denied =>
                      'Access was not granted. Allow access in your health settings, then try again.',
                    StepsPhase.empty =>
                      'No step data was found. Check your health app and try again.',
                    StepsPhase.ready when coverage != null =>
                      'Ready to share step data for ${_daysLabel(coverage)}.',
                    _ =>
                      state.error ??
                          'Read your step history from ${ref.watch(healthSourceNameProvider)}.',
                  }, style: AppTheme.body),
                  if (state.phase == StepsPhase.ready && coverage != null)
                    Text(_coverageDates(coverage), style: AppTheme.bodyMuted),
                  if (showNotice || showInstructions) ...[
                    const SizedBox(height: 16),
                    Text(
                      key: accessMessageKey,
                      showNotice
                          ? 'Apple Health is sharing a limited period of your step history. A longer history helps the study examine changes over time. You can share what’s available or review your access in Apple Health.'
                          : 'In Apple Health, tap your profile picture, then Apps under Privacy. Select this study app. If you want to share a longer Steps history, choose All Recorded Data and Future Data. Return here and tap Check again.',
                      style: AppTheme.body,
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (showInstructions)
                    CupertinoButton.filled(
                      onPressed: () {
                        setState(() => accessPanel = null);
                        controller.read();
                      },
                      child: const Text('Check again'),
                    )
                  else if (state.samples.isNotEmpty)
                    CupertinoButton.filled(
                      key: const ValueKey('step-upload-action'),
                      onPressed: () {
                        if (!showNotice &&
                            controller.takeLimitedAccessNotice()) {
                          showAccessPanel(_AccessPanel.notice);
                          return;
                        }
                        setState(() => accessPanel = null);
                        controller.upload();
                      },
                      child: Text(
                        showNotice
                            ? 'Share available data'
                            : state.phase == StepsPhase.error
                            ? 'Retry upload'
                            : 'Upload step data',
                      ),
                    )
                  else
                    CupertinoButton.filled(
                      onPressed: controller.read,
                      child: Text(
                        state.phase == StepsPhase.idle
                            ? 'Read step history'
                            : 'Try again',
                      ),
                    ),
                  if (!showInstructions &&
                      state.limitedAccess &&
                      state.samples.isNotEmpty)
                    CupertinoButton(
                      key: const ValueKey('review-apple-health-access'),
                      onPressed: () =>
                          showAccessPanel(_AccessPanel.instructions),
                      child: const Text('Review Apple Health access'),
                    ),
                  if (state.phase == StepsPhase.denied)
                    CupertinoButton(
                      onPressed: ref.watch(openHealthSettingsProvider),
                      child: const Text('Open settings'),
                    ),
                ],
                if (state.samples.isNotEmpty && !state.busy)
                  CupertinoButton(
                    key: const ValueKey('show-step-details'),
                    onPressed: () => setState(() => showDetails = true),
                    child: const Text('View step details'),
                  ),
              ],
            ),
    );
  }
}

class _StepDetails extends StatelessWidget {
  final StepImportSummary summary;
  const _StepDetails(this.summary);
  @override
  Widget build(BuildContext context) {
    final recent = summary.recentTotals();
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 20),
      children: [
        Text(_coverageDates(summary), style: AppTheme.cardTitle),
        const SizedBox(height: 16),
        Text(
          '${formatInteger(summary.rawSampleCount)} samples\n${_daysLabel(summary)} with data\n${formatInteger(summary.averageDailySteps)} average daily steps',
          style: AppTheme.body,
        ),
        const SizedBox(height: 24),
        if (recent.length < summary.daysWithData) ...[
          Text(
            'Most recent ${recent.length} days with data',
            style: AppTheme.bodyMuted,
          ),
          const SizedBox(height: 8),
        ],
        StepPreviewChart(data: recent),
        const SizedBox(height: 24),
        const Text('Sources', style: AppTheme.cardTitle),
        for (final source in summary.sources)
          Text(source, style: AppTheme.body),
      ],
    );
  }
}

String _daysLabel(StepImportSummary summary) {
  final days = summary.daysWithData;
  return days == 1 ? '1 day' : '${formatInteger(days)} days';
}

String _coverageDates(StepImportSummary summary) {
  final first = summary.earliestDate;
  final last = summary.latestDate;
  return first != null && first == last
      ? formatDate(first)
      : formatDateRange(first, last);
}
