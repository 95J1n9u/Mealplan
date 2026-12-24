import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// 먹은 음식 사진은 이 휴대폰 안에만 둬요 (서버는 분석하고 바로 버려요).
abstract class MealPhotos {
  /// 사진을 찍거나(gallery=false) 앨범에서 골라요. 취소하면 null. 긴 변 1024px로 줄여요.
  Future<XFile?> pick({bool gallery = false});

  /// 끼니 사진을 앱 폴더에 보관해요.
  Future<void> keep(int mealId, XFile photo);

  /// 끼니 사진 경로 (없으면 null)
  Future<String?> pathOf(int mealId);

  /// 이 폰에 보관한 끼니 사진을 모두 지워요 (개발자 초기화)
  Future<void> clearAll();
}

class DeviceMealPhotos implements MealPhotos {
  Future<Directory> _dir() async {
    final d = Directory(
      '${(await getApplicationDocumentsDirectory()).path}/meal_photos',
    );
    if (!d.existsSync()) await d.create(recursive: true);
    return d;
  }

  @override
  Future<XFile?> pick({bool gallery = false}) => ImagePicker().pickImage(
    source: gallery ? ImageSource.gallery : ImageSource.camera,
    maxWidth: 1024,
    maxHeight: 1024,
    imageQuality: 75,
  );

  @override
  Future<void> keep(int mealId, XFile photo) async =>
      photo.saveTo('${(await _dir()).path}/$mealId.jpg');

  @override
  Future<void> clearAll() async {
    final d = await _dir();
    if (d.existsSync()) await d.delete(recursive: true);
  }

  @override
  Future<String?> pathOf(int mealId) async {
    final f = File('${(await _dir()).path}/$mealId.jpg');
    return f.existsSync() ? f.path : null;
  }
}

final mealPhotosProvider = Provider<MealPhotos>((ref) => DeviceMealPhotos());

/// 끼니 카드에 보여 줄 사진 경로
final mealPhotoPathProvider = FutureProvider.autoDispose.family<String?, int>((
  ref,
  mealId,
) async {
  try {
    return await ref.read(mealPhotosProvider).pathOf(mealId);
  } catch (_) {
    return null;
  }
});

Future<String> photoBase64(XFile photo) async =>
    base64Encode(await photo.readAsBytes());
