import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// 보관하는 사진의 긴 변. 공유 그림(1080×1350px)에 꽉 채워도 흐리지 않은 크기예요.
const keepSide = 1920;
const _keepQuality = 85;

/// 이보다 작은 파일은 이미 줄인 사진이라 그대로 둬요.
const _keepBytes = 700 * 1024;

/// 사진에서 음식을 찾을 때 보내는 크기. 크게 보내도 더 잘 찾지 않고 느려지기만 해요.
const _readSide = 1024;
const _readQuality = 75;
const _readBytes = 250 * 1024;

typedef _Job = ({Uint8List bytes, int side, int quality});

/// JPEG를 긴 변 [side]px 안으로 줄여요. 찍은 곳 같은 사진 정보(EXIF)는 빼요.
/// 읽지 못하면 원본 그대로예요.
@visibleForTesting
Uint8List shrink(({Uint8List bytes, int side, int quality}) job) {
  try {
    final decoded = img.decodeImage(job.bytes);
    if (decoded == null) return job.bytes;
    var out = img.bakeOrientation(decoded);
    if (out.width >= out.height && out.width > job.side) {
      out = img.copyResize(
        out,
        width: job.side,
        interpolation: img.Interpolation.average,
      );
    } else if (out.height > job.side) {
      out = img.copyResize(
        out,
        height: job.side,
        interpolation: img.Interpolation.average,
      );
    }
    out.exif.clear();
    return img.encodeJpg(out, quality: job.quality);
  } catch (_) {
    return job.bytes;
  }
}

/// 화면이 멈추지 않게 다른 일꾼(isolate)에서 줄여요.
Future<Uint8List> _run(_Job job) => compute(shrink, job);

/// 폰에 보관할 사진. 이미 작으면 null (원본 파일을 그대로 옮겨요)
Future<Uint8List?> photoToKeep(XFile photo) async {
  if (await photo.length() <= _keepBytes) return null;
  final bytes = await photo.readAsBytes();
  return _run((bytes: bytes, side: keepSide, quality: _keepQuality));
}

/// 음식을 찾으려고 서버에 보낼 사진
Future<String> photoBase64(XFile photo) async {
  var bytes = await photo.readAsBytes();
  if (bytes.length > _readBytes) {
    bytes = await _run((bytes: bytes, side: _readSide, quality: _readQuality));
  }
  return base64Encode(bytes);
}
