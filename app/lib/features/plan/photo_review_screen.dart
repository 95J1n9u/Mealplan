import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/api/api_client.dart';
import '../../core/api/repository.dart';
import '../../core/models/models.dart';
import '../../core/ui/mascot.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'meal_edit_screen.dart' show EatenSearchSheet;
import 'meal_photos.dart';

/// 사진에서 고른 음식 하나: DB 메뉴 + 양(인분) + 화면에 보일 이름
class PhotoPick {
  const PhotoPick({
    required this.label,
    required this.option,
    required this.portion,
  });

  /// AI가 본 그대로의 이름 (예: 매운 돈코츠 라멘)
  final String label;

  /// 영양을 가져올 DB 메뉴
  final EatenOption option;

  /// 인분 (적게 0.7 · 보통 1 · 많이 1.5)
  final double portion;

  Nutrition get total => Nutrition(
    kcal: option.perServing.kcal * portion,
    proteinG: option.perServing.proteinG * portion,
    carbG: option.perServing.carbG * portion,
    fatG: option.perServing.fatG * portion,
  );
}

/// 사진 분석 → 찾은 음식 확인 화면. 고른 음식 목록을 돌려줘요 (닫으면 null).
Future<List<PhotoPick>?> openPhotoReview(BuildContext context, XFile photo) =>
    Navigator.of(context).push<List<PhotoPick>>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PhotoReviewScreen(photo: photo),
      ),
    );

/// 양 단계 (AI가 고른 값을 사용자가 바꿀 수 있어요)
const _amounts = [(0.7, '적게'), (1.0, '보통'), (1.5, '많이')];

String _amountLabel(double p) {
  var best = _amounts.first;
  for (final a in _amounts) {
    if ((a.$1 - p).abs() < (best.$1 - p).abs()) best = a;
  }
  return best.$2;
}

/// 기다리는 동안 보여줄 한마디
const _tips = [
  '기록이 쌓일수록 내 입맛에 맞는 식단을 더 잘 짜 드려요.',
  '영양 숫자는 AI가 아니라 식약처·자체 음식 DB 값으로 계산해요.',
  '양이 다르면 적게·보통·많이를 눌러 바꿀 수 있어요.',
  '사진은 분석이 끝나면 서버에서 바로 지워요. 이 폰에만 남아요.',
];

class _Item {
  _Item(this.food)
    : option = food.options.isEmpty ? null : food.options.first,
      portion = food.portion,
      on = food.options.isNotEmpty;

  final PhotoFood food;
  EatenOption? option;
  double portion;
  bool on;

  PhotoPick? get pick => on && option != null
      ? PhotoPick(label: food.name, option: option!, portion: portion)
      : null;
}

class PhotoReviewScreen extends ConsumerStatefulWidget {
  const PhotoReviewScreen({super.key, required this.photo});

  final XFile photo;

  @override
  ConsumerState<PhotoReviewScreen> createState() => _PhotoReviewScreenState();
}

class _PhotoReviewScreenState extends ConsumerState<PhotoReviewScreen> {
  List<_Item>? _items;
  Object? _error;
  double _progress = 0;
  int _tip = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _tip = DateTime.now().second % _tips.length;
    // 응답이 올 때까지 95%까지 천천히 차요 (실제 진행률은 알 수 없어요)
    _timer = Timer.periodic(const Duration(milliseconds: 120), (t) {
      setState(() {
        _progress += (0.95 - _progress) * 0.03;
        if (t.tick % 30 == 0) _tip = (_tip + 1) % _tips.length;
      });
    });
    _analyze();
  }

  Future<void> _analyze() async {
    setState(() {
      _error = null;
      _items = null;
      _progress = 0;
    });
    try {
      final r = await ref
          .read(repositoryProvider)
          .photoEaten(await photoBase64(widget.photo));
      if (!mounted) return;
      setState(() => _items = [for (final f in r.foods) _Item(f)]);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _change(_Item it) async {
    final picked = await showModalBottomSheet<EatenOption>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => EatenSearchSheet(
        photo: PhotoResult(names: [it.food.name], options: it.food.options),
      ),
    );
    if (picked != null) {
      setState(() {
        it.option = picked;
        it.on = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null) return _loading(context);
    final picks = [for (final it in items) ?it.pick];
    var k = 0.0, pr = 0.0, c = 0.0, f = 0.0;
    for (final p in picks) {
      final t = p.total;
      k += t.kcal;
      pr += t.proteinG;
      c += t.carbG;
      f += t.fatG;
    }
    final sum = Nutrition(kcal: k, proteinG: pr, carbG: c, fatG: f);
    return Scaffold(
      backgroundColor: AppColors.page,
      appBar: AppBar(
        backgroundColor: AppColors.page,
        title: const Text('기록할 음식'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          _PhotoBoxes(photo: widget.photo, items: items),
          if (items.isEmpty)
            SectionCard(
              child: Text(
                '사진에서 음식을 못 찾았어요. 닫고 메뉴 검색으로 골라 주세요.',
                style: TossTextStyle.st11(color: AppColors.sub),
              ),
            )
          else ...[
            _TotalCard(sum: sum),
            SectionCard(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  for (final it in items)
                    _FoodRow(
                      item: it,
                      onToggle: () => setState(() => it.on = !it.on),
                      onAmount: (p) => setState(() => it.portion = p),
                      onChange: () => _change(it),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                '이름과 양은 AI가 사진을 보고 골랐어요. 열량·탄단지는 음식 DB의 1인분 값에 양을 곱한 값이에요.',
                style: TossTextStyle.st13(color: AppColors.hint),
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: BottomCta(
        child: FilledButton(
          onPressed: picks.isEmpty ? null : () => Navigator.pop(context, picks),
          child: Text(picks.isEmpty ? '고른 음식이 없어요' : '${picks.length}개 담기'),
        ),
      ),
    );
  }

  Widget _loading(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: 0.45,
            child: Image.file(File(widget.photo.path), fit: BoxFit.cover),
          ),
          SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    tooltip: '닫기',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ),
                const Spacer(),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 40),
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: _error == null
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const MascotHop(size: 120),
                            const SizedBox(height: 12),
                            Text(
                              '사진을 보고 있어요 ${(_progress * 100).round()}%',
                              style: TossTextStyle.t5(
                                color: AppColors.title,
                                weight: TossFontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: _progress,
                                minHeight: 6,
                                backgroundColor: AppColors.fill,
                              ),
                            ),
                          ],
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Mascot(mood: MascotMood.worried, size: 100),
                            const SizedBox(height: 12),
                            Text(
                              toApiException(_error!).message,
                              textAlign: TextAlign.center,
                              style: TossTextStyle.t6(color: AppColors.title),
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: () {
                                _timer = Timer.periodic(
                                  const Duration(milliseconds: 120),
                                  (_) => setState(
                                    () =>
                                        _progress += (0.95 - _progress) * 0.03,
                                  ),
                                );
                                _analyze();
                              },
                              child: const Text('다시 해 볼게요'),
                            ),
                          ],
                        ),
                ),
                const Spacer(),
                if (_error == null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(28, 0, 28, 40),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '알고 계셨나요?',
                          style: TossTextStyle.t6(
                            color: Colors.white,
                            weight: TossFontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _tips[_tip],
                          style: TossTextStyle.st11(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 사진 위에 찾은 음식 위치와 이름을 그려요
class _PhotoBoxes extends StatelessWidget {
  const _PhotoBoxes({required this.photo, required this.items});

  final XFile photo;
  final List<_Item> items;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: FutureBuilder<Size>(
          future: _imageSize(photo),
          builder: (context, snap) {
            final size = snap.data;
            if (size == null) {
              return const AspectRatio(aspectRatio: 1);
            }
            return AspectRatio(
              aspectRatio: size.width / size.height,
              child: LayoutBuilder(
                builder: (context, c) => Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.file(File(photo.path), fit: BoxFit.cover),
                    for (final it in items)
                      if (it.food.box case final b?)
                        ..._box(c.biggest, b, it.food.name, it.on),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _box(Size s, List<double> b, String name, bool on) {
    final color = on ? AppColors.primary : Colors.white70;
    return [
      Positioned(
        left: b[0] * s.width,
        top: b[1] * s.height,
        width: (b[2] - b[0]) * s.width,
        height: (b[3] - b[1]) * s.height,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: color, width: 2),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      ),
      Positioned(
        left: b[0] * s.width + 4,
        top: b[1] * s.height + 4,
        child: Container(
          constraints: BoxConstraints(maxWidth: s.width * 0.6),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TossTextStyle.st13(color: Colors.white),
          ),
        ),
      ),
    ];
  }

  static Future<Size> _imageSize(XFile photo) async {
    final bytes = await photo.readAsBytes();
    final image = await decodeImageFromList(bytes);
    final size = Size(image.width.toDouble(), image.height.toDouble());
    image.dispose();
    return size;
  }
}

/// 총 열량과 탄단지 비율 막대
class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.sum});

  final Nutrition sum;

  @override
  Widget build(BuildContext context) {
    final c = sum.carbG * 4, p = sum.proteinG * 4, f = sum.fatG * 9;
    final all = c + p + f;
    Widget part(double v, Color color) => Expanded(
      flex: all <= 0 ? 1 : (v / all * 1000).round().clamp(1, 1000),
      child: Container(height: 10, color: color),
    );
    Widget macro(String label, double g, Color color) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(label, style: TossTextStyle.st13(color: AppColors.sub)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${g.toStringAsFixed(1)} g',
            style: TossTextStyle.t6(
              color: AppColors.title,
              weight: TossFontWeight.semiBold,
            ),
          ),
        ],
      ),
    );
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('총 열량', style: TossTextStyle.st11(color: AppColors.sub)),
          const SizedBox(height: 4),
          Text(
            '${sum.kcal.round()} kcal',
            style: TossTextStyle.t3(
              color: AppColors.title,
              weight: TossFontWeight.bold,
            ),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: Row(
              children: [
                part(c, MacroColors.carb),
                part(p, MacroColors.protein),
                part(f, MacroColors.fat),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              macro('탄수화물', sum.carbG, MacroColors.carb),
              macro('단백질', sum.proteinG, MacroColors.protein),
              macro('지방', sum.fatG, MacroColors.fat),
            ],
          ),
        ],
      ),
    );
  }
}

/// 찾은 음식 한 줄: 담기 체크, 이름, DB 기준 메뉴, 양 단계, 열량
class _FoodRow extends StatelessWidget {
  const _FoodRow({
    required this.item,
    required this.onToggle,
    required this.onAmount,
    required this.onChange,
  });

  final _Item item;
  final VoidCallback onToggle;
  final ValueChanged<double> onAmount;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final o = item.option;
    final kcal = o == null ? null : o.perServing.kcal * item.portion;
    final dim = !item.on || o == null;
    return InkWell(
      onTap: onChange,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 20, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: item.on && o != null,
              onChanged: o == null ? null : (_) => onToggle(),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 10),
                  Text(
                    item.food.name,
                    style: TossTextStyle.t5(
                      color: dim ? AppColors.hint : AppColors.title,
                      weight: TossFontWeight.semiBold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    o == null
                        ? 'DB에서 못 찾았어요 · 눌러서 찾기'
                        : '${o.name}${o.maker == null ? '' : ' (${o.maker})'} 기준 · 바꾸려면 눌러요',
                    style: TossTextStyle.st13(color: AppColors.hint),
                  ),
                  if (o != null) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final a in _amounts)
                          ChoiceChip(
                            label: Text(a.$2),
                            selected: _amountLabel(item.portion) == a.$2,
                            onSelected: (_) => onAmount(a.$1),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (kcal != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  '${kcal.round()} kcal',
                  style: TossTextStyle.t6(
                    color: dim ? AppColors.hint : AppColors.title,
                    weight: TossFontWeight.semiBold,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
