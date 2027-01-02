/// 이야기(게시판·동네 맛집) 모델. 글쓴이는 별명으로만 와요.
library;

/// 글 종류 (서버 POST_KINDS와 같아요)
enum PostKind {
  talk('자유', '오늘 있었던 일, 하고 싶은 말을 적어 주세요.'),
  tip('요리 팁', '예: 두부는 키친타월로 10분 눌러 두면 잘 안 부서져요.'),
  ask('질문', '궁금한 걸 적으면 다른 분들이 답해 줘요.'),
  place('동네 맛집', '무엇이 좋았는지 적어 주세요. 좋았던 곳만 올려요.');

  const PostKind(this.label, this.hint);
  final String label;
  final String hint;

  static PostKind of(String? name) =>
      values.firstWhere((k) => k.name == name, orElse: () => talk);
}

/// 신고하는 까닭 (서버 REPORT_REASONS와 같아요)
const reportReasons = {
  'spam': '광고·도배예요',
  'abuse': '욕설이나 비방이에요',
  'sexual': '음란한 내용이에요',
  'harmful': '몸을 해칠 수 있는 정보예요',
  'privacy': '개인정보가 들어 있어요',
  'false': '사실과 달라요',
  'other': '다른 문제가 있어요',
};

/// 이야기에서 쓰는 내 별명
class CommunityMember {
  const CommunityMember({
    this.nickname,
    this.suggestion,
    this.suspended = false,
    this.admin = false,
    this.sidos = const [],
  });

  factory CommunityMember.fromJson(Map<String, dynamic> j) => CommunityMember(
    nickname: j['nickname'] as String?,
    suggestion: j['suggestion'] as String?,
    suspended: j['suspended'] as bool? ?? false,
    admin: j['admin'] as bool? ?? false,
    sidos: [for (final s in j['sidos'] as List? ?? const []) s as String],
  );

  /// 아직 안 정했으면 null
  final String? nickname;
  final String? suggestion;
  final bool suspended;
  final bool admin;

  /// 동네 맛집의 지역 이름들
  final List<String> sidos;
}

class Post {
  const Post({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.author,
    required this.createdAt,
    this.sido,
    this.area,
    this.menu,
    this.mine = false,
    this.edited = false,
    this.likes = 0,
    this.liked = false,
    this.comments = 0,
    this.hidden = false,
    this.commentList = const [],
  });

  factory Post.fromJson(Map<String, dynamic> j) => Post(
    id: (j['id'] as num).toInt(),
    kind: PostKind.of(j['kind'] as String?),
    title: j['title'] as String,
    body: j['body'] as String,
    author: j['author'] as String,
    createdAt: DateTime.parse(j['created_at'] as String),
    sido: j['sido'] as String?,
    area: j['area'] as String?,
    menu: j['menu'] as String?,
    mine: j['mine'] as bool? ?? false,
    edited: j['edited'] as bool? ?? false,
    likes: (j['likes'] as num?)?.toInt() ?? 0,
    liked: j['liked'] as bool? ?? false,
    comments: (j['comments'] as num?)?.toInt() ?? 0,
    hidden: j['hidden'] as bool? ?? false,
    commentList: [
      for (final c in j['comment_list'] as List? ?? const [])
        PostComment.fromJson(c as Map<String, dynamic>),
    ],
  );

  final int id;
  final PostKind kind;

  /// 동네 맛집은 가게 이름
  final String title;
  final String body;
  final String author;
  final DateTime createdAt;
  final String? sido;
  final String? area;

  /// 동네 맛집의 추천 메뉴
  final String? menu;
  final bool mine;
  final bool edited;
  final int likes;
  final bool liked;
  final int comments;

  /// 신고가 쌓이거나 운영자가 가린 글 (글쓴이와 운영자에게만 와요)
  final bool hidden;
  final List<PostComment> commentList;

  /// "서울 망원동"
  String? get where =>
      sido == null ? null : [sido, area].whereType<String>().join(' ');
}

class PostComment {
  const PostComment({
    required this.id,
    required this.body,
    required this.author,
    required this.createdAt,
    this.mine = false,
    this.byAuthor = false,
    this.hidden = false,
  });

  factory PostComment.fromJson(Map<String, dynamic> j) => PostComment(
    id: (j['id'] as num).toInt(),
    body: j['body'] as String,
    author: j['author'] as String,
    createdAt: DateTime.parse(j['created_at'] as String),
    mine: j['mine'] as bool? ?? false,
    byAuthor: j['by_author'] as bool? ?? false,
    hidden: j['hidden'] as bool? ?? false,
  );

  final int id;
  final String body;
  final String author;
  final DateTime createdAt;
  final bool mine;

  /// 글쓴이가 단 댓글인지
  final bool byAuthor;
  final bool hidden;
}

/// 글을 올리거나 고칠 때 보내는 값
class PostDraft {
  const PostDraft({
    required this.kind,
    required this.title,
    required this.body,
    this.sido,
    this.area,
    this.menu,
  });

  final PostKind kind;
  final String title;
  final String body;
  final String? sido;
  final String? area;
  final String? menu;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'title': title,
    'body': body,
    if (kind == PostKind.place) ...{'sido': sido, 'area': area, 'menu': menu},
  };
}

/// 신고받은 글이나 댓글 (운영자 화면)
class ReportedItem {
  const ReportedItem({
    required this.postId,
    required this.author,
    required this.title,
    required this.body,
    required this.reasons,
    required this.hidden,
    this.commentId,
  });

  factory ReportedItem.fromJson(Map<String, dynamic> j) => ReportedItem(
    postId: (j['post_id'] as num).toInt(),
    commentId: (j['comment_id'] as num?)?.toInt(),
    author: j['author'] as String,
    title: j['title'] as String,
    body: j['body'] as String,
    reasons: {
      for (final e in (j['reasons'] as Map<String, dynamic>).entries)
        e.key: (e.value as num).toInt(),
    },
    hidden: j['hidden'] as bool? ?? false,
  );

  final int postId;
  final int? commentId;
  final String author;
  final String title;
  final String body;
  final Map<String, int> reasons;
  final bool hidden;
}

/// 글 목록에서 지금 고른 것
class PostFilter {
  const PostFilter({this.kind, this.sido, this.query = '', this.mine = false});

  /// null이면 모든 글
  final PostKind? kind;

  /// 동네 맛집의 지역. null이면 전국
  final String? sido;
  final String query;
  final bool mine;
}
