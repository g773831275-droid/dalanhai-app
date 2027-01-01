/// v2.7 P0 云端港口流 DTO（对接 /api/post/* 全套接口）
///
/// 后端约定（详见 ../grandblue-server/部署文档.md §18）：
///   - postId 为自增整数（非 UUID）
///   - 附件只返回 OSS 对象 key（coverKey/coverKeys/avatar），
///     渲染统一走 POST /api/media/sign 换 900s 时效 URL（防爬红线）
///   - 审核不通过/被拉黑作者的资源对外一律 404（不区分原因）
library;

import 'dart:convert';

/// 岛屿筛选 key（后端枚举）↔ 本地 Island.id（拼音）映射
const Map<String, String> kCloudIslandKeys = <String, String>{
  'qingxin': 'clear-mind', // 清心岛
  'jieyan': 'quit-smoke', // 戒烟岛
  'jianshen': 'fitness', // 健身岛
  'zaoshui': 'sleep', // 早睡岛（后端 FLASH_ISLAND_IDS 白名单 key，DB 实锤）
};

/// 后端 island key → 本地 Island.id（详情页显示岛名用）
String? cloudIslandToLocal(String? key) {
  if (key == null || key.isEmpty) return null;
  for (final e in kCloudIslandKeys.entries) {
    if (e.value == key) return e.key;
  }
  return null;
}

/// 作者信息（瀑布流/详情/评论通用）
class CloudAuthor {
  const CloudAuthor({
    required this.uid,
    required this.nickname,
    this.avatar,
    this.closed = false,
  });

  factory CloudAuthor.fromJson(Map<String, dynamic> j) => CloudAuthor(
        uid: (j['uid'] as num).toInt(),
        nickname: (j['nickname'] as String?) ?? '',
        avatar: j['avatar'] as String?,
        closed: (j['closed'] as bool?) ?? false,
      );

  final int uid;
  final String nickname;

  /// 头像 OSS 对象 key（null=未设置；渲染走 media/sign keys）
  final String? avatar;

  /// v2.9.11 账号注销：已注销作者（点击头像/昵称不跳转主页，AGENTS.md §12.1.3）
  final bool closed;

  /// 展示名：昵称优先，未设置回退「船长+编号」（后端只回 id，前缀由前端拼接）
  String get displayName => nickname.isNotEmpty ? nickname : '船长$uid';
}

/// 帖子条目（瀑布流列表项与帖子详情同构，后端 postToFeedJSON）
class CloudPost {
  const CloudPost({
    required this.postId,
    required this.type,
    required this.content,
    required this.author,
    required this.coverKeys,
    required this.tags,
    required this.likeCount,
    required this.liked,
    required this.commentCount,
    required this.createdAt,
    this.coverKey,
    this.island,
    this.isTop = false,
    this.favorited = false,
    this.favoriteCount = 0,
  });

  factory CloudPost.fromJson(Map<String, dynamic> j) => CloudPost(
        postId: (j['postId'] as num).toInt(),
        type: (j['type'] as String?) ?? 'text',
        content: (j['content'] as String?) ?? '',
        author: CloudAuthor.fromJson((j['author'] as Map<String, dynamic>?) ?? const {}),
        coverKey: j['coverKey'] as String?,
        coverKeys: ((j['coverKeys'] as List<dynamic>?) ?? const []).cast<String>(),
        island: j['island'] as String?,
        tags: ((j['tags'] as List<dynamic>?) ?? const []).cast<String>(),
        likeCount: (j['likeCount'] as num?)?.toInt() ?? 0,
        liked: (j['liked'] as bool?) ?? false,
        commentCount: (j['commentCount'] as num?)?.toInt() ?? 0,
        createdAt: (j['createdAt'] as String?) ?? '',
        isTop: (j['isTop'] as bool?) ?? false,
        // v2.9.20 帖子收藏（后端 isFavorited；旧服务端无此字段 → false 兜底）
        favorited: (j['isFavorited'] as bool?) ?? false,
        favoriteCount: (j['favoriteCount'] as num?)?.toInt() ?? 0,
      );

  final int postId;
  final String type; // text | image | video

  /// 首图 key（=coverKeys.first，向后兼容单图字段）
  final String? coverKey;
  final List<String> coverKeys;
  final String content;
  final CloudAuthor author;
  final String? island; // fitness / quit-smoke / sleep / clear-mind
  final List<String> tags; // 无 # 前缀（展示时自行拼 #）
  final int likeCount;
  final bool liked;
  final int commentCount;
  final String createdAt;

  /// v2.9.8：主页日志置顶（仅影响 /api/user/:uid/posts 列表排序，港口流不受影响）
  final bool isTop;

  /// v2.9.20：当前用户是否已收藏（后端 isFavorited；独立于点赞）
  final bool favorited;

  /// v2.9.20：收藏总数（详情页星标右侧计数，与点赞同款展示）
  final int favoriteCount;

  /// 乐观更新用（置顶即时回显；likeCount/liked 供主页列表点赞乐观切换/对账；
  /// favorited/favoriteCount 供详情页收藏星乐观切换）
  CloudPost copyWith(
          {bool? isTop,
          int? likeCount,
          bool? liked,
          bool? favorited,
          int? favoriteCount}) =>
      CloudPost(
        postId: postId,
        type: type,
        content: content,
        author: author,
        coverKey: coverKey,
        coverKeys: coverKeys,
        island: island,
        tags: tags,
        likeCount: likeCount ?? this.likeCount,
        liked: liked ?? this.liked,
        commentCount: commentCount,
        createdAt: createdAt,
        isTop: isTop ?? this.isTop,
        favorited: favorited ?? this.favorited,
        favoriteCount: favoriteCount ?? this.favoriteCount,
      );
}

/// 分页通用结构
class PagedPosts {
  const PagedPosts({required this.total, required this.page, required this.list});

  factory PagedPosts.fromJson(Map<String, dynamic> j) => PagedPosts(
        total: (j['total'] as num?)?.toInt() ?? 0,
        page: (j['page'] as num?)?.toInt() ?? 1,
        list: ((j['list'] as List<dynamic>?) ?? const [])
            .map((e) => CloudPost.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  final int total;
  final int page;
  final List<CloudPost> list;

  bool get hasMore => list.isNotEmpty && list.length < total;
}

/// 评论/子评论（v2.9.7 评论系统 v2，一级与子评论同构）
class CloudComment {
  const CloudComment({
    required this.commentId,
    required this.author,
    required this.content,
    required this.createdAt,
    this.likeCount = 0,
    this.liked = false,
    this.replyCount = 0,
    this.rootCommentId,
    this.replyToCommentId,
    this.replyToNickname,
    this.replyToUid,
    this.isPostAuthor = false,
    this.atUserIds = const [],
  });

  factory CloudComment.fromJson(Map<String, dynamic> j) => CloudComment(
        commentId: (j['commentId'] as num).toInt(),
        author: CloudAuthor.fromJson((j['author'] as Map<String, dynamic>?) ?? const {}),
        content: (j['content'] as String?) ?? '',
        createdAt: (j['createdAt'] as String?) ?? '',
        likeCount: (j['likeCount'] as num?)?.toInt() ?? 0,
        liked: (j['liked'] as bool?) ?? false,
        replyCount: (j['replyCount'] as num?)?.toInt() ?? 0,
        rootCommentId: (j['rootCommentId'] as num?)?.toInt(),
        replyToCommentId: (j['replyToCommentId'] as num?)?.toInt(),
        replyToNickname: j['replyToNickname'] as String?,
        replyToUid: (j['replyToUid'] as num?)?.toInt(),
        isPostAuthor: (j['isPostAuthor'] as bool?) ?? false,
        atUserIds: ((j['atUserIds'] as List<dynamic>?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
      );

  final int commentId;
  final CloudAuthor author;
  final String content;
  final String createdAt;

  /// 点赞数 / 我是否已点赞（评论与子评论通用）
  final int likeCount;
  final bool liked;

  /// 一级评论：直属子评论总数；子评论恒 0
  final int replyCount;

  /// 子评论：所属一级评论 id；一级评论为 null
  final int? rootCommentId;

  /// 子评论：被回复的评论 id（回复一级评论时 = 一级评论 id）
  final int? replyToCommentId;

  /// 场景B（回复的是另一条子评论）▶ 后 @昵称；场景A 为 null
  final String? replyToNickname;

  /// 场景B：被回复人 uid（头部关系标签跳主页用）
  final int? replyToUid;

  /// 评论人是否为帖子作者（渲染【作者】轻标识）
  final bool isPostAuthor;

  /// @用户 id 列表（通知模块预埋，本期不触发通知）
  final List<int> atUserIds;

  /// 是否子评论
  bool get isReply => rootCommentId != null;

  /// 复制并覆盖部分字段（本地乐观更新用）
  CloudComment copyWith({int? likeCount, bool? liked, int? replyCount}) =>
      CloudComment(
        commentId: commentId,
        author: author,
        content: content,
        createdAt: createdAt,
        likeCount: likeCount ?? this.likeCount,
        liked: liked ?? this.liked,
        replyCount: replyCount ?? this.replyCount,
        rootCommentId: rootCommentId,
        replyToCommentId: replyToCommentId,
        replyToNickname: replyToNickname,
        replyToUid: replyToUid,
        isPostAuthor: isPostAuthor,
        atUserIds: atUserIds,
      );
}

/// @用户搜索结果（GET /api/users/search）
class CloudUserSearchItem {
  const CloudUserSearchItem({
    required this.userId,
    required this.nickname,
    this.avatar,
    this.closed = false,
  });

  factory CloudUserSearchItem.fromJson(Map<String, dynamic> j) => CloudUserSearchItem(
        userId: (j['userId'] as num).toInt(),
        nickname: (j['nickname'] as String?) ?? '',
        avatar: j['avatar'] as String?,
        closed: (j['closed'] as bool?) ?? false,
      );

  final int userId;
  final String nickname;
  final String? avatar;

  /// v2.9.11 账号注销：已注销用户（@提及点击命中时静默不跳转，AGENTS.md §12.1.4）
  final bool closed;

  String get displayName => nickname.isNotEmpty ? nickname : '船长$userId';
}

/// 船员搜索结果（GET /api/crew/search，搜索 v1）：回执只含 userId/nickname/avatar，
/// v1 不下发 Lv/粉丝数；visible= nickname 非空（服务端已排除 NULL 昵称，防御兜底）
class CloudCrewItem {
  const CloudCrewItem({
    required this.userId,
    required this.nickname,
    this.avatar,
  });

  factory CloudCrewItem.fromJson(Map<String, dynamic> j) => CloudCrewItem(
        userId: (j['userId'] as num).toInt(),
        nickname: (j['nickname'] as String?) ?? '',
        avatar: j['avatar'] as String?,
      );

  final int userId;
  final String nickname;
  final String? avatar;

  String get displayName => nickname.isNotEmpty ? nickname : '船长$userId';
}

/// 船员搜索分页（结构与 PagedPosts 同口径：total/page/size/list，服务端回执）
class PagedCrew {
  const PagedCrew({
    required this.total,
    required this.page,
    required this.size,
    required this.list,
  });

  factory PagedCrew.fromJson(Map<String, dynamic> j) => PagedCrew(
        total: (j['total'] as num?)?.toInt() ?? 0,
        page: (j['page'] as num?)?.toInt() ?? 1,
        size: (j['size'] as num?)?.toInt() ?? 10,
        list: ((j['list'] as List<dynamic>?) ?? const [])
            .map((e) => CloudCrewItem.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  final int total;
  final int page;
  final int size;
  final List<CloudCrewItem> list;
}

class PagedComments {
  const PagedComments({
    required this.total,
    required this.page,
    required this.size,
    required this.list,
  });

  factory PagedComments.fromJson(Map<String, dynamic> j) => PagedComments(
        total: (j['total'] as num?)?.toInt() ?? 0,
        page: (j['page'] as num?)?.toInt() ?? 1,
        // 服务端 pageParams 钳制后的实际页大小（响应回执，非客户端请求值）
        size: (j['size'] as num?)?.toInt() ?? 10,
        list: ((j['list'] as List<dynamic>?) ?? const [])
            .map((e) => CloudComment.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  final int total;
  final int page;
  final int size;
  final List<CloudComment> list;

  /// 2026-12-22 分页风暴修复：旧的 `list.length < total` 在末页不满页时
  /// 恒为 true（末页 4 条 < 44）→ 调用方反复拉最后一页永不到底。
  /// 新口径：满页才可能还有下一页，且翻页进度未越过 total——
  /// 末页不满立即到底；total 恰好整页时由空页兜底（list.isEmpty → 到底）。
  bool get hasMore => list.length >= size && (page * size) < total;
}

/// 点赞切换返回（POST /api/post/:postId/like）
class LikeResult {
  const LikeResult({required this.likeCount, required this.liked});

  factory LikeResult.fromJson(Map<String, dynamic> j) => LikeResult(
        likeCount: (j['likeCount'] as num?)?.toInt() ?? 0,
        liked: (j['liked'] as bool?) ?? false,
      );

  final int likeCount;
  final bool liked;
}

/// 收藏切换返回（POST /api/post/favorite · /api/post/unfavorite）
class FavoriteResult {
  const FavoriteResult({
    required this.postId,
    required this.favorited,
    required this.favoriteCount,
  });

  factory FavoriteResult.fromJson(Map<String, dynamic> j) => FavoriteResult(
        postId: (j['postId'] as num?)?.toInt() ?? 0,
        favorited: (j['favorited'] as bool?) ?? false,
        favoriteCount: (j['favoriteCount'] as num?)?.toInt() ?? 0,
      );

  final int postId;
  final bool favorited;
  final int favoriteCount;
}

/// 热门标签条目（GET /api/tag/list）
class TagStat {
  const TagStat({required this.tag, required this.count});

  factory TagStat.fromJson(Map<String, dynamic> j) => TagStat(
        tag: (j['tag'] as String?) ?? '',
        count: (j['count'] as num?)?.toInt() ?? 0,
      );

  final String tag;
  final int count;
}

/// 举报提交返回（POST /api/report）
class ReportResult {
  const ReportResult({required this.reportId, this.duplicated = false});

  factory ReportResult.fromJson(Map<String, dynamic> j) => ReportResult(
        reportId: (j['reportId'] as num?)?.toInt() ?? 0,
        duplicated: (j['duplicated'] as bool?) ?? false,
      );

  final int reportId;

  /// true = 24h 内已对同一目标举报过（后端去重，未新建记录）
  final bool duplicated;
}

/// 登录用户档案（登录/注册/me 接口的 user 对象）
class AuthUser {
  const AuthUser({
    required this.id,
    required this.username,
    this.nickname,
    this.avatar,
    this.isFounder = false,
    this.isVideoWhitelist = false,
  });

  factory AuthUser.fromJson(Map<String, dynamic> j) => AuthUser(
        id: (j['id'] as num).toInt(),
        username: (j['username'] as String?) ?? '',
        nickname: j['nickname'] as String?,
        avatar: j['avatar'] as String?,
        isFounder: (j['isFounder'] as bool?) ?? false,
        isVideoWhitelist: (j['isVideoWhitelist'] as bool?) ?? false,
      );

  final int id;
  final String username; // 登录账号（手机号/邮箱）

  /// 昵称（未设置时 null，客户端可回退脱敏账号或引导设置）
  final String? nickname;
  final String? avatar; // 头像 OSS key（渲染走 media/sign keys）
  final bool isFounder;
  final bool isVideoWhitelist;

  /// 展示名（固化规则，前缀仅此一处）：昵称去首尾空格后非空 → 原始昵称；
  /// null / 全空白 → 「船长+id」。后端绝不拼接前缀。
  String get displayName {
    final n = nickname;
    if (n != null && n.trim().isNotEmpty) return n;
    return '船长$id';
  }
}

/// 登录/注册成功返回（POST /api/login/sms 等鉴权接口）
class LoginResult {
  const LoginResult({required this.token, required this.refreshToken, required this.user});

  factory LoginResult.fromJson(Map<String, dynamic> j) => LoginResult(
        token: (j['token'] as String?) ?? '',
        refreshToken: (j['refreshToken'] as String?) ?? '',
        user: AuthUser.fromJson((j['user'] as Map<String, dynamic>?) ?? const {}),
      );

  /// AccessToken（7 天，接口鉴权）
  final String token;

  /// RefreshToken（30 天滑动续期）
  final String refreshToken;
  final AuthUser user;
}

// ════════════════════════════════════════════════════════════
// 第一轮前后端联调（Flash 后端，统一 code=200 成功）
// 文档：游客浏览岛屿 → 打卡触发登录弹窗 → 短信登录 → 云端打卡 → 船长页 → 登出
// ════════════════════════════════════════════════════════════

/// 打卡接口的 islandId 映射（全部岛屿统一云端打卡）
/// 后端白名单：sleep / fitness / quit-smoke / clear-mind（早睡岛固定 sleep）
const Map<String, String> kCloudCheckinIslandKeys = <String, String>{
  'zaoshui': 'sleep', // 早睡岛
  'jianshen': 'fitness', // 健身岛
  'jieyan': 'quit-smoke', // 戒烟岛
  'qingxin': 'clear-mind', // 清心岛
};

/// 云端船长档案（POST /api/login/sms / GET /api/user/me 的 captain 对象）
class CloudCaptain {
  const CloudCaptain({
    required this.id,
    required this.phone,
    this.nickname = '',
    this.avatar = '',
    this.createdAt = '',
    this.bio,
    this.sailLevel,
  });

  factory CloudCaptain.fromJson(Map<String, dynamic> j) => CloudCaptain(
        id: (j['id'] as num?)?.toInt() ?? 0,
        phone: (j['phone'] as String?) ?? '',
        nickname: (j['nickname'] as String?) ?? '',
        avatar: (j['avatar'] as String?) ?? '',
        createdAt: (j['createdAt'] as String?) ?? '',
        bio: j['bio'] as String?,
        sailLevel: j['sailLevel'] as String?,
      );

  final int id;
  final String phone;
  final String nickname;
  final String avatar;
  final String createdAt;

  /// v2.9.6：个人简介 + 航级文本（buildProfile 已下发）
  final String? bio;
  final String? sailLevel;

  /// 展示名（固化规则）：昵称 trim 后非空 → 原始昵称；null/全空白 → 「船长+编号」
  String get displayName => nickname.trim().isNotEmpty ? nickname : '船长$id';
}

/// 岛屿打卡数据（GET /api/user/island/:islandId 出参）
class IslandCheckinData {
  const IslandCheckinData({
    required this.islandId,
    required this.continueDays,
    required this.remainDays,
    required this.isConquer,
    required this.checkinDateList,
    required this.todayChecked,
    this.today,
    this.maxStreakDays,
    this.totalDays,
  });

  factory IslandCheckinData.fromJson(Map<String, dynamic> j) => IslandCheckinData(
        islandId: (j['islandId'] as String?) ?? '',
        continueDays: (j['continueDays'] as num?)?.toInt() ?? 0,
        remainDays: (j['remainDays'] as num?)?.toInt() ?? 21,
        isConquer: (j['isConquer'] as bool?) ?? false,
        checkinDateList:
            ((j['checkinDateList'] as List<dynamic>?) ?? const []).cast<String>(),
        todayChecked: (j['todayChecked'] as bool?) ?? false,
        // v2.9.3：服务端"今天"（Asia/Shanghai）—— 日历窗口/选中格唯一时间来源
        today: j['today'] as String?,
        // v2.9.3：历史最长连续（后端计算下发，前端不再自算）
        maxStreakDays: (j['maxStreakDays'] as num?)?.toInt(),
        // v2.9.6 修复统计断层：全历史去重打卡总天数（后端 total，非 21 天窗口）
        totalDays: (j['total'] as num?)?.toInt(),
      );

  final String islandId;

  /// 连续打卡天数（后端计算，前端只展示）
  final int continueDays;

  /// 距离 21 天征服还差几天
  final int remainDays;
  final bool isConquer;

  /// 最近 21 天打卡日期 yyyy-MM-dd（渲染日历）
  final List<String> checkinDateList;

  /// 今日是否已打卡（控制按钮置灰）
  final bool todayChecked;

  /// 服务端"今天"（Asia/Shanghai，YYYY-MM-DD）—— 日历窗口/选中格唯一时间来源
  final String? today;

  /// 历史最长连续（后端计算下发）
  final int? maxStreakDays;

  /// v2.9.6：全历史去重打卡总天数（后端 total；与船长页统计同口径）
  final int? totalDays;
}

/// 云端打卡提交返回（POST /api/user/island/:islandId/checkin）
class CloudCheckinResult {
  const CloudCheckinResult({
    required this.continueDays,
    required this.remainDays,
    required this.isConquer,
    required this.checkinDateList,
    this.today,
    this.maxStreakDays,
    this.totalDays,
  });

  factory CloudCheckinResult.fromJson(Map<String, dynamic> j) => CloudCheckinResult(
        continueDays: (j['continueDays'] as num?)?.toInt() ?? 0,
        remainDays: (j['remainDays'] as num?)?.toInt() ?? 0,
        isConquer: (j['isConquer'] as bool?) ?? false,
        // v2.9.3：打卡成功后以后端返回为准（完整 21 天列表 + 服务端今天）
        checkinDateList:
            ((j['checkinDateList'] as List<dynamic>?) ?? const []).cast<String>(),
        today: j['today'] as String?,
        // v2.9.3：历史最长连续（后端计算下发）
        maxStreakDays: (j['maxStreakDays'] as num?)?.toInt(),
        // v2.9.6 修复统计断层：全历史去重打卡总天数（后端 total，非 21 天窗口）
        totalDays: (j['total'] as num?)?.toInt(),
      );

  final int continueDays;
  final int remainDays;
  final bool isConquer;
  final List<String> checkinDateList;
  final String? today; // 服务端"今天"（Asia/Shanghai）

  /// 历史最长连续（后端计算下发）
  final int? maxStreakDays;

  /// v2.9.6：全历史去重打卡总天数（后端 total；与船长页统计同口径）
  final int? totalDays;
}

// ════════════════════════════════════════════════════════════
// v2.9.6 社交关系与个人主页 DTO（关注/粉丝/黑名单/航级占位）
// ════════════════════════════════════════════════════════════

/// 他人主页/自身公开预览（GET /api/user/:uid/profile 出参）
class CloudUserProfile {
  const CloudUserProfile({
    required this.uid,
    this.nickname,
    this.avatar,
    this.bio,
    this.sailLevel,
    this.showSailLevelTag = false,
    this.isSelf = false,
    this.closed = false,
    this.following = false,
    required this.stats,
    this.certificates = const [],
  });

  factory CloudUserProfile.fromJson(Map<String, dynamic> j) => CloudUserProfile(
        uid: (j['uid'] as num).toInt(),
        nickname: j['nickname'] as String?,
        avatar: j['avatar'] as String?,
        bio: j['bio'] as String?,
        sailLevel: j['sailLevel'] as String?,
        showSailLevelTag: (j['showSailLevelTag'] as bool?) ?? false,
        isSelf: (j['isSelf'] as bool?) ?? false,
        closed: (j['closed'] as bool?) ?? false,
        following: (j['following'] as bool?) ?? false,
        stats: CloudProfileStats.fromJson(
            (j['stats'] as Map<String, dynamic>?) ?? const {}),
        certificates: ((j['certificates'] as List<dynamic>?) ?? const [])
            .map((e) => CloudCertificate.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  final int uid;
  final String? nickname;
  final String? avatar; // OSS key（渲染走 media/sign）
  final String? bio;
  final String? sailLevel;

  /// 后台开关 && sail_level 非空 —— false 时前端完全不渲染标签（无空白占位）
  final bool showSailLevelTag;
  final bool isSelf;

  /// v2.9.11 账号注销：closed 用户（主页显示【已注销用户】占位，隐藏关注/发消息操作行）
  final bool closed;
  final bool following;
  final CloudProfileStats stats;

  /// 粉丝数本地乐观 ±1（关注/取关即时反馈用；其余字段原样拷贝）
  CloudUserProfile withFollowers(int followers) => CloudUserProfile(
        uid: uid,
        nickname: nickname,
        avatar: avatar,
        bio: bio,
        sailLevel: sailLevel,
        showSailLevelTag: showSailLevelTag,
        isSelf: isSelf,
        closed: closed,
        following: following,
        stats: CloudProfileStats(
          posts: stats.posts,
          following: stats.following,
          followers: followers,
          totalCheckins: stats.totalCheckins,
          maxStreak: stats.maxStreak,
          likesReceived: stats.likesReceived,
        ),
        certificates: certificates,
      );
  final List<CloudCertificate> certificates;

  /// 展示名（与 CloudAuthor 同口径）：昵称优先 → 船长{id}
  String get displayName =>
      (nickname != null && nickname!.trim().isNotEmpty) ? nickname! : '船长$uid';
}

/// 主页统计栏（两行五项）
class CloudProfileStats {
  const CloudProfileStats({
    this.posts = 0,
    this.following = 0,
    this.followers = 0,
    this.totalCheckins = 0,
    this.maxStreak = 0,
    this.likesReceived = 0,
  });

  factory CloudProfileStats.fromJson(Map<String, dynamic> j) => CloudProfileStats(
        posts: (j['posts'] as num?)?.toInt() ?? 0,
        following: (j['following'] as num?)?.toInt() ?? 0,
        followers: (j['followers'] as num?)?.toInt() ?? 0,
        totalCheckins: (j['totalCheckins'] as num?)?.toInt() ?? 0,
        maxStreak: (j['maxStreak'] as num?)?.toInt() ?? 0,
        // v2.9.20 历史累计获赞：旧版本接口无此字段 → ?? 0 兜底，不崩溃
        likesReceived: (j['likesReceived'] as num?)?.toInt() ?? 0,
      );

  final int posts; // 航海日志数
  final int following;
  final int followers;
  final int totalCheckins; // 累计打卡
  final int maxStreak; // 最长连续登岛
  final int likesReceived; // 日志获赞（历史累计；原始整数，展示层统一 formatCompactCount）
}

/// 征服证书（后端按打卡数据计算：单岛最长连续 ≥21 天）
/// island 为后端枚举（sleep/fitness/quit-smoke/clear-mind），渲染前转本地 id
class CloudCertificate {
  const CloudCertificate({required this.island, required this.date});

  factory CloudCertificate.fromJson(Map<String, dynamic> j) => CloudCertificate(
        island: (j['island'] as String?) ?? '',
        date: (j['date'] as String?) ?? '',
      );

  final String island;
  final String date;
}

/// 关注/粉丝/黑名单列表条目（分页）
class CloudUserEntry {
  const CloudUserEntry({
    required this.uid,
    this.nickname,
    this.avatar,
    this.isMyFollow = false,
    this.isFollowMe = false,
  });

  factory CloudUserEntry.fromJson(Map<String, dynamic> j) => CloudUserEntry(
        uid: (j['uid'] as num).toInt(),
        nickname: j['nickname'] as String?,
        avatar: j['avatar'] as String?,
        // isMyFollow=我是否关注对方（兼容旧字段 followedByViewer）；isFollowMe=对方是否关注我
        isMyFollow: (j['isMyFollow'] as bool?) ??
            (j['followedByViewer'] as bool?) ??
            false,
        isFollowMe: (j['isFollowMe'] as bool?) ?? false,
      );

  final int uid;
  final String? nickname;
  final String? avatar;
  final bool isMyFollow; // 我关注了 TA
  final bool isFollowMe; // TA 关注了我

  String get displayName =>
      (nickname != null && nickname!.trim().isNotEmpty) ? nickname! : '船长$uid';
}

/// 用户列表分页（粉丝/关注/黑名单通用）
class PagedUsers {
  const PagedUsers({required this.total, required this.page, required this.list});

  factory PagedUsers.fromJson(Map<String, dynamic> j) => PagedUsers(
        total: (j['total'] as num?)?.toInt() ?? 0,
        page: (j['page'] as num?)?.toInt() ?? 1,
        list: ((j['list'] as List<dynamic>?) ?? const [])
            .map((e) => CloudUserEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  final int total;
  final int page;
  final List<CloudUserEntry> list;

  bool get hasMore => list.isNotEmpty && list.length < total;
}

/// 关注 toggle 返回（POST /api/user/follow）
class FollowResult {
  const FollowResult({required this.targetUid, required this.following});

  factory FollowResult.fromJson(Map<String, dynamic> j) => FollowResult(
        targetUid: (j['targetUid'] as num?)?.toInt() ?? 0,
        following: (j['following'] as bool?) ?? false,
      );

  final int targetUid;
  final bool following;
}

/// 关注状态查询（GET /api/user/follow-status）
class FollowStatus {
  const FollowStatus({
    required this.targetUid,
    this.following = false,
    this.followedBy = false,
  });

  factory FollowStatus.fromJson(Map<String, dynamic> j) => FollowStatus(
        targetUid: (j['targetUid'] as num?)?.toInt() ?? 0,
        following: (j['following'] as bool?) ?? false,
        followedBy: (j['followedBy'] as bool?) ?? false,
      );

  final int targetUid;
  final bool following; // 我关注了 TA
  final bool followedBy; // TA 关注了我
}

/// 后端证书岛屿枚举 → 本地 Island.id（cloudCertIslandToLocal）
/// 复用 kCloudCheckinIslandKeys 的映射方向：后端 sleep/fitness/quit-smoke/clear-mind
String? cloudCertIslandToLocal(String? key) {
  if (key == null || key.isEmpty) return null;
  for (final e in kCloudCheckinIslandKeys.entries) {
    if (e.value == key) return e.key;
  }
  return null;
}

// ════════════════════════════════════════════════════════════
// v2.9.9 消息中心（4 类互动通知 + 私信）
// ════════════════════════════════════════════════════════════

/// 消息分类未读数（GET /api/user/notifications/unread）
class CloudUnreadCounts {
  const CloudUnreadCounts({
    this.likePost = 0,
    this.likeComment = 0,
    this.reply = 0,
    this.mention = 0,
    this.comment = 0,
  });

  factory CloudUnreadCounts.fromJson(Map<String, dynamic> j) => CloudUnreadCounts(
        likePost: (j['like_post'] as num?)?.toInt() ?? 0,
        likeComment: (j['like_comment'] as num?)?.toInt() ?? 0,
        reply: (j['reply'] as num?)?.toInt() ?? 0,
        mention: (j['mention'] as num?)?.toInt() ?? 0,
        comment: (j['comment'] as num?)?.toInt() ?? 0,
      );

  final int likePost;
  final int likeComment;
  final int reply;
  final int mention;
  final int comment; // v2.9.19 收到评论（他人直接评论我的帖子）

  int get dm => 0; // 私信未读在会话列表接口聚合，入口栏单独取
}

/// 互动通知平铺条目（GET /api/user/notifications）
class CloudNotification {
  const CloudNotification({
    required this.id,
    required this.type,
    required this.actorId,
    this.actorNickname,
    this.actorAvatar,
    this.postId,
    this.commentId,
    this.postExcerpt,
    required this.read,
    required this.createdAt,
  });

  factory CloudNotification.fromJson(Map<String, dynamic> j) => CloudNotification(
        id: (j['id'] as num).toInt(),
        type: (j['type'] as String?) ?? '',
        actorId: (j['actorId'] as num?)?.toInt() ?? 0,
        actorNickname: j['actorNickname'] as String?,
        actorAvatar: j['actorAvatar'] as String?,
        postId: (j['postId'] as num?)?.toInt(),
        commentId: (j['commentId'] as num?)?.toInt(),
        postExcerpt: j['postExcerpt'] as String?,
        read: (j['read'] as bool?) ?? false,
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
      );

  final int id;
  final String type; // like_post / like_comment / reply / mention
  final int actorId;
  final String? actorNickname;
  final String? actorAvatar;
  final int? postId;
  final int? commentId;
  final String? postExcerpt;
  final bool read;
  final int createdAt;

  /// v2.9.14 SWR 快照落盘 / 已读回写（内存与快照同步 read 状态）
  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'type': type,
        'actorId': actorId,
        'actorNickname': actorNickname,
        'actorAvatar': actorAvatar,
        'postId': postId,
        'commentId': commentId,
        'postExcerpt': postExcerpt,
        'read': read,
        'createdAt': createdAt,
      };

  CloudNotification withRead(bool value) => CloudNotification(
        id: id,
        type: type,
        actorId: actorId,
        actorNickname: actorNickname,
        actorAvatar: actorAvatar,
        postId: postId,
        commentId: commentId,
        postExcerpt: postExcerpt,
        read: value,
        createdAt: createdAt,
      );
}

/// 私信会话条目（GET /api/user/dm/conversations）
class CloudConversation {
  const CloudConversation({
    required this.peerId,
    this.peerNickname,
    this.peerAvatar,
    required this.lastContent,
    required this.lastAt,
    required this.unread,
  });

  factory CloudConversation.fromJson(Map<String, dynamic> j) => CloudConversation(
        peerId: (j['peerId'] as num).toInt(),
        peerNickname: j['peerNickname'] as String?,
        peerAvatar: j['peerAvatar'] as String?,
        lastContent: (j['lastContent'] as String?) ?? '',
        lastAt: (j['lastAt'] as num?)?.toInt() ?? 0,
        unread: (j['unread'] as num?)?.toInt() ?? 0,
      );

  final int peerId;
  final String? peerNickname;
  final String? peerAvatar;
  final String lastContent;
  final int lastAt;
  final int unread;

  /// v2.9.14 SWR 快照落盘
  Map<String, dynamic> toJson() => <String, dynamic>{
        'peerId': peerId,
        'peerNickname': peerNickname,
        'peerAvatar': peerAvatar,
        'lastContent': lastContent,
        'lastAt': lastAt,
        'unread': unread,
      };
}

/// 私信消息（GET /api/user/dm/:peerUid/messages）
class CloudDmMessage {
  const CloudDmMessage({
    required this.id,
    required this.senderId,
    required this.content,
    required this.createdAt,
    required this.mine,
    this.replyToMsgId,
    this.replyTo,
  });

  factory CloudDmMessage.fromJson(Map<String, dynamic> j) => CloudDmMessage(
        id: (j['id'] as num).toInt(),
        senderId: (j['senderId'] as num?)?.toInt() ?? 0,
        content: (j['content'] as String?) ?? '',
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
        mine: (j['mine'] as bool?) ?? false,
        // v2.9.17 私信引用回复：旧服务端/本地缓存无此字段 → 兜底 null（不渲染引用块）
        replyToMsgId: (j['replyToMsgId'] as num?)?.toInt(),
        replyTo: j['replyTo'] == null
            ? null
            : ReplyDigest.fromJson(j['replyTo'] as Map<String, dynamic>),
      );

  final int id;
  final int senderId;
  final String content;
  final int createdAt;
  final bool mine;
  // v2.9.17 私信引用回复：被引用消息 id + 服务端摘要（missing 降级「原消息已被删除」）
  final int? replyToMsgId;
  final ReplyDigest? replyTo;
}

/// v2.9.13 bug1a：全局 DM 未读聚合（GET /api/user/dm/unread）
class CloudDmUnread {
  const CloudDmUnread({required this.total, this.last});

  factory CloudDmUnread.fromJson(Map<String, dynamic> j) => CloudDmUnread(
        total: (j['total'] as num?)?.toInt() ?? 0,
        last: j['last'] == null
            ? null
            : CloudDmUnreadLast.fromJson(j['last'] as Map<String, dynamic>),
      );

  final int total;
  final CloudDmUnreadLast? last;
}

/// 最新一条未读（本地通知展示用）
class CloudDmUnreadLast {
  const CloudDmUnreadLast({
    required this.peerId,
    this.peerNickname,
    required this.content,
    required this.msgId,
  });

  factory CloudDmUnreadLast.fromJson(Map<String, dynamic> j) => CloudDmUnreadLast(
        peerId: (j['peerId'] as num?)?.toInt() ?? 0,
        peerNickname: j['peerNickname'] as String?,
        content: (j['content'] as String?) ?? '',
        msgId: (j['msgId'] as num?)?.toInt() ?? 0,
      );

  final int peerId;
  final String? peerNickname;
  final String content;
  final int msgId;
}

/// 会话消息分页结果（v2.9.13 bug1b：hasMore 标记是否还有更早历史）
class CloudDmMessagePage {
  const CloudDmMessagePage({required this.list, required this.hasMore});

  factory CloudDmMessagePage.fromJson(Map<String, dynamic> j) => CloudDmMessagePage(
        list: ((j['list'] as List<dynamic>?) ?? const [])
            .map((e) => CloudDmMessage.fromJson(e as Map<String, dynamic>))
            .toList(),
        hasMore: (j['hasMore'] as bool?) ?? false,
      );

  final List<CloudDmMessage> list;
  final bool hasMore;
}

// ════════════════════════════════════════════════════════════
// v2.9.10 群聊（6 个固定内置群，island / tavern）
// ════════════════════════════════════════════════════════════

/// 群列表条目（GET /api/group/list）
class CloudGroupEntry {
  const CloudGroupEntry({
    required this.groupId,
    required this.groupName,
    required this.groupType,
    required this.tags,
    required this.avatar,
    required this.memberCount,
    required this.lastContent,
    this.lastAt,
    required this.unread,
  });

  factory CloudGroupEntry.fromJson(Map<String, dynamic> j) => CloudGroupEntry(
        groupId: (j['groupId'] as String?) ?? '',
        groupName: (j['groupName'] as String?) ?? '',
        groupType: (j['groupType'] as String?) ?? 'island',
        tags: (j['tags'] as String?) ?? '',
        avatar: (j['avatar'] as String?) ?? '',
        memberCount: (j['memberCount'] as num?)?.toInt() ?? 0,
        lastContent: (j['lastContent'] as String?) ?? '',
        lastAt: (j['lastAt'] as num?)?.toInt(),
        unread: (j['unread'] as num?)?.toInt() ?? 0,
      );

  final String groupId;
  final String groupName;
  final String groupType; // island / tavern
  final String tags;
  final String avatar; // emoji
  final int memberCount;
  final String lastContent;
  final int? lastAt;
  final int unread;

  /// v3.x 角标轮询专用：仅替换未读数（预览文案/时间/成员数原样保留——
  /// 轮询只更红点不动列表，社群摘要只在进入页面与下拉刷新时更新）
  CloudGroupEntry withUnread(int newUnread) => CloudGroupEntry(
        groupId: groupId,
        groupName: groupName,
        groupType: groupType,
        tags: tags,
        avatar: avatar,
        memberCount: memberCount,
        lastContent: lastContent,
        lastAt: lastAt,
        unread: newUnread,
      );
}

/// 闹市角标聚合（GET /api/user/badge，v3.x）
/// 5 类通知未读 + 私信未读总数 + 各群未读；供 30~60s 低频轮询一次拉全。
class CloudBadgeSummary {
  const CloudBadgeSummary({
    required this.likePost,
    required this.likeComment,
    required this.reply,
    required this.mention,
    required this.comment,
    required this.dmTotal,
    required this.groupUnread,
  });

  factory CloudBadgeSummary.fromJson(Map<String, dynamic> j) => CloudBadgeSummary(
        likePost: (j['like_post'] as num?)?.toInt() ?? 0,
        likeComment: (j['like_comment'] as num?)?.toInt() ?? 0,
        reply: (j['reply'] as num?)?.toInt() ?? 0,
        mention: (j['mention'] as num?)?.toInt() ?? 0,
        comment: (j['comment'] as num?)?.toInt() ?? 0,
        dmTotal: (j['dmTotal'] as num?)?.toInt() ?? 0,
        groupUnread: (j['groups'] as Map<String, dynamic>?)?.map(
              (k, v) => MapEntry(k, (v as num?)?.toInt() ?? 0),
            ) ??
            const <String, int>{},
      );

  final int likePost;
  final int likeComment;
  final int reply;
  final int mention;
  final int comment;
  final int dmTotal;
  final Map<String, int> groupUnread;
}

/// badge v2 新版面板聚合（GET /api/v2/badge，2027-01-01 上线）
/// 5 大类：赞与收藏（likePost+likeComment+favoriteNew）/ 新增关注 / 评论回复
/// （reply+comment 合并）/ 转发与@（mention+forward）/ 私信 dmTotal。
/// watermarks = 收藏/关注水位回显（服务端当前 max created_at，客户端拉取后
/// 原样 POST /api/v2/badge/watermark 回报即已读，账号维度；无事件回退 1970）。
class CloudBadgeV2 {
  const CloudBadgeV2({
    required this.likePost,
    required this.likeComment,
    required this.favoriteNew,
    required this.newFollowers,
    required this.replies,
    required this.forwardsAndMentions,
    required this.dmTotal,
    required this.watermarkFavorite,
    required this.watermarkFollow,
  });

  factory CloudBadgeV2.fromJson(Map<String, dynamic> j) {
    final likes = (j['likesAndFavorites'] as Map<String, dynamic>?) ?? const {};
    final wm = (j['watermarks'] as Map<String, dynamic>?) ?? const {};
    return CloudBadgeV2(
      likePost: (likes['likePost'] as num?)?.toInt() ?? 0,
      likeComment: (likes['likeComment'] as num?)?.toInt() ?? 0,
      favoriteNew: (likes['favoriteNew'] as num?)?.toInt() ?? 0,
      newFollowers: (j['newFollowers'] as num?)?.toInt() ?? 0,
      replies: (j['replies'] as num?)?.toInt() ?? 0,
      forwardsAndMentions: (j['forwardsAndMentions'] as num?)?.toInt() ?? 0,
      dmTotal: (j['dmTotal'] as num?)?.toInt() ?? 0,
      watermarkFavorite: (wm['favorite'] as String?) ?? '1970-01-01 00:00:00',
      watermarkFollow: (wm['follow'] as String?) ?? '1970-01-01 00:00:00',
    );
  }

  final int likePost;
  final int likeComment;
  final int favoriteNew;
  final int newFollowers;
  final int replies;
  final int forwardsAndMentions;
  final int dmTotal;
  final String watermarkFavorite;
  final String watermarkFollow;
}

/// 群详情（GET /api/group/:groupId/info）
class CloudGroupInfo {
  const CloudGroupInfo({
    required this.groupId,
    required this.groupName,
    required this.groupType,
    required this.tags,
    required this.avatar,
    required this.memberCount,
  });

  factory CloudGroupInfo.fromJson(Map<String, dynamic> j) => CloudGroupInfo(
        groupId: (j['groupId'] as String?) ?? '',
        groupName: (j['groupName'] as String?) ?? '',
        groupType: (j['groupType'] as String?) ?? 'island',
        tags: (j['tags'] as String?) ?? '',
        avatar: (j['avatar'] as String?) ?? '',
        memberCount: (j['memberCount'] as num?)?.toInt() ?? 0,
      );

  final String groupId;
  final String groupName;
  final String groupType;
  final String tags;
  final String avatar;
  final int memberCount;
}

/// 群消息（GET /api/group/:groupId/msg、POST 回执）
class CloudGroupMessage {
  const CloudGroupMessage({
    required this.msgId,
    required this.groupId,
    required this.senderUid,
    required this.senderName,
    this.senderAvatar,
    this.senderClosed = false,
    required this.content,
    required this.createdAt,
    this.msgType = 'text',
    this.replyToMsgId,
    this.replyTo,
    this.revokedAt,
  });

  factory CloudGroupMessage.fromJson(Map<String, dynamic> j) {
    final uid = (j['senderUid'] as num?)?.toInt() ?? 0;
    final name = (j['senderName'] as String?) ?? '';
    return CloudGroupMessage(
      msgId: (j['msgId'] as num).toInt(),
      groupId: (j['groupId'] as String?) ?? '',
      senderUid: uid,
      // v2.9.13 bug1：昵称空兜底「船长+uid」（后端已兜底，此处保底；空串也兜）
      senderName: name.trim().isNotEmpty ? name : '船长$uid',
      senderAvatar: j['senderAvatar'] as String?,
      senderClosed: (j['senderClosed'] as bool?) ?? false,
      content: (j['content'] as String?) ?? '',
      createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
      msgType: (j['msgType'] as String?) ?? 'text',
      // v2.9.16 引用/撤回协议位（阶段 2/3 启用，旧消息恒 null）
      replyToMsgId: (j['replyToMsgId'] as num?)?.toInt(),
      replyTo: j['replyTo'] == null
          ? null
          : ReplyDigest.fromJson(j['replyTo'] as Map<String, dynamic>),
      revokedAt: (j['revokedAt'] as num?)?.toInt(),
    );
  }

  final int msgId;
  final String groupId;
  final int senderUid;
  final String senderName;
  final String? senderAvatar;
  final bool senderClosed;
  final String content;
  final int createdAt;
  final String msgType; // text | image（v2.9.16）| sticker（阶段 6 留位）
  final int? replyToMsgId; // 被引用消息 id（阶段 2）
  final ReplyDigest? replyTo; // 服务端组装的引用摘要（阶段 2；本地缓存消息为 null → 前端回查）
  final int? revokedAt; // 撤回时间戳，非空即已撤回（阶段 3）

  /// image 消息 content 解析（msgType=='image' 时 content 为 JSON）。
  /// 解析失败/字段缺失返回 null → 上层渲染占位，不崩。
  GroupImagePayload? get imagePayload {
    if (msgType != 'image') return null;
    return GroupImagePayload.tryParse(content);
  }

  /// sticker 消息 content 解析（msgType=='sticker' 时 content 为 JSON）。
  GroupStickerPayload? get stickerPayload {
    if (msgType != 'sticker') return null;
    return GroupStickerPayload.tryParse(content);
  }
}

/// v2.9.22 群事件流单条事件（对标大厂 seq 对账：撤回/删除等变更的可传输载体）
class CloudGroupEvent {
  const CloudGroupEvent({
    required this.eventId,
    required this.msgId,
    required this.type,
    required this.createdAt,
  });

  factory CloudGroupEvent.fromJson(Map<String, dynamic> j) {
    return CloudGroupEvent(
      eventId: (j['eventId'] as num).toInt(),
      msgId: (j['msgId'] as num).toInt(),
      type: (j['type'] as String?) ?? 'revoke',
      createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
    );
  }

  final int eventId; // 组内事件序号（服务端 event_id，单调递增）——客户端消费游标
  final int msgId;
  final String type; // revoke | delete（delete 预留：服务端物理删除时下发）
  final int createdAt; // ms
}

/// v2.9.22 群事件流分页结果：latestEventId 恒回（游标推进目标），events 为 >游标 的增量段
class CloudGroupEventsPage {
  const CloudGroupEventsPage({
    required this.latestEventId,
    required this.events,
  });

  factory CloudGroupEventsPage.fromJson(Map<String, dynamic> j) {
    final list = (j['events'] as List<dynamic>?) ?? const [];
    return CloudGroupEventsPage(
      latestEventId: (j['latestEventId'] as num?)?.toInt() ?? 0,
      events: list
          .map((e) => CloudGroupEvent.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  final int latestEventId;
  final List<CloudGroupEvent> events;
}

/// v2.9.16 阶段6 表情消息体（服务端落库 JSON：{packageId, stickerId}，
/// 只存 ID；渲染 asset 见 sticker_manifest.stickerAssetPath）
class GroupStickerPayload {
  const GroupStickerPayload({
    required this.packageId,
    required this.stickerId,
  });

  factory GroupStickerPayload.tryParse(String raw) {
    try {
      final j = jsonDecode(raw);
      if (j is! Map<String, dynamic>) return const GroupStickerPayload(packageId: '', stickerId: '');
      return GroupStickerPayload(
        packageId: (j['packageId'] as String?) ?? '',
        stickerId: (j['stickerId'] as String?) ?? '',
      );
    } catch (_) {
      return const GroupStickerPayload(packageId: '', stickerId: '');
    }
  }

  final String packageId;
  final String stickerId;
}

/// v2.9.16 阶段2 引用回复摘要（服务端组装；missing/revoked 为降级定性）。
/// 图片过期（thumbKey 404）由客户端签名加载失败判定，服务端不预判。
class ReplyDigest {
  const ReplyDigest({
    required this.msgId,
    this.senderName = '',
    this.msgType = 'text',
    this.excerpt = '',
    this.thumbKey,
    this.w = 0,
    this.h = 0,
    this.revoked = false,
    this.missing = false,
  });

  factory ReplyDigest.fromJson(Map<String, dynamic> j) => ReplyDigest(
        msgId: (j['msgId'] as num?)?.toInt() ?? 0,
        senderName: (j['senderName'] as String?) ?? '',
        msgType: (j['msgType'] as String?) ?? 'text',
        excerpt: (j['excerpt'] as String?) ?? '',
        thumbKey: j['thumbKey'] as String?,
        w: (j['w'] as num?)?.toInt() ?? 0,
        h: (j['h'] as num?)?.toInt() ?? 0,
        revoked: (j['revoked'] as bool?) ?? false,
        missing: (j['missing'] as bool?) ?? false,
      );

  final int msgId;
  final String senderName;
  final String msgType; // text | image
  final String excerpt; // 文字摘要（前 50 字）
  final String? thumbKey; // 图片引用块缩略图 key（不拉原图）
  final int w;
  final int h;
  final bool revoked; // 原消息已撤回 → 「原消息已被撤回」
  final bool missing; // 服务端查不到 → 「原消息已被删除」
}

/// v2.9.16 群聊图片消息体（服务端落库 JSON：{key, thumbKey, w, h, branch, expired}）
class GroupImagePayload {
  const GroupImagePayload({
    required this.key,
    required this.thumbKey,
    required this.w,
    required this.h,
    this.branch = 'photo',
    this.expired = false,
    this.status, // 前端本地三态：pending=审核中 / failed=发送失败；服务端消息恒 null
    this.failReason,
  });

  factory GroupImagePayload.fromJson(Map<String, dynamic> j) {
    return GroupImagePayload(
      key: (j['key'] as String?) ?? '',
      thumbKey: (j['thumbKey'] as String?) ?? '',
      w: (j['w'] as num?)?.toInt() ?? 0,
      h: (j['h'] as num?)?.toInt() ?? 0,
      branch: (j['branch'] as String?) ?? 'photo',
      expired: (j['expired'] as bool?) ?? false,
      status: j['status'] as String?,
      failReason: j['failReason'] as String?,
    );
  }

  static GroupImagePayload? tryParse(String raw) {
    try {
      final j = jsonDecode(raw);
      return j is Map<String, dynamic> ? GroupImagePayload.fromJson(j) : null;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'thumbKey': thumbKey,
        'w': w,
        'h': h,
        'branch': branch,
        'expired': expired,
        if (status != null) 'status': status,
        if (failReason != null) 'failReason': failReason,
      };

  final String key;
  final String thumbKey;
  final int w;
  final int h;
  final String branch; // photo | screenshot（压缩分支）
  final bool expired; // OSS 7 天生命周期删除后置 true（客户端兜底，阶段 1 占位用）
  final String? status; // 本地三态扩展（pending / failed）
  final String? failReason; // 失败文案（先审后发失败态）
}

/// 大蓝海支持者徽章（GET /api/user/badge）——纯纪念装饰，不附带任何特权/权益
class CloudSupporterBadge {
  final bool has;
  final String badgeId;
  final String awardedAt;       // 后端本地时间字符串，如 "2026-11-22 00:37"
  final double totalSupported;  // 累计支持金额（元，PAID reward 单合计；仅徽章详情页本人可见展示）

  const CloudSupporterBadge({
    required this.has,
    this.badgeId = '',
    this.awardedAt = '',
    this.totalSupported = 0,
  });

  factory CloudSupporterBadge.fromJson(Map<String, dynamic> j) => CloudSupporterBadge(
        has: j['has'] == true,
        badgeId: (j['badgeId'] as String?) ?? '',
        awardedAt: (j['awardedAt'] as String?) ?? '',
        totalSupported: (j['totalSupported'] as num?)?.toDouble() ?? 0,
      );

  static const none = CloudSupporterBadge(has: false);
}
