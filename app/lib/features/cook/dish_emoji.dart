/// 요리 탭 메뉴 아이콘: 메뉴 이름으로 조리법을 짐작해 3D 이모지를 골라요.
/// 서버 planner/combo.py 의 COOK_STYLES(이름 끝말로 조리법 판정)와 같은 생각이에요.
library;

const _rice = ['볶음밥', '덮밥', '비빔밥', '주먹밥', '김밥', '국밥', '솥밥', '리조또', '밥', '죽'];
const _noodle = [
  '국수',
  '우동',
  '라면',
  '냉면',
  '파스타',
  '스파게티',
  '쫄면',
  '칼국수',
  '막국수',
  '면',
];
const _fish = [
  '고등어',
  '연어',
  '삼치',
  '갈치',
  '조기',
  '꽁치',
  '임연수',
  '가자미',
  '참치',
  '생선',
  '동태',
  '명태',
  '대구',
  '굴비',
  '장어',
];
const _pot = ['찌개', '전골', '국', '탕', '조림', '찜'];
const _pan = ['볶음', '잡채', '전', '부침', '부침개', '말이', '달걀', '계란', '오믈렛', '스크램블'];
const _grill = ['구이', '스테이크', '튀김', '가스', '강정', '치킨', '수육', '보쌈', '갈비'];
const _fresh = ['무침', '나물', '겉절이', '샐러드', '쌈', '생채', '김치', '깍두기', '장아찌', '피클'];
const _bread = ['샌드위치', '토스트', '빵', '버거', '베이글', '또띠아', '랩'];

/// 메뉴 이름 → 이모지 (assets/emoji 에 그림이 있는 것만)
String dishEmoji(String name) {
  final n = name.replaceAll(' ', '');
  bool ends(List<String> xs) => xs.any(n.endsWith);
  if (ends(_rice.sublist(0, 8))) return '🍚';
  if (ends(_noodle)) return '🍜';
  if (ends(_bread)) return '🥪';
  if (_fish.any(n.contains) && !ends(_fresh)) return '🐟';
  if (ends(_pot)) return '🍲';
  if (ends(_pan)) return '🍳';
  if (ends(_grill)) return '🍖';
  if (ends(_fresh)) return '🥗';
  if (ends(_rice)) return '🍚';
  return '🍽️';
}
