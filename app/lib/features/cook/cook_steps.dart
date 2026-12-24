import 'package:material_ui/material_ui.dart';
import 'package:toss_design_system/toss_design_system.dart';

import '../../core/ui/text_wrap.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';

/// 요리하면서 보는 만드는 순서: 글자를 크게, 한 단계를 누르면 끝낸 단계로 흐려져요.
class CookSteps extends StatefulWidget {
  const CookSteps({super.key, required this.steps});

  final List<String> steps;

  @override
  State<CookSteps> createState() => _CookStepsState();
}

class _CookStepsState extends State<CookSteps> {
  final _done = <int>{};

  @override
  Widget build(BuildContext context) {
    final steps = widget.steps;
    return SectionCard(
      title: '만드는 순서',
      trailing: Text(
        _done.isEmpty ? '끝낸 단계를 눌러요' : '${_done.length}/${steps.length} 완료',
        style: TossTextStyle.st11(color: AppColors.sub),
      ),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: Column(
        children: [
          for (final (i, step) in steps.indexed)
            _StepRow(
              number: i + 1,
              text: step,
              done: _done.contains(i),
              onTap: () => setState(
                () => _done.contains(i) ? _done.remove(i) : _done.add(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.number,
    required this.text,
    required this.done,
    required this.onTap,
  });

  final int number;
  final String text;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      checked: done,
      label: '$number단계',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: done ? AppColors.fill : AppColors.primary,
                child: done
                    ? const Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: AppColors.hint,
                      )
                    : Text(
                        '$number',
                        style: TossTextStyle.st12(
                          color: const Color(0xFFFFFFFF),
                          weight: TossFontWeight.bold,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  wrapByWords(text),
                  style: TossTextStyle.t5(
                    color: done ? AppColors.hint : AppColors.body,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
