import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:research_steps_template/questionnaires/controller.dart';
import 'package:research_steps_template/questionnaires/models.dart';
import 'package:research_steps_template/questionnaires/gateway.dart';
import 'package:dio/dio.dart';
import 'gateway_test.dart' show Transport, body;
import 'fixtures.dart';

void main() {
  QuestionnaireController controller(FakeQuestionnaireGateway gateway) =>
      QuestionnaireController(
        gateway: gateway,
        participant: const ParticipantContext('u', 'female'),
        questionnaireId: 'testfrm00000001',
      );
  test(
    'controller rejects invalid relationships through fake and HTTP gateways',
    () async {
      final invalid = fixtureJson();
      final records = (invalid['expand']['questions'] as List)
          .cast<Map<String, dynamic>>();
      records.firstWhere((q) => q['id'] == qid(7))['dependency'] = qid(7);
      records.firstWhere((q) => q['id'] == qid(7))['dependencyValue'] = 1;
      final fake = FakeQuestionnaireGateway()
        ..definition = QuestionnaireDefinition.fromJson(invalid);
      final client = Dio(BaseOptions(baseUrl: 'http://example.test'))
        ..httpClientAdapter = Transport((_) async => body(invalid));
      final http = HttpQuestionnaireGateway(client);
      // Parsing succeeds; cross-question validation has one owner in the controller.
      expect((await http.load('testfrm00000001')).questions.length, 12);
      for (final gateway in <QuestionnaireGateway>[fake, http]) {
        final c = QuestionnaireController(
          gateway: gateway,
          participant: const ParticipantContext('u', 'female'),
          questionnaireId: 'testfrm00000001',
        );
        await c.load();
        expect(c.state.definition, isNull);
        expect(c.state.error, contains('konfiguration'));
        c.dispose();
      }
      client.close();
    },
  );
  test(
    'invalid input is retained and submission failure preserves draft',
    () async {
      final gateway = FakeQuestionnaireGateway();
      final c = controller(gateway);
      addTearDown(c.dispose);
      await c.load();
      c.setAnswer(qid(7), '-');
      expect(await c.submit(), false);
      expect(c.state.answers[qid(7)], '-');
      expect(gateway.submissions, 0);
      answerFixture(c);
      gateway.failure = Exception('offline');
      expect(await c.submit(), false);
      expect(c.state.answers[qid(7)], 0);
      expect(c.state.dirty, true);
      gateway.failure = null;
      expect(await c.submit(), true);
      expect(c.state.response, isNotNull);
      expect(c.state.dirty, false);
      c.setAnswer(qid(7), 5);
      expect(c.state.answers[qid(7)], 0);
    },
  );
  test(
    'conditional fields clear when switching branches and server errors map to fields',
    () async {
      final gateway = FakeQuestionnaireGateway();
      final c = controller(gateway);
      addTearDown(c.dispose);
      await c.load();
      c.setAnswer(qid(2), 'branch_a');
      c.setAnswer(qid(3), '2024-01-01');
      c.setAnswer(qid(2), 'branch_c');
      expect(c.state.answers.containsKey(qid(3)), false);
      answerFixture(c, branch: 'c');
      gateway.failure = AnswerValidationError({qid(7): 'Server validation'});
      await c.submit();
      expect(c.state.errors[qid(7)], 'Server validation');
    },
  );
  test(
    'duplicate taps submit once; disposed sessions ignore late writes',
    () async {
      final gate = Completer<QuestionnaireResponse>();
      final gateway = FakeQuestionnaireGateway()..pendingSubmit = gate.future;
      final c = controller(gateway);
      await c.load();
      answerFixture(c);
      final submission = c.submit();
      expect(await c.submit(), false);
      expect(gateway.submissions, 1);
      var completed = false;
      final d = QuestionnaireController(
        gateway: gateway,
        participant: const ParticipantContext('old', 'female'),
        questionnaireId: 'testfrm00000001',
        onSubmitted: () => completed = true,
      );
      await d.load();
      answerFixture(d);
      final oldRequest = d.submit();
      d.dispose();
      c.dispose();
      gate.complete(
        const QuestionnaireResponse('saved', 'testfrm00000001', {}),
      );
      expect(await submission, false);
      expect(await oldRequest, false);
      expect(completed, false);
    },
  );
  test('disposed session ignores a late definition load', () async {
    final gate = Completer<QuestionnaireDefinition>();
    final gateway = FakeQuestionnaireGateway()..pendingLoad = gate.future;
    final c = controller(gateway);
    final load = c.load();
    c.dispose();
    gate.complete(fixtureDefinition());
    await load;
  });
  test(
    'legacy response opens read-only; empty submission requires no visible questions',
    () async {
      final gateway = FakeQuestionnaireGateway();
      final c = controller(gateway);
      await c.load();
      expect(await c.submit(), false);
      expect(gateway.submissions, 0);
      expect(c.state.errors[qid(7)], 'Svara på frågan.');
      final definition = gateway.definition;
      gateway.definition = QuestionnaireDefinition(definition.summary, []);
      await c.load();
      expect(await c.submit(), true);
      c.dispose();
      gateway.definition = definition;
      final d = controller(gateway);
      addTearDown(d.dispose);
      await d.load();
      expect(d.state.response, isNotNull);
      expect(d.state.answers, isEmpty);
      expect(await d.submit(), false);
    },
  );
  test(
    'participant change disposes the previous controller and drops its draft',
    () async {
      final identity = StateProvider(
        (ref) => const ParticipantContext('first', 'female'),
      );
      final gateway = FakeQuestionnaireGateway();
      final container = ProviderContainer(
        overrides: [
          participantContextProvider.overrideWith((ref) => ref.watch(identity)),
          questionnaireGatewayProvider.overrideWithValue(gateway),
        ],
      );
      addTearDown(container.dispose);
      final provider = questionnaireControllerProvider('testfrm00000001');
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      await Future<void>.delayed(Duration.zero);
      final old = container.read(provider.notifier);
      old.setAnswer(qid(7), 4);
      container.read(identity.notifier).state = const ParticipantContext(
        'second',
        'male',
      );
      final next = container.read(provider.notifier);
      await Future<void>.delayed(Duration.zero);
      expect(identical(old, next), false);
      expect(next.participant.id, 'second');
      expect(next.state.answers, isEmpty);
      old.setAnswer(qid(7), 8); // A late picker callback must be harmless.
      expect(next.state.answers, isEmpty);
    },
  );
}
