import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'meal_photos.dart';

/// 먹은 음식 사진 찍기: 앱 안 카메라 화면. 왼쪽 아래 갤러리 버튼으로 앨범 사진도 골라요.
///
/// 찍거나 고른 사진을 돌려줘요 (닫으면 null). 카메라를 못 열면 앨범만 쓸 수 있게 보여줘요.
/// 휴대폰 기본 카메라 앱에는 갤러리 버튼을 넣을 수 없어서 직접 만들었어요.
Future<XFile?> openMealCamera(BuildContext context, MealPhotos photos) =>
    Navigator.of(context, rootNavigator: true).push<XFile?>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => MealCameraScreen(photos: photos),
      ),
    );

class MealCameraScreen extends StatefulWidget {
  const MealCameraScreen({super.key, required this.photos});

  final MealPhotos photos;

  @override
  State<MealCameraScreen> createState() => _MealCameraScreenState();
}

class _MealCameraScreenState extends State<MealCameraScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = const [];
  int _index = 0;
  CameraController? _controller;
  // 카메라를 못 열었을 때 보여줄 글 (권한 거부, 카메라 없음)
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 앱이 뒤로 가면 카메라를 놓고, 돌아오면 다시 켜요 (다른 앱이 카메라를 쓸 수 있게)
    final c = _controller;
    if (state == AppLifecycleState.inactive) {
      _controller = null;
      c?.dispose();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed && c == null) {
      unawaited(_open());
    }
  }

  Future<void> _start() async {
    try {
      _cameras = await availableCameras();
    } catch (_) {
      _cameras = const [];
    }
    // 뒤 카메라부터
    final back = _cameras.indexWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
    );
    _index = back < 0 ? 0 : back;
    await _open();
  }

  Future<void> _open() async {
    if (_cameras.isEmpty) {
      if (mounted) setState(() => _error = '카메라를 찾지 못했어요.\n앨범에서 사진을 골라 주세요.');
      return;
    }
    final c = CameraController(
      _cameras[_index],
      ResolutionPreset.veryHigh, // 1080p: 공유 그림에 늘려 쓰지 않게
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    try {
      await c.initialize();
    } on CameraException catch (e) {
      await c.dispose();
      if (!mounted) return;
      final denied =
          e.code.contains('AccessDenied') || e.code.contains('Restricted');
      setState(
        () => _error = denied
            ? '카메라를 쓸 수 없어요.\n휴대폰 설정에서 카메라를 허용하거나, 앨범에서 골라 주세요.'
            : '카메라를 열지 못했어요.\n앨범에서 사진을 골라 주세요.',
      );
      return;
    }
    if (!mounted) {
      await c.dispose();
      return;
    }
    setState(() {
      _controller = c;
      _error = null;
    });
  }

  Future<void> _shoot() async {
    final c = _controller;
    if (c == null ||
        !c.value.isInitialized ||
        c.value.isTakingPicture ||
        _busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      HapticFeedback.lightImpact();
      final photo = await c.takePicture();
      if (mounted) Navigator.of(context).pop(photo);
    } on CameraException {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _gallery() async {
    if (_busy) return;
    setState(() => _busy = true);
    XFile? photo;
    try {
      photo = await widget.photos.pick(gallery: true);
    } catch (_) {
      photo = null;
    }
    if (!mounted) return;
    if (photo != null) {
      Navigator.of(context).pop(photo);
    } else {
      setState(() => _busy = false);
    }
  }

  Future<void> _flip() async {
    if (_cameras.length < 2 || _busy) return;
    final old = _controller;
    setState(() {
      _controller = null;
      _index = (_index + 1) % _cameras.length;
    });
    await old?.dispose();
    await _open();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  tooltip: '닫기',
                  icon: const Icon(Icons.close, color: Colors.white, size: 28),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              Expanded(child: Center(child: _preview(c))),
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 20, 32, 28),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _RoundButton(
                      icon: Icons.photo_library_outlined,
                      label: '앨범',
                      onTap: _gallery,
                    ),
                    _Shutter(enabled: c != null && !_busy, onTap: _shoot),
                    _cameras.length > 1 && _error == null
                        ? _RoundButton(
                            icon: Icons.cameraswitch_outlined,
                            label: '전환',
                            onTap: _flip,
                          )
                        : const SizedBox(width: 56),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _preview(CameraController? c) {
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          _error!,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            height: 1.5,
          ),
        ),
      );
    }
    if (c == null || !c.value.isInitialized) {
      return const CircularProgressIndicator(color: Colors.white);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        // 미리보기 비율은 가로 기준이라 세로 화면에선 뒤집어요
        aspectRatio: 1 / c.value.aspectRatio,
        child: CameraPreview(c),
      ),
    );
  }
}

class _Shutter extends StatelessWidget {
  const _Shutter({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '사진 찍기',
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 4),
          ),
          padding: const EdgeInsets.all(5),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: enabled ? Colors.white : Colors.white38,
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white24,
              ),
              child: Icon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
