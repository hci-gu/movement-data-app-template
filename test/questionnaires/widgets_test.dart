import 'package:flutter/cupertino.dart';
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:research_steps_template/questionnaires/controller.dart';
import 'package:research_steps_template/questionnaires/models.dart';
import 'package:research_steps_template/questionnaires/gateway.dart';
import 'package:research_steps_template/questionnaires/questionnaire_screen.dart';
import 'package:research_steps_template/questionnaires/widgets/question_field.dart';
import 'package:research_steps_template/questionnaires/widgets/question_card.dart';
import 'package:research_steps_template/questionnaires/widgets/choice_field.dart';
import 'fixtures.dart';

Future<void> lastPage(WidgetTester tester) async {
  for (var i = 0; i < 20 && find.text('Nästa').evaluate().isNotEmpty; i++) {
    await tester.tap(find.text('Nästa'));
    await tester.pumpAndSettle();
  }
}

CupertinoButton submitButton(WidgetTester tester) => tester.widget(
  find.ancestor(
    of: find.text('Skicka in svar'),
    matching: find.byType(CupertinoButton),
  ),
);

String progress(WidgetTester tester) => tester
    .getSemantics(find.bySemanticsLabel('Besvarade frågor'))
    .getSemanticsData()
    .value;

Future<ProviderContainer> form(
  WidgetTester tester,
  FakeQuestionnaireGateway gateway, {
  double scale = 1,
  bool disableAnimations = true,
  bool nestedScaffold = false,
}) async {
  final container = ProviderContainer(
    overrides: [
      participantContextProvider.overrideWithValue(
        const ParticipantContext('u', 'female'),
      ),
      questionnaireGatewayProvider.overrideWithValue(gateway),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: CupertinoApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: disableAnimations,
          ),
          child: child!,
        ),
        home: nestedScaffold
            ? const CupertinoPageScaffold(
                child: QuestionnaireScreen(questionnaireId: 'testfrm00000001'),
              )
            : const QuestionnaireScreen(questionnaireId: 'testfrm00000001'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

QuestionnaireDefinition small(List<QuestionDefinition> questions) =>
    QuestionnaireDefinition(
      const QuestionnaireSummary(
        id: 'testfrm00000001',
        name: 'Test form',
        description: 'A short description',
      ),
      questions,
    );

void main() {
  testWidgets(
    'saved numeric choices remain visible after changing the input type',
    (tester) async {
      const question = QuestionDefinition(
        id: 'legacy',
        text: 'Days',
        type: QuestionType.singleChoice,
        options: [QuestionOption('0', '0'), QuestionOption('7', '7')],
      );
      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: ChoiceQuestionField(
              question: question,
              value: 7,
              readOnly: true,
              onChanged: (_) {},
            ),
          ),
        ),
      );
      expect(find.byIcon(CupertinoIcons.checkmark_circle_fill), findsOneWidget);
      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: ChoiceQuestionField(
              question: question,
              value: 8,
              readOnly: true,
              onChanged: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('Sparat svar: 8'), findsOneWidget);
    },
  );
  testWidgets('weekly choices and daily hours validate and update progress', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final gateway = FakeQuestionnaireGateway()
      ..definition = small([
        QuestionDefinition(
          id: 'days',
          text: 'Days per week',
          type: QuestionType.singleChoice,
          options: List.generate(8, (day) => QuestionOption('$day', '$day')),
        ),
        const QuestionDefinition(
          id: 'hours',
          text: 'Hours per day',
          type: QuestionType.integer,
          numberSettings: NumberSettings(min: 0, max: 24),
        ),
      ]);
    await form(tester, gateway);
    expect(progress(tester), '0 av 2');
    for (var day = 0; day < 8; day++) {
      expect(find.text('$day'), findsOneWidget);
    }
    await tester.tap(find.text('0'));
    await tester.pump();
    expect(progress(tester), '1 av 2');
    await lastPage(tester);
    final hours = find.byType(CupertinoTextField).hitTestable();
    expect(
      tester.widget<CupertinoTextField>(hours).keyboardType,
      TextInputType.number,
    );
    expect(find.text('Det finns obesvarade frågor.'), findsOneWidget);
    expect(submitButton(tester).onPressed, isNull);
    for (final invalid in ['-1', '2.5', 'x24']) {
      await tester.enterText(hours, invalid);
      await tester.pump();
      expect(
        tester.widget<CupertinoTextField>(hours).controller!.text,
        isEmpty,
      );
    }
    await tester.enterText(hours, '25');
    await tester.pump();
    expect(progress(tester), '1 av 2');
    expect(find.text('Ange högst 24.'), findsOneWidget);
    expect(submitButton(tester).onPressed, isNull);
    for (final valid in ['0', '24']) {
      await tester.enterText(hours, valid);
      await tester.pump();
      expect(progress(tester), '2 av 2');
      expect(submitButton(tester).onPressed, isNotNull);
    }
    await tester.enterText(hours, '');
    await tester.pump();
    expect(progress(tester), '1 av 2');
    expect(submitButton(tester).onPressed, isNull);
    await tester.enterText(hours, '24');
    await tester.pump();
    await tester.tap(find.text('Skicka in svar'));
    await tester.pumpAndSettle();
    expect(gateway.saved?.answers, {'days': '0', 'hours': 24});
    semantics.dispose();
  });

  testWidgets('a choice advances to its visible follow-up after 500 ms', (
    tester,
  ) async {
    final gateway = FakeQuestionnaireGateway()
      ..definition = small(const [
        QuestionDefinition(
          id: 'a',
          text: 'Branch',
          type: QuestionType.singleChoice,
          options: [QuestionOption('Yes', 'yes'), QuestionOption('No', 'no')],
        ),
        QuestionDefinition(
          id: 'b',
          text: 'Follow-up',
          type: QuestionType.text,
          dependency: 'a',
          dependencyValue: 'yes',
        ),
        QuestionDefinition(id: 'c', text: 'Last', type: QuestionType.text),
      ]);
    await form(tester, gateway);
    await tester.tap(find.text('Yes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 499));
    expect(find.text('Fråga 1 av 3'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Fråga 2 av 3'), findsOneWidget);
    expect(find.text('Follow-up').hitTestable(), findsWidgets);
    expect(gateway.submissions, 0);
  });

  testWidgets('keyboard dismissal during advancement preserves the next page', (
    tester,
  ) async {
    final gateway = FakeQuestionnaireGateway()
      ..definition = small(
        List.generate(
          8,
          (i) => QuestionDefinition(
            id: 'q$i',
            text: 'Question $i',
            type: QuestionType.text,
          ),
        ),
      );
    await form(tester, gateway, disableAnimations: false, nestedScaffold: true);
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.text('Nästa'));
      await tester.pumpAndSettle();
    }
    final fullHeight = tester.getSize(find.byType(PageView)).height;
    await tester.tap(find.byType(CupertinoTextField).hitTestable());
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(PageView)).height, lessThan(fullHeight));
    await tester.enterText(
      find.byType(CupertinoTextField).hitTestable(),
      'Answer',
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    for (final bottom in [250.0, 200.0, 150.0, 100.0, 50.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: bottom);
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pumpAndSettle();
    expect(find.text('Fråga 8 av 8'), findsOneWidget);
    expect(find.text('Question 7').hitTestable(), findsOneWidget);
  });

  testWidgets('keyboard next does not move to a previous question', (
    tester,
  ) async {
    final gateway = FakeQuestionnaireGateway()
      ..definition = small(const [
        QuestionDefinition(id: 'a', text: 'First', type: QuestionType.text),
        QuestionDefinition(id: 'b', text: 'Second', type: QuestionType.text),
        QuestionDefinition(id: 'c', text: 'Third', type: QuestionType.text),
      ]);
    await form(tester, gateway, disableAnimations: false);
    await tester.tap(find.text('Nästa'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CupertinoTextField).hitTestable());
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(find.text('Fråga 2 av 3'), findsOneWidget);
    expect(find.text('Second').hitTestable(), findsOneWidget);
  });

  testWidgets('short question content is vertically centered in its page', (
    tester,
  ) async {
    final gateway = FakeQuestionnaireGateway()
      ..definition = small(const [
        QuestionDefinition(id: 'a', text: 'Date', type: QuestionType.date),
      ]);
    await form(tester, gateway);
    final viewport = tester.getRect(find.byType(PageView));
    final top = tester.getTopLeft(find.byType(QuestionnaireRichText)).dy;
    final bottom = tester.getBottomLeft(find.byType(QuestionCard)).dy;
    expect((top + bottom) / 2, closeTo(viewport.center.dy, 1));
  });

  testWidgets('date control opens from the empty right side of its row', (
    tester,
  ) async {
    final gateway = FakeQuestionnaireGateway()
      ..definition = small(const [
        QuestionDefinition(id: 'a', text: 'Date', type: QuestionType.date),
      ]);
    await form(tester, gateway);
    final row = tester.getRect(find.byType(QuestionField));
    await tester.tapAt(Offset(row.right - 8, row.center.dy));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoDatePicker), findsOneWidget);
  });

  testWidgets(
    'typing restarts the delay; clearing and invalid values stay put',
    (tester) async {
      final gateway = FakeQuestionnaireGateway()
        ..definition = small(const [
          QuestionDefinition(
            id: 'a',
            text: 'Number',
            type: QuestionType.integer,
            numberSettings: NumberSettings(min: 0, max: 7),
          ),
          QuestionDefinition(id: 'b', text: 'Text', type: QuestionType.text),
          QuestionDefinition(id: 'c', text: 'Last', type: QuestionType.text),
        ]);
      final container = await form(tester, gateway);
      final input = find.byType(CupertinoTextField).hitTestable();
      for (final invalid in ['-', '8']) {
        await tester.enterText(input, invalid);
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Fråga 1 av 3'), findsOneWidget);
      }
      await tester.enterText(input, '0');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(input, '7');
      await tester.pump(const Duration(milliseconds: 499));
      expect(find.text('Fråga 1 av 3'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Fråga 2 av 3'), findsOneWidget);
      await tester.enterText(input, 'Draft');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(input, '');
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Fråga 2 av 3'), findsOneWidget);
      await tester.enterText(input, 'Complete');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Fråga 3 av 3'), findsOneWidget);
      await tester.enterText(input, 'Final answer');
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Fråga 3 av 3'), findsOneWidget);
      expect(gateway.submissions, 0);
      expect(
        container
            .read(questionnaireControllerProvider('testfrm00000001'))
            .answers,
        {'a': 7, 'b': 'Complete', 'c': 'Final answer'},
      );
    },
  );

  testWidgets('manual navigation and leaving cancel pending advancement', (
    tester,
  ) async {
    final gateway = FakeQuestionnaireGateway()
      ..definition = small(const [
        QuestionDefinition(id: 'a', text: 'First', type: QuestionType.text),
        QuestionDefinition(id: 'b', text: 'Second', type: QuestionType.text),
        QuestionDefinition(id: 'c', text: 'Last', type: QuestionType.text),
      ]);
    await form(tester, gateway);
    await tester.enterText(find.byType(CupertinoTextField).hitTestable(), 'A');
    await tester.tap(find.text('Nästa'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Fråga 2 av 3'), findsOneWidget);
    await tester.enterText(find.byType(CupertinoTextField).hitTestable(), 'B');
    await tester.tap(find.byIcon(CupertinoIcons.xmark));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stanna'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Fråga 2 av 3'), findsOneWidget);
    await tester.enterText(find.byType(CupertinoTextField).hitTestable(), 'C');
    await tester.drag(find.byType(PageView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Fråga 3 av 3'), findsOneWidget);
    expect(gateway.submissions, 0);
  });

  testWidgets('backgrounding and disposing cancel pending advancement', (
    tester,
  ) async {
    final gateway = FakeQuestionnaireGateway()
      ..definition = small(const [
        QuestionDefinition(id: 'a', text: 'First', type: QuestionType.text),
        QuestionDefinition(id: 'b', text: 'Second', type: QuestionType.text),
      ]);
    await form(tester, gateway);
    await tester.enterText(find.byType(CupertinoTextField).hitTestable(), 'A');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Fråga 1 av 2'), findsOneWidget);
    await tester.enterText(find.byType(CupertinoTextField).hitTestable(), 'B');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'dates advance only after confirmation; reopening cancels the delay',
    (tester) async {
      final gateway = FakeQuestionnaireGateway()
        ..definition = small(const [
          QuestionDefinition(id: 'a', text: 'Date', type: QuestionType.date),
          QuestionDefinition(id: 'b', text: 'Last', type: QuestionType.text),
        ]);
      final container = await form(tester, gateway);
      await tester.tap(find.text('Välj datum'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Avbryt'));
      await tester.pumpAndSettle();
      expect(find.text('Fråga 1 av 2'), findsOneWidget);
      expect(
        container
            .read(questionnaireControllerProvider('testfrm00000001'))
            .answers,
        isEmpty,
      );

      await tester.tap(find.text('Välj datum'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Välj'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final dateButton = find.ancestor(
        of: find.textContaining(RegExp(r'^\d{4}-\d{2}-\d{2}$')),
        matching: find.byType(CupertinoButton),
      );
      await tester.tap(dateButton);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Avbryt'));
      await tester.pumpAndSettle();
      expect(find.text('Fråga 1 av 2'), findsOneWidget);
      await tester.tap(dateButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Välj'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Fråga 2 av 2'), findsOneWidget);
    },
  );

  for (final type in [
    QuestionType.text,
    QuestionType.integer,
    QuestionType.singleChoice,
  ]) {
    testWidgets('$type accepts taps at the right edge of the answer row', (
      tester,
    ) async {
      final gateway = FakeQuestionnaireGateway()
        ..definition = small([
          QuestionDefinition(
            id: 'a',
            text: 'Question',
            type: type,
            options: type == QuestionType.singleChoice
                ? const [QuestionOption('Yes', 'yes')]
                : const [],
          ),
        ]);
      final container = await form(tester, gateway);
      final row = tester.getRect(find.byType(QuestionField));
      await tester.tapAt(Offset(row.right - 8, row.center.dy));
      await tester.pump();
      if (type == QuestionType.singleChoice) {
        expect(
          container
              .read(questionnaireControllerProvider('testfrm00000001'))
              .answers['a'],
          'yes',
        );
      } else {
        expect(tester.testTextInput.isVisible, true);
      }
      await tester.pump(const Duration(seconds: 1));
      expect(gateway.submissions, 0);
    });
  }

  testWidgets(
    'keyboard and large text keep navigation reachable with accessible progress',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      final semantics = tester.ensureSemantics();
      final gateway = FakeQuestionnaireGateway()
        ..definition = small(const [
          QuestionDefinition(id: 'a', text: 'First', type: QuestionType.text),
          QuestionDefinition(id: 'b', text: 'Second', type: QuestionType.text),
        ]);
      await form(tester, gateway, scale: 1.8);
      await tester.ensureVisible(find.byType(CupertinoTextField).first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(CupertinoTextField).hitTestable(),
        'Draft',
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pump();
      expect(find.text('Nästa').hitTestable(), findsOneWidget);
      expect(find.bySemanticsLabel('Fråga 1 av 2: First'), findsOneWidget);
      await tester.tap(find.text('Nästa'));
      await tester.pump();
      // Reduced motion uses an immediate jump, with no transition to wait for.
      expect(find.text('Fråga 2 av 2'), findsOneWidget);
      expect(submitButton(tester).onPressed, isNull);
      semantics.dispose();
    },
  );
  testWidgets(
    'server feedback reveals a rejected input beneath long instructions',
    (tester) async {
      final gateway = FakeQuestionnaireGateway()
        ..definition = small([
          QuestionDefinition(
            id: 'a',
            text: 'Invalid integer',
            type: QuestionType.integer,
            introduction: List.filled(25, '<p>Instructions</p>').join(),
          ),
          const QuestionDefinition(
            id: 'b',
            text: 'Middle',
            type: QuestionType.text,
          ),
          const QuestionDefinition(
            id: 'c',
            text: 'Last',
            type: QuestionType.text,
          ),
        ]);
      final container = await form(tester, gateway);
      container.read(
          questionnaireControllerProvider('testfrm00000001').notifier,
        )
        ..setAnswer('a', 1)
        ..setAnswer('b', 'Answer')
        ..setAnswer('c', 'Answer');
      gateway.failure = const AnswerValidationError({
        'a': 'Kontrollera talet.',
      });
      await tester.pumpAndSettle();
      await lastPage(tester);
      await tester.tap(find.text('Skicka in svar'));
      await tester.pumpAndSettle();
      expect(find.text('Fråga 1 av 3'), findsOneWidget);
      expect(find.text('Kontrollera talet.').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'date picker cancel does not set a value; confirm stores month only',
    (tester) async {
      Object? value;
      final question = fixtureDefinition().questions.first;
      await tester.pumpWidget(
        CupertinoApp(
          home: CupertinoPageScaffold(
            child: QuestionField(
              question: question,
              value: value,
              onChanged: (next) => value = next,
            ),
          ),
        ),
      );
      await tester.tap(find.text('ÅÅÅÅ-MM'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker))
            .mode,
        CupertinoDatePickerMode.monthYear,
      );
      await tester.tap(find.text('Avbryt'));
      await tester.pumpAndSettle();
      expect(value, isNull);
      await tester.tap(find.text('ÅÅÅÅ-MM'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Välj'));
      await tester.pumpAndSettle();
      expect(value, matches(RegExp(r'^\d{4}-\d{2}$')));
    },
  );
  testWidgets(
    'form changes branches without moving answers and submits read-only',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final gateway = FakeQuestionnaireGateway();
      final container = ProviderContainer(
        overrides: [
          participantContextProvider.overrideWithValue(
            const ParticipantContext('u', 'female'),
          ),
          questionnaireGatewayProvider.overrideWithValue(gateway),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CupertinoApp(
            home: QuestionnaireScreen(questionnaireId: 'testfrm00000001'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nästa'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Option A'));
      await tester.tap(find.text('Option A'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      final provider = questionnaireControllerProvider('testfrm00000001');
      container.read(provider.notifier).setAnswer(qid(3), '2024-04-01');
      container.read(provider.notifier).setAnswer(qid(7), 3);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Föregående'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Option C'));
      await tester.tap(find.text('Option C'));
      await tester.pumpAndSettle();
      expect(container.read(provider).answers.containsKey(qid(3)), false);
      expect(container.read(provider).answers[qid(7)], 3);
      answerFixture(container.read(provider.notifier), branch: 'c');
      container.read(provider.notifier).setAnswer(qid(7), 3);
      await tester.pumpAndSettle();
      await lastPage(tester);
      await tester.tap(find.text('Skicka in svar'));
      await tester.pumpAndSettle();
      expect(gateway.saved, isNotNull);
      expect(gateway.saved!.answers[qid(7)], 3);
      expect(find.text('Skicka in svar'), findsNothing);
      expect(find.text('Dina sparade svar').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('back prompts before discarding a draft', (tester) async {
    final gateway = FakeQuestionnaireGateway();
    final container = ProviderContainer(
      overrides: [
        participantContextProvider.overrideWithValue(
          const ParticipantContext('u', 'male'),
        ),
        questionnaireGatewayProvider.overrideWithValue(gateway),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const CupertinoApp(
          home: QuestionnaireScreen(questionnaireId: 'testfrm00000001'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    container
        .read(questionnaireControllerProvider('testfrm00000001').notifier)
        .setAnswer(qid(7), 0);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(CupertinoIcons.xmark));
    await tester.pumpAndSettle();
    expect(find.text('Lämna formuläret?'), findsOneWidget);
    await tester.tap(find.text('Stanna'));
    await tester.pumpAndSettle();
    expect(
      container
          .read(questionnaireControllerProvider('testfrm00000001'))
          .answers[qid(7)],
      0,
    );
  });
  testWidgets('rich text keeps emphasis but does not render scripts or images', (
    tester,
  ) async {
    await tester.pumpWidget(
      const CupertinoApp(
        home: QuestionnaireRichText(
          '<p>Hej <strong>världen</strong></p><script>bad()</script><img src="https://example.test/x">',
        ),
      ),
    );
    expect(find.textContaining('världen', findRichText: true), findsWidgets);
    expect(find.textContaining('bad()', findRichText: true), findsNothing);
    expect(find.byType(Image), findsNothing);
  });
  testWidgets('large text and error scrolling keep the form usable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final gateway = FakeQuestionnaireGateway();
    final container = ProviderContainer(
      overrides: [
        participantContextProvider.overrideWithValue(
          const ParticipantContext('u', 'female'),
        ),
        questionnaireGatewayProvider.overrideWithValue(gateway),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: CupertinoApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
          home: const QuestionnaireScreen(questionnaireId: 'testfrm00000001'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final provider = questionnaireControllerProvider('testfrm00000001');
    container.read(provider.notifier)
      ..setAnswer(qid(2), 'branch_c')
      ..setAnswer(qid(12), 25);
    await tester.pumpAndSettle();
    await lastPage(tester);
    expect(submitButton(tester).onPressed, isNull);
    expect(find.text('Det finns obesvarade frågor.'), findsOneWidget);
    expect(find.text('Ange högst 24.'), findsOneWidget);
    expect(
      tester
          .getRect(find.text('Ange högst 24.'))
          .overlaps(const Rect.fromLTWH(0, 44, 390, 800)),
      true,
    );
    expect(gateway.submissions, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'vertical snap and controls retain partial input, skip without defaults, and never auto submit',
    (tester) async {
      final gateway = FakeQuestionnaireGateway()
        ..definition = small(const [
          QuestionDefinition(
            id: 'a',
            text: 'First integer',
            type: QuestionType.integer,
          ),
          QuestionDefinition(
            id: 'b',
            text: 'Second text',
            type: QuestionType.text,
          ),
          QuestionDefinition(
            id: 'c',
            text: 'Last text',
            type: QuestionType.text,
          ),
        ]);
      final container = await form(tester, gateway);
      expect(find.text('Fråga 1 av 3'), findsOneWidget);
      expect(find.text('Second text').hitTestable(), findsNothing);
      await tester.enterText(
        find.byType(CupertinoTextField).hitTestable(),
        '-',
      );
      await tester.tap(find.text('Nästa'));
      await tester.pumpAndSettle();
      expect(find.text('Fråga 2 av 3'), findsOneWidget);
      await tester.drag(find.byType(PageView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text('Fråga 3 av 3'), findsOneWidget);
      expect(gateway.submissions, 0);
      await tester.tap(find.text('Föregående'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Föregående'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CupertinoTextField>(
              find.byType(CupertinoTextField).hitTestable(),
            )
            .controller!
            .text,
        '-',
      );
      expect(
        container
            .read(questionnaireControllerProvider('testfrm00000001'))
            .answers,
        {'a': '-'},
      );
      await lastPage(tester);
      expect(submitButton(tester).onPressed, isNull);
      expect(find.text('Fråga 3 av 3'), findsOneWidget);
      expect(find.text('Det finns obesvarade frågor.'), findsOneWidget);
      expect(gateway.submissions, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'branch removal preserves active question by ID and uses preceding page if it disappears',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final gateway = FakeQuestionnaireGateway()
        ..definition = small(const [
          QuestionDefinition(
            id: 'a',
            text: 'Branch',
            type: QuestionType.singleChoice,
            options: [QuestionOption('Yes', 'yes'), QuestionOption('No', 'no')],
          ),
          QuestionDefinition(
            id: 'b',
            text: 'Conditional',
            type: QuestionType.text,
            dependency: 'a',
            dependencyValue: 'yes',
          ),
          QuestionDefinition(id: 'c', text: 'Always', type: QuestionType.text),
        ]);
      final container = await form(tester, gateway);
      final c = container.read(
        questionnaireControllerProvider('testfrm00000001').notifier,
      );
      await tester.tap(find.text('Yes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Fråga 2 av 3'), findsOneWidget);
      expect(progress(tester), '1 av 3');
      await tester.enterText(
        find.byType(CupertinoTextField).hitTestable(),
        'hidden draft',
      );
      await tester.pump();
      expect(progress(tester), '2 av 3');
      c.setAnswer('a', 'no');
      await tester.pumpAndSettle();
      expect(find.text('Fråga 1 av 2'), findsOneWidget);
      expect(progress(tester), '1 av 2');
      expect(c.state.answers.containsKey('b'), false);
      await tester.tap(find.text('Nästa'));
      await tester.pumpAndSettle();
      c.setAnswer('a', 'yes');
      await tester.pumpAndSettle();
      expect(find.text('Fråga 3 av 3'), findsOneWidget);
      expect(progress(tester), '1 av 3');
      expect(submitButton(tester).onPressed, isNull);
      expect(find.text('Always').hitTestable(), findsWidgets);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );

  testWidgets(
    'server errors jump back; network retry preserves page and blocks duplicate submit',
    (tester) async {
      final gateway = FakeQuestionnaireGateway()
        ..definition = small(const [
          QuestionDefinition(id: 'a', text: 'First', type: QuestionType.text),
          QuestionDefinition(id: 'b', text: 'Last', type: QuestionType.text),
        ]);
      await form(tester, gateway);
      await tester.enterText(
        find.byType(CupertinoTextField).hitTestable(),
        'retained',
      );
      await lastPage(tester);
      await tester.enterText(
        find.byType(CupertinoTextField).hitTestable(),
        'Last answer',
      );
      await tester.pump();
      gateway.failure = const AnswerValidationError({
        'a': 'Server rejected this answer',
      });
      await tester.tap(find.text('Skicka in svar'));
      await tester.pumpAndSettle();
      expect(find.text('Fråga 1 av 2'), findsOneWidget);
      expect(find.text('Server rejected this answer'), findsOneWidget);
      await lastPage(tester);
      gateway.failure = Exception('offline');
      await tester.tap(find.text('Skicka in svar'));
      await tester.pumpAndSettle();
      expect(find.text('Fråga 2 av 2'), findsOneWidget);
      gateway.failure = null;
      final gate = Completer<QuestionnaireResponse>();
      gateway.pendingSubmit = gate.future;
      await tester.tap(find.text('Skicka in svar'));
      await tester.pump();
      final buttons = tester.widgetList<CupertinoButton>(
        find.byType(CupertinoButton),
      );
      expect(buttons.every((b) => b.onPressed == null), true);
      await tester.drag(
        find.byType(PageView),
        const Offset(0, 300),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(find.text('Fråga 2 av 2'), findsOneWidget);
      expect(gateway.submissions, 3);
      gate.complete(
        const QuestionnaireResponse('saved', 'testfrm00000001', {
          'a': 'retained',
          'b': 'Last answer',
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('Skicka in svar'), findsNothing);
    },
  );

  testWidgets(
    'empty and single-question forms require explicit submit; saved response is read-only',
    (tester) async {
      final gateway = FakeQuestionnaireGateway()..definition = small([]);
      await form(tester, gateway);
      expect(find.text('Inga frågor att visa'), findsOneWidget);
      expect(gateway.submissions, 0);
      await tester.tap(find.text('Skicka in svar'));
      await tester.pumpAndSettle();
      expect(gateway.saved!.answers, isEmpty);
      await tester.pumpWidget(const SizedBox());
      gateway.definition = small(const [
        QuestionDefinition(id: 'a', text: 'One', type: QuestionType.text),
      ]);
      gateway.saved = const QuestionnaireResponse('saved', 'testfrm00000001', {
        'a': 'Answer',
      });
      await form(tester, gateway);
      expect(find.text('Fråga 1 av 1'), findsOneWidget);
      expect(
        tester
            .widget<CupertinoTextField>(find.byType(CupertinoTextField))
            .readOnly,
        true,
      );
      expect(find.text('Skicka in svar'), findsNothing);
    },
  );

  testWidgets(
    'long instructions scroll inside the page before changing questions at the boundary',
    (tester) async {
      final gateway = FakeQuestionnaireGateway()
        ..definition = small([
          QuestionDefinition(
            id: 'a',
            text: 'Long question',
            type: QuestionType.text,
            introduction: List.filled(
              25,
              '<p>Long instructions for this question.</p>',
            ).join(),
          ),
          const QuestionDefinition(
            id: 'b',
            text: 'Next question',
            type: QuestionType.text,
          ),
        ]);
      await form(tester, gateway, scale: 1.8);
      await tester.drag(find.byType(PageView), const Offset(0, -250));
      await tester.pumpAndSettle();
      expect(find.text('Fråga 1 av 2'), findsOneWidget);
      // Explicit navigation remains reachable even before reaching the inner end.
      await tester.tap(find.text('Nästa'));
      await tester.pumpAndSettle();
      expect(find.text('Fråga 2 av 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
