import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'health_api.dart';

/// M0 확인용 화면: 서버 /health 결과를 보여줘요.
class HealthScreen extends ConsumerWidget {
  const HealthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(healthProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('식단표')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: switch (health) {
            AsyncData(:final value) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  value.isOk ? Icons.check_circle : Icons.warning_amber,
                  color: value.isOk ? Colors.green : Colors.orange,
                  size: 48,
                ),
                const SizedBox(height: 12),
                Text(
                  value.isOk ? '서버 연결 정상' : '서버는 켜졌지만 DB 연결 안 됨',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'HTTP ${value.httpStatus} · status: ${value.status} · db: ${value.db}',
                ),
              ],
            ),
            AsyncError(:final error) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, color: Colors.red, size: 48),
                const SizedBox(height: 12),
                const Text('서버에 연결할 수 없어요'),
                const SizedBox(height: 8),
                Text('$error', textAlign: TextAlign.center),
              ],
            ),
            _ => const CircularProgressIndicator(),
          },
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => ref.invalidate(healthProvider),
        tooltip: '다시 확인',
        child: const Icon(Icons.refresh),
      ),
    );
  }
}
