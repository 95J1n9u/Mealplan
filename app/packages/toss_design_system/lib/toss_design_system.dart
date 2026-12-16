/// 토스(Toss) 앱 스타일의 Flutter 디자인 시스템 패키지
///
/// 이 패키지는 토스 앱의 디자인 가이드라인을 Flutter에서 사용할 수 있도록
/// 색상, 타이포그래피, 애니메이션, 테마, 위젯을 제공합니다.
///
/// ## 기본 사용법
///
/// ```dart
/// import 'package:toss_design_system/toss_design_system.dart';
///
/// MaterialApp(
///   theme: TossTheme.light(),
///   darkTheme: TossTheme.dark(),
/// )
/// ```
///
/// ## 주요 클래스
///
/// - [TossColors] - 토스 브랜드 색상 팔레트
/// - [TossTextStyle] - 토스 타이포그래피 시스템
/// - [TossCurves] - 애니메이션 이징 곡선
/// - [TossSpring] - 스프링 애니메이션 설정
/// - [TossTheme] - Material 테마 통합
library toss_design_system;

// Colors
export 'src/colors/toss_colors.dart';
export 'src/colors/toss_adaptive_colors.dart';
export 'src/colors/toss_semantic_colors.dart';
export 'src/colors/toss_color_scheme_extension.dart';

// Typography
export 'src/typography/toss_text_style.dart';
export 'src/typography/toss_font_weight.dart';

// Animations
export 'src/animations/toss_curves.dart';
export 'src/animations/toss_spring.dart';
export 'src/animations/toss_duration.dart';

// Theme
export 'src/theme/toss_theme.dart';
export 'src/theme/toss_theme_extension.dart';
export 'src/theme/toss_context_extension.dart';

// Widgets
export 'src/widgets/gap.dart';
export 'src/widgets/toss_spacing.dart';
export 'src/widgets/toss_radius.dart';
export 'src/widgets/toss_container.dart';
export 'src/widgets/toss_divider.dart';
export 'src/widgets/toss_button.dart';
export 'src/widgets/toss_toast.dart';
export 'src/widgets/toss_text_field.dart';
export 'src/widgets/toss_checkbox.dart';
export 'src/widgets/toss_switch.dart';
export 'src/widgets/toss_badge.dart';
export 'src/widgets/toss_loader.dart';
export 'src/widgets/toss_bottom_sheet.dart';
export 'src/widgets/toss_dialog.dart';
export 'src/widgets/toss_list_row.dart';
export 'src/widgets/toss_progress_bar.dart';

// TossFace Emoji
export 'src/widgets/toss_face_emoji.dart';

// Additional Widgets
export 'src/widgets/toss_bubble.dart';
export 'src/widgets/toss_skeleton.dart';
export 'src/widgets/toss_result.dart';
export 'src/widgets/toss_board_row.dart';
export 'src/widgets/toss_table_row.dart';
export 'src/widgets/toss_grid_list.dart';
export 'src/widgets/toss_list_header.dart';
export 'src/widgets/toss_list_footer.dart';
export 'src/widgets/toss_border.dart';
export 'src/widgets/toss_segmented_control.dart';
export 'src/widgets/toss_tab.dart';
export 'src/widgets/toss_menu.dart';
export 'src/widgets/toss_text_area.dart';
export 'src/widgets/toss_search_field.dart';
export 'src/widgets/toss_split_text_field.dart';
export 'src/widgets/toss_slider.dart';
export 'src/widgets/toss_stepper.dart';
export 'src/widgets/toss_numeric_spinner.dart';
export 'src/widgets/toss_rating.dart';
export 'src/widgets/toss_progress_indicator.dart';
export 'src/widgets/toss_tooltip.dart';
export 'src/widgets/toss_bottom_cta.dart';
export 'src/widgets/toss_bottom_info.dart';
export 'src/widgets/toss_top_bar.dart';
export 'src/widgets/toss_highlight.dart';
export 'src/widgets/toss_paragraph.dart';
export 'src/widgets/toss_post.dart';
export 'src/widgets/toss_modal.dart';
export 'src/widgets/toss_agreement.dart';
export 'src/widgets/toss_asset.dart';
export 'src/widgets/toss_chart.dart';
export 'src/widgets/toss_keypad.dart';
