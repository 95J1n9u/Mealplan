import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/token_store.dart';
import '../models/community.dart';
import '../models/models.dart';
import 'api_client.dart';

/// 서버 API를 앱 모델로 바꿔 주는 한 곳이에요. 화면은 이 클래스만 불러요.
/// 테스트에서는 이 클래스를 가짜로 바꿔 끼워요.
class Repository {
  Repository(this._api, this._tokens);

  final Api _api;
  final TokenStore _tokens;

  // ── 로그인 ──
  Future<bool> hasToken() async => await _tokens.refreshToken() != null;

  /// 로그인하고 새 사용자인지 돌려줘요.
  Future<bool> _login(String path, Map<String, dynamic> body) async {
    final data = await _api.postPublic(path, body) as Map<String, dynamic>;
    await _tokens.save(
      data['access_token'] as String,
      data['refresh_token'] as String,
    );
    return (data['user'] as Map<String, dynamic>)['is_new'] as bool;
  }

  Future<bool> loginKakao(String accessToken) =>
      _login('/auth/kakao', {'access_token': accessToken});

  Future<bool> loginApple(String identityToken, String? code) => _login(
    '/auth/apple',
    {'identity_token': identityToken, 'authorization_code': code},
  );

  /// 로컬 서버(APP_ENV=local)에서만 되는 개발용 로그인
  Future<bool> loginDev([String name = 'local']) =>
      _login('/auth/dev', {'name': name});

  Future<void> logout() => _tokens.clear();

  /// 지금 로그인한 계정 번호. 폰 안의 사진을 계정마다 따로 둘 때만 써요. 로그아웃했으면 null.
  Future<String?> accountId() async =>
      accountOfToken(await _tokens.accessToken());

  Future<void> deleteAccount() async {
    await _api.delete('/me');
    await _tokens.clear();
  }

  set onSessionExpired(void Function()? f) => _api.onSessionExpired = f;

  // ── 내 정보 ──
  Future<Profile?> getProfile() async {
    try {
      return Profile.fromJson(await _api.get('/me/profile'));
    } on ApiException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  Future<Profile> saveProfile(Profile p) async =>
      Profile.fromJson(await _api.put('/me/profile', p.toJson()));

  /// 동의한 항목 이름들
  Future<Set<String>> getConsents() async => {
    for (final k in await _api.get('/me/consents') as List) k as String,
  };

  Future<void> setConsent(String type, bool agreed, {String version = 'v1'}) =>
      _api.post('/me/consents', {
        'type': type,
        'version': version,
        'agreed': agreed,
      });

  Future<Entitlements> entitlements({bool refresh = false}) async =>
      Entitlements.fromJson(
        refresh
            ? await _api.post('/me/entitlements/refresh')
            : await _api.get('/me/entitlements'),
      );

  /// 프리미엄 7일 체험권 쓰기 (카드 없이, 계정당 한 번)
  Future<Entitlements> startTrial() async =>
      Entitlements.fromJson(await _api.post('/me/trial'));

  // ── 이야기 (게시판·동네 맛집) ──
  Future<CommunityMember> communityMember() async =>
      CommunityMember.fromJson(await _api.get('/community/me'));

  Future<void> setNickname(String name) =>
      _api.put('/community/me', {'nickname': name, 'agreed': true});

  /// 새 글부터 20개. 더 있으면 다음에 이어 부를 번호도 줘요.
  Future<(List<Post>, int?)> posts(PostFilter f, {int? before}) async {
    final r = await _api.get(
      '/community/posts',
      query: {
        'kind': ?f.kind?.name,
        'sido': ?f.sido,
        if (f.query.isNotEmpty) 'q': f.query,
        if (f.mine) 'mine': true,
        'before': ?before,
      },
    ) as Map<String, dynamic>;
    return (
      [
        for (final p in r['posts'] as List)
          Post.fromJson(p as Map<String, dynamic>),
      ],
      (r['next_before'] as num?)?.toInt(),
    );
  }

  Future<Post> post(int id) async =>
      Post.fromJson(await _api.get('/community/posts/$id'));

  Future<Post> writePost(PostDraft d) async =>
      Post.fromJson(await _api.post('/community/posts', d.toJson()));

  Future<Post> editPost(int id, PostDraft d) async =>
      Post.fromJson(await _api.put('/community/posts/$id', d.toJson()));

  Future<void> deletePost(int id) => _api.delete('/community/posts/$id');

  Future<void> likePost(int id, bool on) => on
      ? _api.put('/community/posts/$id/like', null)
      : _api.delete('/community/posts/$id/like');

  Future<void> addComment(int postId, String body) =>
      _api.post('/community/posts/$postId/comments', {'body': body});

  Future<void> deleteComment(int id) => _api.delete('/community/comments/$id');

  Future<void> reportCommunity({
    int? postId,
    int? commentId,
    required String reason,
  }) => _api.post('/community/reports', {
    'post_id': postId,
    'comment_id': commentId,
    'reason': reason,
  });

  /// 그 글이나 댓글을 쓴 사람의 글을 안 봐요
  Future<void> blockAuthor({int? postId, int? commentId}) => _api.post(
    '/community/blocks',
    {'post_id': postId, 'comment_id': commentId},
  );

  Future<List<String>> communityBlocks() async => [
    for (final b in await _api.get('/community/blocks') as List)
      (b as Map<String, dynamic>)['nickname'] as String,
  ];

  Future<void> unblockAuthor(String nickname) =>
      _api.delete('/community/blocks/${Uri.encodeComponent(nickname)}');

  /// 운영자: 신고받은 글과 댓글
  Future<List<ReportedItem>> reportedItems() async => [
    for (final r in await _api.get('/community/admin/reports') as List)
      ReportedItem.fromJson(r as Map<String, dynamic>),
  ];

  /// 운영자: hide 숨기기 / keep 괜찮아요 / suspend 글쓰기 막기
  Future<void> adminAct(String action, {int? postId, int? commentId}) =>
      _api.post('/community/admin/actions', {
        'post_id': postId,
        'comment_id': commentId,
        'action': action,
      });

  // ── 재료와 메뉴 ──
  /// 싫어하는 재료 찾기: 품종마다가 아니라 재료마다 한 줄이에요 (오이, 돼지고기 전체)
  Future<List<FoodRef>> searchDislikes(String q) async {
    final r = await _api.get(
      '/foods/dislike-search',
      query: {'q': q},
    ) as List<dynamic>;
    return [for (final f in r) FoodRef.fromJson(f as Map<String, dynamic>)];
  }

  Future<List<FoodRef>> searchFoods(String q) async => [
    for (final f in await _api.get('/foods/search', query: {'q': q}) as List)
      FoodRef.fromJson(f as Map<String, dynamic>),
  ];

  Future<List<Dish>> searchDishes(String q, {String? role}) async => [
    for (final d in await _api.get(
      '/dishes/search',
      query: {'q': q, 'role': ?role},
    ) as List)
      Dish.fromJson(d as Map<String, dynamic>),
  ];

  Future<DishDetail> dish(int id) async =>
      DishDetail.fromJson(await _api.get('/dishes/$id'));

  /// "영상이 이상해요" 신고. 서버가 바로 내리고 다음에 다른 영상을 찾아요.
  Future<void> reportVideo(int dishId) async {
    await _api.post('/dishes/$dishId/video/report');
  }

  /// 설정의 "의견 보내기"
  Future<void> sendFeedback({
    required String kind,
    required String text,
    required String platform,
  }) async {
    await _api.post('/me/feedback', {
      'kind': kind,
      'text': text,
      'platform': platform,
    });
  }

  // ── 입맛 ──
  List<TasteDish> _tasteDishes(dynamic j) => [
    for (final d in (j as Map<String, dynamic>)['dishes'] as List)
      TasteDish.fromJson(d as Map<String, dynamic>),
  ];

  Future<List<TasteDish>> tasteRound1() async =>
      _tasteDishes(await _api.get('/taste/round1'));

  Future<List<TasteDish>> tasteRound2({
    required List<int> liked,
    required List<int> disliked,
    required List<int> shown,
  }) async => _tasteDishes(
    await _api.post('/taste/round2', {
      'liked': liked,
      'disliked': disliked,
      'shown': shown,
    }),
  );

  Future<TasteSummary> tastePreview({
    required List<int> liked,
    required List<int> disliked,
  }) async => TasteSummary.fromJson(
    await _api.post('/taste/preview', {'liked': liked, 'disliked': disliked}),
  );

  Future<TasteSummary> getTaste() async =>
      TasteSummary.fromJson(await _api.get('/me/taste'));

  Future<TasteSummary> saveTaste({
    required List<int> liked,
    required List<int> disliked,
  }) async => TasteSummary.fromJson(
    await _api.put('/me/taste', {'liked': liked, 'disliked': disliked}),
  );

  // ── 식단 ──
  Future<String> createPlan({
    required String period,
    required DateTime startDate,
    String? note,
    MealPrep? mealPrep,
    bool lunchbox = false,
    bool easyCooking = true,
    String? adToken,
    List<int>? logSlots,
    List<int> skipSlots = const [],
    List<String> haveItems = const [],
  }) async {
    final data = await _api.post('/plans', {
      'period': period,
      'start_date': _ymd(startDate),
      if (note != null && note.trim().isNotEmpty) 'request_note': note,
      if (mealPrep != null) 'meal_prep': mealPrep.toJson(),
      if (lunchbox) 'lunchbox': true,
      'easy_cooking': easyCooking,
      'ad_token': ?adToken,
      'log_slots': ?logSlots,
      if (skipSlots.isNotEmpty) 'skip_slots': skipSlots,
      if (haveItems.isNotEmpty) 'have_items': haveItems,
    }) as Map<String, dynamic>;
    return data['plan_id'] as String;
  }

  /// 보상형 광고에 넣을 표. 오늘 더 만들 수 없으면 limit_reached예요 (광고를 보기 전에 알려 줘요).
  Future<String> rewardToken() async {
    final data =
        await _api.post('/ads/reward-token', {}) as Map<String, dynamic>;
    return data['token'] as String;
  }

  Future<List<PlanSummary>> plans() async => [
    for (final p in await _api.get('/plans') as List)
      PlanSummary.fromJson(p as Map<String, dynamic>),
  ];

  Future<void> deletePlan(String id) => _api.delete('/plans/$id');

  /// 원본 JSON도 같이 돌려줘요 (오프라인 사본 저장용).
  Future<(Plan, Map<String, dynamic>)> plan(String id) async {
    final data = await _api.get('/plans/$id') as Map<String, dynamic>;
    return (Plan.fromJson(data), data);
  }

  Future<MealUpdateResult> updateMeal(
    String planId,
    int mealId, {
    required String state,
    List<MealItemInput>? items,
  }) async => MealUpdateResult.fromJson(
    await _api.put('/plans/$planId/meals/$mealId', {
      'state': state,
      if (items != null) 'items': [for (final i in items) i.toJson()],
    }),
  );

  Future<List<Alternative>> alternatives(
    String planId,
    int mealId,
    int itemId, {
    String? note,
  }) async {
    final data = await _api.get(
      '/plans/$planId/meals/$mealId/alternatives',
      query: {
        'item_id': itemId,
        if (note != null && note.trim().isNotEmpty) 'note': note,
      },
    ) as Map<String, dynamic>;
    return [
      for (final a in data['alternatives'] as List)
        Alternative.fromJson(a as Map<String, dynamic>),
    ];
  }

  Future<PlanDay> swap(
    String planId,
    int mealId,
    int itemId,
    int dishId,
  ) async {
    final data = await _api.post('/plans/$planId/meals/$mealId/swap', {
      'item_id': itemId,
      'dish_id': dishId,
    }) as Map<String, dynamic>;
    return PlanDay.fromJson(data['day'] as Map<String, dynamic>);
  }

  Future<(ShoppingList, Map<String, dynamic>)> shopping(String planId) async {
    final data =
        await _api.get('/plans/$planId/shopping-list') as Map<String, dynamic>;
    return (ShoppingList.fromJson(data), data);
  }

  /// 이 식단 끝난 다음 날부터 이어서 만들면 넘겨 쓸 남은 재료
  Future<NextLeftovers> nextLeftovers(String planId) async {
    final data =
        await _api.get('/plans/$planId/next-leftovers') as Map<String, dynamic>;
    return NextLeftovers.fromJson(data);
  }

  /// 사진으로 먹은 메뉴 찾기 (구독). 사진은 서버에 남지 않아요.
  Future<PhotoResult> photoEaten(String imageB64) async => PhotoResult.fromJson(
    await _api.post('/eaten/photo', {
      'image_b64': imageB64,
      'media_type': 'image/jpeg',
    }) as Map<String, dynamic>,
  );

  /// AI 코치 든든이에게 묻기 (구독). 최근 대화를 보내고 답 한 줄을 받아요.
  Future<CoachMessage> coachChat(List<CoachMessage> history) async {
    final j = await _api.post('/coach/chat', {
      'messages': [for (final m in history) m.toJson()],
    }) as Map<String, dynamic>;
    return CoachMessage(
      role: 'assistant',
      text: j['reply'] as String,
      used: [for (final u in (j['used'] as List?) ?? const []) u as String],
    );
  }

  /// 주간 리포트와 코치 한마디 (구독)
  Future<WeeklyReport> weeklyReport() async => WeeklyReport.fromJson(
    await _api.get('/report/weekly') as Map<String, dynamic>,
  );

  /// 첫날 "냉장고에 있는 주재료" 칩
  Future<List<String>> mainIngredients() async => [
    for (final n in await _api.get('/main-ingredients') as List) n as String,
  ];

  /// 먹은 메뉴 고르기: 우리 메뉴 + 식당·배달 + 편의점·가공식품
  /// 최근에 먹은 끼니. [label]은 지금 적는 끼니 이름 (같은 끼니에 먹은 것부터 와요).
  Future<List<RecentMeal>> recentEaten(String label) async => [
    for (final e
        in await _api.get('/eaten/recent', query: {'label': label}) as List)
      RecentMeal.fromJson(e as Map<String, dynamic>),
  ];

  Future<List<EatenOption>> searchEaten(String q) async => [
    for (final e in await _api.get('/eaten/search', query: {'q': q}) as List)
      EatenOption.fromJson(e as Map<String, dynamic>),
  ];

  /// 외식 메뉴 룰렛: 내 알레르기와 싫어하는 재료가 든 메뉴는 서버가 빼요
  Future<List<EatOutMenu>> eatOutMenus() async => [
    for (final m in await _api.get('/eat-out') as List)
      EatOutMenu.fromJson(m as Map<String, dynamic>),
  ];

  /// 간식 더하기: 권고한 단백질을 채우는 간식을 그날 식단과 장보기에 넣어요
  Future<PlanDay> addSnack(String planId, DateTime day) async =>
      PlanDay.fromJson(
        await _api.post('/plans/$planId/days/${_ymd(day)}/snack', {})
            as Map<String, dynamic>,
      );

  /// 식단에 없는 음식(간식·야식 등)을 그날 먹은 것에 더해요.
  Future<PlanDay> addExtras(
    String planId,
    DateTime day,
    List<MealItemInput> items, {
    String label = '간식',
  }) async => PlanDay.fromJson(
    await _api.post('/plans/$planId/days/${_ymd(day)}/extras', {
      'items': [for (final i in items) i.toJson()],
      'slot_label': label,
    }) as Map<String, dynamic>,
  );

  Future<PlanDay> removeExtra(String planId, int extraId) async =>
      PlanDay.fromJson(
        await _api.delete('/plans/$planId/extras/$extraId')
            as Map<String, dynamic>,
      );

  Future<List<FridgeItem>> fridge(String planId) async {
    final data =
        await _api.get('/plans/$planId/fridge') as Map<String, dynamic>;
    return [
      for (final f in data['items'] as List)
        FridgeItem.fromJson(f as Map<String, dynamic>),
    ];
  }

  /// 냉장고에서 다 썼어요/버렸어요 (gone=false면 되돌리기)
  Future<void> markFridge(String planId, int foodId, bool gone) =>
      _api.patch('/plans/$planId/fridge/$foodId', {'gone': gone});

  Future<List<PantryFood>> pantry() async => [
    for (final p in await _api.get('/me/pantry') as List)
      PantryFood.fromJson(p as Map<String, dynamic>),
  ];

  Future<List<PantryFood>> savePantry(List<int> foodIds) async => [
    for (final p in await _api.put('/me/pantry', {'food_ids': foodIds}) as List)
      PantryFood.fromJson(p as Map<String, dynamic>),
  ];

  Future<void> checkShopping(String planId, int itemId, bool checked) =>
      _api.patch('/plans/$planId/shopping-list/items/$itemId', {
        'checked': checked,
      });
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

final repositoryProvider = Provider<Repository>(
  (ref) => Repository(ref.watch(apiProvider), ref.watch(tokenStoreProvider)),
);
