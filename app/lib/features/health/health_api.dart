import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';

class HealthStatus {
  const HealthStatus({
    required this.httpStatus,
    required this.status,
    required this.db,
  });

  final int httpStatus;
  final String status;
  final String db;

  bool get isOk => httpStatus == 200 && status == 'ok';
}

class HealthApi {
  HealthApi(this._dio);

  final Dio _dio;

  Future<HealthStatus> fetch() async {
    final res = await _dio.get<Map<String, dynamic>>('/health');
    final body = res.data ?? const {};
    return HealthStatus(
      httpStatus: res.statusCode ?? 0,
      status: body['status'] as String? ?? 'unknown',
      db: body['db'] as String? ?? 'unknown',
    );
  }
}

final healthApiProvider = Provider<HealthApi>(
  (ref) => HealthApi(ref.watch(dioProvider)),
);

final healthProvider = FutureProvider.autoDispose<HealthStatus>(
  (ref) => ref.watch(healthApiProvider).fetch(),
);
