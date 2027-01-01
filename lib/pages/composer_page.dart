import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart'
    show ImagePickerPlatform;
import 'package:wechat_assets_picker/wechat_assets_picker.dart';
import '../theme/colors.dart';
import '../services/cloud_api.dart';
import '../services/cloud_feed.dart';
import '../services/cloud_models.dart' show cloudIslandToLocal;
import '../widgets/keyboard_dismiss.dart';
import '../services/image_pipeline.dart';
import '../services/media_rules.dart';
import '../services/session_store.dart';
import '../services/social_state.dart' show MeState;
import '../app.dart' show appTabIndex;
import '../widgets/at_user_picker.dart';

/// 发帖页 — v2.9.2 起接通云端（此前只写本地 DataStore，云端列表永远看不到新帖）
///
/// 链路：图片压缩 → OSS 直传（uploadImage 换对象 key）→ POST /api/posts
/// （type=text/image + content + attachUrl(s) + island + tags）。
/// 成功后发 kCloudFeedRefreshSignal 让港口流重拉第一页；失败报错不关页。
class ComposerPage extends StatefulWidget {
  /// initialTags：预选标签（如岛屿详情页「去港口分享今日日志」带入当前岛名）
  const ComposerPage({super.key, this.initialTags});

  final Set<String>? initialTags;

  /// 仅测试用开关（转发到 _ComposerPageState，私有类无法从测试文件直接引用）
  @visibleForTesting
  static bool get forceSystemPickerForTest => _ComposerPageState.forceSystemPickerForTest;
  @visibleForTesting
  static set forceSystemPickerForTest(bool v) => _ComposerPageState.forceSystemPickerForTest = v;

  @override
  State<ComposerPage> createState() => _ComposerPageState();
}

class _ComposerPageState extends State<ComposerPage> {
  final _textCtrl = TextEditingController();
  final _focusNode = FocusNode(); // 主输入框焦点（@弹窗打开期间保持键盘）

  /// 仅测试用：跳过 App 内选图器直接走系统通道（photo_manager 全 channel mock
  /// 不现实，widget 测试压降级链路；App 内选图器 UI 由 AVD 真机实测覆盖）
  @visibleForTesting
  static bool forceSystemPickerForTest = false;

  final _selectedTags = <String>{};
  // v2.6.1 媒体规范：单帖最多 4 张（后端强校验，前端同规则前置拦截）
  // v2.9.12：直存压缩产物字节（此前 base64 dataUrl 中转，+33% 内存且上传再解码）
  final List<Uint8List?> _images = List<Uint8List?>.filled(MediaRules.imageMaxPerPost, null);

  static const _allTags = ['清心岛', '戒烟岛', '健身岛', '早睡岛', '日更', '新船员', '妙招'];

  /// 岛屿标签 → 后端 island key（POST /api/posts 的 island 枚举，单值）
  static const Map<String, String> _islandKeyByName = <String, String>{
    '清心岛': 'clear-mind',
    '戒烟岛': 'quit-smoke',
    '健身岛': 'fitness',
    '早睡岛': 'sleep',
  };

  final _picker = ImagePicker();
  final CloudApi _api = CloudApi.instance;
  bool _submitting = false; // 防重复提交（发布中禁用按钮）
  // ── 预上传（2026-11-19 多图 429 修复）────────────────────────
  // 选图后立即串行上传（一张成功再下一张，降并发冲击），全部就绪后
  // 发布按钮才可用 —— 上传中途无法点发布，防重复提交与限流误触。
  final List<String?> _keys = List<String?>.filled(MediaRules.imageMaxPerPost, null); // 槽位对齐的上传产物 key
  bool _uploading = false; // 预上传泵运行中
  int _uploadDone = 0; // 进度计数（本轮泵已完成张数）
  int _uploadTotal = 0;
  String? _submitLabel; // 提交中按钮文案（带图帖=图片审核等待提示）

  // ── @用户唤起（v2.9.9：与评论区/详情页回复输入框同一套交互，复用 AtUserPicker）──
  int _lastTextLength = 0; // 删字检测（文本变短 → 打开中的 @弹窗自动收起）
  bool _atPickerOpen = false; // @搜索弹窗是否打开
  VoidCallback? _closeAtPicker; // 弹窗程序化关闭句柄

  /// 选择图片（点击任意空槽触发，统一入口；v2.0.8 自研选图器路线 A）
  /// - App 内选图器（wechat_assets_picker，微信同款）：网格勾选 + 角标序号
  ///   （勾选顺序 1/2/3/4 显示在图上），勾选顺序 = 返回顺序 = 从左到右填充序；
  ///   maxAssets = 剩余空槽数，第 n+1 张在网格内勾不了（应用层强制）
  /// - 权限拒绝 / 选图器异常 → 降级回系统 Photo Picker 通道（_pickMultiWithLimit，
  ///   系统层限张 + 截断兜底；顺序为系统返回序）
  /// - v2.6.1 压缩管线逐张走：长边 2048px / 画质 0.7~0.8 / ≤5MB；单张压缩失败
  ///   toast 跳过不占槽（其余照常填入）
  Future<void> _pickImages() async {
    final free = MediaRules.imageMaxPerPost - _images.where((x) => x != null).length;
    if (free <= 0) {
      _toast('单次发帖最多 ${MediaRules.imageMaxPerPost} 张图片');
      return;
    }
    final picked = await _pickViaAssetGrid(free);
    if (picked == null || picked.isEmpty) return; // 用户取消（含降级通道取消）
    // 兜底截断：选图器 maxAssets 已限张，防御性保留
    List<XFile> list = picked;
    if (list.length > free) {
      list = list.sublist(0, free);
      _toast('单次发帖最多 ${MediaRules.imageMaxPerPost} 张，已选前 $free 张');
    }
    final List<Uint8List> ready = [];
    for (final x in list) {
      try {
        // v2.9.3：直接传 XFile（Web 跳过原生压缩用原图；移动端走原生压缩管线）
        ready.add(await compressImage(x));
      } on MediaValidationException catch (e) {
        _toast(e.message);
      } catch (_) {
        _toast('图片处理失败，已跳过一张');
      }
    }
    if (ready.isEmpty || !mounted) return;
    setState(() {
      for (final bytes in ready) {
        final slot = _images.indexOf(null); // 填首个空槽（左→右）
        if (slot < 0) break; // 防御：选图期间槽被删除
        _images[slot] = bytes;
        _keys[slot] = null;
      }
    });
    _pumpUploads(); // 选图即入队串行预上传
  }

  /// App 内选图器（wechat_assets_picker 10.x，路线 A）：
  /// - 返回 null = 用户取消；空列表 = 未选中
  /// - AssetEntity → originFile（原图全量）→ XFile 接现有压缩管线，
  ///   网格预览用缩略图不做全量解码（性能）
  /// - 异常（权限被拒未授权、photo_manager 初始化失败等）→ 降级系统通道，
  ///   返回系统通道结果（可能为空 = 取消）
  Future<List<XFile>?> _pickViaAssetGrid(int free) async {
    if (forceSystemPickerForTest) {
      return _pickViaSystem(free);
    }
    try {
      // 权限前置：notDetermined 先弹系统授权框；denied/restricted → 转免权限的
      // 系统 Photo Picker（保证「拒绝相册授权仍可发图」与隐私政策承诺一致）
      final state = await PhotoManager.requestPermissionExtend(
        requestOption: const PermissionRequestOption(
          androidPermission: AndroidPermission(type: RequestType.image, mediaLocation: false),
          iosAccessLevel: IosAccessLevel.readWrite,
        ),
      );
      if (state != PermissionState.authorized && state != PermissionState.limited) {
        return _pickViaSystem(free);
      }
      if (!mounted) return null; // 权限弹窗期间页面已销毁
      final assets = await AssetPicker.pickAssets(
        context,
        pickerConfig: AssetPickerConfig(
          maxAssets: free,
          requestType: RequestType.image, // 只选图片（视频走图片压缩管线必错）
          themeColor: AppColors.gold, // 大蓝海金色主题（角标/选中态/确认条）
        ),
      );
      if (assets == null) return null; // 用户关闭/取消
      final List<XFile> out = [];
      for (final a in assets) {
        final f = await a.originFile;
        if (f != null) out.add(XFile(f.path)); // photo_manager 3.x 返回 dart:io File
      }
      return out;
    } catch (_) {
      return _pickViaSystem(free);
    }
  }

  /// 系统通道（降级路径）：App 内选图器不可用（权限被拒/异常）时走
  /// Photo Picker 强限张多选；剩 1 槽回退 pickImage 单选。空/null=取消。
  Future<List<XFile>?> _pickViaSystem(int free) async {
    if (free == 1) {
      final one = await _picker.pickImage(source: ImageSource.gallery);
      return one == null ? null : [one];
    }
    return await _pickMultiWithLimit(free);
  }

  /// 多选强制走系统 Photo Picker（PickMultipleVisualMedia(limit)）：
  /// 2027-01-01 AVD 实锤——Android <36 且未开 usePhotoPicker 时走 GET_CONTENT，
  /// 该通道收不到 limit（Android 14 解析器恰为 Photo Picker 但不强制限张），
  /// 用户可勾 15 张 → 只能靠截断兜底，且「前 4 张」≠ 用户预期的最新 4 张。
  /// 置 useAndroidPhotoPicker=true 后系统层拦截勾选（第 5 张勾不了），限张语义闭环。
  /// 异常兜底：个别 ROM Photo Picker 不可解析（ActivityNotFound 等）→ 回退
  /// GET_CONTENT 系统相册通道，超量由截断兜底；全程失败按用户取消处理。
  Future<List<XFile>> _pickMultiWithLimit(int free) async {
    try {
      final platform = ImagePickerPlatform.instance;
      if (platform is! ImagePickerAndroid) {
        // 非 Android：iOS PHPicker 自带 selectionLimit，原样走插件
        return await _picker.pickMultiImage(limit: free);
      }
      platform.useAndroidPhotoPicker = true;
      try {
        return await _picker.pickMultiImage(limit: free);
      } catch (_) {
        platform.useAndroidPhotoPicker = false; // 个别 ROM Photo Picker 不可解析 → 回退系统相册通道
        return await _picker.pickMultiImage(limit: free);
      }
    } catch (_) {
      return const <XFile>[]; // 两次都失败按取消处理，不阻塞发帖
    } finally {
      final platform = ImagePickerPlatform.instance;
      if (platform is ImagePickerAndroid) {
        platform.useAndroidPhotoPicker = false; // 全局开关只在本调用窗口生效
      }
    }
  }

  /// 上传失败结构化排障日志（release 静默，同 cloud_api._ossDebug 规范）：
  /// 输出 uid / 失败类型（risk_limit=用户每分钟配额 · ip_freq_waf=WAF/ESA/nginx
  /// IP 频控 · timeout · sign_invalid · file_validate · auth_expired · 其他）/
  /// put-sign 与 PUT 时间戳 / 文件大小、后缀、轻量指纹 / OSS 原始响应
  Future<void> _logUploadFailure(ImageUploadFailure f, int slot) async {
    if (kReleaseMode) return; // debugPrint 不被 release tree-shake，须显式守卫
    int? uid;
    try {
      uid = await MeState.instance.uid();
    } catch (_) {}
    final bytes = _images[slot];
    final size = bytes?.length ?? 0;
    // 轻量指纹：长度 + 前 8 字节 hex（不引入 crypto 依赖，仅用于区分文件）
    final fp = bytes == null
        ? '0'
        : '$size-${bytes.take(8).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
    debugPrint('[upload-fail] uid=$uid failType=${f.failType} stage=${f.stage} http=${f.httpStatus} msg="${f.message}"');
    debugPrint('[upload-fail] putSignAt=${f.putSignAt} putStartAt=${f.putStartAt} file={size:$size, ext:jpg, fp:$fp}');
    if (f.ossResponse != null) {
      debugPrint('[upload-fail] ossResponse=${f.ossResponse}');
    }
  }

  /// 预上传串行泵：扫描待上传槽（有图无 key）逐张上传；泵运行中新增的图
  /// 由 while 轮询接力。失败槽回收（toast 提示删除重选），中止本轮泵。
  Future<void> _pumpUploads() async {
    if (_uploading) return;
    _uploading = true;
    try {
      while (true) {
        final pending = _images
            .asMap()
            .entries
            .where((e) => e.value != null && _keys[e.key] == null)
            .map((e) => e.key)
            .toList();
        if (pending.isEmpty || !mounted) break;
        setState(() {
          _uploadTotal = pending.length;
          _uploadDone = 0;
        });
        for (final i in pending) {
          // v3.x 补位安全：先捕获字节实例再 await——上传期间用户可能删除/
          // 左移导致槽位挪动，完成后按实例重新定位回填 key（找不到=图已删
          // → 丢弃 key）；实例还在但换了槽位 → key 跟图走，不错位
          final Uint8List? bytes = _images[i];
          if (bytes == null) continue; // 槽位因删除/补位移空（pending 快照过期）
          try {
            final key = await _api.uploadImage(bytes, ext: 'jpg');
            if (!mounted) return;
            final idx = _images.indexOf(bytes);
            if (idx < 0) continue; // 上传期间该图被删除 → 丢弃 key
            setState(() {
              _keys[idx] = key;
              _uploadDone++;
            });
          } on ImageUploadFailure catch (f) {
            if (!mounted) return;
            final idx = _images.indexOf(bytes);
            await _logUploadFailure(f, idx >= 0 ? idx : i); // 结构化排障日志（分类：risk限流/IP频控/超时/签名/文件校验/其他）
            _toast('图片上传失败，请删除该图后重新选择'); // 文案不变
            setState(() {
              if (idx >= 0) {
                _shiftLeftFrom(idx);
              }
            });
            return; // 中止泵，待用户处理
          } catch (e) {
            if (!mounted) return;
            final idx = _images.indexOf(bytes);
            await _logUploadFailure(
                ImageUploadFailure('put_sign', 'other', '$e'), idx >= 0 ? idx : i);
            _toast('图片上传失败，请删除该图后重新选择'); // 文案不变
            setState(() {
              if (idx >= 0) {
                _shiftLeftFrom(idx);
              }
            });
            return; // 中止泵，待用户处理
          }
        }
      }
    } finally {
      _uploading = false;
      if (mounted) setState(() {});
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.coral, behavior: SnackBarBehavior.floating),
    );
  }

  /// 定长槽位原位左移（v3.x 补位公用助手）：
  /// ⚠️ _images/_keys 是 List.filled 定长列表，removeAt/add 会抛
  /// 「Cannot remove from a fixed-length list」（2027-01-01 实锤：点图/点叉
  /// 删除无反应的根因——异常在手势回调里被框架吞掉，界面零反应）。
  /// 改为下标整体前移一格、末槽置 null，长度恒为 4 的不变量不破。
  void _shiftLeftFrom(int slot) {
    assert(slot >= 0 && slot < _images.length);
    for (int i = slot; i < _images.length - 1; i++) {
      _images[i] = _images[i + 1];
      _keys[i] = _keys[i + 1];
    }
    _images[_images.length - 1] = null;
    _keys[_keys.length - 1] = null;
  }

  /// 删除图片（点击已选图片）—— 已传 key 一并作废（无引用对象走 OSS 生命周期清退）
  /// 删除图片（点已填槽触发）—— v3.x 左移补位：右侧图片整体左移，
  /// 保持「已填槽从 0 起连续」的不变量（多选填充找首个空槽依赖此语义）；
  /// _keys 同步移动，已上传产物跟着图走，不错位
  void _removeImage(int slot) {
    setState(() {
      _shiftLeftFrom(slot);
    });
  }

  // ── @ 触发检测（与详情页 _onCommentChanged 同款规则）──────────
  // - 仅当【光标前紧邻单独 @（@ 后无任何字符）】才拉起搜索 —— 删 @ 后面
  //   文字的过程中 before 是「@xxx」不满足条件，不会反复触发；
  // - 删字（文本变短）时，打开中的 @搜索弹窗自动收起；
  // - 兼容中文 IME 的全角＠。
  void _onComposerChanged(String text) {
    if (text.length < _lastTextLength && _atPickerOpen) {
      _closeAtPicker?.call();
    }
    _lastTextLength = text.length;

    final sel = _textCtrl.selection;
    final bool beforeAt = sel.isValid &&
        sel.baseOffset > 0 &&
        sel.baseOffset <= text.length &&
        (text.substring(0, sel.baseOffset).endsWith('@') ||
            text.substring(0, sel.baseOffset).endsWith('＠'));
    if (!_atPickerOpen && beforeAt) {
      _openAtPicker(sel.baseOffset - 1);
    }
  }

  /// @用户选择弹窗：选中后在光标位置插入 @昵称␣，光标后置。
  /// 逻辑与详情页回复输入框一致（帖子接口无 atUserIds，仅插入文本不记录 uid）。
  Future<void> _openAtPicker(int atStart) async {
    _atPickerOpen = true;
    // 捕获弹窗 ctx 供删字时程序化关闭（与详情页同款修复）
    BuildContext? sheetCtx;
    _closeAtPicker = () {
      final c = sheetCtx;
      if (c != null && c.mounted) Navigator.of(c).pop();
    };
    final sheetFuture = showModalBottomSheet<(String, int)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      // 键盘避让：浮在输入法上方，否则被键盘完全遮挡
      builder: (bCtx) {
        sheetCtx = bCtx;
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(bCtx).viewInsets.bottom),
          child: AtUserPicker(onClose: () => Navigator.pop(bCtx)),
        );
      },
    );
    final picked = await sheetFuture;
    _atPickerOpen = false;
    _closeAtPicker = null;
    if (!mounted || picked == null) return;
    final (nickname, _) = picked;
    final text = _textCtrl.text;
    // 替换光标前的 @片段 为 @昵称␣
    final end = _textCtrl.selection.baseOffset;
    final safeEnd = end >= atStart && end <= text.length ? end : text.length;
    _textCtrl.text = '${text.substring(0, atStart)}@$nickname ${text.substring(safeEnd)}';
    _textCtrl.selection = TextSelection.collapsed(offset: atStart + nickname.length + 2);
    _lastTextLength = _textCtrl.text.length;
    // 回填后焦点还给主输入框（弹窗期间焦点在搜索框），键盘不收、可继续输入
    if (mounted) FocusScope.of(context).requestFocus(_focusNode);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final text = _textCtrl.text.trim();
    final imgs = _images.whereType<Uint8List>().toList();
    // v2.6.1：单帖 ≤4 张（与后端闸门同规则；槽位本身也限制 4）
    if (imgs.length > MediaRules.imageMaxPerPost) {
      _toast('单次发帖最多 ${MediaRules.imageMaxPerPost} 张图片');
      return;
    }
    if (text.isEmpty && imgs.isEmpty) {
      _toast('写点什么或选张图片再发布吧');
      return;
    }
    if (!SessionStore.instance.hasToken) {
      _toast('登录已失效，请重新登录后再发布');
      return;
    }

    // 带图帖提交后服务端同步过 Green 图片审核（重试≤2 次/12s 超时）——
    // 等待提示明确告知用户（2026-11-19 审核等待体验优化）
    setState(() {
      _submitting = true;
      _submitLabel = imgs.isNotEmpty ? '图片审核加载中，请耐心等待' : null;
    });
    try {
      // 1. 图片 keys：取预上传产物（选图后已串行上传；上传未就绪时按钮已禁用，这里兜底校验）
      final keys = <String>[];
      for (var i = 0; i < _images.length; i++) {
        if (_images[i] != null) {
          final k = _keys[i];
          if (k == null) {
            _toast('图片还在上传中，请稍候再发布');
            return;
          }
          keys.add(k);
        }
      }
      // 2. 岛屿归属（v2.9.3 多岛屿分发）：勾选几个岛就传几个 key，
      //    主岛（展示用）取第一个 —— 不再只取第一个丢掉其余
      final List<String> islandKeys = _islandKeyByName.entries
          .where((e) => _selectedTags.contains(e.key))
          .map((e) => e.value)
          .toList();
      // 3. 发帖（tags 原样传，后端白名单校验 + 自动去 # 前缀）
      final r = await _api.createPost(
        type: keys.isEmpty ? 'text' : 'image',
        content: text,
        attachKeys: keys.isEmpty ? null : keys,
        island: islandKeys.isEmpty ? null : islandKeys.first,
        islands: islandKeys.isEmpty ? null : islandKeys,
        tags: _selectedTags.toList(),
      );
      // 4. 成功：popUntil 回根（清掉岛屿详情页栈）→ 统一切港口 Tab →
      //    按需切岛屿分类 → 刷新流 + 定位新帖（v2.9.3/v2.9.4）
      final int postId =
          (r['postId'] as num?)?.toInt() ?? ((r['id'] as num?)?.toInt() ?? 0);
      if (!mounted) return;
      // toast 先发（用未 pop 的 context；SnackBar 挂在根 messenger，跨路由可见）
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(postId > 0 ? '发布成功，已为你跳转到帖子' : '航海日志已发布',
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 13)),
          backgroundColor: AppColors.cardSolid,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1200),
        ),
      );
      // 跟随最终帖子的岛标签：以提交时的实际选中集为准 ——
      // 换岛（取消预选岛、勾别的岛）跟随新岛；无任何岛标签 → 停【全部】不发信号
      // （pop 前捕获，popUntil 后本 State 不可再读）
      final String? finalIslandName = _selectedTags
          .where(_islandKeyByName.keys.contains)
          .cast<String>()
          .firstOrNull;
      final String? islandKey =
          finalIslandName != null ? _islandKeyByName[finalIslandName] : null;
      // 入口区分：岛屿详情页带 initialTags 进来 = 岛屿入口；否则 = 底部发布入口
      final bool fromIslandEntry = (widget.initialTags ?? const <String>{}).isNotEmpty;
      // popUntil 首页：清空 composer + 岛屿详情页路由栈，直接落回主壳层
      // （正常入口只压了 composer 一层，行为与原 pop 等价，不受影响）
      Navigator.of(context).popUntil((route) => route.isFirst);
      // 切 tab / 发信号延后一帧：等 pop 渲染完成，避免与路由动画同帧抢占时序。
      // ⚠️ 不用 composer 的 mounted 守卫 —— pop 动画结束后本 State 已 dispose，
      // mounted 会恒 false 导致切 tab 被跳过；以下全是全局单例，无 context 依赖。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        debugPrint('[composer-post] callback run, current appTabIndex=${appTabIndex.value}');
        appTabIndex.value = 1; // 港口 Tab（无论从哪个入口进入发布页，行为统一）
        debugPrint('[composer-post] set appTabIndex=1');
        // ── 入口分流（两套信号互相独立）──
        // 1) 岛屿详情页入口：跟随最终帖子的主岛标签切分类（原有逻辑不动）。
        //    ⚠️ PortTab 的 chip id 是本地 Island.id（qingxin/zaoshui...），
        //    必须用 cloudIslandToLocal 转换；直接发后端 key（clear-mind）会
        //    匹配不上 chip 且 kCloudIslandKeys 查不到 → 回落 'all' 刷新（踩坑实锤）
        if (fromIslandEntry) {
          if (islandKey != null) {
            final String? localId = cloudIslandToLocal(islandKey);
            if (localId != null) {
              kPortIslandFilterSignal.value = localId;
              debugPrint('[composer-post] set island filter=$localId');
            }
          }
        } else {
          // 2) 底部发布入口：固定落点【全部】+【最新】—— 无论帖子带不带岛标签。
          //    发 ''（无岛语义）→ PortTab._onFeedAlign 走「切全部+最新」分支；
          //    已在全部+最新时两处判断跳过，等于停留原地，定位照常
          kPortFeedAlignSignal.add('');
          debugPrint('[composer-post] feed align → all+latest');
        }
        kCloudFeedRefreshSignal.value++;
        if (postId > 0) kFeedLocatePostSignal.add(postId);
      });
    } on ApiException catch (e) {
      _toast(e.message); // 失败不关页，草稿保留可改后重发
    } catch (_) {
      _toast('发布失败，请检查网络后重试');
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
          _submitLabel = null;
        });
      }
    }
  }

  /// 预选标签初始化（岛屿详情页跳转带入当前岛名；只接受合法标签，防脏值）
  @override
  void initState() {
    super.initState();
    final pre = widget.initialTags;
    if (pre != null && pre.isNotEmpty) {
      _selectedTags.addAll(pre.where(_allTags.contains));
    }
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.abyss,
      body: SafeArea(
        child: Column(
          children: [
            // 顶栏（返回 + 标题 + 发布按钮；上传中/发布中禁用防重复提交与限流误触）
            _TopBar(
              onSubmit: _submit,
              busy: _submitting || _uploading,
              busyLabel: _uploading
                  ? '上传中 $_uploadDone/$_uploadTotal'
                  : _submitLabel,
            ),
            // 内容（v2.9.2：留白适度加大，减少拥挤感）
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 文本输入（v2.9.2：上限 200→800 字符，对标 X；v2.9.13：800→1500，前后端同口径）
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0x59000000), // rgba(0,0,0,.35)
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.cardBorder),
                        boxShadow: AppColors.cardShadow,
                      ),
                      child: TextField(
                        controller: _textCtrl,
                        focusNode: _focusNode,
                        onTapOutside: unfocusOnTapOutside, // 点空白收起键盘（v2.9.13）
                        onChanged: _onComposerChanged, // @ 触发检测（v2.9.9）
                        maxLines: 6,
                        minLines: 4,
                        maxLength: 1500,
                        style: const TextStyle(color: AppColors.textPrimary, fontSize: 14, height: 1.6),
                        decoration: const InputDecoration(
                          hintText: '分享今天的坚持与状态（最多1500字）',
                          hintStyle: TextStyle(color: AppColors.textHint),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.all(12),
                          counterStyle: TextStyle(color: AppColors.textTertiary, fontSize: 11),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // 4 个图片槽（v2.6.1 媒体规范：单帖最多 4 张；选中即预览缩略图 + 右上角单独删除）
                    // 间距用 SizedBox 独立占位（勿改回 Padding 内缩——会让末槽比前三个宽）
                    Row(
                      children: [
                        for (int i = 0; i < MediaRules.imageMaxPerPost; i++) ...[
                          if (i > 0) const SizedBox(width: 10),
                          Expanded(
                            child: _ImageSlot(
                              image: _images[i],
                              onTap: () => _images[i] == null ? _pickImages() : _removeImage(i),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    // 标签 chips（v2.9.2：弱化厚重边框、降低饱和度；选中保留金色高亮）
                    Wrap(
                      spacing: 6, runSpacing: 6,
                      children: _allTags.map((t) {
                        final on = _selectedTags.contains(t);
                        return GestureDetector(
                          onTap: () => setState(() {
                            if (on) {
                              _selectedTags.remove(t);
                            } else {
                              _selectedTags.add(t);
                            }
                          }),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              gradient: on ? AppColors.btnGoldGradient : null,
                              color: on ? null : AppColors.gold.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(999),
                              border: on ? null : Border.all(color: AppColors.gold.withValues(alpha: 0.35)),
                            ),
                            child: Text(
                              '#$t',
                              style: TextStyle(
                                fontSize: 11,
                                color: on ? AppColors.goldBtnText : AppColors.gold,
                                fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 顶栏 — 对应 H5 composer 弹窗顶栏
class _TopBar extends StatelessWidget {
  final VoidCallback onSubmit;
  final bool busy;
  final String? busyLabel; // 禁用态按钮文案（上传中显示进度）
  const _TopBar({required this.onSubmit, this.busy = false, this.busyLabel});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close, color: AppColors.gold, size: 24),
            onPressed: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: Column(
              children: [
                const Text(
                  '✍️ 发布航海日志',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.gold),
                ),
                const SizedBox(height: 2),
                Text(
                  '记录今天的坚持，寄给同海域的船员',
                  style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: busy ? null : onSubmit,
            child: Text(
              busyLabel ?? (busy ? '发布中…' : '发布'),
              style: const TextStyle(color: AppColors.gold, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// 图片槽 — 对应 H5 .composer .img-slot（aspect-ratio:1, dashed border, + 占位）
class _ImageSlot extends StatelessWidget {
  final Uint8List? image; // 压缩产物字节或 null
  final VoidCallback onTap;

  const _ImageSlot({required this.image, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hasImage = image != null;
    return GestureDetector(
      onTap: onTap,
      child: AspectRatio(
        aspectRatio: 1,
        child: Container(
          decoration: BoxDecoration(
            color: hasImage ? Colors.black : AppColors.card,
            borderRadius: BorderRadius.circular(10),
            border: hasImage
                ? null
                : Border.all(color: AppColors.cardBorder, style: BorderStyle.solid),
          ),
          clipBehavior: Clip.antiAlias,
          child: hasImage
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.memory(image!, fit: BoxFit.cover),
                    // 删除小角标
                    Positioned(
                      top: 4, right: 4,
                      child: GestureDetector(
                        onTap: onTap,
                        child: Container(
                          width: 22, height: 22,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xCC000000),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(Icons.close, color: Colors.white, size: 14),
                        ),
                      ),
                    ),
                  ],
                )
              : const Center(
                  child: Icon(Icons.add_photo_alternate_outlined, color: AppColors.sub, size: 28),
                ),
        ),
      ),
    );
  }
}