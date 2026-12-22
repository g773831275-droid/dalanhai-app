import 'dart:async';

import 'package:flutter/material.dart';

import '../services/cloud_api.dart';
import '../services/cloud_models.dart';
import '../services/search_history.dart';
import '../services/session_store.dart';
import '../theme/colors.dart';
import '../widgets/cloud_post_card.dart';
import '../widgets/user_avatar.dart';
import 'auth_page.dart';
import 'user_profile_page.dart';

/// 独立全屏搜索页（feat(search-ui) v1，用户逐项批准口径）：
/// - 初始态：本地历史（用户主动提交才记录，上限 10/去重置顶/可清空）
///   + 人工精选词（代码常量、透明标注「编辑精选」、点击=普通搜索不写入历史）
/// - 结果态：船员横滑区（GET /api/crew/search，头像+昵称，v1 无 Lv）
///   + 日志单列（GET /api/post/search，CloudPostCard 复用，不做双列/瀑布流）
/// - 防抖 300ms（AtUserPicker 同款）→ single-flight（同词进行中不重发）
///   → 响应序号丢弃旧包（dart:http 无原生取消的既定替代）
/// - 分页：服务端回执 total/page/size，hasMore = 满页且 page*size < total；
///   禁止按列表长度推算页码（AGENTS.md §7-30）
/// - 鉴权：两端点 authRequired（游客口径冻结）→ 未登录显示引导态
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  static const int _pageSize = 20; // 服务端 pageParams 钳 ≤20，请求值即分页基准
  // 人工精选词（v1 代码常量：编译期固定=天然可审计；无动态下发）
  static const List<String> _featuredWords = <String>['航海日记', '打卡', '船长', '岛屿'];

  final TextEditingController _ctrl = TextEditingController();
  final FocusNode _focus = FocusNode();
  final ScrollController _postScroll = ScrollController();
  final ScrollController _crewScroll = ScrollController();
  Timer? _debounce;

  int _seq = 0; // 响应序号：回包序号 != 当前序号即丢弃（防旧包覆盖新结果）
  String? _inFlightQuery; // single-flight：同词请求进行中不再重发

  bool _loggedIn = false;
  List<String> _history = const <String>[];

  bool _searching = false;
  String? _errorMsg;
  String _activeQuery = '';

  List<CloudCrewItem> _crew = const <CloudCrewItem>[];
  int _crewPage = 0;
  int _crewTotal = 0;
  bool _crewLoadingMore = false;
  bool _crewReachedEnd = false;

  List<CloudPost> _posts = const <CloudPost>[];
  int _postPage = 0;
  int _postTotal = 0;
  bool _postLoadingMore = false;
  bool _postReachedEnd = false;

  @override
  void initState() {
    super.initState();
    _refreshLoginState();
    _loadHistory();
    _postScroll.addListener(_onPostScroll);
    _crewScroll.addListener(_onCrewScroll);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    _postScroll.dispose();
    _crewScroll.dispose();
    super.dispose();
  }

  void _refreshLoginState() {
    if (!mounted) return;
    setState(() => _loggedIn = SessionStore.instance.hasToken);
    if (_loggedIn) _loadHistory();
  }

  Future<void> _loadHistory() async {
    final h = await SearchHistory.load();
    if (!mounted) return;
    setState(() => _history = h);
  }

  // ── 输入与提交 ──────────────────────────────────────────
  void _onChanged(String v) {
    setState(() {}); // 刷新清空按钮可见性
    _debounce?.cancel();
    if (v.trim().isEmpty) {
      _resetToInitial();
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _submit(_ctrl.text, record: false);
    });
  }

  /// 主动提交（键盘 search 动作）→ 收键盘 + 写入历史。
  /// 历史词条/精选词点击走 _submit(record:false)：点击位置在输入区域外，
  /// TextField.onTapOutside 已先行收键盘，此处不再重复 unfocus。
  Future<void> _submitFromUser(String q) async {
    _debounce?.cancel(); // 主动提交优先：取消挂起的防抖自动搜，防同词双发
    _focus.unfocus(); // 键盘 search=主动提交：收键盘；防抖自动搜不收，保连续输入焦点
    final next = await SearchHistory.record(q);
    if (mounted) setState(() => _history = next);
    _submit(q, record: true);
  }

  void _resetToInitial() {
    _seq++; // 使在途旧包全部失效
    _inFlightQuery = null;
    setState(() {
      _searching = false;
      _errorMsg = null;
      _activeQuery = '';
      _crew = const <CloudCrewItem>[];
      _posts = const <CloudPost>[];
      _crewPage = 0;
      _crewTotal = 0;
      _postPage = 0;
      _postTotal = 0;
      _crewReachedEnd = false;
      _postReachedEnd = false;
    });
  }

  /// 核心提交：防抖后自动搜（record=false）与用户主动提交（record=true）共用。
  /// single-flight：同词进行中直接返回；回包核对 [_seq] 丢弃旧包。
  Future<void> _submit(String raw, {required bool record}) async {
    final q = raw.trim();
    if (q.isEmpty) {
      _resetToInitial();
      return;
    }
    // 不得在此 unfocus：防抖自动搜也走本入口，收键盘会打断连续输入
    // （f07bc31 回归根因）。收键盘只发生在：键盘 search 动作（_submitFromUser）、
    // 点击输入区域外（onTapOutside / 空白 GestureDetector）、拖动列表（onDrag）。
    if (_inFlightQuery == q) return; // single-flight
    final int mySeq = ++_seq;
    _inFlightQuery = q;
    setState(() {
      _searching = true;
      _errorMsg = null;
      _activeQuery = q;
      _crew = const <CloudCrewItem>[];
      _posts = const <CloudPost>[];
      _crewPage = 0;
      _crewTotal = 0;
      _postPage = 0;
      _postTotal = 0;
      _crewReachedEnd = false;
      _postReachedEnd = false;
    });
    try {
      final results = await Future.wait(<Future<dynamic>>[
        CloudApi.instance.searchCrew(q, includeFounder: true, page: 1, size: _pageSize),
        CloudApi.instance.searchPosts(q, page: 1, size: _pageSize),
      ]);
      if (!mounted || mySeq != _seq) return; // 旧包丢弃
      final PagedCrew crew = results[0] as PagedCrew;
      final PagedPosts posts = results[1] as PagedPosts;
      setState(() {
        _searching = false;
        _inFlightQuery = null;
        _crew = crew.list;
        _crewTotal = crew.total;
        _crewPage = 1;
        _crewReachedEnd = 1 * _pageSize < crew.total ? false : true;
        _posts = posts.list;
        _postTotal = posts.total;
        _postPage = 1;
        _postReachedEnd = 1 * _pageSize < posts.total ? false : true;
      });
    } catch (e) {
      if (!mounted || mySeq != _seq) return;
      setState(() {
        _searching = false;
        _inFlightQuery = null;
        _errorMsg = '搜索失败，请稍后再试';
      });
    }
  }

  // ── 分页 ────────────────────────────────────────────────
  void _onPostScroll() {
    if (!_postScroll.hasClients) return;
    if (_postScroll.position.pixels < _postScroll.position.maxScrollExtent - 400) return;
    _loadMorePosts();
  }

  Future<void> _loadMorePosts() async {
    if (_postLoadingMore || _postReachedEnd || _activeQuery.isEmpty) return;
    final int mySeq = _seq;
    setState(() => _postLoadingMore = true);
    try {
      final next = await CloudApi.instance
          .searchPosts(_activeQuery, page: _postPage + 1, size: _pageSize);
      if (!mounted || mySeq != _seq) return;
      setState(() {
        _posts = <CloudPost>[..._posts, ...next.list];
        _postPage = next.page + 1;
        _postTotal = next.total;
        _postReachedEnd = _postPage * _pageSize < _postTotal ? false : true;
        _postLoadingMore = false;
      });
    } catch (_) {
      if (!mounted || mySeq != _seq) return;
      setState(() => _postLoadingMore = false); // 分页失败静默保留现结果，可再次触底重试
    }
  }

  void _onCrewScroll() {
    if (!_crewScroll.hasClients) return;
    if (_crewScroll.position.pixels < _crewScroll.position.maxScrollExtent - 200) return;
    _loadMoreCrew();
  }

  Future<void> _loadMoreCrew() async {
    if (_crewLoadingMore || _crewReachedEnd || _activeQuery.isEmpty) return;
    final int mySeq = _seq;
    setState(() => _crewLoadingMore = true);
    try {
      final next = await CloudApi.instance
          .searchCrew(_activeQuery, includeFounder: true, page: _crewPage + 1, size: _pageSize);
      if (!mounted || mySeq != _seq) return;
      // 按 userId 去重（翻页间隙新内容插入的防御，保持不重不漏）
      final seen = _crew.map((e) => e.userId).toSet();
      final merged = <CloudCrewItem>[
        ..._crew,
        ...next.list.where((e) => !seen.contains(e.userId)),
      ];
      setState(() {
        _crew = merged;
        _crewPage = next.page + 1;
        _crewTotal = next.total;
        _crewReachedEnd = _crewPage * _pageSize < _crewTotal ? false : true;
        _crewLoadingMore = false;
      });
    } catch (_) {
      if (!mounted || mySeq != _seq) return;
      setState(() => _crewLoadingMore = false);
    }
  }

  void _openProfile(int uid) {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => UserProfilePage(uid: uid)));
  }

  // ── UI ──────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            _buildTopBar(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    final bool hasText = _ctrl.text.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 8),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new,
                  size: 20, color: AppColors.textSecondary),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          Expanded(
            child: TextField(
              controller: _ctrl,
              focusNode: _focus,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: (v) => _submitFromUser(v),
              onChanged: _onChanged,
              // 点击输入框以外区域收键盘（不拦截子级手势）
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 15),
              cursorColor: AppColors.textSecondary,
              decoration: InputDecoration(
                hintText: '搜索船员或日志关键词',
                hintStyle: const TextStyle(color: AppColors.textHint, fontSize: 14),
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(color: AppColors.cardBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(color: AppColors.cardBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide(color: AppColors.textHint),
                ),
                suffixIcon: hasText
                    ? IconButton(
                        icon: const Icon(Icons.close,
                            size: 18, color: AppColors.textHint),
                        onPressed: () {
                          _ctrl.clear();
                          _resetToInitial();
                          setState(() {});
                        },
                      )
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (!_loggedIn) return _buildLoginGuide();
    if (_activeQuery.isEmpty) return _buildInitialState();
    if (_searching && _crew.isEmpty && _posts.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            SizedBox(height: 12),
            Text('正在打捞相关内容…',
                style: TextStyle(fontSize: 13, color: AppColors.textTertiary)),
          ],
        ),
      );
    }
    if (_errorMsg != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.wifi_off, size: 40, color: AppColors.textHint),
            const SizedBox(height: 12),
            Text(_errorMsg!,
                style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => _submit(_activeQuery, record: false),
              child: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (_crew.isEmpty && _posts.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.search_off, size: 40, color: AppColors.textHint),
            const SizedBox(height: 12),
            Text('没有找到与「$_activeQuery」相关的船员或日志',
                style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          ],
        ),
      );
    }
    return _buildResults();
  }

  Widget _buildLoginGuide() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.manage_search, size: 44, color: AppColors.textHint),
          const SizedBox(height: 16),
          const Text('登录后即可搜索船员与航海日志',
              style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () async {
              await Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const AuthPage()));
              _refreshLoginState();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD9B36C),
              foregroundColor: const Color(0xFF12213A),
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            ),
            child: const Text('去登录',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _buildInitialState() {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.translucent,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: <Widget>[
          if (_history.isNotEmpty) ...<Widget>[
            Row(
              children: <Widget>[
                const Text('搜索历史',
                    style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                const Spacer(),
                GestureDetector(
                  onTap: () async {
                    await SearchHistory.clear();
                    if (mounted) setState(() => _history = const <String>[]);
                  },
                  child: const Icon(Icons.delete_outline,
                      size: 16, color: AppColors.textHint),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _history.map(_buildChip).toList(),
            ),
            const SizedBox(height: 20),
          ],
          Row(
            children: <Widget>[
              const Text('编辑精选',
                  style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
              const SizedBox(width: 6),
              const Text('人工整理 · 非算法热搜',
                  style: TextStyle(fontSize: 11, color: AppColors.textHint)),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _featuredWords.map(_buildChip).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildChip(String word) {
    return GestureDetector(
      onTap: () {
        _ctrl.text = word;
        // 精选词点击 = 普通搜索，不写入历史（用户冻结口径；历史只记主动提交）
        _submit(word, record: false);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Text(word,
            style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
      ),
    );
  }

  Widget _buildResults() {
    // 空白点击收键盘：translucent 不拦截子级手势（返回/清除/chips/横滑/卡片不受影响）
    return GestureDetector(
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      behavior: HitTestBehavior.translucent,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (_crew.isNotEmpty) ...<Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: Text('船员',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          ),
          SizedBox(
            height: 104,
            child: ListView.separated(
              controller: _crewScroll,
              scrollDirection: Axis.horizontal,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _crew.length + (_crewReachedEnd ? 0 : 1),
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, i) {
                if (i >= _crew.length) {
                  return const SizedBox(
                    width: 56,
                    child: Center(
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                final item = _crew[i];
                return GestureDetector(
                  onTap: () => _openProfile(item.userId),
                  behavior: HitTestBehavior.opaque,
                  child: SizedBox(
                    width: 64,
                    child: Column(
                      children: <Widget>[
                        UserAvatar(
                          avatar: item.avatar,
                          fallbackText: item.displayName,
                          size: 56,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
        if (_posts.isNotEmpty) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Text('日志 · 共 $_postTotal 条',
                style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          ),
        ],
        Expanded(
          child: _posts.isEmpty
              ? Center(
                  child: Text('没有找到相关日志',
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textHint)),
                )
              : ListView.builder(
                  controller: _postScroll,
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                  itemCount: _posts.length + (_postReachedEnd ? 1 : 1),
                  itemBuilder: (context, i) {
                    if (i >= _posts.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Center(
                          child: Text(
                            _postLoadingMore
                                ? '正在打捞更多日志…'
                                : _postReachedEnd
                                    ? '已经到底啦 · 共 $_postTotal 条'
                                    : '',
                            style: const TextStyle(
                                fontSize: 11, color: AppColors.textTertiary),
                          ),
                        ),
                      );
                    }
                    final post = _posts[i];
                    return CloudPostCard(
                      post: post,
                      onAvatarTap: (author) => _openProfile(author.uid),
                    );
                  },
                ),
        ),
      ],
      ),
    );
  }
}
