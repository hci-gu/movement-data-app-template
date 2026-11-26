import 'dart:convert';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../infrastructure/http_client.dart';
import '../infrastructure/local_storage.dart';
import '../session/controller.dart';
import 'bankid/controller.dart';

class TestLoginGateway {
  final Dio client;
  TestLoginGateway(this.client);

  Future<Map<String, dynamic>> login(String clientSecret) async {
    final response = await client.post(
      '/api/test-login',
      data: {'clientSecret': clientSecret},
      options: Options(extra: {'public': true}),
    );
    return Map<String, dynamic>.from(response.data as Map);
  }
}

class TestLoginController extends StateNotifier<AsyncValue<void>> {
  final Future<Map<String, dynamic>> Function(String) login;
  final Future<void> Function(Map<String, dynamic>) onGrant;
  String? _secret;

  TestLoginController({required this.login, required this.onGrant})
    : super(const AsyncData(null));

  Future<void> start() async {
    if (!mounted || state.isLoading) return;
    state = const AsyncLoading();
    _secret ??= base64UrlEncode(
      List.generate(32, (_) => Random.secure().nextInt(256)),
    ).replaceAll('=', '');
    try {
      final grant = await login(_secret!);
      if (!mounted) return;
      await onGrant(grant);
      if (mounted) state = const AsyncData(null);
    } catch (error, stack) {
      if (error is DioException && error.response?.statusCode == 401) {
        _secret = null;
      }
      if (mounted) state = AsyncError(error, stack);
    }
  }
}

final testLoginProvider =
    StateNotifierProvider.autoDispose<TestLoginController, AsyncValue<void>>((
      ref,
    ) {
      ref.watch(sessionProvider.select((s) => s?.token));
      final gateway = TestLoginGateway(ref.watch(httpClientProvider));
      late final TestLoginController controller;
      controller = TestLoginController(
        login: gateway.login,
        onGrant: (grant) async {
          await SecureBankIdAttemptStore(
            ref.read(secureStorageProvider),
          ).clear();
          if (controller.mounted) {
            await ref.read(sessionProvider.notifier).accept(grant);
          }
        },
      );
      return controller;
    });
