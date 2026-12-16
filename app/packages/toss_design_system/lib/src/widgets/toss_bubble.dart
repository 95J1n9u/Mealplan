import 'package:material_ui/material_ui.dart';
import '../theme/toss_context_extension.dart';
import '../typography/toss_text_style.dart';
import '../colors/toss_colors.dart';
import '../colors/toss_adaptive_colors.dart';
import 'toss_spacing.dart';
import 'toss_radius.dart';

/// 버블 타입
enum TossBubbleType {
  /// 발신 메시지 (내가 보낸 메시지)
  sent,

  /// 수신 메시지 (상대방이 보낸 메시지)
  received,

  /// 시스템 메시지
  system,
}

/// 토스 스타일 채팅 버블
///
/// 채팅, 메시지 UI에서 사용되는 말풍선 컴포넌트입니다.
///
/// ## 사용 예시
///
/// ```dart
/// // 발신 메시지
/// TossBubble(
///   message: '안녕하세요!',
///   type: TossBubbleType.sent,
/// )
///
/// // 수신 메시지
/// TossBubble(
///   message: '반갑습니다!',
///   type: TossBubbleType.received,
///   showAvatar: true,
///   avatar: CircleAvatar(child: Text('김')),
/// )
///
/// // 시스템 메시지
/// TossBubble.system(
///   message: '채팅방이 생성되었습니다.',
/// )
/// ```
class TossBubble extends StatelessWidget {
  const TossBubble({
    super.key,
    required this.message,
    this.type = TossBubbleType.received,
    this.time,
    this.isRead = false,
    this.showAvatar = false,
    this.avatar,
    this.senderName,
    this.maxWidth,
    this.onTap,
    this.onLongPress,
  });

  /// 시스템 메시지 버블
  const factory TossBubble.system({
    Key? key,
    required String message,
    VoidCallback? onTap,
  }) = _SystemBubble;

  /// 발신 메시지 버블 (간편 생성자)
  factory TossBubble.sent({
    Key? key,
    required String message,
    String? time,
    bool isRead = false,
    double? maxWidth,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
  }) {
    return TossBubble(
      key: key,
      message: message,
      type: TossBubbleType.sent,
      time: time,
      isRead: isRead,
      maxWidth: maxWidth,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }

  /// 수신 메시지 버블 (간편 생성자)
  factory TossBubble.received({
    Key? key,
    required String message,
    String? time,
    bool showAvatar = false,
    Widget? avatar,
    String? senderName,
    double? maxWidth,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
  }) {
    return TossBubble(
      key: key,
      message: message,
      type: TossBubbleType.received,
      time: time,
      showAvatar: showAvatar,
      avatar: avatar,
      senderName: senderName,
      maxWidth: maxWidth,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }

  /// 메시지 내용
  final String message;

  /// 버블 타입
  final TossBubbleType type;

  /// 전송 시간 (예: "오후 3:42")
  final String? time;

  /// 읽음 여부 (발신 메시지에서 표시)
  final bool isRead;

  /// 아바타 표시 여부
  final bool showAvatar;

  /// 아바타 위젯
  final Widget? avatar;

  /// 발신자 이름 (그룹 채팅에서 사용)
  final String? senderName;

  /// 버블 최대 너비 (기본값: 화면 너비의 70%)
  final double? maxWidth;

  /// 탭 콜백
  final VoidCallback? onTap;

  /// 롱프레스 콜백
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;
    final isSent = type == TossBubbleType.sent;
    final bubbleMaxWidth =
        maxWidth ?? MediaQuery.of(context).size.width * 0.7;

    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: TossSpacing.xxs,
        horizontal: TossSpacing.md,
      ),
      child: Row(
        mainAxisAlignment:
            isSent ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // 수신: 아바타
          if (!isSent && showAvatar) ...[
            avatar ??
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colors.grey100,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
            const SizedBox(width: TossSpacing.sm),
          ] else if (!isSent && !showAvatar) ...[
            const SizedBox(width: 40), // 아바타 공간 유지
          ],

          // 발신: 시간 + 읽음
          if (isSent) ...[
            _buildTimeAndReadStatus(colors, isSent),
            const SizedBox(width: TossSpacing.xs),
          ],

          // 버블 내용
          Flexible(
            child: Column(
              crossAxisAlignment:
                  isSent ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                // 발신자 이름
                if (!isSent && senderName != null) ...[
                  Padding(
                    padding: const EdgeInsets.only(
                      left: TossSpacing.xs,
                      bottom: TossSpacing.xxs,
                    ),
                    child: Text(
                      senderName!,
                      style: TossTextStyle.caption(color: colors.grey500),
                    ),
                  ),
                ],

                // 버블
                GestureDetector(
                  onTap: onTap,
                  onLongPress: onLongPress,
                  child: Container(
                    constraints: BoxConstraints(maxWidth: bubbleMaxWidth),
                    padding: const EdgeInsets.symmetric(
                      horizontal: TossSpacing.smMd,
                      vertical: TossSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: isSent ? colors.primary : colors.grey100,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(16),
                        topRight: const Radius.circular(16),
                        bottomLeft: Radius.circular(isSent ? 16 : 4),
                        bottomRight: Radius.circular(isSent ? 4 : 16),
                      ),
                    ),
                    child: Text(
                      message,
                      style: TossTextStyle.body(
                        color: isSent ? TossColors.white : colors.grey900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 수신: 시간
          if (!isSent) ...[
            const SizedBox(width: TossSpacing.xs),
            _buildTimeAndReadStatus(colors, isSent),
          ],
        ],
      ),
    );
  }

  Widget _buildTimeAndReadStatus(TossAdaptiveColors colors, bool isSent) {
    if (time == null && !isRead) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment:
          isSent ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isSent && isRead)
          Text(
            '읽음',
            style: TossTextStyle.hint(color: colors.grey400),
          ),
        if (time != null)
          Text(
            time!,
            style: TossTextStyle.hint(color: colors.grey400),
          ),
      ],
    );
  }
}

/// 시스템 메시지 버블
class _SystemBubble extends TossBubble {
  const _SystemBubble({
    super.key,
    required super.message,
    super.onTap,
  }) : super(type: TossBubbleType.system);

  @override
  Widget build(BuildContext context) {
    final colors = context.tossColors;

    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: TossSpacing.sm,
        horizontal: TossSpacing.md,
      ),
      child: Center(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: TossSpacing.smMd,
              vertical: TossSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: colors.grey100,
              borderRadius: TossRadius.borderFull,
            ),
            child: Text(
              message,
              style: TossTextStyle.caption(color: colors.grey500),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}

/// 버블 리스트를 위한 헬퍼 위젯
///
/// 연속된 메시지를 그룹화하여 아바타를 첫 번째 메시지에만 표시합니다.
class TossBubbleGroup extends StatelessWidget {
  const TossBubbleGroup({
    super.key,
    required this.messages,
    this.senderName,
    this.avatar,
    this.type = TossBubbleType.received,
  });

  /// 메시지 목록
  final List<String> messages;

  /// 발신자 이름
  final String? senderName;

  /// 아바타 위젯
  final Widget? avatar;

  /// 버블 타입
  final TossBubbleType type;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: type == TossBubbleType.sent
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < messages.length; i++)
          TossBubble(
            message: messages[i],
            type: type,
            showAvatar: i == 0 && type == TossBubbleType.received,
            avatar: i == 0 ? avatar : null,
            senderName: i == 0 ? senderName : null,
          ),
      ],
    );
  }
}
