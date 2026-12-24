import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api/api_client.dart';
import 'ui/widgets.dart';

/// 이용약관·개인정보처리방침은 서버(/legal/...)에 두고 브라우저로 열어요.
/// 스토어 등록에도 같은 주소를 써요.
enum LegalDoc { terms, privacy }

Uri legalUri(LegalDoc doc) =>
    Uri.parse('${resolveApiBaseUrl()}/legal/${doc.name}');

/// 메일 앱을 열어 문의해요. 메일 앱이 없으면 주소를 복사해 드려요.
Future<void> openContact(BuildContext context, String email) async {
  var ok = false;
  try {
    ok = await launchUrl(
      Uri.parse('mailto:$email?subject=${Uri.encodeComponent('잇츠플랜 문의')}'),
    );
  } catch (_) {}
  if (ok) return;
  await Clipboard.setData(ClipboardData(text: email));
  if (context.mounted) showSnack(context, '메일 앱이 없어서 문의 주소($email)를 복사했어요.');
}

Future<void> openLegal(BuildContext context, LegalDoc doc) async {
  final ok = await launchUrl(
    legalUri(doc),
    mode: LaunchMode.externalApplication,
  );
  if (!ok && context.mounted) showSnack(context, '문서를 열지 못했어요.');
}
