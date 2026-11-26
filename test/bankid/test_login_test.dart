import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:research_steps_template/app/app.dart';
import 'package:research_steps_template/demo/cases.dart';
import 'package:research_steps_template/demo/data.dart';
import 'package:research_steps_template/demo/services.dart';
import 'package:research_steps_template/enrollment/test_login_controller.dart';
import 'package:research_steps_template/infrastructure/http_client.dart';
import 'package:research_steps_template/session/controller.dart';
import 'package:research_steps_template/session/models.dart';
import 'gateway_test.dart' show Transport;

void main() {
  test(
    'test login uses a public request and preserves the server grant',
    () async {
      final session = SessionConnection()..token = 'old-token';
      final client = createHttpClient('https://example.test', session);
      final transport = Transport()
        ..body = {
          'token': 'server-token',
          'expiresAt': 4102444800,
          'record': {
            'id': 'random-database-id',
            'testLogin': true,
            'consentRequired': true,
          },
        };
      client.httpClientAdapter = transport;
      final result = await TestLoginGateway(client).login('request-secret');
      expect(transport.request!.path, '/api/test-login');
      expect(transport.request!.headers['Authorization'], isNull);
      expect(transport.request!.data, {'clientSecret': 'request-secret'});
      final restored = Session.fromJson(Session.fromJson(result).toJson());
      expect(restored.participant.id, 'random-database-id');
      expect(restored.participant.testLogin, isTrue);
      expect(restored.participant.consentRequired, isTrue);
      expect(restored.participant.requiringConsent().testLogin, isTrue);
      client.close();
    },
  );

  test(
    'duplicate taps and failed retries reuse one request identity',
    () async {
      final requests = <String>[];
      final granted = <Map<String, dynamic>>[];
      final first = Completer<Map<String, dynamic>>();
      final controller = TestLoginController(
        login: (secret) {
          requests.add(secret);
          return requests.length == 1
              ? first.future
              : Future.value({'token': 'server-token'});
        },
        onGrant: (value) async {
          granted.add(value);
        },
      );
      final pending = controller.start();
      await controller.start();
      expect(requests, hasLength(1));
      expect(requests.single, matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
      first.completeError(StateError('connection lost'));
      await pending;
      expect(controller.state.hasError, isTrue);
      await controller.start();
      expect(requests[1], requests[0]);
      expect(granted.single['token'], 'server-token');
      controller.dispose();
    },
  );

  test(
    'expired login retries fresh; disposed login cannot replace session',
    () async {
      final requests = <String>[];
      final reply = Completer<Map<String, dynamic>>();
      var accepted = false;
      final controller = TestLoginController(
        login: (secret) {
          requests.add(secret);
          if (requests.length == 1) {
            final request = RequestOptions(path: '/api/test-login');
            throw DioException(
              requestOptions: request,
              response: Response(requestOptions: request, statusCode: 401),
            );
          }
          return reply.future;
        },
        onGrant: (_) async {
          accepted = true;
        },
      );
      await controller.start();
      final pending = controller.start();
      expect(requests[0], isNot(requests[1]));
      controller.dispose();
      reply.complete({'token': 'late'});
      await pending;
      expect(accepted, isFalse);
    },
  );

  testWidgets('Test login opens real consent and proceeds to the checklist', (
    tester,
  ) async {
    final runtime = DemoRuntime(
      DemoStudy.generated(),
      const PreviewCase(
        'review-login',
        'Review login',
        'Review',
        '/introduction',
        signedIn: false,
      ),
    );
    await runtime.prepare();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: runtime.container,
        child: const AppView(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('test-login')),
      300,
    );
    await tester.tap(find.byKey(const ValueKey('test-login')));
    await tester.pumpAndSettle();
    expect(find.text('Samtycke till studien'), findsOneWidget);
    expect(
      find.textContaining('Du använder ett testkonto utan BankID.'),
      findsOneWidget,
    );
    expect(
      runtime.container.read(sessionProvider)!.participant.id,
      'demo-reviewer',
    );
    await tester.ensureVisible(find.byType(CupertinoSwitch));
    await tester.tap(find.byType(CupertinoSwitch));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Bekräfta samtycke och fortsätt'));
    await tester.tap(find.text('Bekräfta samtycke och fortsätt'));
    await tester.pumpAndSettle();
    expect(find.text('Din checklista'), findsOneWidget);
    expect(
      runtime.container.read(sessionProvider)!.participant.canParticipate,
      isTrue,
    );
    expect(
      runtime.container.read(sessionProvider)!.participant.testLogin,
      isTrue,
    );
    expect(runtime.blockedRequests, 0);
    await tester.pumpWidget(const SizedBox());
    runtime.dispose();
  });
}
