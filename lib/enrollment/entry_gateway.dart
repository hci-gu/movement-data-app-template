import 'package:dio/dio.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../infrastructure/http_client.dart';

class EnrollmentEntryGateway {
  final Dio client;
  EnrollmentEntryGateway(this.client);

  Options get publicOptions => Options(extra: {'public': true});

  Future<bool> needsGuardian(String number) async {
    final response = await client.post(
      '/api/enrollment/route',
      data: {'personalNumber': number},
      options: publicOptions,
    );
    return response.data['guardianRequired'] as bool;
  }

  Future<({String credential, List<String> links})> invite(
    String number,
    List<String> guardians, {
    required bool returning,
  }) async {
    final response = await client.post(
      '/api/enrollment/guardians',
      options: publicOptions,
      data: {
        'personalNumber': number,
        'returning': returning,
        'guardians': guardians,
      },
    );
    return (
      credential: response.data['credential'] as String,
      links: List<String>.from(response.data['links'] as List),
    );
  }

  Future<Map<String, dynamic>?> session(String credential) async {
    final response = await client.get(
      '/api/enrollment/session',
      options: Options(
        extra: {'public': true},
        headers: {'Authorization': 'Bearer $credential'},
      ),
    );
    final grant = response.data['grant'];
    return grant == null ? null : Map<String, dynamic>.from(grant as Map);
  }
}

final enrollmentEntryGatewayProvider = Provider(
  (ref) => EnrollmentEntryGateway(ref.watch(httpClientProvider)),
);
final enrollmentRouteProvider = Provider(
  (ref) => ref.watch(enrollmentEntryGatewayProvider).needsGuardian,
);
