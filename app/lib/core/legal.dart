import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api/api_client.dart';
import 'ui/widgets.dart';

/// 이용약관·개인정보처리방침은 서버(/legal/...)에 두고 브라우저로 열어요.
/// 스토어 등록에도 같은 주소를 써요.
enum LegalDoc { terms, privacy }

Uri legalUri(LegalDoc doc) =>
    Uri.parse('${resolveApiBaseUrl()}/legal/${doc.name}');

Future<void> openLegal(BuildContext context, LegalDoc doc) async {
  final ok = await launchUrl(
    legalUri(doc),
    mode: LaunchMode.externalApplication,
  );
  if (!ok && context.mounted) showSnack(context, '문서를 열지 못했어요.');
}
