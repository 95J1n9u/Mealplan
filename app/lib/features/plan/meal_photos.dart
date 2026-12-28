import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import 'photo_shrink.dart';

/// 식단 기록 한 장: 먹은 음식 사진과 그 끼니. 이 휴대폰에만 있어요.
class MealPhoto {
  const MealPhoto({
    required this.id,
    required this.date,
    required this.label,
    required this.takenAt,
    this.names = const [],
    this.totals,
    this.memo = '',
    this.path = '',
    this.extraIds = const [],
  });

  factory MealPhoto.fromJson(Map<String, dynamic> j, String dir) => MealPhoto(
    id: j['id'] as int,
    date: DateTime.parse(j['date'] as String),
    label: j['label'] as String,
    takenAt: DateTime.parse(j['taken_at'] as String),
    names: [for (final n in j['names'] as List) n as String],
    totals: j['totals'] == null
        ? null
        : Nutrition.fromJson(j['totals'] as Map<String, dynamic>),
    memo: j['memo'] as String? ?? '',
    path: '$dir/${j['file']}',
    extraIds: [for (final i in j['extras'] as List? ?? const []) i as int],
  );

  /// 식단표 끼니의 사진. 메뉴를 아직 안 고른 끼니(먹고 기록)는 이름과 영양이 비어 있어요.
  factory MealPhoto.ofMeal(
    Meal meal,
    DateTime date,
    DateTime takenAt, {
    String memo = '',
  }) => MealPhoto(
    id: meal.id,
    date: DateTime(date.year, date.month, date.day),
    label: meal.label,
    takenAt: takenAt,
    memo: memo,
  )._withMeal(meal);

  /// 끼니 id. 식단표에 없는 끼니(간식 등)는 0보다 작은 수예요.
  final int id;
  final DateTime date;
  final String label;
  final DateTime takenAt;
  final List<String> names;
  final Nutrition? totals;
  final String memo;

  /// 사진 파일. 다시 찍으면 파일 이름도 바뀌어서 예전 그림이 남지 않아요.
  final String path;

  /// 식단에 없는 음식의 사진이면, 하루 합계에 더한 음식들의 번호 (식단표에서 빼면 여기서도 빠져요)
  final List<int> extraIds;

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String().substring(0, 10),
    'label': label,
    'taken_at': takenAt.toIso8601String(),
    'names': names,
    'totals': totals?.toJson(),
    'memo': memo,
    'file': path.split('/').last,
    if (extraIds.isNotEmpty) 'extras': extraIds,
  };

  MealPhoto copyWith({String? memo, String? path}) => MealPhoto(
    id: id,
    date: date,
    label: label,
    takenAt: takenAt,
    names: names,
    totals: totals,
    memo: memo ?? this.memo,
    path: path ?? this.path,
    extraIds: extraIds,
  );

  /// 하루 합계에 더한 음식의 이름과 영양을 옮겨 적어요.
  MealPhoto withExtras(Iterable<ExtraFood> foods) {
    final sum = foods.isEmpty
        ? null
        : foods
              .map((f) => f.nutrition)
              .reduce(
                (a, b) => Nutrition(
                  kcal: a.kcal + b.kcal,
                  proteinG: a.proteinG + b.proteinG,
                  carbG: a.carbG + b.carbG,
                  fatG: a.fatG + b.fatG,
                ),
              );
    return MealPhoto(
      id: id,
      date: date,
      label: label,
      takenAt: takenAt,
      names: [for (final f in foods) f.name],
      totals: sum,
      memo: memo,
      path: path,
      extraIds: [for (final f in foods) f.id],
    );
  }

  /// 끼니의 메뉴와 영양을 옮겨 적어요 (식단이 지나가도 기록에는 남게).
  MealPhoto _withMeal(Meal meal) {
    final has = meal.items.isNotEmpty && meal.state != 'skipped';
    return MealPhoto(
      id: id,
      date: date,
      label: label,
      takenAt: takenAt,
      names: has ? [for (final i in meal.items) i.name] : const [],
      totals: has ? meal.totals : null,
      memo: memo,
      path: path,
    );
  }
}

/// 먹은 음식 사진은 이 휴대폰 안에만 둬요 (서버는 분석하고 바로 버려요).
/// 한 폰에서 다른 계정으로 로그인해도 앞사람 사진이 보이지 않게 계정마다 따로 둬요.
abstract class MealPhotos {
  /// 사진을 찍거나(gallery=false) 앨범에서 골라요. 취소하면 null.
  Future<XFile?> pick({bool gallery = false});

  /// 보관한 기록 모두
  Future<List<MealPhoto>> all();

  /// 사진 파일을 앱 폴더에 옮겨 두고, 그 경로를 돌려줘요.
  Future<String> store(int id, XFile photo);

  /// 기록 목록을 통째로 저장해요.
  Future<void> write(List<MealPhoto> photos);

  /// 사진 파일 하나를 지워요.
  Future<void> deleteFile(String path);

  /// 이 계정이 폰에 보관한 사진과 기록을 모두 지워요 (탈퇴, 개발자 초기화).
  /// 이미 로그아웃했으면 [account]로 어느 계정인지 알려 줘요.
  Future<void> clearAll([String? account]);
}

class DeviceMealPhotos implements MealPhotos {
  DeviceMealPhotos({
    required this.account,
    this.base = getApplicationDocumentsDirectory,
  });

  /// 지금 로그인한 계정 번호 (로그아웃했으면 null)
  final Future<String?> Function() account;
  final Future<Directory> Function() base;
  static const _index = 'index.json';

  /// 계정의 사진 폴더. 로그아웃했으면 null.
  Future<Directory?> _dir([String? who]) async {
    who ??= await account();
    if (who == null) return null;
    final root = Directory('${(await base()).path}/meal_photos');
    final d = Directory('${root.path}/u_$who');
    if (!d.existsSync()) await d.create(recursive: true);
    await _moveOld(root, d);
    return d;
  }

  /// 계정을 나누기 전에 모은 사진은 지금 계정으로 옮겨요. 목록은 사진을 다 옮긴 뒤에 옮겨서,
  /// 옮기다 앱이 꺼져도 다음에 이어서 옮겨요.
  Future<void> _moveOld(Directory root, Directory to) async {
    final index = File('${root.path}/$_index');
    if (!index.existsSync() || File('${to.path}/$_index').existsSync()) return;
    for (final f in root.listSync().whereType<File>()) {
      if (f.path == index.path) continue;
      await f.rename('${to.path}/${f.uri.pathSegments.last}');
    }
    await index.rename('${to.path}/$_index');
  }

  Future<Directory> _myDir() async =>
      await _dir() ?? (throw StateError('로그인이 필요해요'));

  @override
  Future<XFile?> pick({bool gallery = false}) => ImagePicker().pickImage(
    source: gallery ? ImageSource.gallery : ImageSource.camera,
    maxWidth: keepSide.toDouble(),
    maxHeight: keepSide.toDouble(),
    imageQuality: 85,
  );

  @override
  Future<List<MealPhoto>> all() async {
    final dir = await _dir();
    if (dir == null) return [];
    final f = File('${dir.path}/$_index');
    if (!f.existsSync()) return [];
    final List<dynamic> list;
    try {
      list = jsonDecode(await f.readAsString()) as List;
    } on FormatException {
      return [];
    }
    return [
      for (final j in list)
        MealPhoto.fromJson(j as Map<String, dynamic>, dir.path),
    ].where((p) => File(p.path).existsSync()).toList();
  }

  @override
  Future<String> store(int id, XFile photo) async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final path = '${(await _myDir()).path}/${id}_$stamp.jpg';
    final small = await photoToKeep(photo);
    if (small == null) {
      await photo.saveTo(path);
    } else {
      await File(path).writeAsBytes(small, flush: true);
    }
    return path;
  }

  @override
  Future<void> write(List<MealPhoto> photos) async {
    // 새 파일에 다 쓴 뒤 바꿔 놓아요. 쓰다가 앱이 꺼져도 예전 목록이 남아요.
    final path = '${(await _myDir()).path}/$_index';
    final tmp = File('$path.tmp');
    await tmp.writeAsString(
      jsonEncode([for (final p in photos) p.toJson()]),
      flush: true,
    );
    await tmp.rename(path);
  }

  @override
  Future<void> deleteFile(String path) async {
    final f = File(path);
    if (f.existsSync()) await f.delete();
  }

  @override
  Future<void> clearAll([String? account]) async =>
      (await _dir(account))?.delete(recursive: true);
}

final mealPhotosProvider = Provider<MealPhotos>(
  (ref) => DeviceMealPhotos(account: ref.watch(repositoryProvider).accountId),
);

/// 식단 기록: 최근 것부터. 아래 "기록" 탭과 끼니 카드의 작은 사진이 같이 봐요.
class MealDiary extends AsyncNotifier<List<MealPhoto>> {
  MealPhotos get _files => ref.read(mealPhotosProvider);

  @override
  Future<List<MealPhoto>> build() async => _sorted(await _files.all());

  static List<MealPhoto> _sorted(List<MealPhoto> list) =>
      [...list]..sort((a, b) {
        final d = b.date.compareTo(a.date);
        return d != 0 ? d : b.takenAt.compareTo(a.takenAt);
      });

  Future<void> _set(List<MealPhoto> next) async {
    await _files.write(next);
    if (ref.mounted) state = AsyncData(_sorted(next));
  }

  /// 사진을 남겨요. 같은 끼니에 다시 남기면 새 사진으로 바꾸고, 메모를 안 적었으면 예전 메모를 둬요.
  Future<void> add(MealPhoto photo, XFile file) async {
    final now = await future;
    final old = now.where((p) => p.id == photo.id).firstOrNull;
    final path = await _files.store(photo.id, file);
    await _set([
      photo.copyWith(
        path: path,
        memo: photo.memo.isEmpty ? old?.memo : photo.memo,
      ),
      for (final p in now)
        if (p.id != photo.id) p,
    ]);
    if (old != null) await _files.deleteFile(old.path);
  }

  Future<void> setMemo(int id, String memo) async => _set([
    for (final p in await future) p.id == id ? p.copyWith(memo: memo) : p,
  ]);

  Future<void> remove(int id) async {
    final now = await future;
    final old = now.where((p) => p.id == id).firstOrNull;
    if (old == null) return;
    await _set([
      for (final p in now)
        if (p.id != id) p,
    ]);
    await _files.deleteFile(old.path);
  }

  /// 끼니의 메뉴를 고치면 사진 기록에도 옮겨 적어요.
  Future<void> syncDays(Iterable<PlanDay> days) async {
    try {
      final now = await future;
      if (now.isEmpty) return;
      final meals = {
        for (final d in days)
          for (final m in d.meals) m.id: m,
      };
      final extras = {for (final d in days) d.date: d.extras};
      MealPhoto copied(MealPhoto p) {
        if (meals[p.id] case final m?) return p._withMeal(m);
        if (p.extraIds.isNotEmpty && extras[p.date] != null) {
          return p.withExtras(
            extras[p.date]!.where((e) => p.extraIds.contains(e.id)),
          );
        }
        return p;
      }

      final next = [for (final p in now) copied(p)];
      final changed = [
        for (final (i, p) in now.indexed)
          jsonEncode(next[i].toJson()) != jsonEncode(p.toJson()),
      ].contains(true);
      if (changed) await _set(next);
    } catch (_) {
      // 사진 기록을 못 읽어도 식단표는 그대로 써요.
    }
  }

  Future<void> clearAll([String? account]) async {
    await _files.clearAll(account);
    if (ref.mounted) state = const AsyncData([]);
  }
}

final mealDiaryProvider = AsyncNotifierProvider<MealDiary, List<MealPhoto>>(
  MealDiary.new,
);

/// 끼니에 남긴 사진 (없으면 null)
final mealPhotoProvider = Provider.autoDispose.family<MealPhoto?, int>(
  (ref, mealId) => ref
      .watch(mealDiaryProvider)
      .value
      ?.where((p) => p.id == mealId)
      .firstOrNull,
);

/// 오늘까지 며칠 이어서 남겼는지. 오늘 아직 안 남겼으면 어제까지로 세요.
int photoStreak(List<MealPhoto> photos, DateTime now) {
  final days = {for (final p in photos) p.date};
  var d = DateTime(now.year, now.month, now.day);
  if (!days.contains(d)) d = DateTime(d.year, d.month, d.day - 1);
  var n = 0;
  while (days.contains(d)) {
    n++;
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return n;
}
