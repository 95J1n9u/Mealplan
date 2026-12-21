/// 한글 문장을 낱말 단위로만 줄바꿈해요 (CSS word-break: keep-all처럼).
///
/// Flutter는 한글을 글자마다 끊어서 "…보내지 않아 / 요."처럼 낱말 중간이 잘려요.
/// 낱말 안 글자 사이에 단어 이음표(U+2060, 보이지 않음)를 넣어 띄어쓰기에서만 끊기게 하고,
/// 마지막 낱말은 줄바꿈 없는 공백으로 앞 낱말에 붙여 혼자 떨어지지 않게 해요.
String wrapByWords(String text) {
  final words = text.split(' ');
  final joined = words.map((w) => w.split('').join('\u2060')).toList();
  if (joined.length < 2) return joined.join(' ');
  final last = joined.removeLast();
  return '${joined.join(' ')}\u00A0$last';
}
