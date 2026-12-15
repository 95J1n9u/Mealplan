import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 지금 시각. 테스트에서 날짜를 고정할 수 있게 provider로 둬요.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
