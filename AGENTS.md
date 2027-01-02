# AGENTS.md — dalanhai-app (Flutter 重写版「大蓝海」)

> **本文件供 AI 编码代理（codex / Claude Code / Copilot 等）及协作者快速接手项目。改动代码前请先读完。**
>
> 接手前必读：① 项目简介 ② 设计规范 ③ 当前进度 ④ 关键文件说明 ⑤ 已知陷阱

---

## 1. 项目简介

**大蓝海（GRAND BLUE）** Flutter 重写版，替代原有的 H5 + Capacitor 栈。iOS + Android 统一用 Flutter 出包。

| 项 | 值 |
|---|---|
| 定位 | 习惯记录工具（App Store 12+ 分级 / Google Play 全年龄） |
| 开发者 | kaiteng guan（苹果个人开发者 + Google Play 个人开发者，**Google Play 待注册**） |
| **著作权人** | **杭州浩海星辰数字科技有限公司**（软著以企业名义申请，所有材料署名必须统一，不得出现个人姓名） |
| Bundle ID | **双平台分离（2026-11-21）**：iOS = `com.kaitengguan.dalanhai`（线上存量，勿动）；Android applicationId = `com.haohaixingchen.dalanhai`（软著登记包名，安卓商店上架用）；Android namespace 仍为 `com.kaitengguan.dalanhai`（代码包路径，≠applicationId，不影响最终包名） |
| 商业模式 | 基础功能永久免费。变现：「支持开发者」自愿赞赏（Android = 支付宝 App 支付 tobias；iOS = Apple IAP 内购，§13.14~13.16）+ 客服微信引流；赞赏仅发纪念徽章，不解锁任何功能/权益/曝光（§13.12 合规定位）。⚠️ 旧定位「App 内零收费、无 IAP」自 2026-11-22 起作废 |
| 当前阶段 | P0~P5 代码完成 + UI 与 H5 1:1 对齐；**Flutter 版功能全量落地（岛屿/打卡/船长/UGC/集市 + 头像上传）**；**后端 v2.9.10 已上线生产**（2026-11-15：v2.9.7 评论系统 v2 → v2.9.8 置顶/批量删除 → **v2.9.9 密码找回全栈 + 消息中心（4 类互动通知聚合 + 私信）** → **v2.9.10 群聊第一版（g001-g006 固定群，list/info/msg/read + Green 线上审核 + 本地敏感词兜底）**，最新备份锚点 index.js.bak-20261115-220456 + src/db.js.bak 同时间戳）；**Flutter 端 v2.9.8 全量落地**（置顶金标/单人上限1条替换确认/批量删除二次确认/长按菜单/置顶接口不存在友好 toast；**关注/取关粉丝数乐观更新+对账**）；**Flutter 网络层域名统一锁定 `https://api.idalanhai.com`**（session_store 单点管理，设备旧缓存自动清除）；2026-11-10 修复船长页打卡统计联动断层（cloudTotals 全历史口径）；软著补正材料已就绪待提交（~11/20 截止）；Apple 个人→组织迁移进行中（案例 103004430882）；**2026-11-11 下午：@提及系统全量落地（正文高亮跳转 MentionText + 发帖页 @搜索弹窗 AtUserPicker 共用组件）+ 游客可见图片（media/sign 匿名化）+ 批量操作栏吸顶 + @搜索排除 founder 系统账号 + 未登录点 @ 直跳主页（users/search optionalAuth，查看类游客可读）**（后端三次热修已部署生产，备份 bak-20261111-125211/144604/151506）；**2026-12-12：v2.9.18 账号封禁体系上线生产（banned_accounts 黑名单 + users.status='banned' 全闸口 + ban_log 审计台账；键政/侮辱昵称三案处置留痕，前端零改动）**（备份锚点 bak-20261212012535/012737/140653）；✅ dalanhai-app/ 已 git init（2026-11-10，本地 master 领先远程，**待 user push**）；⚠️ grandblue-server/ 本地 git 仓已建（v2.9.8 基座 + 11-11 热修 29c0ddf/a942470 等，无远程）**【已过时→2026-12-01 见下表】**；**2026-11-16/17 冲刺（v2.9.11，全栈已上线生产）**：深蓝主题文字对比度优化（38 文件文字层级+卡片边框阴影）→ 色彩对齐 H5 原版质感（正文 #EAF2FF/辅助 #8FA6C4/hint #5A7099，聊天气泡改左浅米 #F1E4C6 右金色渐变）→ 发帖弹窗 4 图片槽尺寸 bug 修复 → 私信/群聊头像跳主页 + 他人主页【发消息】打通私信 → **账号注销功能全栈落地（§12 已实现：closed 匿名化 + 双层确认 UI + 生产真实注销 uid12 验收）** → 注销后同手机号重注册打卡统计残留 bug 修复（本地存档会话边界重置） | **2026-11-18 冲刺（v2.9.12 安全/性能 9 项修复 + 图片渲染域名切换，Pixel7 adb + 单元测试验收）**：高危修复 = cleartext 出主 manifest（仅 debug 包保留 `usesCleartextTraffic`，release 恒 HTTPS）+ `_ossDebug` 加 kReleaseMode 守卫（debugPrint 不被 release tree-shake，曾泄露 Authorization 前缀/OSS XML 进 release logcat）→ 性能修复 = CloudApi 共享 http.Client 连接池（host 变更才重建）+ 头像批量签名 prefetchKeys（≤10/批，消除 N+1）+ composer 图片 Uint8List 直存（去 base64 中转）+ DataStore 400ms 防抖写盘（catchError；clearAll 先取消定时器防旧数据回写）+ 私信/群聊轮询 WidgetsBindingObserver 生命周期感知（后台停/resume 立即拉一次）+ 签名缓存过期淘汰 + 视频流式直传（不再整文件 readAsBytes）+ compressImage 二次压缩复用首档输出 + signMedia postId int.tryParse 防御 → **图片渲染域名切换 img.idalanhai.com（media_sign_cache 单点 _mapRenderUrl：只换 scheme+host，防盗链签名 query 原样跟随；上传链路 put-sign 仍走 OSS 原始域名；服务端实测 200/防盗链 403 正常）**。未做（下版本）：token 迁 flutter_secure_storage、auth_service 死代码清理、SSL pinning | **2026-11-18 下午（服务端端口迁移 3000→8080 + 匿名图片放行回归）**：Node 服务 .env 迁 8080（HOST/PORT 两行，nginx 反代同步）、后端部署生效后 curl 回归 = media/sign 匿名 200（多图帖全签）而 user/me/点赞/发帖仍 401（放行仅签名通道，登录校验零回退）；Pixel7 实测匿名态与 uid23 登录态港口页图片/文字渲染完全一致（App UI 登录表单 adb 自动化走通） | **2026-11-18 晚（ESA 图片域名接入事件全记录）**：img.idalanhai.com 切 ESA 边缘 → 初期边缘证书下发不完整+回源 9-12s → 24 轮复测 24/24 占位 → App 端 kRenderHost 临时回退 OSS 原始域名止血 → **阿里云工单定性：ESA 已开启 OSS 私有 Bucket 自动回源鉴权，URL 携带 OSS 签名参数 = 双重鉴权冲突（随机 400/SSL 重置）** → 最终方案 = 渲染 URL 剥离全部签名 query（_mapRenderUrl 用 Uri 重建）+ kRenderHost='img.idalanhai.com'，双场景 12/12+7/7 图片恢复、直连 OSS 无签名 403 防盗链生效；**Green 图片审核 404 已修（2026-11-19 00:31 部署）：送审 imageUrl 改 ESA 无签名直链 + 下载重试 ≤2 次（单次 12s 超时），生产实战 uid23 发图帖第 3 次重试成功入库** | **2026-11-19 凌晨（多图上传 429 修复 + 审核等待体验 + 上传失败结构化日志）**：①多图 429 真根因 = checkUploadGate 用户维度 60s/5 张（一次 4 图发布即破限；App 端本就串行 for-await 非并发）→ risk.js 默认 5→20 **（⚠️ .env 残留同名变量=5 覆盖代码默认值，改代码未生效 —— 部署遗漏已 sed 修正，教训见 §7）** + POST /api/posts 加独立 postsLimiter（10/min/IP，实测 9×200+3×429 精确生效）②composer 预上传改造：选图即入串行泵 _pumpUploads（新图自动接力/失败槽回收），上传中发布按钮禁用显示「上传中 x/N」，全部就绪才可发布 ③带图帖提交时按钮文案 =「图片审核加载中，请耐心等待」（_submitLabel，纯文本帖保持「发布中…」）④上传失败结构化日志：ImageUploadFailure 异常类（stage/failType/httpStatus/ossResponse/putSignAt/putStartAt）+ _classifyImageFailure 分类（risk_limit=JSON 429 用户配额层 / ip_freq_waf=非 JSON 429/403 WAF 层 / sign_invalid=OSS XML / file_validate=后端 ext/size 校验 / timeout/network/auth_expired）+ composer _logUploadFailure 输出 uid/时间戳/文件指纹（kReleaseMode 守卫）—— 实机命中 network（断网）+ risk_limit（并发 curl 打满配额）两场景，正常上传零错误日志 | **2026-11-22 冲刺（支付三连：§13.14~13.16，全栈已上线生产）**：①支付宝原生接入 tobias ^5.3.4（弃 flutter_alipay——Dart 3 incompatible；reward_sheet Android 分支 Tobias().pay(orderString)，iOS 分支不调插件；AGP9 consumer proguard 坑见 §7）→ ②赞赏档位 256→198（1/6/30/68/198 三端统一）→ ③**Apple IAP 接入（§13.16）**：in_app_purchase ^3.3.1 + StoreKit1 回退（verifyReceipt 路线）、后端 src/appleiap.js（生产/沙箱 21007 自动分流 + 白名单映射金额 + transaction_id 防重放）、orders 表 v3.1 迁移 +pay_type、补单双保险（后端 5 分钟轮询留档 receipt + 前端恢复购买）；数据收集与隐私清单见 §14；**2026-12-08 现状**：群聊 v2 全量落地（图片先审后发/撤回/引用/仅自己可见删除/sticker/外链白名单/图片磁盘缓存 6de1e47）+ 私信引用回复全链路（9720699）+ 滚动修复（da11f7c）；生产 API=d86403d（群聊 v2 接口已活），服务端 v2.9.17 私信引用已 push master **未部署**；线上在架 Android 2.0.3+5 / iOS 2.0.1；**发版走法 A：versionCode 锁 6，全功能定型后一次性发版**（version.json 维持 latest=5/min=5，详见迭代流水表 12-07/12-08 行）【✅ 已完结：v2.0.6 于 12-09/10 发版、v2.0.7 于 12-14 发版并强更 min=7，code 6 已消耗退役；现网 latest=7/min=7，后续新版本从 code 8 起——见迭代流水表 12-14 行】 |

H5 原版位置（参考用，不要再改）：`../dalanhai/index.html`（约 1542 行 CSS + JS 单文件）

---

## 2. 技术栈

| 依赖 | 版本 | 用途 |
|---|---|---|
| Flutter | 3.44.9 stable | UI 框架 |
| Dart | 3.12.2 | 语言 |
| shared_preferences | ^2.3.2 | 本地持久化（对应 H5 localStorage） |
| image_picker | ^1.1.2 | 发帖/头像 图片选择（**v2.0.8 起降级为选图兜底通道**：App 内选图器不可用/权限被拒时走） |
| wechat_assets_picker | ^10.1.3 | **v2.0.8 自研选图器路线 A**（photo_manager 3.13.0 传递）：发帖 App 内相册网格（微信同款角标序号保留勾选顺序）；权限声明与合规口径见 §14.5 / 迭代表 01-02 行 |
| image | ^4.5.4 | 图片压缩备用（JPEG 1920px max / 85% quality；composer 已切 flutter_image_compress） |
| flutter_image_compress | ^2.3.0 | **v2.6.1 媒体规范**：图片压缩（长边 2048 / 画质 0.7~0.8 / 目标 ≤5MB，输出 jpg） |
| video_compress | ^3.1.4 | **v2.6.1 媒体规范**：视频转码（mov/HEVC → mp4+H.264+AAC，24fps 中等画质） |
| http | ^1.2.2 | 云端对接（OSS PostObject 直传 + media/sign + 发帖） |
| tobias | ^5.3.4 | 支付宝原生 App 支付（alipay.trade.app.pay，仅 Android 调用；iOS 分支不调用本插件，见 §13.14） |
| package_info_plus | ^8.3.0 | v2.9.13 版本检查：读 versionCode（pubspec +N）供 VersionGate 比对 |
| cached_network_image_ce | ^4.13.2 | **v2.9.14 港口图片磁盘缓存**：网络图 内存→磁盘→网络 三级缓存 + 按显示尺寸降采样（社区维护分支，hive_ce 缓存层；统一走 lib/widgets/net_image.dart 组件，勿直接 Image.network） |
| sqflite | ^2.4.x | **v2.9.14 群聊本地库**：群消息 SQLite 持久化（lib/data/group_message_db.dart，messages+group_meta 双表，按 uid 分库） |
| path_provider | ^2.1.x | 取本地库文件路径（配合 sqflite，group_chat_\<uid\>.db 存应用文档目录） |
| flutter_launcher_icons | ^0.14.1 (dev) | 从单一源图生成 iOS+Android 图标 |

**字体**：Cinzel Variable TTF（125KB，打包在 `assets/fonts/`，拉丁装饰）+ 系统中文降级（iOS=PingFang SC / Android=Noto Sans CJK）

**Flutter SDK 路径**：`E:\Program\FlutterSDK\flutter\bin\flutter`
**iOS 构建**：本机无 Mac，走 Codemagic 云端

---

## 3. 目录结构

```
dalanhai-app/
├── lib/
│   ├── main.dart                       # 入口：WidgetsFlutterBinding + runApp(GrandBlueApp)
│   ├── app.dart                        # 根组件：多层径向渐变背景 + 水波纹 + 顶栏 + 4 Tab
│   ├── theme/
│   │   ├── colors.dart                 # AppColors 配色 + 12 个渐变（bodyGradient/heroGradient/detailGradient/goldTextGradient/titleGoldGradient/btnGoldGradient/streakPillGradient/gridDoneGradient/certGradient/tabbarGradient/mineBubbleGradient/islandCardGradient）+ **v2.9.11 文字层级六常量（textPrimary/textSecondary/textTertiary/textHint/cardBorder/cardShadow，口径见 §4.1 表）**
│   │   ├── typography.dart             # AppTypography 文字样式（Cinzel + 中文降级）
│   │   └── theme.dart                  # AppTheme.dark ThemeData
│   ├── data/
│   │   ├── models.dart                 # 数据模型（AppData/Certificate/Post/Captain/Report/Island/Group/GroupMessage）
│   │   ├── prefs.dart                  # Prefs 封装（3 个键：dalanhai_v2/used_names/eula）
│   │   ├── island_logic.dart           # 打卡纯逻辑（streak/totalDays/doCheckin/CheckinResult）
│   │   ├── data_store.dart             # DataStore（ChangeNotifier，全局状态管理；**v2.9.11 关键：本地存档 dalanhai_v2 设备级单份，账号维度数据必须经 resetCheckinMirror() 会话边界重置——login()/logout()/main.dart 冷启动三处已挂，新增账号维度数据照此办理，见 §7 账号数据隔离坑**；v2.9.12：_persist 改 400ms 防抖 + catchError，clearAll 先取消定时器防旧数据回写，勿改回同步直写）
│   │   ├── data_store_provider.dart    # InheritedNotifier 注入
│   │   ├── seed_data.dart              # 7 条种子帖 + 70+ 敏感词 + 6 群定义 + 种子消息 + filterText()
│   │   ├── group_message_db.dart       # v2.9.14 群聊本地库（messages+group_meta 双表按 uid 分库 group_chat_<uid>.db，msg_id 游标；onUpgrade 迁移必须 PRAGMA table_info 取列名，见 §7 陷阱 12）
│   │   ├── media_path_map_db.dart      # 2026-12-10 离线图片映射库：media_path_map(mediaKey/stablePath/updatedAt) 单表独立库，MediaSignCache 离线兜底数据源（零签名 token 落盘）
│   │   └── auth_service.dart           # 认证服务（dev 本地模式，prod 接 SMS）
│   ├── services/                      # v2.6.1 媒体上传规范 + 云端对接层
│   │   ├── media_rules.dart           # 媒体规范常量（与后端 MEDIA_RULES 对齐：10MB/2048/4张、30MB/30s/1条）
│   │   ├── image_pipeline.dart        # 图片压缩（flutter_image_compress，两档 78→70，>10MB 拦截）
│   │   ├── video_pipeline.dart        # 视频转码（video_compress；①原始时长>30s 拒 ②转码 ③输出≤30MB≤30s 校验）
│   │   ├── cloud_api.dart             # API 客户端（统一 {code,msg,data} + oss put-sign 直传 + media/sign + 发帖；v2.7 /api/post/* 七方法；v2.9.6 增 follow/follow-status/followers/following/userProfile/userPosts/likedPosts/unblock/blocklist + updateProfile bio + @visibleForTesting httpClientOverride 注入；onAuthenticated 静态回调 = 鉴权后落库 hook；v2.9.9 增 sendDm/dm 会话/通知/密码找回 + v2.9.11 增 closeAccount()、searchUsers 返回带 closed；v2.9.12 增 **共享 http.Client 连接池（_shared()，host 变更才重建，勿改回每请求新建——keep-alive 依赖它）** + _putObjectStream 视频流式直传（openRead 边读边发，勿改回 readAsBytes）+ _ossDebug kReleaseMode 守卫（勿删守卫——debugPrint release 照打）+ signMedia postId int.tryParse 防御；v3.x badge v2 增 fetchBadgeV2（GET /api/v2/badge）+ reportBadgeWatermark（POST /api/v2/badge/watermark））
│   │   ├── cloud_models.dart          # 云端 DTO（CloudPost/CloudAuthor/PagedPosts/CloudComment/LikeResult/ReportResult/TagStat/AuthUser/LoginResult/CloudCaptain；v2.9.6 增 CloudUserProfile/Stats/Certificate/UserEntry/PagedUsers/FollowResult/FollowStatus + cloudCertIslandToLocal；v3.x 增 CloudBadgeV2——badge v2 五大类 + watermarks 回显）
│   │   ├── session_store.dart         # v2.7 JWT 登录态持久化；**v2.9.6 域名单点**：defaultBaseUrl=https://api.idalanhai.com 唯一线上域名（代码单点管理，restore 强制注入并清除设备端持久化旧 baseUrl 残留键 dalanhai_api_base）
│   │   ├── social_state.dart          # v2.9.6 社交全局状态单例：MeState（本人云端 uid 缓存，登出 clear）+ FollowState（关注状态 Map 缓存 + notifyListeners，toggle 成功才写缓存——详情页/他人主页双向实时联动）
│   │   ├── cloud_feed.dart            # v2.7 云端瀑布流 Loader（分页累积/筛选/触底加载/点赞同步/拉黑移除/签名预热，ChangeNotifier；代际守卫 _gen 勿删）
│   │   └── media_sign_cache.dart      # 时效签名缓存（900s 过期重取，missing→占位图；v2.7 增 urlForKey 裸 key 头像渲染；v2.9.12 增 prefetchKeys 头像批量签名（≤10/批）+ 过期淘汰 _purgeExpired + **渲染域名映射 _mapRenderUrl：签名 URL 的 OSS host → img.idalanhai.com（只换 scheme+host，签名 query 原样；改图片域名只动这里）**；登录/登出仍全量 clear 兜底）
│   ├── tabs/
│   │   ├── islands_tab.dart            # 航海报 + 四岛卡片
│   │   ├── port_tab.dart               # 港口瀑布流（单列时间线 v2.9.2；作者头像点击→他人主页）
│   │   ├── bazaar_tab.dart             # 闹市 Tab：消息中心 5 卡入口（v3.x badge v2：赞与收藏/新增关注/评论回复/转发与@/私信 + 水位回报）+ 岛屿社群 + 同好酒馆
│   │   └── captain_tab.dart            # v2.9.6 本人管理视角：hero 卡片（头像/昵称/航级标签占位/简介 + 竖排【编辑资料】【账号设置】双按钮）→ 统计栏（关注/粉丝可点弹列表）→ 征服证书横滚 → 航海日志/SAIL LOG 双 Tab（我的日志/点赞的日志）→ 页脚；**底部船员服务已收拢进账号设置页**；订阅 DataStore 打卡通知 → 600ms 去抖重拉 profile（统计联动修复，refreshDebounce 可测试注入）
│   ├── pages/
│   │   ├── island_detail_page.dart     # 详情页（大数字 + 21 天进度格 + 云端打卡；镜像同步传 totalDays 全历史口径）
│   │   ├── auth_page.dart              # 登录/注册（phone/email 云端 + password 本地 flag 模拟；**v2.9.11：登录成功后 _prefetchCheckinMirror 拉 4 岛云端打卡镜像回填——kCloudIslandKeys 循环 fetchIslandCheckin→syncIslandCheckins，静默容错**）
│   │   ├── post_detail_page.dart       # 帖子详情（多图轮播 + 点赞/举报）——本地种子数据
│   │   ├── cloud_post_detail_page.dart # 云端帖子详情（多图/点赞/评论/发评论；v2.9.6：本人无关注按钮、非本人金色关注按钮+顶栏···菜单收纳举报/拉黑、作者/评论头像点击→他人主页）
│   │   ├── user_profile_page.dart      # v2.9.6 他人主页/自身公开访客预览（同一页面双视角：头像区+航级标签+简介 → 关注/发消息/··· → 统计栏 → 证书横滚 → 日志流式列表；无编辑/无服务菜单）
│   │   ├── account_settings_page.dart  # v2.9.6 账号设置（入口=船长页 hero【账号设置】按钮）：顶部【账号ID】静态展示当前登录 uid（v2.9.9，只读无点击，MeState 缓存）→ 三分组【船员服务】联系船务长/打卡提醒 →【黑名单】黑名单管理（路由）→【其他】隐私政策 / 退出登录（v2.9.11 由「下船登出」改文案，逻辑不变）/ **注销账号（v2.9.11：⚠️红字条目，双层弹窗——确认 → 身份校验输入账号 ID 匹配才可执行，成功后清本地会话回首页）**
│   │   ├── edit_profile_page.dart      # v2.9.6 编辑资料（头像上传复用 avatar_upload + 昵称 1-12 + 简介 ≤100，内联红字报错规范）
│   │   ├── blacklist_page.dart         # v2.9.6 黑名单管理独立页（分页 + 解除拉黑；解除不恢复原关注关系）
│   │   ├── composer_page.dart          # 发帖（文本 + 4 图片槽等大 + 7 标签金系；多岛屿分发 + 压缩管线；v2.9.12 图片槽直存 Uint8List 压缩字节，勿改回 base64 dataUrl 中转）
│   │   ├── group_page.dart             # 群聊（消息气泡左浅米右金 + 输入栏；成员头像点击→成员主页，closed 拦截；v2.9.12 轮询挂 WidgetsBindingObserver 后台停/前台恢复，勿删 observer）
│   │   ├── dm_chat_page.dart           # v2.9.9 私信会话（10s 轮询 + v2.9.12 生命周期感知后台停/前台恢复；对方头像云端加载+点击→对方主页，closed 拦截）
│   │   ├── dm_conversations_page.dart  # v2.9.9 私信会话列表（金色昵称 + coral 未读角标）
│   │   ├── notification_list_page.dart # v2.9.9 消息中心（4 类互动通知聚合 + 全部已读；v3.x 增虚拟合并入口 'likes' 赞与收藏 / 'reply' 评论回复 / 'mention' 转发与@——并发拉两类合并按 id DESC，全部已读齐清两类）
│   │   ├── forgot_password_page.dart   # v2.9.9 密码找回（三步流：账号→验证码→新密码）
│   │   ├── password_settings_page.dart # v2.9.9 密码设置（设置/修改密码）
│   │   ├── profile_page.dart           # v2.9.9 补设密码的昵称补充页
│   │   └── splash_page.dart            # 2026-12-10 开屏页：铺满品牌启动图 + 等待 warmUpSession 就绪跳主页（4s 超时兜底/热启动 resumed 跳过；改启动逻辑前必读 §6 Splash 链路条目）
│   └── widgets/
│       ├── bottom_nav.dart             # 4 Tab + 居中凸起金色「+」发布按钮
│       ├── glass_card.dart             # 玻璃拟态卡片
│       ├── progress_grid.dart          # 21 天进度格（7×3）
│       ├── certificate_dialog.dart     # 征服证书弹窗
│       ├── eula_dialog.dart            # 航海守则弹窗
│       ├── signed_image.dart           # v2.6.1：attachKey→media/sign 时效 URL 渲染 + 占位图
│       ├── image_viewer.dart           # v2.9.4：PostImageGrid（1/2/3/4 图自适应网格，>4 截前4）+ showImageViewer 全屏预览（自研零依赖）
│       ├── avatar_crop_page.dart       # v2.9.5：1:1 头像裁剪页（拖动/捏合/圆形参考线）
│       ├── avatar_upload.dart          # v2.9.6：头像上传全流程抽取（选图→>10MB拦截→裁剪→压缩→put-sign直传→后端审核→返回 key；船长页/编辑资料页共用）
│       ├── user_avatar.dart            # v2.9.5：统一头像组件（OSS key→media/sign 900s 签名；data: base64 兼容；失败回退首字）
│       ├── alert_toast.dart            # v2.9.5：统一醒目报错 Toast（深底+红边框红字 2500ms）
│       ├── sail_level_tag.dart         # v2.9.6：航级身份标签（金色小胶囊；showSailLevelTag=false 完全不渲染，无空白占位）
│       ├── social_dialogs.dart         # v2.9.6：「···」更多操作菜单（举报/拉黑/取消）+ 拉黑专属二次确认弹窗（标准文案全站统一）
│       ├── follow_list_sheet.dart      # v2.9.6：关注/粉丝列表底部弹窗（仅展示）+ 黑名单弹窗（带解除）
│       ├── cloud_post_card.dart        # v2.9.6：公共日志卡片（样式=港口流 _CloudCard；他人主页/船长页双 Tab 复用；onAvatarTap 头像跳主页）
│       ├── profile_sections.dart       # v2.9.6：主页公共区块（ProfileStatsGrid 统计栏两行五项 + ProfileCertGallery 证书横滚 + ProfileSectionTitle），他人主页与船长页共用保证样式一致
│       ├── comment_section.dart        # v2.9.7：评论区全套组件（分层评论树/子回复折叠展开/长按菜单/点赞防抖/回复关系头部标签/_stripReplyPrefix/@高亮），改评论逻辑前必读 §6 comment_section 条目
│       ├── at_user_picker.dart         # v2.9.9：@用户搜索底部弹窗（详情页评论/楼中楼与发帖页共用；搜索框 autofocus 自动聚焦 + 空文本退格关弹窗兜底 + 结果按 userId 去重）
│       ├── mention_text.dart           # v2.9.9：正文 @提及渲染组件（正则解析 + sky 蓝高亮 + TapGestureRecognizer 点击「昵称精确搜索→跳主页」，评论区同口径；recognizer 按昵称缓存防泄漏；港口卡片/帖子详情正文已接入）
│       └── service_dialog.dart         # v2.9.6：showServiceDialog 联系船务长二维码弹窗 + showInfoDialog 通用提示弹窗（账号设置页用）
├── test/
│   ├── widget_test.dart                # 旧冒烟测试（「打卡」用例已过时：未适配云端登录闸门，失败非产品 bug）
│   └── captain_stats_sync_test.dart    # v2.9.6 船长页统计联动回归测试（MockClient 注入；打卡通知→统计刷新 + 登录闸门恢复两用例）
├── tools/
│   ├── find_btn.dart                   # adb 验收辅助：金色按钮包围盒+中心坐标（ViewImage 缩略图坐标系坑，见 §7）
│   ├── analyze_shots.dart              # 像素方差批量判定占位/真图（概率性故障验收，见 §7）
│   └── email_e2e_v2.js                 # 2026-12-21 邮箱登录长期在线 E2E 复核（全自动：captcha 算术题→发码→服务端 DB 读码→email/login→refresh 轮换→旧 refreshToken 重放防重放→业务接口→测试会话自清理；scp 到生产 /opt/grandblue 下 node 执行，勿在本机跑——Windows curl POST 卡死代理坑）
├── assets/
│   ├── fonts/Cinzel-Variable.ttf       # Cinzel 字体（125KB）
│   └── images/
│       ├── icon.png                    # 品牌图标（帆船+灯塔+巨浪+海鸥，1024×1024）
│       ├── splash_brand.png            # 2026-12-10 品牌启动图（1080×2400 Pillow 预渲染，三端同源，重新生成方式见 §6 Splash 链路）
│       └── wechat-qr.jpg               # 客服微信二维码（H5 复用）
├── android/                            # Android 工程（已配置 release signing 结构 + 国内镜像）
├── ios/                                # iOS 工程（Info.plist 5 项合规已加：加密声明/全屏/竖屏/相机/相册权限）
├── codemagic.yaml                      # iOS Codemagic CI 配置（从 H5/Capacitor 改写为 Flutter pipeline）
├── pubspec.yaml                        # 依赖 + 字体 + 资产声明
└── AGENTS.md                           # 本文件

../copyright-materials/                 # 软著申请材料（父目录，不在本仓库内）
├── 程序鉴别材料-大蓝海移动应用软件V1.0.pdf   # 源码前30页+后30页，每页50行，共60页
├── 文档鉴别材料-...-用户手册.pdf          # 60页手册：23张图(图3-1~图9-5)统一207×450pt，纯文字页≥30行
├── gen_program_pdf.py                  # 程序鉴别材料生成脚本（改代码后重跑）
├── gen_manual_pdf.py                   # 手册生成脚本（FIGURES锚点系统+TIPS/QUICKREF迭代填充+TARGET_PAGES=60）
├── gen_login_mockups.py                # 4张登录页配图生成（按 auth_page.dart+theme.dart 真实渲染绘制）
└── screenshots/                        # 全部配图：s01~s19 真机截图 + mock_login_*.png + mock_logout_confirm.png + _statusbar_strip.png(真机状态栏裁切)
```

---

## 4. 设计规范（与 H5 一致，必须遵守）

### 4.1 配色（H5 `:root` CSS 变量 → AppColors）

| 颜色名 | AppColors 常量 | 值 | 用途 |
|---|---|---|---|
| abyss | `AppColors.abyss` | `#04101F` | 最深底色（背景、文本色） |
| deep | `AppColors.deep` | `#0A1F3D` | 次深色（按钮背景） |
| ocean | `AppColors.ocean` | `#123A6B` | 主蓝（岛屿、按钮） |
| foam | `AppColors.foam` | `#BFE3FF` | 浪花（today 描边、副标题） |
| gold | `AppColors.gold` | `#E8B84A` | 帝国金（强调色） |
| goldLight | `AppColors.goldLight` | `#F7D77A` | 金渐变亮端 |
| goldBright | `AppColors.goldBright` | `#FFF3C4` | 金色文字渐变最亮 |
| copper | `AppColors.copper` | `#B7702B` | 金渐变暗端 |
| coral | `AppColors.coral` | `#E45B3A` | 旗帜红（红点、警告） |
| parchment | `AppColors.parchment` | `#F1E4C6` | 羊皮纸 |
| inkLight | `AppColors.inkLight` | `#3B2708` | 证书文字色 |
| sub | `AppColors.sub` | `#8FA6C4` | 次要文本 |
| goldHalf | `AppColors.goldHalf` | `gold@50%` | 渐变线（const 上下文用） |
| goldBtnText | `AppColors.goldBtnText` | `#2A1A05` | 金色按钮上的深色文字 |

**v2.9.11 文字层级常量（2026-11-17 色彩对齐 H5 定版，改文字色一律用这组，别散落硬编码）**：

| 常量 | 值 | 语义 |
|---|---|---|
| `AppColors.textPrimary` | `#EAF2FF` | 主正文（H5 body color；岛屿名/帖子正文/评论/群消息/弹窗正文/昵称类另用 #F4FAFF） |
| `AppColors.textSecondary` | `#8FA6C4` | 次级辅助 = `sub` 同值（slogan/签名/消息预览/未选中导航） |
| `AppColors.textTertiary` | `#8FA6C4` | 时间/计数弱小字（与 secondary 同值，语义分层保留扩展位） |
| `AppColors.textHint` | `#5A7099` | 输入框 hint 占位（H5 ::placeholder；`placeholder` 常量已同步此值） |
| `AppColors.cardBorder` | `sky@12%` | 卡片统一细边框（H5 .post 边框口径） |
| `AppColors.cardShadow` | `0 6px 16px black35%` | 卡片统一柔和阴影（const List<BoxShadow>，引用勿重写） |

> 聊天气泡既定规范：**左侧对方气泡浅米色 `#F1E4C6` 墨字、右侧己方气泡金色渐变深棕字**（群聊 + 私信两处已落地，深蓝气泡已移除）；@高亮仍为 sky 蓝、置顶金标/红点/证书羊皮纸不动。

### 4.2 关键视觉规范

- **金色渐变文字**：用 `ShaderMask` + `AppColors.titleGoldGradient`（顶栏标题/船长名字）或 `AppColors.goldTextGradient`（大数字）
- **波浪 SVG**：用 `CustomPainter`，2 条波浪 path（opacity .25 + .4），底部 44px 高
- **罗盘装饰**：70x70 CustomPainter，opacity 0.10，放在 _TopBar 右上角（被 ClipRect 限制不溢出）
- **emoji 图标**：底栏用 🏝️⚓🧭 + CustomPaint 房屋 SVG（闹市），未选中用 `ColorFiltered` 矩阵去饱和度 40% + `Opacity(0.75)`
- **发布按钮**：54x54 圆形金色渐变 + 68x68 虚线圆圈（40 个 dash）+ CustomPaint + 号（stroke-width 3.0）

### 4.3 已知约束（绝对不能违反）

- **「戒色岛」必须叫「清心岛」**（Adult Content 审核风险）
- 整体定位「习惯记录工具」，12+ 分级
- 无 IAP、无广告 SDK（首版）
- icon 不得含文字（App Store 约束）
- iOS Bundle ID: `com.kaitengguan.dalanhai`（不要改）；Android applicationId: `com.haohaixingchen.dalanhai`（软著包名，不要改）
- Android release 签名：`android/dalanhai-release.jks`（alias=dalanhai，有效期 10950 天）+ `android/key.properties`，两者均 gitignore 不入库；release 构建已禁用 debug 签名降级

### 4.3.1 Android Release 签名档案

> ⚠️ 高危重要资产：丢失后该安卓包无法迭代更新，无法补发，不可恢复！

- jks 文件名称：dalanhai-release.jks
- 存放路径：android/dalanhai-release.jks
- 密钥别名 alias：dalanhai
- 密钥库密码 & 密钥密码：bDqnb0BAJXyo9QilHWtu8DDP
- 加密算法：RSA 2048
- 有效期：10950天
- SHA256指纹（支付宝开放平台使用）：
  `F5:27:FE:30:E2:ED:50:F2:E5:EE:85:87:05:5B:8A:A3:22:3C:A4:5B:64:E3:E0:53:EA:C1:C7:D8:FA:25:F7:0B`
- 绑定包名：com.haohaixingchen.dalanhai
- 用途：华为应用市场、安卓全渠道 release 包签名
- 备份要求：离线网盘 + 独立密码管理器两处备份，禁止提交到 git
- 客服微信 `abccba978`，邮箱 `gktvipyx@163.com`，开发者 `kaiteng guan`
- 认证用真实短信/邮件服务（**非演示验证码**，P2 阶段选型）
- **软著著作权人 = 杭州浩海星辰数字科技有限公司**：申请表、源码 PDF、手册三处统一，源码注释中不得出现个人著作权署名

---

## 5. 当前进度

### ✅ 已完成

| 阶段 | 内容 |
|---|---|
| P0 脚手架 | 主题/字体/底栏/4 Tab 占位/数据层 |
| P1 岛屿 | 航海报 + 4 岛卡片 + 详情页 + 21 天进度格 |
| P2 船长 | 登录/注册 + 船长档案 + 证书墙 + 服务列表 |
| P3 港口 | 瀑布流 + 帖子详情 + 发帖（含真实图片选择/压缩）+ EULA |
| P4 闹市 | 群列表 + 群聊 |
| P5 代码 | iOS Info.plist 5 项合规 + Codemagic 流水线 + 品牌图标 + Android 签名结构 |
| UI 1:1 复刻 | 2026-08-07：14 个 UI 文件对照 H5 CSS 逐项重写（渐变文字/光晕/波浪/罗盘/羊皮纸证书/emoji 底栏等全部对齐），`flutter analyze` 0 issue |
| 软著材料 | 2026-09-16 首版 → **2026-10-21 补正版**：补正通知书（流水号 2026R11L3218139）两缺陷已修——①软件名改「大蓝海移动应用软件」②手册补 23 张界面截图（图3-1~图9-5，统一 207×450pt，4 张登录页按 auth_page.dart 真实渲染绘制+真机状态栏裁切）；60 页、纯文字页全部 ≥30 行；12 项自动审计全过 |
| **2026-11-09 冲刺**（全部模拟器 adb 自动化 E2E 验收，逐项日志+截图双重确认） | ①**发帖定位链路终局修复**：`_onTabSelected` 改 `appTabIndex.value=i` 单一向源（旧版只 setState 导致第二遍发帖不切 tab）；定位弃用 GlobalKey（ctx 恒 null 死路）→ idx==0 直接 `animateTo(0)` + 高亮走 postId 比较；②**多岛屿分发**：后端 `post_island` 多对多表（存量回填 + ON DELETE CASCADE）+ composer 传全部勾选岛 `islands[]`；③**多图网格+大图预览器**（零新增依赖自研）；④**全岛打卡按钮置灰**（done 参与禁用 + 守卫只信云端日期——模拟器 UTC 时区与云端 Asia/Shanghai 偏移会让本地镜像误报已打卡）；⑤**岛屿页分享日志发帖闭环**：ComposerPage +`initialTags` 预选岛标签 → 成功 popUntil 回港口 + 分类信号跟随最终帖子的岛标签（`kPortIslandFilterSignal`；⚠️ 两套岛屿 key 命名空间：UI chip=本地 id `qingxin/zaoshui`，后端=`clear-mind/early-sleep`，发信号必须 `cloudIslandToLocal` 转换）；⑥**底部发布入口固定落【全部+最新】**（`kPortFeedAlignSignal` broadcast Stream + 未匹配保留 pending 重试 3 次×700ms 补偿）+ **CloudFeedLoader 代际守卫 `_gen`**（迟到的旧筛选响应覆盖新列表 → 过期丢弃）；⑦**船长页头像修改全流程**（前端裁剪/压缩/直传 + 后端 PATCH nickname 补 Green 文本审核 + profile 头像 OSS HEAD 二次校验）；⑧**统一表单报错规范**（§7.1）；⑨**头像重置 bug 修复**（DataStore.login 重建 Captain 丢 avatar → +updateNickname 只改名 + 冷启动/登录 fetchMe 回填） |
| **2026-11-10 冲刺（v2.9.6 社交 + 统计联动 + 环境治理）** | ①**后端 v2.9.6 已上线生产**（备份锚点 index.js.bak-v2.9.5 + grandblue.db.bak-20261110）：users 补 bio/sail_level、新表 user_follow/app_settings、reports.type+user；接口 9+ 新增（follow toggle/follow-status/followers/following/user profile 全历史统计+证书派生/user posts/liked-posts 自动过滤拉黑/unblock/blocklist/admin settings 航级开关/admin sail-level）；profile bio 编辑（送审）；report type=user；**双向拉黑 isBlockedPair 全站拦截**（详情/点赞/评论/关注/主页 404/403）+ 拉黑瞬间双向清空关注；自测 test-social-api.sh 42 PASS + 全量回归 181 PASS（4 失败=频控/清理时序既有项）；②**Flutter 社交全量**：他人主页/自身公开预览双视角、日志详情关注按钮+···菜单（拉黑标准文案二次确认）、船长页双 Tab（我的日志/点赞的日志）+ 证书横滚 + 统计栏、FollowState 全局关注状态单例、航级标签 UI 占位（后台开关 enable_sail_level_tag 控制）、头像点击全站跳主页；③**打卡统计联动修复**：v2.9.6 重写船长页后统计成一次性快照+无 DataStore 监听 → IndexedStack 常驻卡死——CaptainTab 订阅 DataStore 600ms 去抖重拉 profile；**口径统一**：checkins 镜像只有 21 天窗口会缩水 → 补解析后端 total（全历史）+ AppData.cloudTotals 持久化 + totalDaysOf 云端优先（岛屿卡片/航海报与船长页同口径）；Pixel7 实测打卡后船长页 2→3 实时更新；④**Flutter 域名统一锁定** `https://api.idalanhai.com`（session_store 单点 + 清设备旧 baseUrl 键；裸 IP 不可路由——3000 仅监听 127.0.0.1）；⑤**环境治理**：C 盘清 ~1.15G（.gradle 907M 废弃缓存——GRADLE_USER_HOME/PUB_CACHE 已迁 D:\FlutterCache；gradle wrapper 切 -bin 防膨胀；node_modules 51M 清）；⑥**release 联网阻断修复**：main/AndroidManifest.xml 补 INTERNET 权限（Flutter 新模板只给 debug/profile）；⑦**船长页入口收拢**：hero 卡片竖排双按钮（编辑资料/账号设置）+ 底部服务菜单移除收进账号设置页（三分组）+ 黑名单管理独立路由页；⑧联动回归测试 test/captain_stats_sync_test.dart 2 用例（MockClient 注入） |
| **2026-11-10/11 冲刺（v2.9.7 评论系统 v2，全部模拟器 adb 自动化验收）** | ①**后端 v2.9.7 已上线生产**（备份锚点 index.js.bak-v2.9.6 + src/db.js.bak-v2.9.6；详见 §11.4 v2.9.7 增量）：评论/子评论/评论点赞/删评论/删帖级联/@用户搜索全套接口 + comments 三列迁移 + comment_likes 表；自测 test-v297-comments.sh 全过；②**Flutter 评论区组件** lib/widgets/comment_section.dart：分层评论树（子回复缩进、场景B头部「A ↩ B」纤细箭头关系标签、正文剥离历史预填 @前缀 `_stripReplyPrefix`）、长按 500ms 菜单（复制/删除按权限显隐）、❤️点赞防抖、子回复折叠（默认前2条+「查看余下X条回复」+转圈loading+收起回复）、【作者】标识、统一日期、空态「暂无评论，快来抢沙发」；③**回复输入框**：预置 @昵称置灰固定前缀（prefix Widget 内部不可编辑、空文本退格整体删除 `_commentFocus.onKeyEvent`）、hint 回复@xxx、空内容置灰、@用户搜索弹窗（头像+模糊搜索，删字到光标前紧邻单独@才唤起——半角/全角＠兼容，删字自动收起）；④**删帖**：作者···菜单+二次确认+后端级联清理+`kPostDeletedSignal` 船长页同步；⑤**计数/刷新对齐**：`kCommentCountChangedSignal` 船长页同步评论计数、船长页+他人主页 RefreshIndicator 下拉刷新、评论点赞 FollowState 联动；⑥dalanhai-app git init（本地 master 15+ commit 待 push）；grandblue-server 仍无 git |
| **2026-12-12 冲刺（v2.9.18 封禁体系上线，前端零改动零发版）** | **后端账号封禁 + 黑名单 + 归档台账全栈落地（详见前端仓 §11.4 增量与后端仓 AGENTS.md 12-12 行）**：①封禁机制——`banned_accounts` 黑名单（注册/发码三路闸口拦截）+ `users.status='banned'`（四条登录路 403 + middleware `status!=='normal'` 即时全接口踢下线 + @搜索/提及不可见 + 主页/卡片匿名化）+ **ban_log 审计台账**（uid/手机号/昵称快照/原因/操作人/status/lifted_at 解封流转，线上唯一数据源，证据 JSON 仅辅助备份）；②三案处置（事务化脚本模板已固化）：uid498 键政 / uid563 键政（注册即连发 4 帖政论）/ uid431 昵称侮辱——内容下架/群聊 revoked 墓碑/评论删除/黑名单防转世，证据与台账留痕 `/opt/grandblue/evidence/`；③顺带：uid448 头像违规重置 avatar=NULL、群消息 1233 定点撤回（四重 WHERE 锁单行）、**修复存量漏洞 flashCodeLogin（POST /api/login/sms）从未校验 closed/banned**；④**前端呈现零改动**——banned 用户的可见性全部由后端口径控制（主页匿名化/搜索不可见/卡片 author 匿名），App 无需发版；⑤运营观察：键政用户引流观望（498 处置后 4h 新注册 563 继续输出），Green 能拦 uid560 political_negative_group×2 但纯文字政论打分不够 90——「新号冷启动期 + 高风险标签二次人审」风控待立项 |
| **2026-11-11 下午冲刺（@提及系统 + 匿名图片 + 吸顶栏，全部模拟器 adb 验收）** | ①**船长页批量操作栏吸顶（commit 4572d10，仅改 captain_tab.dart）**：批量模式【全选/删除选中/退出批量】banner 触顶后固定在船长导航栏（_TopBar）正下方、回滚解除——锚点=CaptainTab 视口顶部（IndexedStack Expanded 顶边=导航栏底边）；吸顶时流内 banner `IgnorePointer+Opacity(0)` 原位保留高度（列表零跳动），可见副本 `Stack>Positioned(top:0)` 渲染同一 `_buildBatchBar()`（样式/回调同源）；仅批量模式生效，切 Tab/退出批量重置 `_batchBarStuck`；②**密码登录占位文案**：`手机号 / 邮箱 / 创始人账号` → `手机/邮箱/大蓝海账号`（app 071108f + server b2fd11d 注释对齐；⚠️ 密码登录 tab 仍是本地模拟登录 auth_page.dart TODO，不走后端 /api/login）；③**未登录港口图片不加载修复（server 29c0ddf 已部署，备份 index.js.bak-20261111-125211）**：根因=`POST /api/media/sign` 挂 authRequired 游客 401 → 前端签名缓存吞异常返回 null → 占位图；修复=authRequired→optionalAuth（复用现成中间件）+ 匿名 media_sign_log 记哨兵 userId=0 + `checkMediaSignGate` userId=0 跳过用户维度仅按 IP 频控（否则全游客共享 0 号桶 120张/分钟误伤）——**前端零改动**，点赞/评论/发布等 authRequired 全部未动；未登录端测 5 项全过（图片渲染/4图田字格/预览器/三拦截）；④**发布页 @ 用户搜索弹窗（commit 52a5936）**：详情页私有 `_AtUserPicker` 提取为公共 `lib/widgets/at_user_picker.dart`，composer 主输入框接入同款触发（光标前紧邻单独 @/＠ → 唤起；选中插入 `@昵称␣` 光标后置；createPost 无 atUserIds 不记 uid）；**顺带修了评论区两个从未生效的隐性 bug**：`_closeAtPicker` 从未赋值（?.call() 打 null）+ 弹窗搜索框 autofocus 抢焦点致主框删字检测永不触发；⑤**正文 @ 高亮跳转 + 弹窗自动聚焦（commit 3257d60）**：新建公共 `lib/widgets/mention_text.dart`（正则/sky高亮/昵称精确搜索跳主页同评论区口径，recognizer 缓存防泄漏）接入港口卡片正文+详情正文；AtUserPicker 恢复 autofocus + 搜索框空文本退格关弹窗兜底 + 回填后 refocus 主输入框；⑥**@搜索重复用户修复（app a42a72c / server a942470 已部署，备份 index.js.bak-20261111-144604）**：根因=生产库 uid=1（founder 系统账号）与 uid=12（真实用户）同名「大蓝海创始人」——SQL 单表不可能返回重复行，userId 去重滤不掉不同 uid 同名条目；修复=后端 users/search 加 `AND account_type != 'founder'`（系统账号不参与社交 @）+ 前端 AtUserPicker 结果按 userId 去重防御；验收：搜「海」单条/回填/跳转主页 61 日志=uid=12 确证；⑦**未登录点 @ 弹错误 toast 修复（app 2cebfd9 / server 80cfb74 已部署 bak-20261111-151506）**：根因双层=前端 @ 点击写死登录拦截（MentionText + comment_section 两处 hasToken→「请先登录后再点亮航标」，是④对齐口径时错误带上的）+ 后端 users/search authRequired 游客必 401；修复=前端两处删拦截（跳主页=游客可读）+ 后端改 optionalAuth（游客哨兵 userId=0）；未登录自测 4 项全过（正文/评论 @ 直跳主页无 toast、点赞/关注拦截原样、高亮不变）；⚠️ 教训：用户手动操作模拟器会污染 adb 自测读数，验收前先确认画面是自己的操作结果 |
| **2026-11-11 冲刺（v2.9.8 置顶/批量删除 + 生产部署 + 粉丝数乐观更新）** | ①**UI/交互精修一批**（逐项模拟器验收）：评论时间统一 `yyyy-MM-dd HH:mm:ss`；抖音式布局对齐（主帖+评论/子回复 时间/点赞右侧统一基准线 Expanded+right:4、超长昵称 ellipsis 截断）；评论正文 @用户名 TapGestureRecognizer 点击跳主页（GET /api/users/search 精确匹配）；编辑资料页简介回显（`_load()` 补拉 /api/user/:uid/profile，根因=/api/user/me 不下发 bio）；②**日志置顶+批量删除全栈**（后端 v2.9.8：posts.is_top 列幂等迁移、PATCH /api/posts/:id/top 仅作者+单人上限1条同事务清旧、POST /api/posts/batch-delete 仅本人+任一非法 id 403 全量不删+级联清理、排序 is_top DESC,id DESC；前端 commit b170fc4+7b6945a：CloudPost.isTop/copyWith、置顶金标 Positioned(top:10,right:10)、长按菜单 Sheet+替换确认+批量操作栏、乐观更新+finally 释放 _topBusy、`_loadProfile(silent)` 空终态；**⚠️ CloudPostCard 外层 GestureDetector 必须 HitTestBehavior.opaque**——默认 deferToChild 下卡片空白装饰区不参与命中，「空白区长按」从未生效）；③**网络层健壮性**：cloud_api._request 连接+读响应各 15s 超时（TimeoutException→ApiException，防后端失联时 _topBusy/_loadingPosts 永久锁死无限转圈）；AndroidManifest `usesCleartextTraffic=true`（过渡期兼容生产 http 签名 URL，后端部署后为无害冗余）；port_tab `_onFilterChanged/_onSortChanged` 在 _cloud==null 时调 _retryCloud()（消除种子死锁——云端首拉瞬时失败静默回落种子后切筛选/排序 no-op 卡死）；④**后端 getUgcOssClient 加 secure:true**（ali-oss 默认签 http:// 明文 URL，Android 9+ 禁明文→图片全占位；同 URL https 实测 200）；⑤**生产部署 v2.9.8（2026-11-11 由 AI 经 SSH 直连执行）**：安全组加白 112.10.221.79/32 后——备份 index.js.bak-20261111-095542+src/db.js.bak-20261111-095542 → scp index.js+src/db.js → node --check → pm2 restart grandblue → 日志确认 is_top 迁移自动执行+health OK；服务端零数据变更冒烟（置顶空操作 wantTop=当前值/batch-delete 非法 id 验路由/media/sign 验 https）；Pixel7 生产包全套自测过（三轮发帖定位/置顶金标/替换确认/取消置顶不锁死/图片/打卡/评论删/批量删，posts 总数 67 部署前后一致零污染；**⚠️ .env FOUNDER_USER=dalanhai 是 uid1 role:founder，App「大蓝海创始人」是 uid12——403 只有日志作者可置顶是正确权限行为**）；⑥**粉丝数关注/取关刷新不同步修复（commit bc055b2）**：根因=端侧 POST 偶发迟滞（后端实测 0.18s 秒达无任何问题）——POST 未落库时下拉刷新 GET 先到拉到旧值；修复=`_toggleFollow` 乐观更新（点击瞬间 FollowState.set 翻按钮+`_applyLocalFollowers` 本地±1粉丝数，成功 `_loadProfile(silent:true)` 对账、失败回滚+toast）+ `_onRefresh` 先 await `_pendingToggle` 再拉数据 + `CloudUserProfile.withFollowers` 拷贝构造；Pixel7 验收：取关→0/关注→1（核心场景）+二轮循环全过；⑦**数据疑云三次排查**（均无损失）：「船长62」空白号=测试包连本地库真实手机号自动建号（备份后清 293 测试帖+uid62）；「图片全没了」=游客态 media/sign 强制 JWT 防爬设计+http 明文占位（非误删，生产 66 帖 attachKeys/OSS 全完好）；「港口变回 H5」=debug 包种子死锁（见③） |

| **2026-11-15 冲刺（v2.9.9 消息中心 + 密码找回 + v2.9.10 群聊接入，全部模拟器 adb/curl 自动化验收）** | ①**邮箱输入全角归一化（app 6c41381）**：Gboard 拼音键盘手输 `.`→「。」、`@`→全角＠（小屏肉眼难辨），前端正则只认半角 → 误拦李雷 gmail；修复=`AuthService.normalizeEmail`（＠→@、。/．→.）`isValidEmail` 内部先归一化，auth_page 邮箱两处读取点（发码/登录）校验与请求共用同一归一化值（后端正则也只认半角）；输入框展示保持原样；②**找回密码双分支全栈（app 553ffdf / server 6468697 已部署，备份 index.js.bak-20261115-182220）**：`/api/sms/code`、`/api/email/code` 加 `purpose=reset`（reset 不自动注册、未注册 404、冷却按 purpose 分桶，login 原逻辑零变化）+ `POST /api/password/reset`（仅手机/邮箱，purpose=reset 一次性核验复用登录风控口径，bcrypt 更新，成功不自动登录）；Flutter 找回密码页弃本地模拟接真实 API，成功 toast 后 pop 回登录页；**Email reset 发码豁免 captcha**（找回页无验证题 UI，风控闸门+3条/h/邮箱+10条/h/IP+60s 冷却兜底）；李雷/创始人两账号真实短信+邮件收码全链路验收（新密码 666666）；③**HTTP 401 业务文案透传（app cde8b0f）**：`cloud_api._request` 原 401 一律替换「登录已失效，请重新登录」吞掉后端「账号或密码错误/账号不存在/未设置密码」→ 改为优先透传 body.msg 解析失败回退默认文案（token 失效场景后端 msg 本就相同行为不变）；④**船长页日志列表登录态刷新修复（app 98879fd）**：IndexedStack 常驻 initState 只跑一次，冷启动未登录态 _loadPosts 401 失败后登录新账号 `_onStoreChanged` 只重拉统计不重拉列表 → 统计对了列表仍空；修复=去抖回调里 `_loadProfile()+_loadPosts()` 一起拉；⑤**消息中心（server 5c155f0 已部署 bak-20261115-205815 / app d09ea56）**：新表 notifications（like_post/like_comment/reply/mention）+ dm_conversations/dm_messages；埋点=帖子赞/**⚠️ Flutter likePost 走 `/api/post/:postId/like`（该路由必须埋），`/api/posts/:postId/like` 旧路由也埋（单请求只走一条）**+评论赞+评论（reply 通知被回复者、mention 通知 atUserIds 并与 reply 去重）；接口 unread 4 类计数/平铺列表（聚合「磐石、南十字等4人点赞了你的航海日志」由前端按 postId/commentId 分组）/read 批量/read-all；私信 POST /api/user/dm（拉黑禁止、founder 拒收、500 字上限）+会话列表（未读）+会话消息（打开即置已读）；Flutter：闹市 5 个大圆角方形入口一行 Expanded×5（评论获赞=气泡内嵌红心自绘 Stack、角标>99 显 99+、未登录整体隐藏）+ 4 类共用通知列表页（like 聚合+全部已读+空态「暂无消息，等待船员互动」）+ 私信会话/聊天页（10s 轮询、失败回填）+ 详情页 `initialCommentId` → `CommentSectionState.scrollToComment`（等首屏 loadFirst → 逐页 loadMore → 子评论展开根线程 → ensureVisible+金色边框高亮 2s）；⑥**群聊后端接入 v2.9.10（server e7e3b75 已部署 bak-20261115-220456 / app c837ace）**：新表 groups（g001-g006 seed 幂等）/group_msg/user_group_unread（PK uid+group_id）；接口 list（member_count=发过言去重 uid 动态统计、unread=动态 COUNT(msg_id>last_read_msg_id) 无需推送）/info/msg 分页（last_msg_id 上拉更早）/POST msg（登录+Green 线上审核（实测已启用）+**本地敏感词兜底词表** GROUP_LOCAL_BANNED_WORDS 第二道闸）/POST read UPSERT；Flutter：闹市群列表登录→云端渲染（未读角标时间右侧）未登录→seed 降级、点击登录直进群免邀请、未登录弹「需要登船」引导、seed 群 id→g00x 映射 `_seedToCloudId`；群聊页乐观发送（负 msgId 临时气泡→回执替换→失败 toast 回填）+滚动到顶上拉分页+10s 轮询+空输入置灰+头像 UserAvatar+sys 邀请文案移除；自测 9/9 过；测试残留：g001-g003 有群消息（训练日志 25 条等），上线前清库 `DELETE FROM group_msg; UPDATE groups SET member_count=0;` |
| **2026-11-16/17 冲刺（v2.9.11 对比度优化 + H5 色彩对齐 + 注销功能全栈落地，全部 Pixel7 adb 自动化验收）** | ①**文字对比度优化**：colors.dart 新增 textPrimary/textSecondary/textTertiary/textHint/cardBorder/cardShadow 六组 const 常量，38 文件按语义套用（金色/底色/布局零改动，git diff 扫描确认无误改）；②**色彩对齐 H5 原版**：常量值级切换（正文 #EAF2FF、辅助 #8FA6C4、hint #5A7099、卡片边框 sky@12%、阴影 0 6px 16px black35%、名字类 #F4FAFF、列表卡渐变 ocean@55%），聊天气泡既定规范落地（左浅米 #F1E4C6 墨字 / 右金渐变 深棕字，群聊+私信两处），composer 未选中标签纠回金系；③**4 图片槽等大 bug 修复**：Row 内 Padding 内缩改 SizedBox 独立占位（composer_page 1 处）；④**私信/群聊头像跳转 + 发消息链路**：dm_chat 补 _peerAvatar 加载+点击跳主页、群聊 _Avatar 全员可点跳主页、他人主页【发消息】由占位 toast 改 push DmChatPage；⑤**账号注销功能全栈落地（按 §12）**：后端 users.status 迁移 + POST /api/account/close 匿名化事务 + closed 全链路拦截（登录/续期 401、搜索排除、profile 匿名清零、dm/follow 403、群聊快照实时匿名覆盖）+ Flutter 注销入口（账号设置【退出登录】改文案 +【注销账号】⚠️双层弹窗身份校验）+ closed 渲染（作者/@提及点击无响应或静默、关注按钮/操作行隐藏）；本地 API 自测 23/23 PASS；**生产真实注销 uid12 验收通过**（库确认 closed/昵称改写/手机号释放）；⑥**注销后同手机号重注册打卡残留修复**：根因=Flutter 本地存档 dalanhai_v2 设备级单份不隔离账号，DataStore.resetCheckinMirror() 会话边界重置（login/logout/冷启动三处）+ 登录后 4 岛云端回填（auth_page _prefetchCheckinMirror + main.dart refreshCheckinMirror）+ 后端注销事务加 DELETE user_island_checkins（uid12 残留 15 条已清）；§12.1.7/12.2.2 规范同步改版（打卡注销即清） |
| **2026-11-18 冲刺（v2.9.12 安全/性能 9 项 + 图片域名切换，单测 6/6 + Pixel7 adb 验收）** | ①cleartext 出主 manifest（release 恒 HTTPS，debug 保留）；②_ossDebug kReleaseMode 守卫；③CloudApi 共享 http.Client（keep-alive 连接池，host 变更重建，httpClientOverride 测试注入语义不变）；④MediaSignCache.prefetchKeys 头像批量签名（≤10/批）+ _purgeExpired 过期淘汰；⑤composer 图片 Uint8List 直存（去 base64 中转省 33% 内存）；⑥DataStore 400ms 防抖写盘 + catchError（clearAll 先取消定时器防旧数据回写；拆分 key 存储未做）；⑦dm/group 轮询 WidgetsBindingObserver（paused/hidden 停、resumed 立即拉+恢复；/proc/net/tcp 实测后台 0 连接）；⑧视频 _putObjectStream 流式直传（openRead 边读边发，120s 超时）；⑨compressImage 二档复用首档输出 + signMedia postId int.tryParse 防御；⑩**渲染域名 img.idalanhai.com**（_mapRenderUrl 单点，签名 query 跟随，curl 实测 200/无签名 403；新单测覆盖 host 替换 + 参数保留断言）；回归用例落 test/regression_fixes_test.dart（防抖/分批/防御/域名映射） |
| **2026-11-18 下午（服务端迁移 + 匿名放行回归，curl + Pixel7 adb 验收）** | Node .env 迁 HOST=0.0.0.0/PORT=8080（两行外零改动，nginx 反代跟随）；部署生效后四接口探针：media/sign 匿名 200 / user-me 401 / like 401 / posts 401 —— **匿名放行只覆盖 media/sign 签名通道**；模拟器匿名态（pm clear）与登录态（uid23 App UI 登录）港口页图片渲染一致 |
| **2026-11-18 晚（ESA 图片域名事件，curl 矩阵 + 24 轮 + 13 轮复测）** | 排障三层实锤：①ESA 边缘节点质量参差（8 节点 2 个 TCP 死、多数 TLS 秒断、正常节点回源 9-12s）②工单定性双重鉴权冲突 → App 端 `_mapRenderUrl` 剥离签名 query（Uri 重建防尾随 `?`）③最终 13/13 图片恢复（匿名 7 + 登录 6） |
| **2026-11-19 凌晨（Green 审核 404 修复，仅后端 2 文件）** | ①`moderateImage` 送审 imageUrl：`ugcSignedUrl(600)` → **ESA 无签名直链** `https://img.idalanhai.com/<key>`（规避国内 Green 节点跨境下载香港 OSS 404）②`imageModerationPlus` 重试循环（1+2 次尝试、单次 `IMAGE_TIMEOUT_MS=12s` 可 env 调、间隔 500ms）+ `cipRpc` 支持 `opts.timeoutMs`；③兜底 fail-closed 不变。生产实战：uid23 发图帖重试第 3 次成功入库（前 2 次 ESA 偶发 404 被兜住），composer-post 回调 + feed 展示 ✓；敏感词文本帖 403 拦截链路 ✓。遗留观察：Green 经 ESA 下载仍偶发 404（重试兜住，若持续 3/3 失败再评估 Green 切香港 region / OSS 迁国内） |
| **2026-11-19 凌晨二（多图 429 + 预上传 + 审核文案 + 上传失败日志）** | ①risk.js 图片配额默认 5→20（**.env 残留 5 覆盖代码 —— 部署遗漏实锤**）+ postsLimiter 独立计数器 10/min/IP ②composer 预上传串行泵 + 发布按钮上传就绪才启用 ③带图帖 loading 文案「图片审核加载中，请耐心等待」④ImageUploadFailure 结构化分类日志（实机命中 network/risk_limit，响应形态实锤 file_validate=「不支持的图片格式」、sign 形态 RequestTimeTooSkewed）；probe 帖已清理（DELETE `/api/posts/:postId` **复数路径**，单数 `/api/post/:id` 是 404） |
| **2026-11-21 下午（支付宝支付后端模块全链路验收闭环 ✅，详见 §13）** | grandblue-server 新增支付模块（src/alipay.js + orders 表 + 三接口）：预下单 RSA2 签名 / 异步 notify 验签（字节级，剔 GBK 转码坑）/ 幂等防重发货 / 定时查单兜底（5min 扫描 + 30min 自动关单）；**0.01 元真实订单全链路生产验收通过**（scheme 二维码扫码付款 → 真实 notify → PAID，交易号 2026112123001470161403747523，0 验签报错）；密钥三件套已配好入服务器 .env（AppId 2021007121620744，应用公钥/支付宝公钥均已验证生效），**平台配置与密钥不再动**；Flutter 端支付页面待开发（对接契约见 §13，入口计划放开服公告） |
| **2026-12-01（后端仓版本托管：GitHub Private 建仓 + 首推 + 说明书）** | grandblue-server 建 GitHub **Private** 私有仓 `github.com/g773831275-droid/grandblue-server`（分支 `master`，最新 `29394c0`，upstream 已跟踪）——**修正 §1 过时信息：后端仓不再是"无远程"**；推前审计全过（.env / 收款码 / .accept-otn.txt / nginx-pay-notify.conf / gen-accept-qr.js 全部未入库，.env 全历史零提交，密钥全部 process.env 无硬编码）；新增后端专属 `grandblue-server/AGENTS.md`（项目说明书：目录/路由 104 条/启动/部署/安全红线/进度，前端仓不重复维护细节）；红线提醒：`.env` 含生产真实密钥永不入库，换机 clone 后从服务器 `/opt/grandblue/.env` 单独拷取；两端进度同步习惯：后端改动 commit 后 `git push origin master` |
| **2026-11-28 冲刺（v2.9.13 私信全链路上线生产 + deploy-1128.sh 一键部署）** | ①**双账号 DM 全链路 Pixel7 验收通过**（通知即时/未读角标/历史聚合/分页/掉单兜底轮询，见 §11.5）；②**生产部署脚本化** `dalanhai-deploy/grandblue-deploy-1128/deploy-1128.sh`：备份→scp 覆盖→pm2 restart→4 项验收（unread 401/登录 {total,last}/老接口回归/JWS 400 拒绝）→失败自动回滚，验收 7/7（备份锚点 index.js.bak.20261128-230607）；**⚠️ 部署文档过期信息实锤：生产 pm2 进程名=grandblue、目录=/opt/grandblue、端口=8080（文档里 ugc-api/ugc-backend 均不存在）**；③安全组出口 IP 白名单临时规则流程跑通（部署时放行 112.10.221.95/32，验收后删除） |
| **2026-11-29 冲刺（群聊实时资料 + 昵称兜底 + 时间格式 + 文案删除 + 键盘收起，后端 3 次生产部署全过验收）** | ①**群聊头像/昵称快照型 bug 修复**（根因 A 快照：group_msg 落库冗余 sender_name/avatar、groupMsgJSON 返快照）→ groupProfileResolver 每请求缓存 Map + senderUid 实时读 users（快照列保留仅审计，旧消息零迁移渲染即实时；closed 落库匿名值自然兼容）；②**昵称兜底「船员」→「船长+uid」**：后端 4 接口源头兜底（groupMsgJSON/DM peer/通知 actorNickname/profile，trim 空判）+ 前端 7 处 `?? '船员'` 改船长+id（CloudGroupMessage fromJson 空串也兜；authorJSON 不动——前端已有船长N 拼接约定）；③**私信时间格式**：先当天/跨天分支（HH:mm / MM-dd HH:mm）→ 产品要求**统一 yyyy-MM-dd HH:mm**；服务端时间戳核对 = dm_messages/group_msg.created_at 均 Unix 毫秒（UTC 绝对时间），fromMillisecondsSinceEpoch 即 toLocal 语义无时区陷阱；Pixel7 时区对照验收（UTC 显示 2026-11-28 18:26 ↔ 切 Asia/Shanghai 同消息变 2026-11-29 02:26，+8h toLocal 生效）；④**支持者徽章感谢信页删退款提示**（iOS 端由 App Store 购买…整句删除 + 连带删 dart:io Platform import 与 isAndroid getter 防 unused_import）⑤**键盘点空白收不起 bug**（四场景全修）：新增 lib/widgets/keyboard_dismiss.dart 统一回调 unfocusOnTapOutside（**unfocus + TextInput.hide 双保险**——composer 自定义 focusNode 出现「焦点已清但 IME 残留」）+ 5 处 TextField 挂 onTapOutside（composer 正文/post_detail 评论框+_askText 弹窗/group_page/dm_chat_page）；生产部署三次（bak.20261129-004202/020400/183332/193015），每次验收 7/7；**后端生产实测确认 bug1 生效：uid27（空昵称）群消息渲染「船长27」、closed uid12 渲染「已注销用户」不被覆盖** |
| **2026-12-09/10 冲刺（IAP 修复 + 版本门槛双轨制 + 群聊历史两 bug 修复 + ESA 破缓存，详见 §7 新增陷阱 11~17）** | ①**IAP「缺少支付凭证」根因修复（c617ef0）**：verifyAppleIapReceipt 请求体 `{?outTradeNo: outTradeNo,...}` 空感知语法把运行时值当 map key，实发 body=`{"<完整JWS>":"<完整JWS>"}` → 服务端恒 400；修复=空感知移到 value 位（`'key': ?value`）。生产 tcpdump 抓包 + dart run 语义实验双重实锤，全仓审计仅此一处踩坑。交易未 finish → 同商品再购被 storekit_duplicate_product_object 拒（弹窗不再出现秒报「支付未完成」）的连带现象一并解释。测试扣款未落地无需退款。②**版本门槛双轨制**：`ea882f1` Android 专属硬编码门（ANDROID_MIN_FORCE_CODE=6，仅 Android、fail-open 同口径、app.dart 硬门优先命中短路远程检查防双弹窗）+ `8855829` 原版远程门 `!Platform.isAndroid` 早退（iOS 永久封死远程强制通道）。**version.json 现网 latest=6/min=6（2026-12-09 21:50 生效）**——抬门槛前提=iOS 实际 build 号（ASC 自动递增，2.0.2 分发版=21）≥ 新 min，已实证无感。③**群聊历史两 bug 修复（b269556，双端双版本实证）**：①onUpgrade v1→v2 `query(limit:0)` 恒空行集 + `cols.first` 必抛 StateError → 从 2.0.3 覆盖升级的设备本地库全废、上拉永久失效且重启无效（每次 open 重跑重崩）——改 PRAGMA table_info 直取列名（sqflite_ffi 三场景实证：老库+原码崩/老库+修复=迁移成功历史完好/全新装正常）；②新装首启 `_reachedEnd=local.length<20` 空库种子 0<20 拦死上拉（首会话失效、重进/重启才自愈）——`_pollNew` 首拉满页(≥20)重置 false。修复版 APK 已覆盖 OSS 并经 `?v=20261210` 破缓存链接全网可达。④**ESA 边缘缓存坑**：APK 覆盖上传同对象键不刷新边缘（1h+ 仍吐旧包）；**校验必须看 ETag 不看 Content-Length**（修复前后字节数巧合相同 59492323）；解法=官网下载链接加 `?v=YYYYMMDD` 破缓存键（index.html 已改）。⑤服务端联动（详见后端仓 AGENTS.md）：v2.9.17 部署 + 闹市 sticker 预览友好化 + 撤回回滚查询修复，均已上线生产 |
| **2026-12-10（晚）冲刺（图片缓存调参 + MediaSignCache 持久化离线看图 + Splash 品牌开屏页，feat/image-cache-tuning 分支 4 commit，全部 Pixel7 AVD 在线/离线双场景验收）** | ①**图片磁盘缓存调参（c1f75fb）**：新增 `MediaImageCacheManager`（帖子/头像专用，stalePeriod 30 天 / maxNrOfCacheObjects 500；CE 4.13.2 默认实为 7 天/200，net_image.dart 旧注释「30 天 TTL」系误写已修正）——200 上限被多图帖+头像预热共享，一轮刷列表即超限触发 TtlCleanupStrategy 淘汰→杀后台重进被淘汰图真重下；群聊 `ChatImageCacheManager`（4 天/500）保持不动；实测杀后台重进缓存 mtime 零变化=零重下载、深滚动反复杀后台旧图零淘汰（171/500 余量充足）。②**MediaSignCache 持久化映射（40eafd4）**：新增 `lib/data/media_path_map_db.dart` 单表 media_path_map(mediaKey/stablePath/updatedAt)（独立 sqflite 库）——只存剥离签名后的稳定渲染 path（img.idalanhai.com，**零签名 token 落盘**）；在线链路零变化（成功后同步 upsert，含 prefetch 批量）；离线兜底=签名请求 ApiException 时查表+惰性校验磁盘缓存文件存在才返回，文件不存在删映射保持占位；签名成功但 missing（未过审/已清理）不兜底；登出不清理映射表。③**MeState uid 持久化（dc9f3bc，离线链路赋能修复）**：原纯内存 uid 离线冷启动 fetchMe 失败→_myUid=0→GroupMessageDb 按 uid 分库加载被跳过→离线群页恒空；uid 落 SharedPreferences（me_state_uid_v1），登出 clear 同步清键防串号。④**Splash 品牌开屏页（c7c075e→9f4b81b+9243ba9 三轮改版终态，详见 §6 Splash 链路条目）**：main.dart 拆分（本地毫秒级初始化立即 runApp，网络预热抽 warmUpSession 交闪屏等待——原实现全阻塞 runApp 前=弱网白屏）；SplashPage 铺满 Pillow 预渲染品牌启动图（海军蓝渐变+金框+四层立体鎏金「大蓝海」）三端同源；等待就绪跳主页/4s 超时兜底/热启动跳过；放射线装饰已全部移除（敏感联想规避）；v31 系统闪屏只能纯色（SplashScreen API 限制）；导航栏透明 edge-to-edge（windowFullscreen 试验后移除——引擎窗口不 resize 上下留黑边）；VersionGate 仍在根 initState 立即启动。⑤**验证**：analyze 0 新增、回归测试 6/6 过（widget_test 两个失败 stash 对照=main 存量）；在线 feed/头像/群聊渲染行为不变（映射静默落库 41 行）、飞行模式杀后台重进群聊消息+梗图+头像离线完整渲染、删缓存文件→占位+映射惰性删除（41→40）、恢复网络自愈回补。⑥**发版策略（已确认）**：versionName 2.0.6/versionCode 6 不变，release APK 覆盖 `publish/app/grandblue-v2.0.6.apk` 待 OSS 同名覆盖上传（⚠️ 上传后官网链接必须换新 `?v=YYYYMMDD` 破缓存，陷阱 14）；version.json/index.html 不动；iOS 走 Codemagic 手动触发 ios-release；旧 code6 用户不强升需手动官网重下。**分支已合 main（2026-12-10 05:47 快进 cae28c9）** |
| **2026-12-12/13 冲刺（活跃心跳前端 v2.9.20 + api 直连切换记录）** | ①**活跃心跳（前端侧，代码已入 main，随 code 6 发版生效）**：`lib/services/cloud_api.dart` 新增 `sendActiveHeartbeat()`——无 token（游客态）直接跳过；try/catch 静默失败（弱网/离线允许丢失，不弹窗、不阻塞主流程），下次冷启动/回前台自然重试。`lib/app.dart`：_GrandBlueAppState 混入 WidgetsBindingObserver——didChangeAppLifecycleState resumed 上报（回前台）+ 闪屏 onDone 触发 `_sendColdStartHeartbeat()`（冷启动仅一次；触发时机在 SessionStore.restore/warmUpSession 之后，token 必已就绪）。后端 POST /api/active-heartbeat（uid+active_date 主键幂等，uid 取自 token 拒伪造，测试号 17/18/23/24/25/68/79-88/604-606 静默拒绝），服务端详见 grandblue-server 仓 AGENTS.md 2026-12-12/13 行 + §10。flutter analyze 0 issue。②**api.idalanhai.com 已切直连源站 8.210.145.212**（DNS 全量生效）——客户端零改动（域名不变）；img.idalanhai.com 仍在 ESA；三层防护（nginx/ccGuard/路由级限流）详见服务端仓 AGENTS.md §10。③**发版注意**：心跳数据自 App 新版发版日起积累；留存报表服务器 `/opt/grandblue/report_retention.sql` 双口径（A=心跳/B=写行为）自动对照，新用户留存汇报默认用心跳口径。 |
| **2026-12-14（v2.0.7 发版：code 7 首发 + 强更 min=7，commit 31f15d9）** | ①**背景**：v2.0.7 首发两个功能 commit——活跃心跳（d442479，12-13 入 main，旧版 APK 12-10 构建不含→无人上报心跳表恒空，v2.0.7 发版后开始积累）+ 消息中心「收到评论」（12119e6）；本周其余改动全在后端（图片送审 OSS 内网直读 v2.9.21，前端零改动，详见后端仓 AGENTS.md 12-14 行）。②**构建**：pubspec 2.0.6+6→2.0.7+7，release 重打 57.8MB，aapt 实证 versionCode=7/versionName=2.0.7/com.haohaixingchen.dalanhai；md5 `0CC7F7FD...`（60,656,805B）。③**强更口径（用户拍板）**：version.json **latest=7/min=7**——code 3/5/6 全部安卓用户启动即弹不可关闭强更窗（v2.0.7 不是刚需修复，选强更为心跳数据快速普及；注意本版**未**同步抬硬编码门 `ANDROID_MIN_FORCE_CODE`（仍=6，不阻碍本次强更——远程门 7 已覆盖 3/5/6；**下次发 2.0.8 抬 min=8 时必须在 2.0.8 代码里同步改该常量**）。④**publish/ 物料目录事件与规则（用户指令入档）**：发现本地 `dalanhai-app/publish/`（含 12-04 v2.0.3、12-10 v2.0.6 两代 APK 物料）整目录已丢失（不入 git 无痕迹不可考；全盘仅存微信收到的旧 v2.0.3-beta）——**publish/ = 用户手动维护的发版物料目录，AI 永不清理/移动；OSS 为唯一权威源，本地缺失提示从桶恢复**；`.gitignore` 已加 `publish/`（12-04 口径成文）；桶内 grandblue-v2.0.6.apk 完整性核对指纹：60,656,741B / ETag(md5) 0BC245DE272E48B051F342D4690BAEFE。⑤**物料重建**：publish/app/grandblue-v2.0.7.apk + publish/version.json（latest=7/min=7）+ publish/index.html（**从官网 idalanhai.top/index.html 拉现网页为底稿**改版：下载链接 2.0.7 + `?v=20261214` 破缓存；⚠️ 本地 company-website/index.html 是 10-25 旧版非现网物料，勿混用）。⑥**OSS 上传仍用户手动**（AK 无 APK 桶/官网桶权限，AccessDenied 实锤）；上传后验收三 curl（version.json latest=7 min=7 / APK 200+size=60,656,805 / 首页 grep 2.0.7）待用户执行；强更生效验证：code6 设备启动弹窗。⑦iOS：TestFlight build 号 ASC 自动递增（≥7 恒成立），不受 min=7 影响。 |
| **2026-12-14（后端图片送审 OSS 内网直读改造 v2.9.21，前端零改动零发版）** | ①**事件与修复**：Green ImageModeration 间歇 `405 download timeout(imageUrl)`（ESA/香港公网拉图链路不稳）致发图兜底拦截——后端一天三版改造（421cd70→9f2b7a3，详见后端仓 AGENTS.md 12-14 行）：终版 = 审核前把 UGC 对象流式中转到杭州桶 dalanhai-website-cn（moderation-temp/ 临时前缀）→ Green 同 region 内网直读（attempt=1 首试 1s 过审）→ 降级链 hk-oss → image-url；桶 lifecycle（moderation-temp/ 1 天）+ 阿里云工单 + 每小时健康观测自动化已配。②**前端零改动**——送审链路全在后端 moderateImage 统一出口，App 上传/渲染链路不受影响。③**测试口径**：测试号 uid605 发图帖全链路验收（AVD Pixel7 adb 自动化）；测试帖与 OSS 测试对象已清理；moderation_logs 6144-6148 为工单凭证保留。 |
| **2026-12-15（评论回复分页故障修复 e142990，随 v2.0.7 发版）** | **现象**：回复最多看 20 条、「查看余下 N 条回复」点击拉不出（用户反馈原话「楼最多只能建 20 楼，剩下的 23 24 看不了」）。**根因**：后端 pageParams 把 size 钳制 ≤20（index.js:2565），前端 `_expandReplies` 请求 size=50 实际只回 20 条，而页码公式分母用请求值 50 → `(20/50)+1=1` 页码恒为 1，点击永远重拉第 1 页去重后无变化。**修复**：comment_section.dart `_expandReplies` 改 size=20（与后端钳制上限对齐），页码按 `(list.length/20)+1` 推算（预热的 2 条被第 1 页覆盖去重，不影响偏移）。**验收**：AVD Pixel7 帖子 357/root 评论 999（total=24，全只读）：服务端 `[replies-page]` 日志见 page=1 rows=20 → **page=2 rows=4 hasMore=false**（旧版永远发不出 page=2 请求），UI 按钮变「收起回复」= 24 条全载。**⚠️ 根因模式留档**：前端任何分页页码公式**不得用请求 size 当分母**（服务端钳制后恒错位）；后端 replies 接口已加 `[replies-page]` 日志（root/page/size/rawSize/rows/total/hasMore/viewer，rawSize 字段暴露客户端真实入参），详见后端仓 AGENTS.md 12-15 行 |
| **2026-12-16（五连：点标题回顶 d5e2c49 / 评论框折行 e0744c9 / 群聊图片保存 782a08e / 闹市消息入口合并 b3a3086 / 跳转定位修复+删除校验，全部随 v2.0.7 发版，均纯前端零后端改动）** | ①**点标题回顶（d5e2c49）**：港口/船长页点击顶部标题区域回列表顶部——`_TopBar` 加可选 `onTitleTap`，主壳按 `_tabIndex` 下发（港口→`kPortScrollTopSignal`、船长→`kCaptainScrollTopSignal`，**复用双击底部 Tab 同一信号链路**，监听端自带 hasClients+已在顶部静默防御）；岛屿/闹市传 null 不可点；标题区域原本无手势零功能覆盖。AVD uid87 验收（船长/港口回顶、顶部再点无异常、fling 途中点击正常）。②**评论框折行（e0744c9）**：帖子评论/回复输入框 TextField 加 `keyboardType: multiline` + `textInputAction: newline` + `minLines:1/maxLines:4`（对齐群聊输入框：宽度边界自动折行禁横向滚动、高度自适应、超 4 行内部滚动）；**交互变化=回车从「发送」变「换行」**，发送统一走右侧按钮；展示层 Text.rich 本就 softWrap 折行零改动。③**群聊图片保存（782a08e）**：`_ChatImageViewer` 长按弹「保存图片/取消」底部弹层 → **复用 `ImageSaveService.saveWithWatermark`**（下载原图→发送者水印合成→gal 入库，权限自动请求+异常全兜底），与港口帖子保存同一套代码零重复；签名 URL 未就绪/已过期不挂长按手势（无保存入口）；水印溯源发送者 uid+昵称由 msg 传入（本地乐观消息 senderName='我'→传 null 回退「船长+uid」）。④**闹市消息入口合并（b3a3086）**：「评论回复」+「收到评论」→ 单一「评论回复」入口（6 卡→5 卡，红点=reply+comment 合计，统一对话框图标）；NotificationListPage type='reply' 并发拉两类合并按 id DESC 排序，条目文案按**自身 CloudNotification.type** 区分来源（回复了你的评论/评论了你的航海日志）；全部已读并发清两类；缓存仍按 'reply' 键存合并快照；数据/推送/后端零改动，日志获赞/评论获赞/@提及/私信不动。⑤**跳转定位修复+删除校验（comment_section/notification_list_page）**：消息跳转目标回复在根评论折叠分页（预热仅前 2 条）时定位不到 → 新增 `_searchRepliesAcrossThreads` 逐根展开拉全回复链查找（复用修好的 20 条/页分页，页间无增长防死循环），命中走原高亮定位，全查完仍无（已删/异常 id）静默不定位不卡死；**进帖前**借 `GET /api/comments/:id/replies` 当存在性探针（comments 表无行→404）→ toast「该评论已删除」终止跳转，其他异常静默放行 |
| **2026-12-17（🚨 v2.0.7 发版状态勘误——12-14 行记录的「已上传生效」实为从未上传成功）** | ①**实测复核（Windows curl 需 `--ssl-no-revoke`；`x-site-cache-status=DYNAMIC` 排除边缘缓存假象）**：version.json 现网仍 **latest=6/min=6**（Last-Modified=2026-12-09 13:51）；官网 APK `grandblue-v2.0.7.apk` **404**；官网 index.html 仍挂 2.0.6?v=20261210——**12-14 行记录的 7/7 强更从未上线**（用户确认未上传）。②**现网状态自洽安全**：无强更指向不存在包的断链风险（6/6 门 + 2.0.6 在架）。③**本地 publish/ 三件物料完好**：APK md5 `0CC7F7FDF95C925B4C8FC18C3937778A` / 60,656,805B、version.json 7/7、index.html 2.0.7?v=20261214——**仅剩用户手动上传 OSS 三件（version.json+APK+index.html），传完跑三 curl 验收**。④12-15 分页修复 + 12-16 五连全部已入 main，随 v2.0.7 打包发出；**陷阱 17⑤「现网 7/7」表述作废，以本行为准**；本批改动量大，建议发版前全量回归 |
| **2026-12-18（点赞纯隐形热区定稿 b4bcaa4 + 群聊小 Emoji 光标插入 d57639f，随 v2.0.7 发版，纯前端零后端）** | ①**点赞热区（b4bcaa4，⚠️ 前历 v1 3f55b79/v2 2797674/cherry-pick 04093d4 与 2826a76 共四轮全被用户否决回滚，教训：UI 改动先出小样过目，视觉必须逐像素零变化）**：新增公共组件 `lib/widgets/hit_test_area.dart`——**越界命中测试**（RenderProxyBox.hitTest 覆写扩展命中矩形 + TapGestureRecognizer 正式参与竞技场，与滚动/外层手势正常仲裁，滑动误触不触发），**布局树零影响**（与 padding 撑热区的本质区别：不改变行高/间距/留白）；信息流卡片 ❤️/💬 命中区 ±(8,10)dp≈44、详情页主帖 ❤️ ±(8,14)dp=48、评论区 💬/❤️ ±(3,11)dp=44；icon/计数/间距/头像全部原字号原样式；唯一行为变化=信息流爱心从跳详情改为**流内直接点赞**（loader.toggleLike：乐观→接口→服务器值对账→失败回滚，_likeBusy 按帖隔离；未登录 SessionStore.hasToken 预判+评论区同款 toast），💬 仍跳详情；同步走既有 applyLikeResult。②**群聊小 Emoji（d57639f）**：根因=阶段 6 遗留「emoji tap 即发送」（_sendEmojiChar 直接 sendGroupMessage 单字符消息）→ 整链删除，改 `_insertEmojiAtCursor`（选区替换/光标处插入/无选区插末尾，caret 移到插入后；**程序化写 TextEditingValue 不触发 onChanged → _canSend 手动同步**）；微信式连续点选/文字混排/面板保持打开，点发送才一条文本消息；sticker 大表情 tap 即发送按约定保留；消息协议/后端零改动。两项均 analyze 0 issue，AVD 已装包待用户实测 |
| **2026-12-19（证书弹窗重复 bug 双层修复 + 返回热区 44×44 + 证书虚线结构修复，全部随 v2.0.7 待发；后端热修已上线生产）** | ①**征服证书弹窗重复 bug（发现→双层修复）**：后端 `isConquer = maxStreak≥21` 是永久状态位，前端详情页打卡后裸判 `r.isConquer` 弹证书 → 第 22/23/… 天每天重复弹。**根因在前端**（后端永久语义本身正确），但由后端字段驱动 → 后端热修可让存量 App 零发版修复：后端 POST checkin 的 isConquer 拆为「本次达成」语义（prevMax<21 且 newMax≥21 才 true，GET 永久语义不动，详见后端仓 AGENTS.md 12-19 行）；前端双保险 `island_detail_page.dart` sync 前取 `wasCert` 快照，`if (r.isConquer && !wasCert)` 才弹（2998bb4）。**生产验证**：uid604 测试床伪造 20 连 + 现签 token，day21 POST isConquer=true / day22 POST false / GET true / 重复打卡 409 全过，测试数据已清。②**返回热区修复（801de60）**：详情页左上角返回是裸 `GestureDetector + Text('‹')`，真实命中盒仅 glyph 26.25×26（`deferToChild` + RenderPadding hitTestSelf=false → padding 全是死区，tap(45,28) 落空实锤）→ `_DetailTopBar`（全岛共用）内叠 44×44 透明命中层（Stack+Positioned+`HitTestBehavior.opaque`，覆盖导航条全高，不占布局位标题零偏移）；附真实渲染命中回归测试 `test/back_hit_area_test.dart`（四边四角/连点/转场/小屏/大字体；转场中 pops=0 是 Navigator 平台标准行为非回归）。③**c12480b 教训留档**：证书卡虚线压线第一次修复（padding 16→22/18）基于 HTML 小样拍板 → 落地后更糟被用户 revert（be12b83）——**根因是结构错误：`Positioned.fill` 填的是 padding 后内容盒，虚线随内容联动平移，调 padding 永远修不好**；教训=UI 修复必须真实渲染验证，HTML 小样不能替代。④**虚线结构修复（3c98c62，经真实 Flutter 渲染探针验证后落地）**：Stack 提升到卡片级——虚线 `Positioned.fill+Padding(6)` 锚定卡片（H5 `::before inset:6` 相对 border 内侧语义，Container 把 Border 1px 并入子盒 → 虚线距外沿 7、内容 Padding(16) 距外沿 17、净距 10）；内容零位移断言、四场景（390 单行/320 折行/1.3 折行）回归测试 `test/cert_note_verify_test.dart` + 3 张 golden 入库；提交整理：原 fede70b 夹带 9 个过程 golden/miora → backup/fede70b-original 分支留档 → soft reset be12b83 重做干净提交（顶栏 7px 溢出过滤：异常 message + informationCollector creator 链双条件判 `_DetailTopBar` + filteredCount==1 防误吞断言）。⑤**⚠️ v2.0.7 发版注意**：publish/ 里 12-14 构建的 APK（md5 0CC7F7…）**不含** 12-15/12-16/12-19 修复，上传 OSS 前必须重新构建 release APK（version.json 7/7 策略不变，upload 后跑三 curl 验收）。⑥**运维同步**：12-18 内容处置三单（赵大夫 uid503 g005 撤 8 条 + 船长832 uid832 三群撤 11 条，生产库 revoked_at 直接置位=SOP 复用，详见后端仓 12-18 行）；uid832 有持续违规倾向可考虑升级封禁（用户未拍板未动）。⑦**独立挂账**：顶栏标题 Column textScale 1.3 竖向溢出 7px（:514）、_SectionTitle 小屏横向溢出 66px、320dp/1.3 真机观感待用户验收——均已冻结等用户安排 |
| **2026-12-19 晚~12-21（岛屿页海图化改造全链，Pixel7 实机验收，全部本地 commit 未发版）** | ①**素材**：用户 SVG 定稿（岛屿主页-航海图-v2.svg）内嵌 base64 提取 9 张透明图标（莲花=清心/禁烟碑=戒烟/臂像=健身/月屋=早睡/塔桥=兴趣/穹顶书=学习/城堡镜=形象/灯塔/雾灰山=未建设），PIL 流水线抠烘焙棋盘格（**⚠️ floodfill 哨兵色必须 4 元组，RGBA 图传 3 元组静默异常**）+右下水印裁切+webp 压缩；②**布局**：固定设计画布坐标系（画布 393×441dp + FittedBox scaleDown + 绝对像素坐标常量于 island_groups.dart，**废弃 Alignment 比例换算**——根治节点挤压/漂移/遮挡）；③交互：群岛聚合弹面板→子岛 CommunityIslePage、自律四岛复用 IslandDetailPage、打卡状态仅显示不触发；④**今日打卡状态修复（fde27fe）**：TodayCheckState{checked,unchecked,loading,fail} 状态驱动胶囊+状态行，真源=服务端 todayChecked + Asia/Shanghai（shanghaiTodayStr），**禁止用累计/连续天数推断今日**（健身 23d 徽章+今日未打卡即实证），AppData +cloudToday/cloudTodayChecked 镜像（JSON 向后兼容），4 处 syncIslandCheckins 调用方透传 todayChecked/serverToday；⑤**早睡岛 key 修复（28ebba9）**：工程双映射不一致——详情页 kCloudCheckinIslandKeys=sleep ✅ vs 主页回填/港口筛选/发帖标签 kCloudIslandKeys=early-sleep ❌（H5 残留），服务端白名单 FLASH_ISLAND_IDS=[sleep,...] DB 实锤 → 统一 sleep（连锁修复港口筛选+发帖标签+打卡三条暗坏链路；教训：同一后端枚举全工程只允许一张映射表，见 §7-25）；⑥底图多轮迭代终版：**H5 body 同源渐变（abyss→bgMid→abyss+bgGlow1/2 双柔光）**+左上大陆装饰（land_tl.webp 27KB @画布(-6,-4)/145dp/Opacity0.20，用户素材抠烘焙棋盘格+调色 remap）；⑦**大陆剪影 landTR/landBL 删除（0e05b60，A 方案）**：隔离实证左下叶形+细弧=landBL（90% 像素贡献）、右上染色=landTR(3%)+ghost(18%)——0.16 透明度剪影不承担图2大陆体量语义只产生干扰浅形状；⑧InteractiveViewer 移除（0c1865f）：panEnabled+boundaryMargin 致整组岛屿可拖动+offset 持久残留，方案 A 保留 FittedBox scaleDown；⑨岛名统一 12.5/w800/ls0.5（L565 群岛/L589 灯塔）、未建设标签两行（11/w700「未建设岛屿」+9/w500「远景·尚未开放」#9FB0C8，脱离整节点 Opacity0.45）、灯塔详情页重复胶囊删除（144cd38）；⑩开辟新航线按钮 Column 固定槽位 bottom 112（导航 94+18 让位；shell extendBody:true 实锤）|
| **2026-12-21（登录长期保持 + 开辟新航线 18dp + 海图 painter 对齐，三 commit 已 push main，全部随 v2.0.7 发版；后端参数已上线为准备口径）** | ①**登录长期保持（6c68aeb，修「第 7 天被踢重输验证码」）**：根因三层=AccessToken 7d 硬过期 + App 全代码从未调 /api/refresh（§11.4 旧文档「401 先试 refresh」从未实现，纯文档债）+ 短信/邮箱登录 Flash 契约无 refreshToken 且 saveSession 空串覆写。App 端三处：`cloud_api._request` 收 401→**single-flight 静默刷新**（共享 Future 防并发互踢；刷新直走 _send 防递归）→成功落盘即时生效并**重放原请求一次**（仍 401 才抛，防循环）；**豁免端点清单**（/api/login|register|refresh|login/sms|email/login|sms/code|email/code|reset-password 等）业务 401 文案透传不吞（错密码 toast 实测）；刷新网络异常上抛不误踢（UI 只对 code==401 登出）；`loginBySms/loginByEmail` 读 refreshToken 落盘；`saveSession` 空串/null 不覆写已存值（修短信登录覆写空串根因）；SessionStore 注入 refreshTokenProvider。单测 `test/login_refresh_test.dart` 9/9（重放/single-flight/会话真死/弱网不误踢/无凭据/豁免/防循环/空串/provider）。**后端配套同日上线（生产 .env 2h/90d + flashCodeLogin 补 refreshToken，详见后端仓 AGENTS.md 12-21 行）**。AVD Pixel7 常规验收 13 项全过：服务端签「过期 30min/同 sid」access 写入 prefs→冷启动 fetchMe 401→静默刷新→新 token 恰 120min→重放全程无感；轮换后旧 refreshToken 重放 401（nginx 实录）→干净登出（prefs 清空+session revoked+无崩溃）；短信登录（服务端 verify_codes 读码免用户转告）refreshToken 90 天落盘；飞行模式往返不误清；主动退出 prefs 双 token 清空+服务端 session revoked=1；覆盖安装/冷启动恢复/多端独立会话（验收期间创始人真机并行登录 uid23 互不影响，天然实证）。**旧用户升级 v2.0.7 后需重新登录一次**（存量 refreshToken 为空/已掉线），此后进入 90 天滑动续期不再 7 天踢。②**开辟新航线贴底栏修复（57966b0）**：槽位写死 112→`MediaQuery.paddingOf(context).bottom+18`（extendBody:true 下 body padding.bottom=底栏实高 72+22+inset，`test/bottom_bar_geometry_test.dart` 四档 inset 0/24/34/48 实测 94/118/128/142 锁定前提）；全机型按钮底边→底栏顶边恒 **18dp**（旧 112 隐含 inset≤18：iPhone17PM(inset34) 重叠 16dp/三键(48) 重叠 30dp/Pixel7 手势(24) 重叠 6dp——「AVD 正常」实为踩线）；AVD 像素级复核手势/三键/textScale1.3 均 18.0dp 不回退；BottomNav 自身零改动。③**海图 painter 双坐标系对齐（5fbc38e，方案 B 拍板）**：底图 painter 原在 box 屏幕坐标系（经纬网锚 box 原点 step52/同心圆 center=(w/2,0.46h) r=0.46w/海岸弧 r=0.52w·0.44w）与画布 393×441 设计坐标系割裂→跨机型对位漂移（Pixel7 vs iPhone 恒差 14.3,15.9dp，真机再叠 TopBar 高差）；新增顶层纯函数 `chartDesignTransform(box)`=与 FittedBox(scaleDown) 完全同公式 s=min(1,w/393,h/441)+居中 ox/oy；**经纬网**相位锁画布原点向 box 全域延展（step=52s、透明度 0.032 不变）；**同心圆**圆心锁画布 (196.5,202.9)（与灯塔 x 同轴恒成立）、半径 180.8s/**133.6s**（0.34×393=133.62）；**海岸弧**锚 box 角不变（防角落缺口、端点自然终止无硬裁切）、半径锁设计值 204.3s/172.9s；渐变/柔光/暖金/顶影/暗角保持 box 系纯氛围；节点/航线/大陆/BottomNav 零改动。验收交付：grandblue-server/compare/ 三图（同区域前后裁切并排 + ×15 差异增强**示意**——0.032 网格信号低于噪声不做像素实测口径；大陆区 diff 纯黑=零变化实证）+ 第二环半径口径表；探针转正式回归 `test/chart_geometry_probe_test.dart`（Pixel7 手势/iPhone17PM/三键 48/320dp 四档视口断言 painter=FittedBox 同变换、五锚点反算设计坐标跨机型一致、大陆出血≤设计值(-6/-4)×s、按钮 18dp；**precacheImage 预热修 webp 异步时序假象**）。④**v2.0.7 范围定版（用户拍板）**：原范围（活跃心跳/消息中心/图片缓存/离线看图/品牌开屏）+ 登录长期保持 + 57966b0 + 5fbc38e + e142990 评论分页；**v2.0.8 取消不预留**；最终恒 2.0.7+7（APK versionCode=7）；中间候选包一律作废，**创始人本人验收海图后才进入干净构建**（构建→aapt/MD5/lastUpdateTime 核对→publish 物料→OSS→三 curl→装机验收）。⑤**独立适配债（不进本次，继续挂账）**：顶栏 44 固定高 textScale1.3 竖向溢出、_CertNote 折行 7 存量失败测试、长岛名节点溢出、**320dp 实测溢出（SectionTitle Row 21px/AppBanner Column 11px，本日 widget test 实锤）**、landTR/landBL 存量警告、dead-refresh clear 竞态窗口 1s 内二次 /api/refresh 401（非阻塞，有界无循环无风暴，不加闸门）|
| **2026-12-21 晚（邮箱登录长期在线端到端复核，只读+测试零生产变更，按手机号同款口径归档）** | ①**结论**：邮箱链路与短信同伞全通——`/api/email/login` 新登录返回 token+refreshToken（flashCodeLogin 共用路径实证）；access=120min、refresh=90d typ=refresh；`/api/refresh` 轮换成功（sid 更替、旧 access 同步作废）；旧 refreshToken 重放=401「登录已过期」防重放有效；新 access 打 /api/user/me 200；sessions 落库 expires_at=created+90d 滑动续期实证。②**测试口径**：uid604 modtest_210109@test.com 机制链路 + uid18 g773831275@gmail.com 真实送达双验（captcha 算术题自动作答→发码→服务端 DB 读码免转告）；uid18/uid604 测试窗内会话按 user_id+时间窗精确吊销未伤真实登录态；verify_codes 测试码已标 used。③**记录边界**：存量本地无 refreshToken 的邮箱用户更新后可能重登一次（与手机号同款）；`/api/refresh` 成功响应 code:0（ok）与 fok 系 code:200 口径差异单独挂账，新对接方注意；Windows 本机 curl POST 卡死按本机代理问题记录（GET 正常 POST 不出网，临时验证一律服务器上跑）。④**零生产变更**：不触发构建、不抬 pubspec、不影响海图 5fbc38e 待创始人验收状态；可复用脚本 tools/email_e2e_v2.js 入仓，服务器 /tmp 临时脚本已删、无临时脚本或测试数据残留 |
| **2026-12-21 深夜（主页帖子点赞开通：自己主页/他人主页红心接入同一套 toggle，创始人拍板实施，纯前端 7 文件零后端）** | ①**根因确认（先只读复核）**：两处主页均用 CloudPostCard，红心 onTap: openDetail 纯展示+跳详情；数据字段早齐（GET /api/user/:uid/posts → postToFeedJSON 返回 liked/likeCount，键名与 CloudPost.fromJson 对齐），缺的只是交互；后端零改动（POST /api/post/:id/like 幂等 toggle + likeLimiter + 双向拉黑 403 + insertNotification 已过滤 self 自通知）。②**实施（复用不复制）**：cloud_feed.dart 新增 LikeChangedEvent + kLikeChangedSignal broadcast（照抄 kFeedLocatePostSignal 模式）；详情页 _toggleLike 成功后广播；CloudPostCard 加可选 onTapLike（null 保持旧行为跳详情）+ HitTestArea ±(8,10)≈44×44 热区（港口口径，视觉零变化）；user_profile_page / captain_tab 各持 _likeBusy 按帖隔离 + 乐观切换→服务器对账→失败回滚→未登录 toast（模板照抄详情页）；port_tab 订阅信号 → loader.applyLikeResult，详情↔主页↔港口三向同步闭环；CloudPost.copyWith 扩展 likeCount/liked。③**行为细节**：船长页双 Tab 都可点赞；「点赞的日志」Tab 取消赞后本地移除该卡并 total-1（列表语义=我赞过的日志）；访客视角自己主页同样可赞（后端允许赞自己，无自通知）。④**验证**：analyze 0 error（14 条存量 warning/info 为 islands_tab 剪影遗留+未跟踪 test 探针；git stash 复跑实锤 cert golden 3 败为存量字体渲染环境问题，与本改动无关）；login_refresh / captain_stats_sync / bottom_bar_geometry 15 用例全过。⑤**待实机验收**：红心即时回显/防连点/断网回滚/未登录提示/三向同步；随 v2.0.7 发版（APK 本需重构建） |
| **2026-12-22 凌晨（主页点赞收尾 + 消息已读闭环 + 评论分页风暴修复，五 commit 全 push，纯前端零后端零发版）** | ①**主页点赞回包下标隐患修复（a8caf8f，创始人批准）**：993ec07 引入的 _toggleLike 用闭包下标写 list[i]——点赞在途期间整列表重拉（clear+addAll）可越界 RangeError 或错位写错对象；修复=回包/回滚一律按 postId 重新 indexWhere（找不到静默丢弃不越界不写错不 toast）+ 回滚加乐观态守卫（列表已被重拉覆盖为服务端真值时不写旧快照防污染）；test/like_toggle_resilience_test.dart 4 场景（原帖仍在/已消失/新帖占位/下拉重拉），CaptainTab 走 kCaptainRefreshSignal、UserProfilePage 走 RefreshIndicator 真实入口。②**消息已读闭环（138ae7b，创始人批准）**：消息中心「评论回复」点击已删除内容后 toast「该评论已删除」但未标已读、红点恒亮（uid79 通知 id=8020 生产实锤 read=0 且 comment_id 已不在 comments 表）；根因=_openTarget 探针 404 分支 toast 后提前 return 跳过 _markRead；修复=确认不可访问后先复用现有 _markRead 完成闭环（内存+NotificationCache+onChanged 闹市角标）再弹 toast，空未读幂等、失败吞错不写本地（服务端未读=本地未读无假消红点）；**服务端删帖级联删评论（index.js:2807/3154）→ 删帖/帖主注销/删评论三场景同一路径全覆盖**；test/notification_deleted_read_test.dart 4 用例。③**评论分页风暴修复（105c1bd 核心修复 + fdd232d 测试补充 + 683adf4 探针入仓，创始人三批批准）**：12-21 12:08 uid23 出口 IP 三分钟 411 读请求、post/195/comments 拉取 94 次实锤（readRiskGate IP 120/min 撞墙 74 次 403「请求过于频繁」）；**三根因**=loadMore 页码 `floor(_comments.length/10)+1` 末页不满时页码卡死（total=44：page5 返回 4 条 append 后 length=44 → 页码恒 5 死循环）+ `hasMore = list.length < total` 末页恒真（_reachedEnd 永不置位）+ scrollToComment 失败静默循环重发同一页（403 十连发）；**修复**=页码改服务端回执 r.page+1（_nextPage 状态，与列表长度完全解耦）+ hasMore 改 `list.length >= size && page*size < total`（PagedComments 加 size 回执字段，末页不满立即到底）+ scrollToComment 经 loadMore 返回 Future<bool> 感知失败立即 break + 403/429/5xx 一次即退避封顶/其他失败连续 3 次封顶/封顶后零请求 + loadFirst 重拉重置退避 + single-flight 保留；**验证四层**=mock 7 场景（A total44 第5页恰1次/B 定位有界 5 请求即止/C 403 同页不连发+封顶零请求/D 重复 id 注入不影响翻页/E 429/F 5xx/G single-flight 三连发合并 1 次）+ 真机 post/195（Dart VM Service ext.dart.io.getHttpProfile 实证 page1→5 各恰 1 次、page6=0、到底后零新增）+ 真机消息端到端 post/1247（探针×1→read×1→详情→定位 page1→2 即停、角标 1→0）+ 既有 23 用例全过。④**验收方法论沉淀（本批新工具链）**：flutter test 进程内真实 IO 被框架层拦截返回空体 400（dart run 同代码/token 同请求 200 实锤）——**flutter test 无法直连生产，生产等效观察走 `tools/probe_post195_comments.dart`（dart run 直连 + 复用真实 PagedComments + 修复后 loadMore 同款逻辑）**；真机请求计数取证走 **Dart VM Service `ext.dart.io.getHttpProfile`**（flutter run wire 模式 + 纯 dart:io WebSocket JSON-RPC，ext.dart.io.httpEnableTimelineLogging 开启后精确记录全部 HttpClient 请求 URL/计数）；SSH 22 端口两次验收窗均超时（22 不通/443 通/ICMP 不通=服务器在线但 22 被阻断，疑似安全组白名单变化）→ nginx 服务端取证不可用，客户端计数替代。⑤**已读语义定稿（方案 A）**：点开即处理（探针非 404 失败仍 markRead）——重复点击幂等、不喂养风控循环；方案 B（成功打开或确认删除后才已读）挂账待分页修复回归后复评，复评时必须同时给防重试放大方案。⑥**账号状态变化披露**：真机验收期间 uid23 消息 id=10693 经方案 A 正常标已读（角标 1→0），uid23/uid79 会话未退出未重登。⑦**遗留挂账（独立工单）**：_expandReplies 页码公式同款隐患（t.list.length/20+1）、replies 预热放大（单次进出全量预热每根 replyCount>0 一个 size=2 请求，热帖 32 根=32 请求/次进出）、readRiskGate 阈值评估（单次正常浏览详情页 40+ 读请求，120/min 仅容 3 次进出；分页修复后复评）、403 与「频繁」文案语义、SSH 22 运维排查 |
| **2026-12-23（登录寿命回归全链排查 + 生产应急回滚 7d：只读取证 + 用户确认变更）** | ①**触发**：uid1027（手机 189\*\*\*\*5638、无密码纯短信登录、nickname=NULL 显示回退「船长1027」）群聊抱怨「每次进来都要重新登陆」。②**取证（全只读：`sqlite3 -readonly` + nginx 逐秒关联 + git 祖先检测）**：sessions 3 条（12-21 23:18 注册即登录 / 12-22 11:18 / 12-22 22:47）**全 revoked=0、零 refresh 轮换**，三次均为 login/sms 200（nginx 同秒命中，IP 180.98.195.215 / 49.84.140.51×2，UA 仅 Dart/3.12 无版本）；两次重登距上次成功鉴权 12h/11.5h 均 >2h、期间零请求；sessions 表无法区分登录 vs 续期（refresh 轮换也插新行），登录方式/IP/UA 全靠 nginx。③**根因定案：不是客户端 bug，是 12-21 09:24 服务端参数先行**——旧生产 .env 无 ACCESS_TOKEN_EXPIRES 行（走代码默认 7d/30d，备份 .env.bak-20261221-pre-login-refresh 实证）→ 改 2h/90d + pm2 09:24:21 生效（服务端仓 commit 11bcfac「登录长期保持后端准备」），而消费端 6c68aeb 未发版 → 全量在架用户登录寿命 7d→2h；「之前 7 天后重登」= access 7d 兜底与客户端无关；REFRESH_TOKEN_DAYS=90 从未生效（无人调用，无害）。④**处置（01:58，用户确认）**：.env 回滚 ACCESS_TOKEN_EXPIRES=7d（备份 .env.bak-20261223-revert-7d）+ pm2 restart grandblue --update-env，内网 banners=200 + 外网 api 域名 200 双验收；存量 2h token 不受影响，用户下次登录后恢复 7 天寿命。⑤**发版红线（⚠️ 推翻 12-17 行「仅剩上传」结论）**：publish/ 现存 v2.0.7 APK（12-14 构建，md5 0CC7F7…，非 31f15d9 后重建）**不含 6c68aeb**——直接传 OSS 解决不了重登；必须重建收入 6c68aeb（可同车评估 e142990 分页修复）→ 用户传 OSS 三件 → **切回 2h 等三绿灯**（version.json 现网 7/7 + 真实用户 /api/refresh 流量 + sessions 轮换链，详见 §7-33），已设每日 10:00 自动检查提醒。⑥**口径修正**：iOS 在架已为 v2.0.6（用户 12-23 拍板，旧档 iOS 2.0.1 作废）；uid1027 无盗号迹象（无密码登录、无他人续期、验证码需持机）；安全组 22 白名单 112.10.220.31 用完待删。 |
| **2026-12-23 上午（搜索功能全量落地：罗盘差异化 + 独立搜索页 + 键盘三轮修复 + 精选词定稿，六 commit 全 push，后端同日三连部署见服务端仓 AGENTS.md 12-23 行）** | ①**feat(compass) ac0f88f**：`_TopBar` 配置化（showCompass/trailing），港口 Tab 关装饰罗盘 + 右上 44×44 搜索图标（其余 Tab 罗盘原样）；「放大镜点不动」定性=no-op 设计内非故障（debugPrint 一次性取证未入提交）。②**feat(search-ui) ef9de10 + 68a5e66**：独立全屏搜索页接通已上线的 crew/post 搜索端点——初始态=本地历史（`search_history.dart` 独立键 `dalanhai_search_history`，上限 10/去重置顶/仅主动提交写入）+ 编辑精选（代码常量、透明标注「人工整理 · 非算法热搜」、点击=普通搜索不写历史）；结果态=船员横滑（头像+昵称，v1 无 Lv）+ 日志单列复用 CloudPostCard；防抖 300ms → single-flight（同词进行中不重发）→ `_seq` 响应序号丢旧包；分页=服务端回执 total/page/size 推进（陷阱 30 口径）；authRequired 游客引导态；**主壳跳转必须用 `appNavigatorKey.currentContext`（Navigator.of(context) 在主壳外炸——flutter run 实时 console 抓到，68a5e66 修复）**。③**键盘三轮**：f07bc31 首轮（onTapOutside 点空白收/列表 onDrag 收/提交收键盘+精选词 record:false+主动提交取消防抖 Timer）→ 复验发现「每输入一个字键盘就收起」回归，**根因=`_submit` 对防抖自动搜与主动提交共用 unfocus** → e041e93 修复（unfocus 挪到 `_submitFromUser` 仅键盘 search 动作收；收键盘入口收敛=search 动作/真实点外/拖列表三处；回归测试=连续多字输入零失焦+结果态点外才失焦）→ 创始人复验通过。④**3e91f82**：编辑精选去掉「航海日记」→ 3 词（打卡/船长/岛屿）。⑤**测试**：test/search_page_test.dart 10 用例全过（MockClient 注入 CloudApi.httpClientOverride；⚠️ `http.Response(String)` 默认 latin1 中文抛错，用 `http.Response.bytes(utf8.encode(...))`；失焦断言用 `focusNode.hasFocus` 而非 FocusManager.primaryFocus——unfocus 后落 FocusScope 非 null）。⑥AVD 验收包多轮重建重装（最终 md5 8e50c8b5…，commit 3e91f82）；AVD 重装后键盘自动弹=IME 状态残留非代码问题（manifest 无 stateVisible、纯冷启动 mInputShown=false 实测）。⑦**待发版**：本批全部随 v2.0.7 重建收入（publish/ 现存 APK 不含） |
| **2026-12-24 凌晨（消息定位闭环 + 429 三层治理 + exit 5 构建工具链排查 + 拉黑/镜像两补漏，全栈多 commit）** | ①**消息定位闭环**（8a7d292）：uid23 末页目标定位失败只读取证定案「详情打开但未展开定位」（nginx+pm2 逐行还原 04:51 点击链：末页 GlobalKey 未 build 被误判子回复→逐根展开 30+ 请求撞 403→静默 return）；scrollToComment 重构=延迟轮询等 build→数据层在 _comments 直接滚动绝不展开→仅 _reachedEnd+非顶层才展开→403/429 终止整轮→分类 toast（操作频繁/暂时无法定位）；3b12d00 补末条评论锚定回归（正文晚渲染顶开视口→300/700/1200ms 三次重新锚定+高亮 3s+会话守卫）。②**429 治理**（客户端 6c927d5 + 后端 c1a2c8e 已部署）：触发源=L3 readRiskGate 120/min/IP；客户端 CloudApi 读缓存 10s TTL+single-flight（连点同帖通知≈零请求）；后端登录用户改 uid 桶 240/min+Retry-After 头+秒数文案，AVD 复测连点 5 通知 39 请求全 200。③**exit 5 构建排查终局**：non-base64 dart-defines 与 exit 5 是两个独立失败（非法 defines 实测退出码 1）；真因=Gradle daemon 毒化态（14148 承载 16 连败）+并发冲突，gradlew --stop+clean+pub get 后 IDE 恢复；JBR25 ProcessBuilder .bat 参数转义（D://双斜杠→native_assets Bad state）与 Defender 行为监控为两个潜伏嫌疑（exit 5 历史可溯 12-03）；**tobias proguard 补丁被 pub 重新解析冲掉复发一次，已按 §7 重新注释（13 处标记 AGP9-20261224）**。④**拉黑双向补漏**（服务端 46a0c46 已部署）：/api/posts 信息流只有单向过滤（我拉黑的），对方拉黑我其帖仍出现——补反向子查询，只读 SQL 验证 viewer68 看 696 归零/670 正常帖不受影响。⑤**未登录幽灵胶囊**（d78240e）：resetCheckinMirror 漏清 cloudToday 日期戳+_checkinMirrorFail——登出后跨自然日 4 自律岛全显「状态同步失败」（每天 0 点后 100% 触发），补两行清理+回归 3 用例。⑥测试：新增 read_cache_singleflight 6 用例+checkin_mirror_reset 3 用例；flutter test 全量 67 过/7 败为既有环境类失败（widget_test 3+cert_note 4） |
| **2026-12-24 上午（帖子收藏全链路 + 船长页三 Tab + toast 全站统一 + 海图两笔微调，两 commit 已 push main，后端已部署生产见服务端仓 12-24 上午行）** | ①**帖子收藏全链路（3a63b6d + 服务端 c5ea8a8）**：CloudPost.favorited/favoriteCount+copyWith、FavoriteResult、favoritePost/unfavoritePost/fetchFavoritePosts、kFavoriteChangedSignal broadcast（照 LikeChangedEvent 模式）；**详情页互动栏终版口径=【收藏星→点赞红心】两动作**（用户三次迭代定稿：①不要评论图标②两热区同尺寸——统一 48×48 固定热区盒 + 图标 22 + 间距 24，星 26 补 Material star 字形光学差与 22 号 favorite 心形等重③星标右侧计数与点赞同款）；乐观 ±1 计数+服务器对账+失败回滚（回滚带 favoriteCount 旧值）+未登录 toast；**船长页航海日志双 Tab→三 Tab（我的/点赞/收藏）**：沿用自绘分段 Tab 而非 TabBar+TabBarView（三列表状态独立缓存等效达成需求，避免重构整页滚动结构引入批量吸顶/回顶信号回归）；收藏 Tab 订阅 kFavoriteChangedSignal——取消收藏即移除卡片+total-1（列表语义=我收藏过的日志），与「点赞的日志」取消赞移除同构；AVD 验收闭环：空态→收藏金色+toast→列表出现→重进详情 isFavorited 初始化金色→取消收藏→列表同步空态→我的/点赞两 Tab 回归。②**toast 全站统一**：10 处 ocean 底黑字/white70 SnackBar（auth×2/port/composer/forgot/comment_section/island_detail/notification/本地版 post_detail×2/mention_text/user_profile）→ 船长页模板 cardSolid 底+textPrimary 13px 白字（保留原时长），grep `backgroundColor: AppColors.ocean` 归零。③**海图两笔（78f6bd4）**：a) 删左下/右上角同心圆弧（用户「同心圆」实为 _ChartBasePainter §6 右上/左下海岸弧 coastBand 18px+coastLine 两组 drawArc，r 锚画布角 204.3s/217.3s/172.9s/185.9s——整体删除，中间同心大圆环 180.8s/133.6s 保留）；b) **左上大陆 land_tl.webp 方案 A**：从设计画布内 Positioned(-6,-4,145) 挪出锚海图 box 左上角（_ChartArea 加 LayoutBuilder+chartDesignTransform 取 s，left/top/width 乘 s）——根因=FittedBox 居中余量 ox 使宽屏机型（iPhone Pro Max 430pt，s=1 时 ox≈18.5）大陆离屏边 ~12pt，Pixel7（411.9pt，ox≈9.4）仅 ~3dp 视觉贴边；外溢由外层 Stack 硬裁剪=全机型贴边；chart_geometry_probe_test 契约同步（大陆断言「反算设计坐标跨机型一致」→「相对 box 偏移跨机型一致 -6s/-4s/145s」），四档视口全过。④**发版口径**：本批全部随下次 v2.0.7 重建收入（publish/ 现存 APK 与 12-23 重建候选均不含）；后端已在生产，App 端老版本对 isFavorited/favoriteCount 新字段无感（fromJson 兜底 false/0，additive 安全）。 |
| **2026-12-10（深夜）收尾（main 合入 + Codemagic 提审约定定版 + iOS 白屏排查）** | ①**iOS 白屏根因**：用户实机截图开屏纯白——设备装的是旧构建（TestFlight build 21/24/25 均构建于闪屏改动之前），main 当时的 LaunchScreen 还是 Flutter 模板默认态（白底+空白 LaunchImage）；分支内 storyboard/imageset 核实无误。**判据：iOS 开屏异常先查装的是哪个 build（闪屏改动随 commit cae28c9 才进主干），不是代码 bug**。②**main 合入**：feat/image-cache-tuning 快进合入 main（cae28c9，21 文件 +527/-75 零冲突），双分支同步推进。③**Codemagic 提审约定定版（2b97e91，长期硬约定）**：`codemagic.yaml` 恒为 `submit_to_testflight: false`——流水线行为=打包→上传 ASC 入库，不自动发起 TestFlight Beta 提审，规避同版本列车 "Another build is in review" 422 冲突；**未经用户提前确认禁止改 true**（中途曾按旧计划改 true 的 c16107b 已回退）；测试人员分发全部走 ASC 网页手动添加测试组。④下一步：Codemagic UI 触发 main 的 ios-release（build 号 ASC 自动递增）→ ASC 手动分测试组 → 实机验证品牌开屏 |

| **2026-12-24（深夜）~12-25（凌晨）：数据画像 + 获赞全栈 + 划词复制（main 4 commit，部分已部署生产）** | ①**数据画像**：生产库只读统计（tools/analysis_dau*.js + gen_dau_report.py 留档可复跑，报告在项目根）——真实用户 ~1043、12-02 起拉新爆发（周新增峰值 379）、全行为日活峰值 12-21=130、加权留存 D1 14.6%/W1 26.4%；⚠️ user_daily_active 埋点 ≤v2.0.7 未生效（全表 4 行 2 人），本次 DAU 全用行为代理口径（登录∪发帖∪评论∪点赞∪私信∪群聊去重），v2.0.8 起须修复埋点才能度量真实 DAU；②**v2.9.20 历史累计获赞（后端已部署生产，备份锚点 index.js.bak-20261224-235655）**：users 补列 likes_received（幂等迁移+存量回填 1091 人，口径=likes×posts(status='pass')），点赞/取消实时 ±1（MAX 下限防并发负数）、用户删帖不回滚、违规 reject 批量扣除+清 likes 行；profile stats +likesReceived（closed/banned 匿名分支补 0）；③**前端统计改版**（b3fb605）：ProfileStatsGrid 两行重排（日志获赞/关注/粉丝 + 航海日志/累计打卡/最长连续）、formatCompactCount 抖音计数全端统一（<1万直显，≥1万 x.x万 四舍五入去尾 .0；统计网格 5 项+帖子/评论点赞共 6 处）、CloudProfileStats likesReceived ?? 0 兼容旧接口（withFollowers 拷贝链已同步）；**打卡镜像时钟漂移修复**：todayStateOf 旧判定 cloudToday≠设备上海今天即 fail——设备时钟超前/漂移时恒 fail 且回填无法自愈（真机实锤：设备时钟 3:29 vs 真实 23:29，4 自律岛全红），新口径仅 cloudToday<设备今天（真跨自然日）才 fail、否则信任服务端镜像并按服务端日期取值，回归 checkin_mirror_reset_test 5/5（+2 用例）；④**正文划词复制+外链识别**（50edd79）：MentionText 新增 selectable 模式（详情页正文走 SelectableText.rich，X 推文同款：长按拖动自由划选、选区跨普通文字与链接连续、轻点链接跳转——tap 与长按选择手势分离），外链复用群聊 chat_link_util 白名单口径（_trimTrailingPunctuation 改公开 trimTrailingPunctuation），Share/Copy/Select all 为系统选中菜单自带；卡片预览（selectable=false 默认）与评论区整条复制口径均不变；⑤**评论区外链识别**（0680bc2）：_buildContentSpans URL 段优先切出+URL 间文本内切 @段，链接轻点白名单直开/非白名单「即将离开大蓝海」弹窗，主评论与回复引用两条渲染路径均生效；⑥**发版口径（用户拍板 12-25 01:08）**：以上全部并入 v2.0.7 一次发出（连同 12-15 评论分页/12-16 点标题回顶/收藏全链路），**versionCode=7**（v2.0.7 未发布未消耗），pubspec 2.0.7+7 与 publish/version.json latest=7/min=7 均不动，发版前必须从最新 main 重建 APK 替换 publish/ 旧物料（12-14 物料不含新功能，新包 md5 会变）；后端 v2.9.20 已先行上线，旧版 App 收新字段自动忽略（additive 安全）；⑦**事故复盘（00:03-00:06）**：国际出口抖动——SSH 连续 reset/超时、本机代理节点全挂、真机 3G 访问香港节点超时「App 进不去」三者同源；期间紧急回滚 4 次 SSH 全失败**实际从未执行**（生产 index.js mtime 23:57:00+代码特征实锤，服务零中断）；uid85 专项排查=登录/4岛/profile/日志全 200 正常、无锁定无 BUSY，「其他账号可以」系本地会话缓存差异；教训见陷阱 39/40 |
| **2026-12-25（闹市体验三连 + 分享入口第一版，app 6c8db01/919f84d/9602896，后端已部署见服务端仓 12-25 行）** | ①**闹市角标聚合+轮询+下拉刷新**：BazaarTab 加 WidgetsBindingObserver+30s badge-summary 轮询（退后台停/回前台立即拉/ApiException 静默保留旧角标/只映射更新条目 unread 不动列表预览与时间——停留期间列表不自动变动）+RefreshIndicator 下拉全量刷新（badge+fetchGroups）；CloudBadgeSummary 模型+CloudGroupEntry.withUnread；fetchUnreadCounts 旧接口保留未删（badge-summary 替代主链路）。②**群聊增量拉取修 gap**：_pollNew 弃「恒拉最新 20 条」改 since_msg_id 增量（游标真源=GroupMessageDb.maxMsgId 读 messages 表 MAX——**勿用 group_meta.last_msg_id，upsertAll 写的是本批最大会被上拉历史批次覆盖变小**）；满页 50/批循环续拉（_gapSyncMaxRounds=20 轮上限）补断线堆积；失败静默不动游标；初始化（本地空拉最新 20 建基线）/上拉历史/known set 去重零改动；markRead 合并为一次。③**分享入口第一版**：详情页收藏左侧转发 icon+底部面板+复制链接+RepaintBoundary 分享图预览页（1080px PNG+固定引导文案+Gal 保存） |
| **2026-12-26~27（分享功能改造 v2 全量 + 「转发与@」入口，app f1b30a1/c0cf988/5e43382/9fe4128/7bdf3fe；后端配套见服务端仓 12-26/27 行，落地页/OG/isFollowMe/forward 已全部上线生产）** | ①**详情页分享**：图标改 Icons.redo（右弯箭头，收藏左侧 48 热区）；ShareSheet 底部面板 7 渠道固定顺序=私信好友→群聊→微信好友→朋友圈→QQ好友→QQ空间→微博（后 5 占位点击提示开发中，二期接 SDK 只换 _onChannelTap）；**复制链接按钮已隐藏（kCopyLinkEnabled=false，落地页/Universal Link 整套就绪后置 true 放开，UI 零改动）**；生成分享图独占一行。②**私信/群聊真实分享**：ShareTargetPickerPage（dmFriends=fetchFollowing 分页拉全+isFollowMe 过滤互关；groups=fetchGroups）选中即 sendDm/sendGroupMessage 发 ShareSheet.shareTextOf 文本（首行【航海日志分享】约定）；成功「已发送给 xxx/已发送到 xxx 群」。③**帖子分享消息卡片**：PostShareMsgCard（私信+群聊 text 消息识别前缀渲染卡片）点击→fetchPostDetail 站内开详情；chat_link_util openExternalLink 头部拦截 idalanhai.top/post/<id>（消息内链接同样站内打开）；dm_chat 文本消息补 LinkifiedText（原纯 Text）。④**deep link**：Android manifest+iOS Info.plist 注册 grandblue://、pubspec +app_links ^6.3.2、PostDeepLinkHandler（app.dart initState start(appNavigatorKey)，冷启动 getInitialLink+热启动 uriLinkStream→解析拉详情）——**随下版发版生效**。⑤**分享图**：无图/加载失败占位改大蓝海 App 图标（icon.png+品牌字样，2026-12-27 用户定版替代灰图标）。⑥**「转发与@」**：闹市入口文案「被@提及」→「转发与@」（mention 计数含服务端 forward）；通知列表标题/条目文案按条目 type 区分「转发了你的航海日志/在评论中提到了你」。⑦**发版口径**：本批+12-25 三连+12-24 全部未随 v2.0.7 发出，**下次发版必须 versionCode=8 起（ANDROID_MIN_FORCE_CODE 抬 8 前先改 version_gate.dart 硬编码门）**，v2.0.7 物料不含这些功能 |
| **2026-12-29（商店审核合规三连：OPPO/vivo/小米驳回修复，隐私政策 V2.1→V2.2）** | ①**OPPO 驳回**（com.alipay.sdk 公示不准确/缺失）：dalanhai-privacy-public 网页升 **V2.1**（da43a93）新增「第三方 SDK 目录」（OPPO 定版口径逐字，内容不得改动——见 §14.4）；②**vivo 驳回**（隐私三要素不完整 + 开辟新航线主要功能未实现）：**审核专用分支 `vivo-audit-2.0.7`**（worktree 基于 v2.0.7 构建基线 78f6bd4，commit effe5a8/5a7bd30，**冻结勿同步主干**）——islands_tab 回退 51796f8 四岛卡片旧版并删除开辟新航线入口（_CreateCard/_showToast）；隐私弹窗按 vivo 三要素扩写（App 名称+开发者「杭州浩海星辰数字科技有限公司」/权限清单=**合并 manifest 实测 7 项如实公示**含插件带入的 VIBRATE、ACCESS_NETWORK_STATE、ACCESS_WIFI_STATE、BILLING/收集四要素/SDK 目录）；产物 **grandblue-v2.0.7-xiaomi-vivo-audit.apk**（62MB，aapt 2.0.7/7/包名 ✅ + apksigner release 证书 ✅，放 ../vivo-audit-deliverable/）**一个包提审 vivo+小米两家**；⚠️ 构建坑：worktree 缺 key.properties（gitignore 不入库）需从主仓复制后才能 release 构建。③**小米驳回**（首启无隐私弹窗 + 网页/弹窗/应用内三者不一致）：新增 `lib/widgets/privacy_policy_content.dart` **唯一内容源**（14 章节）+ PrivacyPolicyView 全文页；**首启同意闸门**（app.dart，标记复用 dalanhai_eula——此前从未被写入→全量用户首启弹一次；首装无 token 时 DmNotify/warmUp 空转=同意前零收集）；登录页《隐私政策》链接 + 设置页 _showPrivacy 统一跳全文页（旧简版弹窗文案删除防双源漂移）；审核包拒绝=pop+exit(0) 杀进程（vivo/小米原话要求退出）；网页 V2.2（33cb909）与 App 全文逐字同口径，线上 curl 验收通过 |
| **2026-12-30（首启闸门上主干 + 拒绝行为统一，app d5aa04e/6bb703d）** | ①**审核分支方案上主干**（华为/OPPO/iOS 受益，不等 v2.0.8 评估）：闸门三态（null 检查中走闪屏 / false 同意页 / true 放行）+ 全文页 + 三处入口统一（§14.5 重构后口径），旧简版弹窗副本清除；②**拒绝行为统一（用户 12-30 定版）**：**不杀进程**，弹「需要同意隐私政策——不同意将无法使用大蓝海」停留同意页，iOS/Android 同版（exit() 全面弃用——苹果有程序性强杀被拒先例）；**xiaomi/vivo 审核包分支保留 pop+exit 版**（两家原话要求「拒绝后退出」，冻结勿同步；未来若统一口径包提审被驳，二级方案=提示弹窗加「不同意并退出」按钮）；③测试回归：flutter test 79 过/7 败——cert_note golden 像素失败为**存量问题**（stash 改动前基线复跑同败），与隐私改动无关；④⚠️ v2.0.8 发布后全量存量用户（含已登录）首启见一次同意页；⑤年龄分级评估留档：**保持 12+ 不改 18+**（见 §14.5 第 4 条） |
| **2026-12-30（II）：群事件流 v2.9.22（客户端部分随 v2.0.8 发出；服务端已上线生产）** | ①**背景（架构级盲区实锤）**：群消息本地 SQLite 持久化 + 轮询按 since_msg_id 增量拉新 → 撤回的旧消息永远不会再被拉到 → 已缓存设备永久显示原文（12-30 用户实测实锤，此前「重进/轮询不复活原文」注释语义有误）；对标大厂 seq 对账方案（用户拍板方案 2）。②**实现**：服务端 group_events 表 + GET events 端点 + revoke 写事件（详见服务端仓 AGENTS.md 12-30 行）；客户端 CloudGroupEvent/CloudGroupEventsPage 模型 + fetchGroupEvents + 本地库 v3（group_meta.last_event_id 游标）+ group_page `_syncEvents`（轮询尾部消费：revoke→本地 content='' + revoked_at 墓碑 + 内存同步；delete→本地删行；200/批循环至追平，游标 null 从 0 起步消费全量历史事件——升级设备借此学到上线前的撤回/清群）。③**注意**：`_loadInitial` 读本地库渲染不受影响；事件消费在 _pollNew 内 ApiException 已被外层 catch，DB 异常 try 包裹不阻塞主链路；测试回归 79 过/7 败与基线一致（cert_note 存量） |
| **2027-01-01（闹市面板接入 badge v2：5 大类新版 + 水位回报 + 「赞与收藏」合并入口，服务端已上线生产见服务端仓 12-31~01-01 行）** | ①**数据源切换**：bazaar_tab 角标轮询/全量刷新 `fetchBadgeSummary`（v1 badge-summary）→ **`fetchBadgeV2`（GET /api/v2/badge）**，新模型 CloudBadgeV2（likesAndFavorites{likePost,likeComment,favoriteNew}/newFollowers/replies/forwardsAndMentions/dmTotal + watermarks 回显）；云 Api 新增 `reportBadgeWatermark`（POST /api/v2/badge/watermark）。②**新 5 卡布局**：日志获赞/评论获赞两卡合并为**「赞与收藏」**（=likePost+likeComment+favoriteNew，水位计数无列表、只入角标数）+ **「新增关注」**（newFollowers，新增 person 图标）+ 评论回复/转发与@/私信沿用；「新增关注」点击=showFollowListSheet 粉丝 tab（MeState.uid）。③**「赞与收藏」列表页**：NotificationListPage 新增虚拟 type **'likes'**——照 reply 合并先例（并发拉 like_post+like_comment → id DESC 合并 → _groups 联合键 postId:commentId 天然分组互不混淆 → 条目文案按 actors.first.type 区分 → 全部已读齐清两类）；跳转定位 initialCommentId 沿用原表达式（like_post 组 commentId=null 天然正确）。④**水位已读闭环（拉取即已读，用户定版口径）**：fetchBadgeV2 成功后 `_maybeReportWatermarks` 把回显值原样回报（内存去重防重复写；fire-and-forget 失败下轮再报；服务端防回退兜底；重启重报同值=服务端幂等 no-op）。⑤**行为变化留档**：v2 无 groups 字段——**群红点在停留期间不再 30s 自动更新**（进入/下拉/子页返回时照常刷新），群列表预览/时间逻辑零改动；DmNotifyService 20s 轮询照旧（dmTotal 两源同口径）。⑥**存量首拉承接**：老账号首次进入闹市页 favoriteNew/newFollowers 会显示历史全量（服务端初始水位 1970），首次回报后 ≤30s 轮询归零。⑦测试：4 文件 flutter analyze 0 issues；flutter test 全量 +79/-7 与基线完全一致（cert_note 渲染探针 7 败为存量环境类失败，stash 基线复跑同败实锤）。⑧发版口径：本批随 v2.0.8 收入（服务端已先行上线，旧版 App 不调 v2 无感）。 |
| **2027-01-01（晚）：早睡岛发帖 400 修复——服务端 island key 统一 sleep（前端零改动，commit 9887492 已部署生产，详见服务端仓 2027-01-01 晚行）** | 用户 iOS TestFlight 发帖选 #早睡岛 报 400「islands 含非法岛屿 sleep」实锤：服务端双白名单（打卡域 FLASH_ISLAND_IDS=sleep vs 发帖/筛选域 ISLAND_KEYS=early-sleep），前端 12-20 统一 sleep 后发帖域服务端未跟上；创始人拍板方案 A——服务端 ISLAND_KEYS 改 sleep + DB 迁移 posts 9 行/post_island 43 行 early-sleep→sleep + 港口筛 sleep 恒 400/恒空的暗坏同批闭环；**前端 12-20 已统一 sleep 零改动**，旧 App 零发版生效；陷阱「岛屿 key 两套命名空间」条目已同步更新 |
| **2027-01-01（晚 II）：发帖选图多选改造（对齐大厂交互，用户反馈「一次只能选一张费劲」；随 v2.0.8 收入）** | ①**根因**：composer_page 用 image_picker 单选 API `pickImage`，4 槽各选各的，选 4 张要进出 4 次相册。②**统一多选入口**：`_pickImages()` 替代 `_pickImage(slot)`——任意空槽点击都进 `pickMultiImage(limit: 剩余空槽数)`，**系统相册原生限张**（实读 image_picker 1.2.4 源码：Android=PickMultipleVisualMedia(limit)、iOS=PHPicker selectionLimit，勾到第 n+1 张被系统拦住，无需「超选后截断」）；limit 校验要求 ≥2 → 只剩 1 空槽回退 `pickImage` 单选；**平台兜底**：个别旧 Android 通道不强制 limit → 返回超量时截断前 free 张 + toast。③**勾选顺序=排列顺序=发布顺序**：返回列表从左到右填首个空槽（`indexOf(null)`），与微信/抖音同语义；不做拖动排序（4 张删重选成本可接受，挂账后续增强）。④**删除左移补位**：`_removeImage` 改 removeAt+add(null)，`_images`/`_keys` 同步移动，保持「已填槽从 0 连续」不变量。⑤**⚠️ 上传泵补位安全（本批最关键防御）**：左移会让 in-flight 上传的槽位索引漂移——旧守卫 `_images[i]==null` 会漏判「图挪走了但新槽非空」→ key 错位=发布张冠李戴的图；改**实例身份定位**：await 前捕获字节引用，完成后 `_images.indexOf(bytes)`（Uint8List == 恒 identity）回填 key，找不到=图已删丢弃 key；失败分支同款定位后再 removeAt 补位；泵 while(true) 重扫兜住补位后漏传的图。⑥**零新依赖**（image_picker 1.2.4 既有能力）、后端/审核/限流/预上传泵串行语义全不动。⑦验证：analyze 0 issues；flutter test +79/-7 与基线一致；release 包构建供真机验收（pubspec 仍 2.0.7+7，仅本地测试安装，不上传 OSS 不动 version.json）。 |
| **2027-01-02（II）：隐私政策 V2.4——相册读取权限申报补齐（自研选图器合规配套，随 v2.0.8 发版前处理项）** | ①**背景**：01-02 自研选图器（wechat_assets_picker/photo_manager）让 App 从「系统选择器免权限」变为「自己读相册」，隐私政策第 7 条「无需额外权限」表述失效；三处同步（Dart 内容源 / privacy-policy.html / ASC+商店权限申报，§14 三层分离纪律）。②**权限前置分支（composer）**：_pickViaAssetGrid 先 `PhotoManager.requestPermissionExtend`（AndroidPermission(image, mediaLocation:false) + IosAccessLevel.readWrite）——notDetermined 弹系统授权框；**authorized/limited → App 内选图器；denied/restricted → 免权限系统 Photo Picker 兜底**（保证隐私承诺「拒绝授权仍可发图」成立）；`!mounted` 守卫。③**文案（V2.4，2027-01-02 生效）**：第 4 条拆「存储写（仅 Android 10 及以下）」；新增第 7 条「相册读取（READ_MEDIA_IMAGES / READ_MEDIA_VISUAL_USER_SELECTED，Android 13+；READ_EXTERNAL_STORAGE，Android 12 及以下；iOS 为相册访问权限）：读取您在 App 内选图器中主动选中的照片，不扫描、不上传整个相册」+ 第 8 条敏感权限否认与降级说明；Dart 与网页版逐字同口径；GitHub Pages 随 push 自动生效，**dalanhaiapp.com 手动 scp 补齐（01-02 00:51，用户加白 47.114.60.214 后执行：备份 bak-20270101-v23 → `git show d4b4758:` LF blob → md5 对账 → 公网 curl 实测 V2.4；SSH 22 需按当时出口 IP 加白，家宽重拨即失效）**，Apple/Huawei 两侧三处全 V2.4。④**商店权限申报（用户手动，v2.0.8 发版检查项）**：OPPO/vivo/小米/华为控制台权限清单补 READ_MEDIA_IMAGES=「读取相册图片用于发帖选择」/ READ_MEDIA_VISUAL_USER_SELECTED=「Android 14 半授权」/ READ_EXTERNAL_STORAGE(≤32)=「旧版本读取所选图片」；iOS ASC 无需新增（NSPhotoLibraryUsageDescription 已在 Info.plist）。⑤验证：analyze 0 issues；+82/-7 与基线一致 |
| **2027-01-02：自研 App 内选图器路线 A（wechat_assets_picker，解决「系统 Photo Picker 返回序与勾选顺序无关」的系统层限制；随 v2.0.8 收入）** | ①**背景**：01-01 夜 AVD 乱序实测实锤系统 Photo Picker 返回序=内部游标序 [④①③②]，「按勾选先后从左到右」系统层无法实现 → 创始人拍板自研，评估给出 A（wechat_assets_picker 现成轮子）/B（photo_manager 自绘）两路线，选 **A**。②**实现**：pubspec +`wechat_assets_picker ^10.1.3`（photo_manager 3.13.0 传递）；composer `_pickViaAssetGrid(free)` 替代系统通道为主入口——`AssetPicker.pickAssets(maxAssets: 剩余空槽, requestType: image, themeColor: AppColors.gold)`（金色主题对齐大蓝海），网格勾选角标序号显示勾选顺序（微信同款），第 n+1 张应用层勾不了；AssetEntity→`originFile`(dart:io File)→XFile 接既有压缩管线（下游零改动）；**降级链保留**：选图器异常/权限被拒 → `_pickViaSystem`（Photo Picker 强限张多选，剩 1 槽 pickImage 单选），null=用户取消。③**权限**：manifest +READ_MEDIA_IMAGES(13+)/READ_MEDIA_VISUAL_USER_SELECTED(14+ 半授权)/READ_EXTERNAL_STORAGE(maxSdk 32)；iOS NSPhotoLibraryUsageDescription 文案已覆盖用途；⚠️ 商店权限申报/隐私政策需补「读取相册（选择图片发帖）」用途——系统 Photo Picker 免权限的合规优势让位于交互，属定版代价。④**10.x API 要点**：`AssetPicker.theme()` 已废→`AssetPickerConfig(themeColor:)`；`originFile` 返回 File 非 XFile。⑤**测试基建**：photo_manager 全 channel mock 不现实 → `ComposerPage.forceSystemPickerForTest` @visibleForTesting 开关让既有 3 用例压系统降级链路；App 内选图器 UI 由 AVD 真机实测覆盖。⑥**AVD 全链路实测（adb 驱动，权限预授）**：选图器网格打开 ✓；乱序勾 4 张角标序号 [Image7=1, Image1=2, Image14=3, Image10=4] 正确显示 ✓；`Confirm (4/4)` 限张 ✓；4 张全量返回 ✓（不再只回 1 张——01-01 的 third_party 插件补丁仍兜底系统通道）；**composer 排列顺序=勾选顺序逐格比对缩略图实锤 ✓**。⑦验证：analyze 0 issues；composer 3 用例过；flutter test +82/-7 与基线一致（-7 全 cert_note 存量）。 |
| **2027-01-02（III）：图片渲染链路变更感知 + 方案 C 评估挂账（服务端已上线 nginx 桥接，详见服务端仓 01-02 行）** | ①**背景**：用户手机（移动网络）发帖图片永恒加载而 WiFi 正常——ESA 边缘对运营商网络基本不可用；服务端上线方案 B 桥接（img.idalanhai.com DNS→8.210.145.212，nginx 静态 upstream 反代 ESA + 30 天缓存），**客户端零改动**（v2.0.6/2.0.7 在架版照常请求 img.idalanhai.com 无签名直链，桥接对老 App 完全透明），用户手机实测新帖图片恢复加载。②**方案 C 评估挂账（v2.0.8 可选）**：`_mapRenderUrl` 改「保留 OSS 签名 query + host 直连 OSS bucket 域名」（media/sign 出参已是签名 URL，客户端不剥签名即可）——**纯客户端改动，仅影响 v2.0.8+ 新装用户；v2.0.6/2.0.7 老版本代码路径不变、继续走 img 桥接链，零影响**；桥接须保留至旧版本自然消亡（min=7 强更已推但存量仍在）；⚠️ 成本提醒：C 让图片流量从 ESA CDN 转为 OSS 外网流出计费（~0.5 元/GB 量级），且失去 CDN 边缘缓存（只剩客户端磁盘缓存）；决策时对比 ESA 费用/稳定性 vs OSS 流量费。③现状确认：旧 App（≤2.0.7）与方案 C 新 App 可共存——img 域名（桥接）与 OSS 域名（直连签名）互不依赖，任一侧故障互不传染。 |
| **2027-01-02（IV）：国内迁移任务计划书定稿（香港 ECS 到期倒逼，计划书=项目根 `国内迁移任务计划书-20270102.md`）** | **背景**：香港 ECS `8.210.145.212` 2027-01-06 23:59 到期，续费价 **139 元/月**（用户实价，非此前口径的 99/年——99 包年是杭州 47.114.60.214）；现网全量用户（≤v2.0.7）走未备案老域名 `*.idalanhai.com`，**老域名指向杭州 ECS 会被大陆备案拦截系统阻断 80/443** ⇒ 香港机器短期退役不了。**终态架构**：API+SQLite+媒体源落杭州包月 2C4G 新机；香港按月续费降级为「未备案老域名反代代理（api.idalanhai.com→杭州:8080）+ img 桥接上游切杭州桶 + 回滚锚点」，估存续 2~3 个月待 v2.0.8 强更覆盖率达标；v2.0.8 客户端域名双轨（api/img.dalanhaiapp.com 备案域走大陆 ESA 优先 + idalanhai.com 兜底）。**分工**：A 系列（用户手动）=A1 续香港（按月）/A2 采购杭州机发 IP/A3 ssh 通路/A4 安全组 22·80·443/A5 割接前 DNS TTL 调 300s/A6 杭州私有桶 dalanhai-app-media-cn+CRR/A7 大陆 ESA 接入（1/6 后）/A8 公安备案更新/A9 割接夜到场/A10 发版手动项；B 系列（AI）=B1 域名双轨客户端代码/B2 新机预装（**Node 必须同 20.20.2，better-sqlite3 要编译环境**）/B3 三层防护链路复原（nginx 30r/s·5r/s + ccGuard v2.9.19 + .bak 锚点惯例）/B4 割接夜 runbook（03:00 香港 pm2 stop 停写→sqlite `.backup` 在线快照（3.26 无 VACUUM INTO）→rsync /opt/grandblue→新机起服务→香港 nginx 改反代+img 桥接上游切杭州桶）/B5 验收（三 curl `--ssl-no-revoke`+API 回归+库计数对账）/B6 v2.0.8 物料（先抬 ANDROID_MIN_FORCE_CODE=8）/B7 文档 push。**两条红线**：①老域名绝不指向杭州；②割接后香港 grandblue.db 冻结只读防双库漂移。**排期**：1/3 或 1/4 凌晨 03:00 割接（10~15 分钟窗口），1/6 前全绿；ESA/公安备案后置不阻塞。**难度评估**：中等偏低——香港反代/img 桥接都是在已跑通 conf 上改 upstream 一行，DB 为单文件 SQLite，风险点（备案拦截/双库漂移）已红线锁死，回滚链路（TTL 300s+快照 72h）齐全。 |
| **2027-01-02（V）：点顶栏回顶全 App 统一 + 热区方案 A + 8dp 边缘死角修复（4 文件，随 v2.0.8 收入；用户逐轮实机反馈驱动三轮迭代）** | ①**落点四页**：他人主页（user_profile_page）/云端详情页（cloud_post_detail_page，正文+评论同一 SingleChildScrollView，animateTo(0) 即回帖顶）/本地旧帖详情页（post_detail_page，**原无 ScrollController 补挂**）/主壳 _TopBar（app.dart，港口/船长复用 v2.0.7 全局信号 kPortScrollTopSignal/kCaptainScrollTopSignal，监听端零改动）。②**主壳 _TopBar**：回顶手势从标题列提升为包整条顶栏容器（含 topPadding+10 区，对齐 iOS 点状态栏回顶惯例）；仅 onTitleTap!=null 挂手势（岛屿/闹市零影响）。③**方案 A（用户定版：搜索/··· 同选）**：功能位从 44×44 升格**右缘全高竖条 56dp**——_TopBar 新增 onTrailingTap 参数，trailing Positioned 挂 ClipRect 内 Stack 顶层（图标 Padding(top+10,bottom 8) 补偿=原 44 行视觉位置不变）；详情页「···」同款 56dp 全高；**返回键同改全高热区**（含上下 padding 条）。④**手势竞技场留档**：外层回顶 opaque + 功能键内层手势 → 内层优先各只触发自身；SizedBox(null child) 不吸收命中，落回外层=回顶。⑤**8dp 边缘死角（用户实机抓出「··· 最右仍回顶」）**：根因=顶栏 Padding(horizontal:8) 把 Row 内推，贴边窄条落外层回顶；修法=去 horizontal padding、返回 48→56 贴左缘（图标 Padding(left:8) 补偿）、功能位贴右缘（Padding(right:8) 补偿）、配重 48→56 保标题居中；港口搜索条本就 Positioned right:0 无此坑。⑥**视觉零变化承诺**：所有补偿以图标中心点核算（顶栏总高 60dp、图标 x/y 坐标逐一对账）。⑦验证：analyze 0 issues×4 文件；flutter test +82/-7 与基线一致（-7 全 cert_note 存量）。 |
| **2027-01-02（VI）：群聊图片查看器统一复用帖子查看器（方案 B，用户两轮实机反馈驱动：A 双击偏移翻车 → B 落地 → assert 写反热修；随 v2.0.8 收入）** | ①**背景**：群聊 `_ChatImageViewer`（group_page.dart 阶段 1 最小版）双指被钳在原图框内——根因 = Center 宽松约束 + ChatNetworkImage 无 width/height → 子组件按原图固有尺寸布局，InteractiveViewer 平移边界=子组件场景尺寸；帖子查看器正确（子组件 width/height: infinity 撑满视口 → 边界=全屏）。②**方案 A 翻车留档（⚠️ 教训）**：`ChatNetworkImage` 撑满视口 + 手写双击锚点矩阵 `Matrix4(...)`——**vector_math 构造参数是列主序**，按行主序传 tx/ty（第 4/8 位）落进 scale 槽，锚点矩阵变垃圾数据图片飞出镜头；**给 Matrix4 手写列主序构造必踩坑，锚点变换一律用 `translateByDouble`/`scaleByDouble` 链**（帖子查看器 T(anchor)·S·T(-anchor) 同款）。③**方案 B 落地（用户定版）**：`showImageViewer`/`_ImageViewerPage` 加可选 `urlByIndex` 解析链参数（ossKey 基 `MediaSignCache.urlForKey`，与 postId 基 `urlFor` 签名链 assert 二选一；postId 改可空）；group_page `_openViewer` 直调 `showImageViewer(count: 1, urlByIndex:, authorUid/authorNickname 水印溯源)`，`_ChatImageViewer` 整类删除（约 -190 行，含其保存 sheet/双击/动画控制），image_save_service import 摘除；捏合全屏平移/双击锚点放大/下滑关闭/长按保存与港口帖完全同源。④**assert 热修（用户实机抓出「图片点不开」）**：二选一断言原式 `(urlByIndex==null)==(postId!=null)` 只放行 postId 链，群聊「postId:0 + urlByIndex」被拒；修 = 异或判断 + 群聊调用去掉多余 postId。⑤验证：analyze 0 issues；flutter test +82/-7 与基线一致；commits 3715c95(A)/ec0b4f2(B)/44d62e8(热修) 已 push。⑥挂账：远期可评估 dm 私信图片查看器同源统一。 |

### 🟡 待用户操作（按优先级）

**（2027-01-02 置顶：国内迁移 A 系列，详见迭代流水表 01-02（IV）行 + 项目根《国内迁移任务计划书-20270102.md》）**：①**香港 ECS 8.210.145.212 按月续费（139 元/月，2027-01-06 23:59 到期，最优先）**；②采购杭州包月 ECS（2C4G 按流量，镜像同香港版本，买好发公网 IP + ssh 通路）；③安全组放行 22/80/443；④割接前 1 天 DNS TTL 调 300s（api/img.idalanhai.com）；⑤杭州私有桶 dalanhai-app-media-cn + CRR（AI 给逐步指引）；⑥割接夜到场（1/3 或 1/4 凌晨 03:00）；⑦ESA 接入 + 公安备案更新（1/6 后）；⑧既有挂账：v2.0.8 商店权限申报（OPPO/vivo/小米/华为补 READ_MEDIA_IMAGES 等 3 条）。


**（2026-12-10 晚追加）feat/image-cache-tuning 分支发布收尾**：①Android release APK（缓存调参+离线看图+品牌开屏）已覆盖 `publish/app/grandblue-v2.0.6.apk`，待确认后 OSS 同名覆盖上传——⚠️ 上传后官网下载链接必须换新 `?v=YYYYMMDD` 破缓存（陷阱 14，ETag 校验）；②Codemagic UI 手动触发 `ios-release`（main 分支；⚠️ 硬约定（2026-12-10 定版）：codemagic.yaml 恒为 `submit_to_testflight: false`——流水线只打包+上传 ASC 入库，不自动发起 TestFlight Beta 提审（规避同版本列车 "Another build is in review" 422），未经用户提前确认禁止改 true；测试人员分发全部走 ASC 网页手动添加测试组）；③原 backlog「MediaSignCache 持久化离线看图」已销账（40eafd4），剩余 backlog 见下条 token 迁移等项不变。

**（2026-12-10 追加）群聊历史修复发布收尾**：①修复版 APK（b269556，含 onUpgrade PRAGMA 修复 + `_pollNew` 重置 `_reachedEnd`）已经 `?v=20261210` 链接全网可达，官网公告可发（话术：更新最新版即可恢复历史消息，覆盖安装不丢数据——坏库用户装修复版后首次打开自动完成迁移）；②Codemagic 出 iOS build25（TestFlight 覆盖装即含双修复；存量 build24 覆盖装用户中 onUpgrade 崩溃版需装 build25 自动救回）；③已升坏用户零操作恢复验证：装修复版 → 打开群聊 → 迁移自动完成 → 历史完好（ffi 场景 B 实证）。**（2026-11-18 追加）v2.9.12 两端改动未 commit**：Flutter 端 9 项安全/性能修复 + 图片渲染域名 img.idalanhai.com 切换 + 新增 test/regression_fixes_test.dart；工作区还叠着 v2.9.11 未提交内容，建议按功能分批 commit。**下版本排期**：token 迁 flutter_secure_storage（现为 shared_preferences 明文）、auth_service 死代码清理（sendCode/verifyCode/lastSentCode 内存验证码逻辑仅本地演示，生产只该留 isValidPhone/normalizeEmail/isValidEmail）、api.idalanhai.com SSL pinning、release 包 [feed-refresh] 等 debugPrint 统一加 kReleaseMode 守卫。**验证备注**：uid23（13125557972）已实测登录态发帖图片上传全链路（PUT 走 OSS 原始域名、渲染走 CDN）+ 私信/群聊轮询后台停前台恢复 + 匿名图片放行回归（media/sign 匿名 200、受保护接口仍 401，2026-11-18 下午）；群聊「发送消息」UI 自动化未覆盖（模拟器 input text 焦点问题），建议手点一次。

**（2026-11-17 追加）dalanhai-app + grandblue-server 两端本次改动未 commit**：v2.9.11 全量（对比度优化 38 文件 + H5 色彩对齐 + 图片槽修复 + 私信链路 + 注销功能 + 打卡镜像修复），工作区改动量较大，建议按功能分批 commit；grandblue-server 生产已部署但本地仓未推（无远程）。

**（2026-11-17 追加）uid12 手机号重注册验收**：13125557972 已释放，可随时走注册流程拿全新空白 uid（需真实短信码；重注后打卡/粉丝/日志全部从零，旧内容保持【已注销用户】——§12.2 已实测打卡口径，其余链路顺带核对）。

**Apple 个人→组织迁移（2026-10-25 启动，案例 103004430882）**
- 邮件 6 要点：①双重认证（去 appleid.apple.com 确认已开）②**组织网站=硬门槛**（公开可访问+域名与公司关联）③迁移期间 CIP 门户锁、ASC 不受影响（Codemagic 签名会受阻，别排 iOS 构建）④迁移后开发者名变公司（✅ 与软著对齐）⑤个人版"销售和趋势"无法获取 ⑥付费收入转银行账户（无 IAP 不适用）
- 关键路径：买域名（阿里云公司实名）→ 做公司官网 → 部署杭州 ECS → ICP 备案 1~2 周 → 网站公开可访问后回复 Apple 开始迁移
- **迁移时机最佳**：未上架无用户无收入，迁移成本最低；但要避开审核/构建任务
- 回复 Apple 邮件模板（确认双重认证+询问网站要求+说明正在准备）已在历史对话中给出

**软著补正提交（材料已就绪，30 天期限 ~11/20）**
1. 申请表软件全称「大蓝海移动应用软件」+ 版本号 V1.0 + 著作权人「杭州浩海星辰数字科技有限公司」（与两份 PDF 一致）
2. 申请表"软件主要功能"照手册 1.3 节 7 条填；"源程序量"填约 5800 行
3. 补正说明栏模板已在历史对话中给出（2 条：名称规范 + 截图补充）
4. 提交：申请表 + 两份 PDF + 企业营业执照副本

**后端 / 服务器（✅ 本地 v2.6.2 完成 166 PASS/0 FAIL/3 SKIP 全绿 + 真实链路 9/9 健康检查 + 视频 E2E 闭环，待部署；完整文档见 §11 及 ../grandblue-server/部署文档.md §15-§17）**
1. **版本演进**（本地路径 `../grandblue-server/`，Express + JWT + SQLite + 零新增 npm 依赖）：
   - **v2.4 OSS 直传 + 内容安全审核**：`GET /api/oss/policy` 双 bucket 直传签名（UGC 图片 `ugc/`+视频 `video/` 全存香港 `dalanhai-app-check`；官网资源走杭州 `dalanhai-website-cn` 仅创始人）；`src/moderation.js` 手写 acs ROA 签名调阿里云内容安全旧版 green API（官方 SDK 有缺陷弃用）——图片**同步**审核不过不入库 403，视频**异步**审核入库 `pending`；posts 表加 `status/moderation_task_id/moderation_detail/reviewed_at` 四列；审核开关=`GREEN_ACCESS_KEY_ID/SECRET` 配置即启用，未配放行（仅限开发）
   - **v2.5 短信防刷风控**（`src/risk.js`，纯 SQLite 4 张新表）：规则①账号近1h发码≥3次且零核销→前置人机验证；②验证码连错3次→锁10分钟；③同IP 1h内给≥6个不同账号发码→强制滑块（算术题 `GET /api/captcha/challenge`，无第三方依赖）；运营看板 `GET /api/admin/sms/stats`（核销率<30%告警、TOP10号码/IP、风险分级）；阈值全 `RISK_*` 可调
   - **v2.5.1 流水自动清理**：`sms_send_log` 默认保留 30 天（`SMS_LOG_RETENTION_DAYS` 可调），每日 03:00 调度器 + 手动接口 `POST /api/admin/sms/cleanup`（创始人）
   - **v2.5.2 P1 三项基建**：①captcha 过期凭证清理（并入 03:00 调度器）；②创始人风控管理接口 5 个（`POST /api/admin/sms/risk/lock|unlock|clearFlag|blacklistAdd|blacklistRemove`，审计写 risk_flags.note）；③全局异常捕获 + `src/logger.js` 结构化 JSON 日志（敏感字段打码/手机号中段打码/AK 保留前6位）+ `wrap()` 包装 async 路由 + 进程级兜底
   - **v2.6 机器审核增强版 + OSS 时效签名防爬（P0，2026-11-07）**：①文本审核 TextModerationPlus（`ugc_moderation_byllm_pro`，同步先审后放行，接入发帖正文+评论）；②图片审核 ImageModeration（`postImageCheckByVL`，同步；⚠️ 控制台 `image_moderation_pro` 只是控制台服务标识不是 API Service 参数值，五地域实测 401；`ImageModerationPlus` Action 不存在）；③判定映射 RiskLevel none/low→pass、medium→review 拦截、high→block，超时/异常兜底一律拦截不入库；④审核留存 `moderation_logs` 表（requestId/label/判定/帖子/用户，90 天）；⑤防爬四道闸：UGC 桶私有读（✅ 2026-11-07 已改私有，直访 403）+ 帖子只返回 `attachKey` 不发永久直链 + `POST /api/media/sign`（JWT+频控 120/600 每分钟+只签 status=pass 帖+900s 时效）+ 高频拦截 429 写 `media_sign_log`/`risk_flags`；⑥签名实现手写 RPC V1 HMAC-SHA1（green-cip 2022-03-02），零 npm 依赖，文本/图片真机验证 Code=200；⑦视频链路 v2.6.2 已迁移 green-cip `VideoModeration`（异步提交）+ `VideoModerationResult`（轮询，Code 280=检测中），旧版 green 2018-05-09 + acs ROA 签名代码整体删除（新账号未开通旧版服务返回 596）
   - **v2.6.2 视频审核迁移 green-cip 统一栈（2026-11-07）**：文本/图片/视频三链路全部走 green-cip 2022-03-02 + 同一 `cipRpc`（RPC V1 签名）；视频=Service `videoDetection`（杭州仅此服务，`MODERATION_VIDEO_SERVICE` 可换 videoDetectionByVL 仅北京/上海），判定口径与图文一致（Data.RiskLevel none/low→pass、medium/high→reject）；结果接口单 taskId/次→逐任务并发查询，单任务失败（网络/限流/bad taskId）降级 pending 下轮重试不阻断整批，24h 兜底 reject 零改动；`videoScanSubmit/videoScanQuery` 函数签名不变 → index.js 轮询/提交调用点零改动、DB/对外接口/错误码零改动（Flutter 零感知）；回调改轮询模式（旧 callback 端点保留兼容不再触发）；真实 E2E：991KB mp4 上传→发帖 pending→`vi_f_*` 任务提交→60s 轮询→pass 入库→media/sign 900s URL GET 200
   - **v2.7 P0 港口流/帖子详情七接口（2026-11-08，已上线生产）**：①`GET /api/post/list` 瀑布流分页（island 枚举筛选 + tag 白名单筛选带不带 # 均可 + page/size≤20 + 拉黑过滤 + 只返回 pass）；②`GET /api/post/:postId` 详情（coverKey/coverKeys/author{uid,nickname,avatar}/island/tags/likeCount/liked/commentCount，拉黑作者 404）；③`GET /api/post/:postId/comments` 评论分页（正序 + 拉黑评论过滤）；④`POST /api/post/:postId/like` 幂等 toggle（复用 likes 表，返回 {likeCount,liked}）；⑤`POST /api/user/block` 拉黑（列表/详情/评论三向隔离，创始人不可被拉黑）；⑥`POST /api/report` 举报（理由送审→reports 人工队列不自动删帖，同目标 24h 去重，隐藏资源 404）；⑦`GET /api/tag/list` 热门标签；配套：`POST /api/posts` 接受 island/tags（白名单=清心岛/戒烟岛/健身岛/早睡岛/日更/新船员/妙招/装备党）、`POST /api/user/profile`（nickname/avatar 送审落库）、media/sign 新增 `keys` 参数（≤10，头像等非帖子资源）、读取接口 IP 风控 readRiskGate（READ_LIMIT_IP_PER_MIN 默认 120，超限 flagRisk(read_rate)+403；验证码锁定账号 403）；DB 迁移幂等：posts+island/tags/comment_count（存量回填）、users+nickname/avatar、新表 user_block/reports、moderation_logs biz_type 扩展+report/profile（重建表）；⚠️ 两处与需求文档的必要适配：postId=整数自增 ID（非 uuid）、coverUrl→coverKey/coverKeys（防爬红线不下发永久直链，头像走 media/sign keys）；⚠️ scp 陷阱：`scp index.js src/db.js host:/opt/grandblue/` 会把 src/db.js 平铺到根目录而非 src/ 子目录，必须分两条 scp；本地 test-p0-api.sh 62 PASS + 全量回归 166 PASS/0 FAIL/3 SKIP 零回归；生产部署后真实审核模式 62 PASS/0 FAIL，测试残留已清（终态 founder+2 原帖）；备份锚点 `grandblue.db.bak_p0_20261108`
   - **v2.6.1 媒体上传规范（PutObject 之前闸门，2026-11-07）**：①`MEDIA_RULES` 常量：图片 10MB/长边 2048px/4 张/帖/jpg,jpeg,png,webp（拦截 gif/heic），视频 30MB（转码后 mp4）/30s/1 条/帖/仅 mp4 容器（H.264+AAC 由 Flutter video_compress 转码保证）；②`GET /api/oss/policy` 前置校验声明参数 ext/size/duration/width/height，非法 400 不发签名，视频必带 duration；③上传频控：单用户图片 5 张/分钟、视频 1 条/分钟（policy 签发+中传统一计数），超限 429 写 `upload_log`（第 14 张表）+ `risk_flags(upload_rate)`；④`POST /api/posts` 支持 `attachUrls` 多图数组（1-4 张逐张送审），违规有附件帖入库 status=reject 留存（审计+清理定位）；⑤OSS 7 天清理任务：reject 帖超 `OSS_PURGE_REJECT_AFTER_DAYS`（默认 7）删对象+标记 `posts.oss_purged=1`，每日 03:00 调度 + `POST /api/admin/oss/purge` 手动；⑥media/sign 多图帖逐 key 签发 `{url, urls[], expiresAt, expiresIn}`，oss_purged=1 不再签发；⑦中转 `/api/upload` 去 gif、`/api/upload/video` 收紧仅 mp4 ≤30MB
2. **真实链路已验证（2026-11-07）**：①OSS 直传——RAM 子账号 `dalanhai-oss-app`（仅 oss:PutObject）授权后，香港桶 ugc/、video/ 与杭州桶 static/ 均 HTTP 204，越权目录 403；②短信——`src/notify.js` 修复 3 个致命 bug（方法名小写驼峰 / 必传 SendSmsRequest 模型实例 / 补业务码检查）后，13125557972 真实收码，发码→冷却→注册→登录全链路闭环；③增强版审核——手写 RPC V1 签名调 green-cip 2022-03-02 一次跑通，TextModerationPlus（ugc_moderation_byllm_pro）与 ImageModeration（postImageCheckByVL）均 Code=200，新 AK（GREEN/OSS 共用）PutObject 204 / 审核签名 URL 200 / 过期签名 403 全验证
3. 业务规则（v2）：**所有登录用户可发图文帖/评论/点赞/传图；视频帖+视频上传仅白名单用户（创始人默认在）；白名单仅创始人可管，用户加微信 abccba978 人工开通**；规避网文证风险
4. **架构红线**：UGC 全走香港 `dalanhai-app-check` 桶；官网/APK 走杭州 `dalanhai-website-cn` 桶；零新增 npm 依赖；AK/SK 全走 `.env` 不入文档不入公开仓库
5. **生产节点（✅ 已上线，2026-11-08）**：香港 `8.210.145.212` `/opt/grandblue`（pm2: `grandblue`），Base URL **`https://api.idalanhai.com`**（nginx 443 反代 + Let's Encrypt 自动续期 + 限流；后端仅监听 127.0.0.1:3000，公网 3000 不可达）。运维锚点：全量备份 `/opt/grandblue_bak_20261108_pre_v262`（部署前）与 `/opt/grandblue_db_backup_before_cleanup_20261108.db`（清库前）；nginx 配置 `/etc/nginx/conf.d/api.idalanhai.com.conf`；证书 `/etc/nginx/ssl/api.idalanhai.com.{crt,key}`（acme.sh cron 自动续期）。服务器 `.env` 现状：真实 OSS/GREEN AK（与本地同组）+ 真实 SMTP（163 新授权码）+ SMS 未配置走日志兜底 + `DEV_MODE=0`/无 `MODERATION_MOCK`/`TRUST_PROXY=1`。**改代码后部署**：scp 改动文件 → `pm2 restart grandblue --update-env`（⚠️ 严禁上传 grandblue.db）。剩余运维项：安全组删 3000 放行规则（无实际风险，清理性质）、AK 上线稳定后轮换
6. 下一步（按优先级）：**Flutter 对接生产 API**（`https://api.idalanhai.com`；services 层已就绪：CloudApi/MediaSignCache/双管线/SignedImage，剩登录态注入 + DataStore 混改 + needCaptcha 适配 + composer 视频入口）；P2（私信/举报/帖子管理/大盘）后续迭代

**上架**
1. Google Play 开发者账号注册（$25 一次性，验证几天）
2. 生成 Android keystore：`keytool -genkey -v -keystore ~/dalanhai.jks -keyalg RSA -keysize 2048 -validity 10000 -alias dalanhai`，填入 `android/key.properties`
3. Codemagic 配置：确认 ASC 集成名「大蓝海」、Team ID `5QLTMB4JGC`、Provisioning Profile 已上传
4. 触发首次 Codemagic 构建验证 `codemagic.yaml`
5. App Store Connect 截图重出 6.5"（Flutter UI）

### 🟢 ASC 端已就绪（可复用 H5 版）

- iOS App「大蓝海」1.0 已可分发（之前 H5 上架过，**Flutter 版不需要新建 App 条目**）
- Bundle ID `com.kaitengguan.dalanhai` 已注册
- 销售范围已设：175 个国家或地区（141 正常 + 34 无法销售）
- 名称「大蓝海」、副标题「自律打卡岛屿 · 21天养成好习惯」已填

---

## 6. 关键文件说明

### `lib/app.dart`
- `GrandBlueApp`：根组件，4 Tab + 顶栏 + 背景
- `_AppBackground`：多层径向渐变 + 水波纹点阵
- `_TopBar`：金色渐变标题（ShaderMask）+ 罗盘装饰（70x70, opacity 0.10），被 ClipRect 包（防止溢出）
- **顶栏标题**：H5 默认**左对齐**（详情页才居中），用 `Align(alignment: Alignment.centerLeft)` + `Column(crossAxisAlignment: start)`

### `lib/widgets/bottom_nav.dart`
- 4 Tab + 居中凸起发布按钮
- **关键陷阱 1**：发布按钮放在 `ClipRect` 外面独立 Stack 节点，否则上半圆被裁剪
- **关键陷阱 2**：`_ComposeButton` 的 GestureDetector 必须设 `behavior: HitTestBehavior.opaque`，否则 Positioned+BackdropFilter 组合下点击穿透无反应
- 整体 `SizedBox(height: 72 + 22 + bottomInset)`，tab 行高 72 + 凸出空间 22 + home indicator

### `lib/data/data_store.dart`
- 全局状态管理（ChangeNotifier）
- 关键方法：`checkin/islandId → CheckinResult`、`addPost(text, tags, images) → String?`、`toggleLike`、`deletePost`、`reportPost`、`blockUser`、`clearAll`、`ensureLocalCaptain`
- **打卡统计口径（v2.9.6 修复后）**：`totalDaysOf/streakOf/maxStreakOf` 均云端镜像优先（cloudTotals/cloudStreaks/cloudMaxStreaks，全历史口径）→ 老存档 null 时空安全降级本地计算；`syncIslandCheckins(..., totalDays:)` 打卡/拉取时同步三镜像 → 岛屿卡片/航海报与船长页 stats 完全同口径
- **v2.9.5 状态更新红线**：改昵称必须用 `updateNickname(name)`（只改 name），改头像用 `updateAvatar(key)`；**绝不用 `login()` 更新已登录用户的资料** —— login 会整体重建 Captain 对象丢掉 avatar（已修过的头像重置 bug，别退化）

### 社交状态单例（services/social_state.dart，v2.9.6 改社交逻辑前必读）
- `MeState.instance.uid()`：本人云端 uid（本地 Captain 无 id 字段），冷启动/登录后 fetchMe 拉取并缓存；**登出必须 clear**（账号切换防串号）
- `FollowState.instance`：关注状态 `Map<uid,bool>` 缓存 + ChangeNotifier；`toggle(uid)` **网络成功后才写缓存**（保证无状态错乱）→ 日志详情页/他人主页 AnimatedBuilder 监听实时刷新；`ensure(uid)` 拉状态；登出 clear
- 船长 Tab 统计联动：CaptainTab 在 didChangeDependencies 订阅 DataStore（IndexedStack 常驻不重建，**必须主动订阅**）→ 打卡通知（syncIslandCheckins）→ 600ms 去抖重拉 profile；`CaptainTab.refreshDebounce` 可测试注入（联动测试 test/captain_stats_sync_test.dart）

### 统一表单报错规范（v2.9.5，后续 UGC 审核报错一律参照）

| 类型 | 形式 |
|---|---|
| 单行文本输入类（昵称、简介） | 控件下方**内联红色 #ef4444 文字** + 输入框边框转红；内容变更自动清除（参照 profile_page.dart `_errorText`） |
| 图片/文件上传类（头像、帖子配图） | `showAlertToast`（widgets/alert_toast.dart）：不透明深底 + 红边框红字，中央弹出 2500ms；**禁止用底部淡色半透明 SnackBar 报错**（成功提示类浮条可保留） |
| 审核失败固定文案 | 昵称「昵称未通过安全审核，请修改后再试」/ 头像「头像未通过安全审核，请更换图片后重试」（判定：`e.message.contains('安全审核')`） |

### 全局信号一览（services/cloud_feed.dart，改发帖/港口逻辑前必读）

| 信号 | 类型 | 触发方 → 消费方 | 语义 |
|---|---|---|---|
| `kCloudFeedRefreshSignal` | ValueNotifier<int> | composer 成功 → port_tab 刷新流 | 值自增 |
| `kFeedLocatePostSignal` | broadcast Stream\<int\> | composer 成功 → port_tab `_onLocateSignal` | 定位+金框高亮新帖 |
| `kPortIslandFilterSignal` | ValueNotifier\<String\> | composer（**岛屿详情页入口**，跟随最终帖子岛标签）→ port_tab 切分类 | 值=**本地 Island.id**（cloudIslandToLocal 转换过），''=无操作 |
| `kPortFeedAlignSignal` | broadcast Stream\<String\> | composer（**底部发布入口**，固定落全部+最新）→ port_tab `_onFeedAlign` | 值=帖子主岛本地 id 或 ''（''=切全部+最新） |
| `appTabIndex` | ValueNotifier\<int\> | 底部 tab 双向同步单一向源 | 0岛屿/1港口/2闹市/3船长 |

两条分类信号**互相独立**（composer 按 `initialTags` 是否为空分流），改任何一边先读 port_tab.dart 的 `_onExternalFilter` / `_onFeedAlign`。

### EULA 重置链路（与 H5 doResetLocal 行为一致）
- 船长页「重置本地数据」确认后执行 `store.clearAll()` + **`await Prefs.clearAll()`**（清 data/used_names/**eula** 三键）
- 只清 DataStore 不清 Prefs 的话，重置后点「发布」不会再弹 EULA —— 这是已修过的 bug，别退化
- EULA 逻辑：点发布 → `Prefs.isEulaAccepted()` 为 false → 弹协议 → 同意后才进发帖页

### `lib/widgets/comment_section.dart`（v2.9.7 评论区组件，改评论逻辑前必读）
- 一级评论列表 + `_ReplyThread`（每条一级评论的子回复线程：list/total/expanded/loading）
- **预热**：一级评论加载后并发拉前 2 条子回复（折叠展示）；展开按钮「查看余下 X 条回复」X=total−2；展开 size50 去重合并；`expanded && loadedAll` → 「收起回复」（⚠️ 外层渲染条件含 `t.total > 2` 分支，漏了会导致收起按钮消失——已修过的 bug）
- 长按 500ms → 复制/删除评论（权限=本人∥帖主∥父一级评论作者，二次确认）
- 点赞防抖 `_likeBusy`；`insertComment/insertReply` 发送后实时插入 + `Scrollable.ensureVisible` 定位
- 回复关系排版（抖音对齐）：头部「A昵称 ↩ B昵称」纤细箭头标签（Icons.reply 翻转），**头部昵称点击跳主页、正文不渲染系统 @前缀**（`_stripReplyPrefix` 剥离历史预填数据）；用户手敲 @ 高亮纯样式无点击
- 输入框预置 @：detail 页 `_replyPrefix`（灰色 prefix Widget，内部不可编辑，空文本退格整体删除——`_commentFocus.onKeyEvent`）；发送 content 只含用户输入，关系由 replyToCommentId 表达

### 全局信号补充（v2.9.7，cloud_feed.dart）
| 信号 | 方向 | 说明 |
|---|---|---|
| `kPostDeletedSignal` | 详情删帖 → captain_tab 重拉列表 | 港口流本地移除走 `loader.removePostById` |
| `kCommentCountChangedSignal` | 详情发/删评论 → captain_tab 重拉 | 船长页评论计数与详情/港口对齐 |
| 详情页 `_onReplyTap` | 💬 → 输入框预置 @置灰前缀 | 见上 comment_section 条目 |

### @ 提及体系（v2.9.9，改 @ 相关逻辑前必读）
- **渲染**：`MentionText`（widgets/mention_text.dart）——正则 `@[\w\u4e00-\u9fa5·\-]{1,20}`、sky 蓝高亮、点击「`GET /api/users/search` 昵称精确匹配 → 跳 UserProfilePage」；已接入港口卡片正文 + 帖子详情正文；**评论区渲染是独立实现，勿往 MentionText 合**；**点 @ 跳主页是游客可读权限（v2.9.9 热修）：前端两处（MentionText/comment_section）登录拦截已删、后端 users/search 改 optionalAuth——未登录点 @ 直接跳主页不弹 toast**；搜不到 → 「未找到该船员」
- **输入唤起**：`AtUserPicker`（widgets/at_user_picker.dart）——发帖页 composer 与详情页评论/楼中楼共用；触发=光标前紧邻单独 @/＠（onChanged 监听 + `_lastTextLength` 判增删）；选中插入 `@昵称␣` 光标后置
- **焦点取舍（实测定版）**：搜索框 `autofocus: true`（弹窗弹出光标即进搜索框，直接打字）——代价是主输入框删字检测在弹窗打开期间不触发，「删 @ 自动收起」由**搜索框空文本退格关弹窗**兜底（Focus.onKeyEvent）；关闭/选中后 refocus 主输入框（composer `_focusNode` / detail `_commentFocus`），键盘不收可续打
- **去重**：AtUserPicker 结果按 `userId` 去重（`seen.add(u.userId)`）；后端 users/search 已排除 founder 系统账号（uid=1 与 uid=12 同名「大蓝海创始人」曾致列表重复）
- composer 不记 atUserIds（`POST /api/posts` 无该参数），详情页评论才传

### 图片磁盘缓存双 manager（lib/widgets/net_image.dart，2026-12-10，改缓存配置前必读）
- `MediaImageCacheManager`（帖子/头像链路）：stalePeriod 30 天 / maxNrOfCacheObjects 500——**CE 4.13.2 默认实为 7 天/200**（旧注释「默认 30 天 TTL」系误写，已修正），200 上限被多图帖+头像批量预热共享，一轮刷列表即超限触发 TtlCleanupStrategy 淘汰 → 杀后台重进被淘汰图真重下
- `ChatImageCacheManager`（群聊链路）：独立目录 `chat_image_cache`，4 天 TTL/500，**保持不动**；两 manager 独立目录完全隔离，TTL 配置不外溢
- 渲染组件统一 `PostNetworkImage`/`ChatNetworkImage`/`AvatarNetworkImage`（cacheKey=剥签名稳定 URL，`_mapRenderUrl` 单点）；**全库禁止 `Image.network(`**（现有命中均为注释残留）

### MediaSignCache 持久化映射（services/media_sign_cache.dart + data/media_path_map_db.dart，2026-12-10，改签名/离线逻辑前必读）
- 表 `media_path_map(mediaKey TEXT PK, stablePath TEXT, updatedAt INT)`，独立库 media_path_map.db；**只存剥离签名后的稳定 path（img.idalanhai.com），零签名 token 落盘**
- mediaKey 约定：帖子附件=`post:<postId>:<index>`，头像等裸 key=`key:<ossKey>`；stablePath=签名 URL 剥 query 后的稳定渲染 URL
- 在线链路零变化：urlFor/urlForKey/_refresh/prefetch 签名成功后同步 upsert（失败不影响正常返回）
- 离线兜底：签名请求 ApiException（网络失败）时查表 → **惰性校验磁盘缓存文件存在**（对应 manager 缓存目录内查找）才返回 stablePath；文件不存在=删该条映射+返回 null 占位（不扫全表）；签名成功但 missing（未过审/已清理/无权限）**不兜底**，维持占位语义；登出不清理映射表（与磁盘缓存同生命周期，跨账号同 path）
- 已知边界：帖子 feed 离线回落种子数据（feed 无本地持久化，存量设计），**离线图片兜底的可达面=群聊**（本地消息库 sqflite）；离线冷启动群页可达依赖 MeState uid 持久化（见下条）

### Splash 开屏链路（pages/splash_page.dart + main.dart + 双端原生层，2026-12-10，改启动/闪屏逻辑前必读）
- **main.dart 拆分定式**：本地毫秒级初始化（DataStore.load/SessionStore.restore）完成后立即 runApp；网络预热（fetchMe 档案对齐 + refreshCheckinMirror）抽成 `warmUpSession(store)` 传给 SplashPage 等待——**勿把网络调用挪回 runApp 之前**（弱网白屏回归）
- SplashPage：铺满 `assets/images/splash_brand.png` + 等待 initFuture → onDone 进主页；4s Timer 超时强制放行（warmUp 后台继续跑完不丢数据）；`didChangeAppLifecycleState resumed`（热启动）跳过剩余等待；主页就绪后闪屏卸载
- 品牌图三端同源（改视觉只重生成一张图三处同步）：Android `drawable-nodpi/launch_brand.png`（LaunchTheme+**NormalTheme** windowBackground 均经 launch_background→bitmap `gravity="fill"`；1080×2400 与主流窗口同比例 1:1 无变形；⚠️ `centerCrop` 不是合法 bitmap gravity，aapt 拒绝）；iOS `SplashBrand.imageset` 铺满 LaunchScreen.storyboard；Flutter `Image.asset`。源图 Pillow 生成：深海军蓝渐变 0B1F3A→071528 + 中心径向提亮 + 极淡颗粒 + 底部暗角 + 金色双线圆角边框 + 四层立体鎏金「大蓝海」（simhei 310px 逐字 bbox 精确渐变：深蓝描边 22px/厚投影/金渐变/上缘高光）；**放射线/旭日纹类装饰禁止再加**（敏感联想规避，已两轮移除）
- v31 系统闪屏（SplashScreen API）：`windowSplashScreenBackground=@color/launch_bg`（#0B1F3A 与品牌图顶色衔接）+ `windowSplashScreenAnimatedIcon=@drawable/splash_transparent`（1dp 透明占位顶掉 launcher icon）——**API 31+ 品牌图展示窗口=Flutter SplashPage，系统闪屏阶段（引擎首帧前 0.3-1s）只能纯色**
- VersionGate 检查仍在根 initState 立即启动（不等待闪屏），命中更新框直接盖在闪屏上；导航栏透明/edge-to-edge 系统栏样式在 app.dart initState `SystemChrome.setSystemUIOverlayStyle`（`windowFullscreen` 勿用，见 §7 陷阱 21）

### `lib/theme/colors.dart`
- 12 个渐变 + 20+ 颜色
- 添加新颜色时**保持 const**（避免 .withValues() 在 const 上下文报错）
- 想用半透明颜色时定义独立常量（如 `goldHalf = Color(0x80E8B84A)`），不要在 const 里调 `.withValues()`

### `../copyright-materials/` 软著生成脚本
- `gen_program_pdf.py`：读 lib/*.dart 按模块顺序拼接 → 折行 → 前 30+后 30 页，每页 50 行。改代码后重跑即可更新
- `gen_manual_pdf.py`：MARKDOWN 文本 + FIGURES 锚点系统（按章节标题插入图）+ TIPS/QUICKREF 两内容池迭代填充短页。改图或文字后重跑
- `gen_login_mockups.py`：4 张登录页配图——严格按 `lib/pages/auth_page.dart` + `lib/theme/theme.dart` 真实渲染绘制，状态栏用真机截图裁切（`_statusbar_strip.png`）贴入

---

## 7. Flutter 调试关键经验（踩过的坑）

### 🚨 Stack 尺寸规则：必须有一个 non-positioned child

```dart
// ❌ 错误：全 Positioned.fill → Stack 变成 0×0，整个内容消失
Stack(children: [
  Positioned.fill(child: ...),
  Positioned.fill(child: ...),
  Positioned.fill(child: ...),  // 全部 0×0，banner 消失
])

// ✅ 正确：内容层用普通 child 决定尺寸
Stack(children: [
  Positioned.fill(child: DecoratedBox(...)),  // 装饰层
  Padding(child: Column(...)),  // ← non-positioned，决定 Stack 尺寸
  Positioned.fill(child: ...),  // 其他装饰
])
```

### 🚨 emoji 颜色控制：`TextStyle.color` 对 emoji 无效

```dart
// ❌ 错：emoji 仍显示默认彩色
Text(emoji, style: TextStyle(color: Colors.transparent))

// ✅ 对：用 ColorFiltered 矩阵去饱和度 + Opacity
ColorFiltered(
  colorFilter: ColorFilter.matrix([...去饱和度矩阵...]),
  child: Opacity(opacity: 0.75, child: Text(emoji)),
)
```

### 🚨 ClipRect 会裁剪溢出子 widget

发布按钮如果放在 ClipRect 内部，凸出到 Container 顶部之上的部分会被裁剪。**解决方法**：把要凸出的元素放在 ClipRect 外面独立 Stack 节点。

### 🚨 Scaffold 默认 backgroundColor 是 Material 黑色

如果 IndexedStack 的某个 Tab 没填满整个区域，会露出 Scaffold 默认的 `#121212` 黑色背景。**解决**：显式设置 `Scaffold(backgroundColor: AppColors.abyss)`。

### 🚨 pubspec 中 icon 路径

`flutter_launcher_icons` 配置的 `image_path` 必须是 PNG，源图放 `assets/images/icon.png`。改图标后重新跑 `dart run flutter_launcher_icons`。

### 🚨 GestureDetector 点击无反应（hit test 穿透）

在 `Stack > Positioned` + 兄弟节点有 `BackdropFilter` 的组合下，`GestureDetector` 不设 `behavior` 时点击区域可能被下层吞掉。**解决**：`GestureDetector(behavior: HitTestBehavior.opaque, ...)`，且按钮 Column 用 `mainAxisSize: MainAxisSize.min`。

### 🚨 底栏 tabbar 渐变必须不透明

半透明渐变（如 abyss@70%→95%）会在 home indicator 区域透出底层黑色，造成「底部颜色断层」。**解决**：tabbarGradient 用不透明端点（abyss@80%→abyss@100%）。

### 🚨 软著文档 PDF 分页（reportlab）单位统一

`gen_manual_pdf.py` 的分页计数**必须用"行槽"整数单位**，不能 pt 与行数混用——否则 `state["h"] += SLOT`（每行加 20pt）会早早触发 `h >= CAPACITY`（35），导致每页只有 2 行。全部用行槽：`_h[0] += 1`（文字）/`_h[0] += FIG_SLOTS`（图），`CAPACITY = 35`。

### 🚨 PDF 生成中的列表引用陷阱

`pages.append(cur_page)` 后**不能 `cur_page.clear()`**——pages 里存的是同一列表对象的引用，clear 会把已入队的页清空。必须 `pages.append(list(cur_page))` 拷贝再 clear。

### 🚨 reportlab 绘图：Cinzel 字体无中文字形

`assets/fonts/Cinzel-Variable.ttf` 是纯拉丁字体，渲染中文会显示成方块（tofu）。Flutter 实际运行时会自动降级到系统字体，但 reportlab/PIL 不会——**手绘或 PDF 里混排中文时，中文部分用 SimHei 系统字体**（如按钮文字），Cinzel 只用于纯拉丁品牌词（GRAND BLUE）。

### 🚨 短文字页填充策略

含图手册里图前后页容易只排十几行文字（<30 行违规）。**不能跨章节拉文字填页**（会破坏图文对应顺序，审核员会看出图跑位）。解决：迭代算法找出短页→在断点处插入真实"提示"（≤5 条/页）+"功能速查"行→重排→收敛到全部 ≥30 行。

### 🚨 岛屿 key 两套命名空间（v2.9.4 实锤，跨 UI/后端必转；2027-01-01 后端已完成 sleep 统一）

UI 岛屿 chip id 用**本地 Island.id**（`qingxin/jieyan/jianshen/zaoshui`），composer/后端用**枚举 key**（`clear-mind/quit-smoke/fitness/sleep`——2027-01-01 服务端把发帖/筛选域 ISLAND_KEYS 的 `early-sleep` 统一为 `sleep`，与打卡域 FLASH_ISLAND_IDS 对齐并迁移存量 DB 行，详见服务端仓 AGENTS.md 2027-01-01 晚行；此前 12-20 前端先统一为 sleep 时曾出现「发帖 400 islands 含非法岛屿 sleep」暗坏，服务端补齐后闭环）。直接把后端 key 发给 port_tab 的分类信号：chip 永不亮（`filterId == id` 不匹配）+ `kCloudIslandKeys` 查不到回落 `'all'`。**转换用 `cloudIslandToLocal(key)`（cloud_models.dart），别造轮子**。

### 🚨 ValueNotifier 同值不通知（tab 切换/信号类）

`appTabIndex.value = 1` 连续两次赋同值，第二次不触发 listener。底部发布入口的对齐信号因此用 **broadcast Stream**（`kPortFeedAlignSignal`）。状态双写（setState + ValueNotifier）也会脱钩 —— **单一向源**：tab 状态只走 `appTabIndex.value`，listener 统一 setState。

### 🚨 异步刷新响应乱序（列表数据竞态）

`CloudFeedLoader.refresh` 无并发防护时，40 秒前发出的旧筛选慢请求迟到完成会把新列表整体覆盖（日志打印的 `island=all` 是当前字段值，掩盖响应归属）。已加**代际守卫 `_gen`**：refresh 响应回来若代际已过期直接丢弃，loadMore 期间发生过刷新不追加。改刷新逻辑时别删 `_gen` 判断。

### 🚨 GlobalKey.currentContext 定位是死路（惰性 build）

SliverList 惰性 build 下，刷新重建后新帖的 GlobalKey 根本没进 map（offset=0、卡片可见、keys 数不增），`currentContext` 恒 null，逐帧重试无效。**新帖定位正确做法**：最新流 idx==0 直接 `feedCtrl.animateTo(0)` + 高亮走 itemBuilder 的 `postId == highlightPostId` 比较，完全不依赖 ctx。另外定位 pending 未匹配（首次刷新响应还没含新帖）时**保留 pending 重试 3 次×700ms** 再放弃，别一次未匹配就消费掉。

### 🚨 adb/工具链自动化坑（模拟器 E2E）

- `adb shell input text` 空格必须 `%s`（裸空格整条静默丢弃）；中文走 Gboard 拼音候选逐词上屏（点候选前先截图确认字与坐标，**点候选会撤销整个 composing 拼音串**；生僻字翻不到直接改 DB 更省）
- `adb emu clipboard set` 不可用；ViewImage 工具按内容去重（相同画面返回 unchanged 提示），验证「画面无变化」用 `md5sum` 对比 adb 截屏 PNG
- uiautomator dump 偶发空输出；Flutter 页面坐标定位用截图换算（**截图 px → 物理坐标按屏幕比例换算**，如 1080x2400 屏上 486x1080 截图坐标 ×2.222）
- flutter run 会话被 force-stop 带崩 exit 1 属预期；flutter 日志可 `adb logcat -d -s flutter` 抓（不占用 run 会话）
- **非交互 flutter run 会挂**：后台跑 `flutter run`（无 stdin）会 "Lost connection to device"；要独立运行 App 用 `flutter build apk --debug` + `adb install -r` + `adb shell am start -n com.kaitengguan.dalanhai/.MainActivity`
- 同名 AVD 不能双开（FATAL Running multiple emulators with the same AVD）；`adb shell` 里的路径在 Git Bash 会被 MSYS 转换 → 包 `MSYS_NO_PATHCONV=1` 或整条命令加引号
- **release 包 adb 点击命中率极低（2026-11-11 实锤 ~1/6）**：`input tap`/`input swipe 零距离`/`motionevent DOWN+UP` 在 release 构建上同一按钮多次点击被吞（同屏无 AnimatedBuilder 的按钮正常）——先怀疑注入而非代码，换坐标/方式重试或临时 `debugPrint` 构建 **debug 包**（`flutter run` attach 失败无妨，APK 已装，`adb logcat -d | grep flutter` 直接抓输出）定位「onTap 是否触发」，验完移除打印重建 release；中文 IME 下 `input text` 会把字母/数字转成候选字（e→哦 2→2），自测文本用无意义短串即可
- flutter run 附加被本机代理拦（WebSocket upgrade 失败）不影响 debug 包已装运行——**不需要 attach 也能拿日志**；生产部署 SSH：阿里云安全组加白开发机公网 IP（112.10.221.79 这类动态 IP 用完删规则）后可直接 `ssh/scp root@8.210.145.212`，沙箱内可能拦 22 出站需沙箱外执行

### 🚨 本机代理会劫持 localhost（curl/flutter test 全中招）

环境变量 `http_proxy=127.0.0.1:59838`（WorkBuddy 动态端口）会把 curl 到 127.0.0.1/localhost 的请求全部劫持（os error 10061），flutter test 的 WebSocket（flutter_tester 连接）同样被劫持直接失败。**解决**：跑任何本地 curl/test 前先 `export no_proxy='127.0.0.1,localhost' NO_PROXY='127.0.0.1,localhost'`。

### 🚨 flutter_test fakeAsync 无法驱动 dart:io 真实 IO

widget 测试里 `http.get` 真实请求永远不会完成（fakeAsync 冻结事件循环，runAsync 轮询也救不了）——**官方解法是注入 HttpClient 实现**。本项目方案：`CloudApi.instance.httpClientOverride = MockClient(...)`（package:http/testing.dart），fakeAsync 下全同步可 pumpAndSettle。两个坑：①MockClient 返回含中文的 body 必须 `http.Response.bytes(utf8.encode(...), 200, headers: charset=utf-8)`——默认 latin1 编码对中文直接 ArgumentError；②测试完 `tearDown` 清 override + configure(baseUrl: '')，**下个测试必须重新 configure 否则 isConfigured=false 静默抛"云端服务未配置"**。

### 🚨 testWidgets 里 dependOnInherited 必须在首帧后

`initState` 里调 `DataStoreProvider.of(context)` 会 assert 崩。**解决**：`didChangeDependencies` 中订阅（配合 `_boundStore` 判重防重复注册），或 `addPostFrameCallback`。另外 IndexedStack 常驻的 Tab 页（船长页统计/日志）**不会因切 Tab 重建**——需要响应全局状态（打卡/登录/登出）就必须主动 addListener 订阅 ChangeNotifier，别指望 initState 一次性拉取。

### 🚨 hero 卡片横排双按钮溢出（1080 宽屏实锤）

船长页 hero「编辑资料+账号设置」横排 Row 固定宽，昵称 Expanded 挤压不足时整体溢出 45px（Flutter 渲染红条 RIGHT OVERFLOWED BY 45 PIXELS）。**终版解法：竖向右对齐堆叠**（Column + crossAxisAlignment.end，上高频下低频），竖排宽度只占一个按钮天然无溢出。

### 🚨 本地构建缓存已迁 D 盘（C 盘清理后新格局）

`GRADLE_USER_HOME=D:\FlutterCache\Gradle`、`PUB_CACHE=D:\FlutterCache\PubCache`（用户级环境变量）——C 盘 `~/.gradle`、`AppData\Local\Pub\Cache` 均为**废弃目录**（2026-11-10 已删）。Gradle wrapper 已切 `gradle-9.1.0-bin.zip`（腾讯镜像）。命令行跑 gradlew 需 `JAVA_HOME=E:\Program\Android\Androidstudio\jbr`（Android Studio 自带 JBR）；pub 拉包国内镜像偶发 "package not available" → 切 `PUB_HOSTED_URL=https://pub.dev` + 代理。

### 🚨 main/AndroidManifest.xml 缺 INTERNET 权限（已修，勿回退）

Flutter 新模板只在 debug/profile manifest 给 INTERNET 权限——release 正式包会**完全无法联网**。v2.9.6 已在 main manifest 补 `<uses-permission android:name="android.permission.INTERNET"/>`，勿删。

### 🚨 本机 Flutter 配置：已开启 Windows 桌面编译支持

已执行 `flutter config --enable-windows-desktop`。目的：保留桌面端编译能力，后续如需开发 Windows 版本可直接调试打包。
风险提醒：如果误选中 Windows desktop 目标运行，会生成大量 CMake 编译中间文件占用 C 盘。
约束规则：**所有自动化自测命令固定指定 `-d emulator-5554`**，强制走 Pixel7 模拟器，不自动选择 Windows 桌面。
后续如需关闭桌面端，执行命令：`flutter config --no-enable-windows-desktop`。

补充说明——开启 Windows 桌面编译仅在以下场景需要：① 开发、调试 Windows 桌面端版本，本地直接运行 exe；② CI 打包产出 Windows 安装包。本项目现阶段只维护 Android / iOS 移动端，无桌面端计划，日常开发固定使用 Pixel7 模拟器。

### 🚨 adb 自动化 E2E 补充坑（2026-11-15 实锤）

1. **`adb input text` 会被拼音 IME composing 污染**：Gboard 中文模式下注入 `g773831275@gmail.com` 实际上屏「给773831275@Gmail。」——字母 g 组词成汉字「给」、`.` 转中文句号「。」（这正是线上邮箱误拦 bug 的真实用户场景）。对策：输入前先切英文（点键盘「拼音」键会 commit composing，点地球键切英文模式；composing 状态下退格 keyevent 67 无效，先 commit 再删）；或用 `input keyevent 66`（Enter）前先 commit composing，否则 Enter 只确认候选词不触发 onSubmitted。
2. **release 包按钮点击命中率不稳定**：GestureDetector 包小文本链接（如「忘记密码？」）adb tap 几十次全部 miss；BackdropFilter/键盘遮挡下的发送按钮同理。对策：能 URL 化的交互用 curl 直测接口 + 气泡/列表渲染截图佐证；大块 Material 按钮（ElevatedButton/InkWell 卡片）命中率高；「冷启动后前几秒点击窗口期」规律——重要导航序列在启动后立即连续执行。
3. **App 重启会恢复 Activity 页面栈**（install -r 不清数据）：截图前先 `screencap` 确认当前页面，别假设在首页；导航前用 md5 对比截图判断点击是否生效。
4. **HTTP 401 统一文案会吞业务 msg**（已修）：`cloud_api._request` 对 401 状态码曾直接 throw 固定文案「登录已失效，请重新登录」，导致密码登录「账号或密码错误」「账号不存在」「该账号未设置密码」全被遮蔽。已改为优先透传 body.msg（解析失败回退默认）。新增接口时后端 401 业务语义可直接依赖此透传。
5. **IndexedStack 常驻 Tab 的登录态数据刷新**：Tab 页 initState 只在 App 冷启动跑一次，登录/登出必须经 DataStore listener 重拉**所有**登录态数据（统计+列表），只重拉一部分会出现「统计对了、列表还是登出前的空数据」。
6. **后端同名业务双路由陷阱**：点赞同时存在 `/api/post/:postId/like`（Flutter 现用）与 `/api/posts/:postId/like`（旧）——埋点/改逻辑必须两条路由都改，或先确认 Flutter 端 `cloud_api.dart` 实际调用哪条。
7. **评论区跨页定位**：`CommentSectionState.scrollToComment` 必须先等 `loadFirst` 完成（`_loading` 期间 `loadMore` 会被 guard 直接 return，循环空转 10 次瞬间结束定位失败）；子评论定位需展开其根评论线程（`_itemKeys` 只挂一级评论块）。

### 🚨 adb 自动化 E2E 补充坑（2026-11-16/17 实锤）

1. **adb tap「无响应」九成是坐标差几像素**：底部输入条 tap y=2185 无反应（EditText 真实 bounds `[39,2187][856,2308]`，差 2px miss）——**先 `uiautomator dump` 拿真实 bounds 再点**，别靠截图目测坐标反复试；键盘弹出后输入条被顶起，发送按钮坐标必须重新 dump（实测从 y≈2188 变 y≈1409）
2. **数字键盘污染输入**：身份校验输入 `12` 实际上屏 `012`（number 键盘 composing 残留），先验证不匹配拦截路径反而是意外收获；重输前先连发 keyevent 67（退格）清空
3. **本地 node 服务随 shell 退出被杀**：`(node index.js &)` 子 shell 后台化在 Git Bash 会话结束即死，curl 全部 connection refused——**必须用后台任务机制启动**（run_in_background），且重启后确认监听端口（本地 3100/生产 3000 不同）
4. **node -e 直接 require 后端模块不会自动加载 .env**：`JWT_SECRET` 为空 → issueTokens 签出的 token 服务端验签必败；自测脚本须手动 parse `.env` 注入 process.env
5. **本地验证码双重坑**：①生产 .env 配了真实阿里云短信，本地起服务会真发短信且 13800138000 假号码触发天级流控——本地自测用 `SMS_ACCESS_KEY_ID= SMS_ACCESS_KEY_SECRET=` 空值启动走日志兜底；②日志兜底的验证码也被打码 → 直接读本地库 `verify_codes` 表拿码；③login/sms 本地通道「发 login 码→自动建号」，与生产 register 通道口径不同，自测脚本要按通道适配
6. **短信风控会让 E2E 注册测试卡死**：60s 冷却 + 天级上限层层触发，连续跑注册类自测脚本前先想清楚号码池/冷却，或直接用库内现有账号签 token（绕开短信链路）
7. **md5 对比截图是验证「无响应」的利器**：@提及静默/作者点击无响应这类「什么都不该发生」的验收，md5 对比点击前后截图 + ViewImage 双重确认，比肉眼比对可靠
8. **（2026-11-18）登录页表单 adb 自动化可行**：扬帆登船页数字输入（手机号/验证码）`input text` 正常注入 —— 先勾 EULA 复选框、逐框 tap 聚焦再输入即可；群聊输入框注不进是个例，别一概而论
9. **（2026-11-18）目检陷阱：帖子图片内容 ≠ 真实 UI**：历史截图（如「需要登船」弹窗图）作为帖子附件渲染时，极易误读为真实弹窗/页面状态 —— 目检时以**底部 tab 高亮 + 状态栏时间**判断真实页面，图片区域先确认所属帖子卡片边界

### 🚨 账号数据隔离坑（2026-11-17 实锤，v2.9.11 注销验收暴露）

1. **本地存档 dalanhai_v2 是设备级单份，不分账号**：DataStore 里 checkins（21 天窗口）/cloudTotals/cloudStreaks/cloudMaxStreaks/certificates 全是设备级——换账号登录会直接读到上一账号的打卡镜像残留。**改账号相关逻辑前必读**：`resetCheckinMirror()` 已在 login()/logout()/冷启动恢复登录态（main.dart fetchMe 分支）三处调用；新增任何账号维度数据必须走同样的会话边界重置
2. **冷启动恢复登录态不走 auth_page 的 login()**：main.dart `fetchMe` 成功后仅 updateCaptain/updateAvatar，昵称相同则不触发 login() → 只在 auth_page 挂镜像重置**漏掉冷启动场景**（注销验收时「已征服 10 次」残留就是这么漏的）；会话边界初始化必须三处对齐：login()/logout()/main.dart 冷启动
3. **better-sqlite3 数字绑定陷阱**：注销事务里 `account` 改名用 JS 数字拼字符串出现 `closed#12.0#`（number 类型 `.0` 尾巴）——拼 uid 前先 `String(parseInt(uid))`；无功能影响但日志/排查看着别扭
4. **IndexedStack 常驻 Tab 的登出红 toast**：注销/登出回首页时常驻页仍会重拉一次数据弹「未登录，缺少 token」红 toast（登出既有伴随现象，非注销引入）——做登录态相关验收时别误判为新 bug；根治方向=DataStore 登出信号统一闸门（§7 前一节第 5 条同源）

### 🚨 调试/验证坑（2026-11-18 实锤，v2.9.12 冲刺）

1. **debugPrint 在 release 包照常输出**：不被 tree-shake（`[feed-refresh]`/`[oss-direct]` 曾进 release logcat）——凡要「release 静默」的日志必须显式 `if (kReleaseMode) return;` 守卫（_ossDebug 已修，[feed-refresh] 等待统一处理）
2. **模拟器同一 AVD 不可双开**：`emulator -avd Pixel_7` 报 `FATAL: Running multiple emulators with the same AVD` 时，先查 `adb devices` 是否已有 `emulator-5554` 在线，直接复用
3. **curl(schannel) 报 CRYPT_E_REVOCATION_OFFLINE**：本机代理环境下证书吊销检查被挡的误报（服务器证书正常），加 `--ssl-no-revoke` 重试即可，别误判为证书配置问题
4. **flutter_test 里 `Prefs._instance` 跨 setMockInitialValues 串扰**：SharedPreferences 实例被静态缓存，setUp 里 reset mock 后旧实例读写可能落到旧 store —— 断言读写统一走 `Prefs.loadData()` 同一实例路径（regression_fixes_test.dart 有注释）
5. **uiautomator dump 看不到 Flutter 节点**（未开 semantics）：只有系统 UI（photo picker 等）可 dump；Flutter 页面坐标定位靠截图目测 + 换算（截图 540 宽 = 真机 1080，坐标 ×2）
6. **adb input text 注不进 Flutter TextField**：焦点注入在群聊输入框两次失败（photo picker 可用）；遇到 UI 自动化卡点先评估收益，改用 curl 直调 API 或等效路径（pm clear ≈ 登出态），别死磕
7. **Android Studio Run 会话会抢占模拟器**：IDE 部署（logcat `installPackageLI`）会 force-stop + 重装覆盖 adb 手动装的包 —— adb 装包验证期间若出现异常白屏/重启，先查 logcat 是否被 IDE 重装打断
8. **相册 Recent 排序按媒体库时间**：adb push 的图保留源文件 mtime（可能排到很后面）；`touch -m` 改时间 + `content call --method scan_file` 重扫，或直接选列表里的既有截图（验证上传链路等效）
9. **（2026-11-18）ViewImage 展示的是缩略图，坐标换算是大坑**：截图文件实际 1080x2400，ViewImage 呈现 485x1080 缩略 —— 目测缩略坐标 ×2.2268 换算极易偏（EULA「同意并继续」真实 y≈1778 而非目测 1420；auth 页 tab 行 y=741 而非 679）。**程序化定位代替目测**：`dart run tools/find_btn.dart <截图>` 输出金色按钮包围盒+中心坐标；点击无反应先怀疑坐标而非代码
10. **（2026-11-18）键盘遮挡按钮**：input text 后软键盘占下半屏，底部按钮（扬帆登船等）被盖 → 先 `input keyevent KEYCODE_BACK` 收键盘再点（**单次 BACK**，双击 = 收键盘+退 App）
11. **（2026-11-18）登录页 BACK = 退出 App**：auth_page 是根路由页面，BACK 直接出桌面 —— 冷启动恢复（am start）等 15s+ 再操作；恢复后表单残留直接点按钮即可
12. **（2026-11-18）验证登出/匿名态必须 pm clear**：IndexedStack 常驻 tab 登出后残留登录态数据（船长日志仍显示），UI 登出不彻底；pm clear 连带清 EULA 同意（每次重弹「航海守则」）+ 图片缓存 —— 这才是真状态

### 🚨 ESA 图片链路与跨境坑（2026-11-18 深夜实锤，图片渲染必读）

1. **ESA 私有访问模式 = URL 不能带签名参数**（阿里云工单结论）：ESA 站点开启 OSS 私有 Bucket 自动回源鉴权后，ESA 节点内部自行签名回源；URL 再带 OSSAccessKeyId/Expires/Signature 会双重鉴权冲突 → **随机 400/SSL 重置/断连**（curl 矩阵实锤：同 URL 无 query 200、带 query 000 秒断）。渲染 URL 必须剥离全部 query —— `_mapRenderUrl` 已实现（Uri 重建，勿用 `replace(query:'')` 会留尾随 `?`）
2. **鉴权边界正确形态**：经 ESA 域名无签名 = 200（ESA 自动鉴权）；**直连 OSS 原始域名无签名 = 403（防盗链生效）** —— 验收时 403 不是坏事，是边界正确
3. **「列表图正常」是缓存假象**：签名 URL 900s 有效 + Flutter ImageCache 命中 → 旧截图里图片正常 ≠ 链路正常；**pm clear 后冷启动才见真状态**（24 轮复测 24/24 占位就是这么漏判的）
4. **概率性故障用像素方差批量判定**：`dart run tools/analyze_shots.dart <png...>` 采样首帖图片区域方差（占位≈225 / 真图≈645，阈值 400）—— 多轮 chips 切换（tap 107,416）驱动 feed 重载，每轮截图批量判，比逐张目检可靠且快
5. **边缘节点质量参差是常态风险**：8 节点中出现过 2 个 TCP 死、多数 TLS 秒断、可用节点回源 9-12s；DNS 轮询命中坏节点 = 概率性失败 —— 疑似节点问题先 `--resolve` 逐 IP 强制测，别被平均值骗
6. **跨境链路系统性问题（境内 ↔ 香港 OSS）**：ESA 国内边缘回源香港 9-12s 慢、Green 内容审核境内下载香港图片 404 —— 同一根因，两处表现。**Green 侧已修（2026-11-19）**：送审 imageUrl 改 ESA 无签名直链（ESA 自动鉴权回源）+ 下载重试 ≤2 次/12s 超时（`moderation.js` `IMAGE_TIMEOUT_MS`/`IMAGE_RETRY_MAX` 可调），实战兜住偶发 404；根治仍 = bucket 迁国内或审核切香港 region（若重试也持续失败再启动）
7. **模拟器偶发断网**：状态栏 3G 图标 + ping 100% 丢包 + feed-refresh n=0 → App 全部请求失败（别误判为 App bug）；`cmd connectivity airplane-mode enable/disable` 开关一轮即恢复
8. **发帖带图生产链路（已修 2026-11-19）**：上传 PUT 走 OSS 原始域名、送审走 ESA 无签名直链 + 重试 —— 排障先查服务端日志（pm2 logs grandblue / `~/.pm2/logs/grandblue-error.log`，重试日志格式「图片审核第 N/3 次尝试失败」）而非 App 端

### 🚨 .env 覆盖代码默认值的部署陷阱（2026-11-19 实锤，改配置类代码必读）

**改任何「env 可调」的默认值前，先查生产 .env 是否有同名变量** —— env 优先于代码默认值，只改代码 = 改动静默失效。实锤案例：多图 429 修复把 `UPLOAD_IMAGE_LIMIT_USER_PER_MIN` 默认 5→20 并部署，但生产 .env 残留 `=5` → 线上仍是 5（429 继续发生），curl 实测响应「上限 5 张」才暴露 → sed 修 .env + restart 才真正生效。**部署检查清单**：①改默认值的变量 → grep 生产 .env；②部署后 curl 实测行为（响应里的数值/文案）；③pm2 restart 后 `pm2 list` 确认 pid 变化。

### 🚨 限流体系与上传失败分类（2026-11-19 实锤，排障必读）

1. **三层限流独立计数**（互不影响，排障先定位层）：
   - `policyLimiter`（60/min/IP）挂 policy/put-sign —— express-rate-limit 非 JSON 429
   - `checkUploadGate`（risk.js 用户维度，图片 20/min 可 env 调、视频 1/min）—— JSON 429「图片上传过于频繁（单用户每分钟上限 N 张）」
   - `postsLimiter`（10/min/IP）挂 POST /api/posts（2026-11-19 新增）+ signBurstLimiter（300/min/IP）挂 media/sign
   - **_request 统一改写 429 文案**为「操作过于频繁，请稍后再试」（丢失服务端原始 msg，但 statusCode 保留）—— App 端分类只能靠 message 模式 + http 状态
2. **App 端 ImageUploadFailure 分类**（cloud_api.dart `_classifyImageFailure` + composer `_logUploadFailure`）：`[upload-fail] uid=.. failType=.. stage=put_sign/put_oss http=.. msg=.. putSignAt=.. putStartAt=.. file={size,ext,fp}` —— failType 判定：`risk_limit`（msg 含「操作过于频繁」）/ `ip_freq_waf`（msg 含「服务响应异常（HTTP 429/403」= 非 JSON 层）/ `file_validate`（「不支持的图片格式」「超过大小上限」或 OSS XML EntityTooLarge/InvalidArgument）/ `sign_invalid`（OSS XML SignatureDoesNotMatch/AccessDenied）/ `timeout` / `network` / `auth_expired`（401）
3. **实测触发方法**：risk_limit = 并发 21 curl put-sign 打满用户配额 → App 立即选图（滚动窗口 60s，慢速串行 curl 早期请求会滚出窗口测不准）；network = 飞行模式选图；file_validate 形态 = curl put-sign `ext=exe` →「不支持的图片格式（exe）」；sign 形态 = 伪造 Authorization PUT → OSS XML（RequestTimeTooSkewed）
4. **ICMP ping 在模拟器 NAT 恒 100% loss**（误判断网）—— 断网判定改看 logcat `feed-refresh` 是否 n=0 或 App 请求是否 SocketException；真断网恢复用 `cmd connectivity airplane-mode enable/disable` 开关一轮
5. **composer 预上传架构（v2.9.13）**：选图即入串行泵 `_pumpUploads`（一张成功再下一张、泵运行中新增图自动接力、失败槽回收+中止），`_keys` 槽位对齐 `_images`；发布按钮 `busy: _submitting || _uploading`，文案三态「上传中 x/N / 图片审核加载中，请耐心等待（带图帖）/ 发布中…」—— 改 composer 相关逻辑先读这套状态机
6. **测试垃圾帖清理**：创始人删帖 `DELETE /api/posts/:postId`（**复数**；单数 `/api/post/:id` 404）；rate-limit probe 之类压测帖记得删，别污染 feed

### 🚨 tobias 5.3.4 consumer proguard 与 AGP 9 不兼容（2026-11-22 实锤，pub cache 修复后必看）

1. **现象**：接入 tobias 后 `flutter build apk` 报 `:tobias:mergeDebugConsumerProguardFiles > Global keep option -dontshrink was specified as a consumerProguardFile... should not be used in a consumer configuration file` —— 本项目 AGP 9.0.1 严禁插件 consumer 配置携带全局 proguard 指令（`-dontshrink`/`-dontoptimize`/`-dontpreverify`/`-flattenpackagehierarchy`/`-allowaccessmodification`/`-printmapping`/`-renamesourcefileattribute`/`-optimizationpasses`/`-verbose`/`-dontusemixedcaseclassnames`/`-dontskipnonpublic*`/`-ignorewarnings`）
2. **已采用的修复**：直接注释 pub cache 文件 `D:\FlutterCache\PubCache\hosted\pub.flutter-io.cn\tobias-5.3.4\android\consumer-proguard-rules.txt` 里的全局指令（keep 类规则保留）。⚠️ **`flutter pub cache repair` / 删 cache 重装后该文件回退、构建再挂** —— 报错时回来重新注释即可
3. **无效方案勿再试**：根 build.gradle.kts 里 `afterEvaluate` 清空 tobias 的 `consumerProguardFiles`（AGP 9 在 task 创建时锁定 inputs，DSL 改动不生效）。支付宝 SDK keep 规则已放 `android/app/proguard-rules.pro`（当前 release 未开 minify 无实际作用，开 R8 时兜底）
4. **版本升级注意**：tobias 6.0.0 修复面未知但要求 Dart ≥3.13（本项目 3.12.2 装不上）；升级 Flutter/AGP 时同步验证 tobias 构建兼容

### 🚨 adb 自动化 E2E 大坑合集（2026-11-28/29 实锤，自测前必读）

1. **`adb shell input text` 会被拼音 IME 拦截转换**：英文串 `msg` → 上屏成「面试官」（拼音候选），横杠变全角长划线——E2E 输入内容**只用纯数字**（如 777777）或走 API 直发再刷新验证。
2. **`--dart-define` 没生效 = App 静默连生产**：构建后必须验证 feed 来源——`logcat | grep feed-refresh`：`n=3 first=302`=本地测试库 / `n=6 first=189`=生产。误连生产时本地 JWT 打生产 401 → **SessionStore 清 token** → 群聊 401 降级 seed 渲染，极易误判为 bug。
3. **release 包不可 `run-as`**（package not debuggable）——云端 token 注入（shared_prefs XML 重写 push）必须用 debug 包；debug→release 覆盖装报 `INSTALL_FAILED_UPDATE_INCOMPATIBLE`（签名不同）需先 uninstall。
4. **键盘弹出后页面下半屏全被键盘覆盖**：adb 点「空白」坐标若落在键盘区，事件根本到不了 Flutter → onTapOutside「不触发」假象（composer 页尤其明显，键盘占 ~60% 屏幕）。点键盘上方区域（如顶部 SafeArea）才有效。
5. **底部 Tab 真实坐标以 uiautomator dump / 当帧截图实测为准**（本机 Pixel7：闹市 (756,2244)、发布 (540,2244)、船长 (972,2244)）；uiautomator dump 对 Flutter 树的 text 节点时灵时不灵，**截图直接量坐标最可靠**；y=2300 会落到手势条被系统吃掉。
6. **本地测试库密码 hash 会被后续流程覆盖**（登录失败先 `bcrypt.compareSync` 核对再重置）；**生产 uid24/25 密码已改为 666666**（uid23 仍 666666）。
7. **模拟器默认时区 UTC**（状态栏 12h 制 `6:26 PM`=18:26）；切换 `adb shell cmd alarm set-timezone Asia/Shanghai`，切完杀进程重进 App 才生效于 Flutter。
8. **生产部署脚本**：`dalanhai-deploy/grandblue-deploy-1128/deploy-1128.sh`（备份→覆盖→pm2 restart grandblue→验收 7/7→失败自动回滚），生产进程名 grandblue / 目录 /opt/grandblue / 端口 8080（部署文档 ugc-api 为过期信息）。SSH 密钥直连需安全组放行本机出口 IP（临时规则，用完删）。
9. **Edge headless 截图是排版假象源**：headless（新旧模式都）无视 `--window-size`（实际按 496px 视口渲染再被截图裁切）且缺中文字体度量偏宽——「按钮溢出/居中偏移」三轮假象实锤；**网页排版判定用 AVD Chrome 真实视口**（本机 http server + adb reverse tcp:PORT tcp:PORT + AVD 访问 127.0.0.1:PORT）。另：沙箱 Bash 的 127.0.0.1 与宿主 loopback 不互通，静态 server 必须非沙箱起，且同端口多实例监听会 EMPTY_RESPONSE（先 netstat 杀干净）。
10. **FutureBuilder 的 future 在 build 里新建实例 = 闪烁隐患**：父级任意 setState → 子组件 rebuild → 新 Future → 回退 waiting 态闪占位符（评论区逐字输入图片闪烁实锤）。修法 = StatefulWidget 在 initState/didUpdateWidget 持有同一 Future；全局预防 = 服务层记忆化 Future。
11. **🚨 Dart 空感知 map 元素 `{?expr: expr}` 把「值」当 key**（2026-12-09 IAP 事故实锤）：`{?outTradeNo: outTradeNo}` 的真实语义是「expr 求值结果作 key、null 才省略条目」，不是「固定键名 + 空值省略」——实际发出了 `{"<完整JWS>":"<完整JWS>"}` 这种 body，服务端读不到任何字段。**正确写法：`'key': ?value`（? 放 value 位）**。构造请求体一律用字面量键名 + value 空感知，全仓别再出现 `{?` 开头的 map 元素。
12. **🚨 sqflite 迁移探测列名必须用 `PRAGMA table_info`**（2026-12-10 实锤）：`query('t', limit: 0)` 恒返回**空行集**（LIMIT 0 零行，sqflite 不返回列元数据），`rows.first.keys` 必抛 StateError → openDatabase 失败。更狠的是**迁移失败会永久化**：user_version 不推进，每次 open 重跑 onUpgrade 重崩，DB 全废且重启无法自愈。写迁移一律 `rawQuery('PRAGMA table_info(<table>)')` 直取列名；改迁移逻辑后用 sqflite_common_ffi 跑「老库升级/全新建库」两路径验证（v1 老库样例 + 逐字复刻 onUpgrade 即可复现）。
13. **🚨 本地缓存条数不能做「历史到头」判定种子**（2026-12-10 实锤）：`_reachedEnd = local.length < 20` 在全新安装（空库）时种成 true，上拉被 `!_reachedEnd` 拦死整个会话（重进群/重启才自愈——轮询落库后重读就翻 false）。规则：「到头」只能信**真实翻页响应**（older.length < 20）；轮询/首拉成功后应矫正该标志。判断「触发层死没死」看服务端日志有没有游标请求，别靠 UI 猜。
14. **🚨 ESA 边缘缓存：覆盖上传同对象键不刷新边缘**（2026-12-10 实锤）：OSS 覆盖后边缘节点 1h+ 仍吐旧文件（节点间驱逐不同步）。**解法 = 下载链接加 `?v=YYYYMMDD` 破缓存键**（官网 index.html 已实践）；有 EdgeOne 控制台可提交缓存刷新加速。**校验只认 ETag 不认 Content-Length**——修复前后 APK 字节数可能巧合相同（59492323 实锤），ETag（OSS=内容 MD5）才是内容指纹；带 `?x` 查询串可绕边缘缓存直查源站。
15. **🚨 UA 判别设备/版本不可靠**（2026-12-10 实锤）：dart:io UA 的 Dart 版本号（Dart/3.12 vs 3.13）随构建工具链变化，**不能当安卓/iOS 判别器**（Codemagic 历史构建两种都出现过）。排查线上问题时判别设备用**功能指纹**：某版本新增的接口调用（如已读回执 POST group/:id/read = 12-03 后构建才有的代码）。
16. **🚨 AVD（沙箱内）没有真实外网**：ping/TCP 全断，远程版本门等网络依赖逻辑在 AVD 上**恒 fail-open 放行**，「无弹窗」观察可能是假阴性（硬编码门不依赖网络不受影响）。真实验证法：`adb reverse tcp:PORT tcp:PORT` + 本地起配置服务器 + debug 包 `--dart-define=VERSION_CONFIG_URL=http://127.0.0.1:PORT/version.json` 覆盖通道（release 恒走生产 URL，仅 debug 生效）。
17. **🚨 版本门槛纪律（2026-12-09 定版）**：①iOS 包的 build 号是 **ASC 自动递增**（2.0.2 分发版=21、build24 等），与 pubspec buildNumber 无关——抬 `minSupportedVersionCode` 前必须确认 iOS 实际 build 号 ≥ 新值，否则 iOS 全量死锁（不可关闭弹窗 + App Store 无包可装）；②原版远程门已 `!Platform.isAndroid` 早退（8855829），iOS 永久不参与远程强制；③安卓另有硬编码门 `ANDROID_MIN_FORCE_CODE=6`（version_gate.dart，调门槛需发新版）；④TestFlight **覆盖升级保留数据容器**——旧版本 sqflite 库会带入新版本触发迁移（见陷阱 12），卸载重装才是全新容器；⑤现网 version.json **latest=6/min=6（12-17 实测勘误：12-14 行记录的 7/7 从未上传成功，v2.0.7 未发版）**，官网下载链接仍 2.0.6?v=20261210；⑥`ANDROID_MIN_FORCE_CODE` 硬编码门当前仍=6——下次发 2.0.8 抬 min=8 时**必须在 2.0.8 代码里同步改该常量再构建**（v2.0.7 发版上传后现网将转 7/7，以 12-17 勘误行为准）。
18. **🚨 AVD GPU 后端长时间运行会灾难性劣化**（2026-12-10 实锤）：`hw.gpu.mode=auto` 走 host GL（GTX 1650）连续运行 1.5h+ 后单帧 20~120 秒、全部输入超时假死（点击/滑动/轮播全无响应，App 无任何 bug）；换 `-gpu host` 冷启动同样复现。**解法=冷启动 `emulator -avd Pixel_7 -gpu swiftshader_indirect -no-snapshot`**（宿主 CPU 空闲时软件渲染稳定，冷启动 40s）。判别顺序：输入「全死」先看 `logcat | grep app_time_stats` 帧耗时，再怀疑 App；App 内点击坐标生效但底部区域「死区」多半是坐标缩放错（见 19）。
19. **🚨 截图量坐标必须按真实缩放系数**（2026-12-10 实锤）：截图预览显示宽 486px、真实 1080 → 换算系数 **×2.222 不是 ×2.0**（曾以 ×2.0 点出「底部 Tab 死区」假象排查半小时——实际全部落在按钮间隙）。流程：`adb shell wm size` + PNG 头尺寸核对 → 算系数 → 点底部 Tab 前先用中部大按钮（如发布 FAB）做点击注入测试。
20. **🚨 adb 拉二进制文件必须 `exec-out`**（2026-12-10 实锤）：`adb shell cat` 会 LF→CRLF 污染字节（sqlite db 20480→20490，sqlite3 打不开报「file is not a database」）；用 `adb exec-out "run-as <pkg> cat <path>" > local`。热 journal/WAL 未落盘先 `am force-stop` 再拉；或 db/-journal/-wal 三件套同名配对拉回本地让 sqlite3 自动回放。
21. **🚨 启动/闪屏链路坑（2026-12-10 实锤，改 Splash 前必读）**：①API 31+ 系统闪屏（SplashScreen API）**接管 windowBackground**，品牌图只能靠 Flutter SplashPage 展示，系统阶段只能纯色+图标（透明 1dp 占位顶掉 launcher icon）；②`Text` 在深色主题下会被 DefaultTextStyle **继承残留画出幽灵下划线**——品牌大字必须显式 `decoration: TextDecoration.none`（AVD 实锤文字下方金色横线）；③`android:windowFullscreen=true` 在 Flutter 引擎下窗口不 resize → 全屏上下留黑边（含主页），勿用，系统栏样式走 `SystemChrome.setSystemUIOverlayStyle`（immersive 模式还有首启系统提示条干扰）；④bitmap drawable 合法 gravity 只有 fill/tile/center 等枚举，**`centerCrop` 非法**（aapt 构建报错）；⑤Android/iOS 原生层与 Flutter SplashPage 用同一张品牌图三端同源，改视觉先重生成 `assets/images/splash_brand.png` 再三处同步（见 §6 Splash 条目）。
22. **🚨 Pillow 生成中文粗体标题字**（2026-12-10 实锤）：`C:/Windows/Fonts/simhei.ttf` 黑体最粗重（msyhbd.ttc 偏细、simkai 楷体笔画细不符「粗重」；ST 系美术字体本机无）；逐字 `textbbox` 精确渐变映射（整段统一渐变会因字高差错位）；描边 `stroke_width` 与 fill 同色并入 mask 可增粗笔画（试过 +7px 观感变差已回退，用户定版不加粗）。

23. **🚨 AVD Quick Boot 快照回滚**（2026-12-20 实锤）：模拟器恢复旧快照会让 App 回退旧版（画面旧 UI + `lastUpdateTime` 不更新假象）；复验前必须三核对——APK md5（`adb shell md5sum <pm path>` vs 本地 app-debug.apk）+ versionName + lastUpdateTime，不一致先 `adb install -r` 强装再截屏。
24. **🚨 AVD Pixel7 逻辑参照系**（2026-12-20 实锤）：本机 AVD dpr=**2.625**（wm density 420）、逻辑 **411.4×890.3dp**（不是 393×873）；screencap 2400px 高含 **63px skin 下巴装饰**（应用视口止于 y≈2337px）——像素测量一律以视口底换算，勿把 skin 下巴当手势条 inset；`MediaQuery.viewPadding.bottom=0`、`padding.bottom=94`（=nav 高，Scaffold extendBody 注入）。
25. **🚨 同一后端枚举只允许一张映射表**（2026-12-20 实锤）：FLASH_ISLAND_IDS=[sleep,fitness,quit-smoke,clear-mind] 在工程内出现两张表（kCloudCheckinIslandKeys / kCloudIslandKeys）且早睡岛不一致 → 详情页正常而主页回填/港口筛选/发帖标签全坏（GET 400 被静默吞）；新岛接入先对服务端白名单。
26. **🚨 隔离验证 bbox 先换算画布 dp**（2026-12-21 实锤）：临时隐藏某层做像素 diff 时，目标区 box 必须从画布 dp 换算屏 px（错位曾致 landBL 被误排除一轮，浪费一次 build+定位）；全宽 diff 会被 Banner 轮播/状态栏时钟污染——裁纯目标区再比，且隐藏某层后目标区像素变化 0% 即明确记「排除」。
27. **🚨 配置变量死名坑**（2026-12-21 实锤）：生产 .env 曾写 `JWT_EXPIRES=7d` 而代码只读 `ACCESS_TOKEN_EXPIRES`/`REFRESH_TOKEN_DAYS`（src/middleware.js）——JWT_EXPIRES 是死变量，"改了"7 天永不动（登录态 7 天被踢排查初期差点被它误导）；改任何 env 类配置先 grep 代码引用确认变量名；服务器顶层 `/opt/grandblue/middleware.js` 是无引用历史残留，实际加载 `src/middleware.js`。
28. **🚨 extendBody 下 body 安全区口径**（2026-12-21 实锤）：`Scaffold(extendBody:true)` 时 body 内 `MediaQuery.paddingOf(context).bottom` = bottomNavigationBar 实高（72+22+viewPadding.bottom），可直接当底栏让位用，**勿再叠加 viewPadding**（重复加安全区）；前提经 widget test 四档 inset 0/24/34/48 实测锁定（test/bottom_bar_geometry_test.dart）；Pixel7 AVD 手势导航 inset 实测 **24dp**（`dumpsys window` navigationBars frame 高 63px÷2.625），三键导航 48dp——估算几何必须实测校准。
29. **🚨 widget test webp 异步加载时序假象**（2026-12-21 实锤）：testWidgets 首跑时 `Image.asset` 未完成解码 → 插画高度塌 0、布局矩形失真（假 bug）；必须 `precacheImage`（rootBundle）预热或跑第二轮吃进程缓存交叉互证，布局断言以缓存态数据为准；见 test/chart_geometry_probe_test.dart 头注释。
30. **🚨 分页页码公式禁用列表长度/请求 size 当分母**（2026-12-22 实锤二犯）：comment_section loadMore `floor(_comments.length/10)+1` 在末页不满页时页码卡死（total=44：page5 返 4 条 append 后 length=44 → 页码恒 5）+ `hasMore=list.length<total` 末页恒真 → 死循环拉最后一页（12-21 生产 94 次实锤）；**页码一律用服务端回执 r.page+1，hasMore 判据=满页且未越 total（list.length>=size && page*size<total）**；此前 12-15 评论回复分页（size 钳制≤20）是同款模式第一犯。
31. **🚨 flutter test 进程真实 IO 被框架层拦截**（2026-12-22 实锤）：flutter test（含 tester.runAsync）内任何 dart:io 网络请求被返回**空体 400**（dart run 直连同代码/token 同请求 200 实锤，6 变体对照）——flutter test 无法直连生产做等效观察；生产等效观察用 dart run 脚本复用真实模型类+修复后逻辑（tools/probe_post195_comments.dart 模式），真机请求计数取证用 VM Service `ext.dart.io.getHttpProfile`（ext.dart.io.httpEnableTimelineLogging 先开启；flutter run wire 模式下纯 dart:io WebSocket JSON-RPC 即可，无需 vm_service 包依赖）。
32. **🚨 403/429 失败静默+自动循环=反馈风暴燃料**（2026-12-22 实锤）：scrollToComment 等 for 循环内 loadMore 失败若静默吞掉后继续下一迭代 → 同一页十连发 403（12-21 生产实锤）；**自动循环必须经失败返回值立即中止 + 403/429/5xx 一次即退避封顶 + 封顶后零请求**；且「红点保留驱使用户反复点击」类交互（如已读方案 B）在风控/分页问题未修前会放大风暴，复评 B 时必须带防重试放大方案。
34. **🚨 IDE 构建 exit 5（compileFlutterBuildDebug exit value 5）排障决策树**（2026-12-24 实锤 16 连败终局）：①先分清两个独立失败——内层 flutter assemble 报「non-base64 dart-defines」退出码是 **1**，而 exit 5 是另一回事（勿混）；②exit 5 首查 **Gradle daemon 毒化/并发**：daemon 日志（D:/FlutterCache/Gradle/daemon/9.1.0/daemon-*.out.log）统计 BUILD SUCCESSFUL vs exit value 5 分布，同一 daemon 混两者=状态毒化；**恢复序列=gradlew --stop 杀光 daemon + flutter clean + pub get（03:20 实测一次复活 IDE 构建）**；③AI 侧构建/clean/test 与用户 IDE run **必须串行**（16 次失败全部撞上 AI 构建窗口）；④历史可溯 12-03/07/10/16 的偶发 exit 5 两个潜伏嫌疑：JBR 25 ProcessBuilder 对 .bat 参数做 cmd 转义把反斜杠路径改成 D://双斜杠→native_assets「Bad state: Could not determine run package name」（flutter#169475 同款；Java spawn 同参数复现实锤）+ Defender 行为监控拦截 java→cmd→.bat 链（IDE 失败构建的内层 flutter.bat 连透传壳都没进=ACCESS_DENIED 特征）；⑤内层真报错取证手段：Gradle 非 --info 吞内层输出且 IDE 不落 daemon 命令行——**用 Java ProcessBuilder+同款 JBR+同参数复刻 spawn 方式**是唯一通路；gradlew.bat 临时留痕（echo 参数到 build/gradlew_calls.log）可对比 IDE 与 CLI 的 -Pdart-defines/-Ptarget 原始值（实锤逐字节相同后排除 defines 理论）。
35. **🚨 pub cache 手工补丁会被 pub 重新解析冲掉**（2026-12-24 二次实锤）：tobias 5.3.4 consumer-proguard-rules.txt 的 AGP9 全局指令注释补丁（见上文）在 pub get 重新解析/重装依赖后回退未修补态 → 构建报 mergeDebugConsumerProguardFiles Global keep option 复挂；**识别标记**：补丁行注释前缀「AGP9-20261224」，grep -c 归零即需重打；凡 pub cache repair/重装/re-extract 后构建挂，先查此处。
36. **🚨 镜像清理必须连带日期戳与失败标记**（2026-12-24 实锤）：resetCheckinMirror 曾漏清 _data.cloudToday（持久化 dalanhai_v2）与 _checkinMirrorFail → 登出/401 后跨自然日 todayStateOf 走「镜像过期」→ 未登录态 4 个自律岛全显「状态同步失败」（每天 0 点后 100% 复现；纯新装游客不触发——未登录不走同步 main.dart:81 提前 return）；**会话边界清理函数新增镜像字段时必须同步盘点**；镜像 fresh 断言的 serverToday 一律用 logic.shanghaiTodayStr() 动态生成，硬编码日期会被「镜像过期」分支正确判 fail（测试踩坑）。
37. **🚨 AVD 可能被用户并行操作导致登录身份漂移**（2026-12-24 实锤）：验收期间用户曾亲自操作 AVD 切换登录账号（uid23→uid68 实锤）——「UI 状态与 DB 记录矛盾」（星标未亮但 post_favorites 有该用户收藏行）先核对 App 当前身份再怀疑代码：`adb shell run-as com.haohaixingchen.dalanhai cat shared_prefs/FlutterSharedPreferences.xml | grep me_state_uid`（MeState 持久键 flutter.me_state_uid_v1）；服务端接口真值自测=服务器本机回环自签 jwt（须带 sid 且 sessions 表先插未吊销行，测完删）。
38. **🚨 服务端 ok() 成功码是 code=0**（2026-12-24 踩坑）：grandblue-server src/middleware.js ok()=`{code:0,msg,data}`、fail()=HTTP status + `{code:-1}`——写冒烟/断言脚本勿用 `code===200` 判成功（首轮收藏冒烟 14 项假 FAIL 全是断言口径错，数据实际全对）；HTTP 层成功与否看 res.status，业务层看 code===0。
39. **🚨 SQLite 整数时间戳列与日期字符串比较恒 false**（2026-12-24 误报实锤）：user_island_checkins.created_at 是 INTEGER 毫秒（Date.now()），`WHERE created_at >= '2026-11-25'`（字符串）因 SQLite 类型排序（INTEGER<TEXT）全表恒空——曾据此误报「打卡链路 11-25 后断链」，实际链路一直正常；按日期过滤整数时间戳必须 `date(created_at/1000,'unixepoch','localtime')` 或换算毫秒边界，写完先抽样核对返回条数合理性。
40. **🚨 开发机代理污染生产验证 curl**（2026-12-25 实锤）：开发机 bash 常驻 http_proxy 环境变量，curl 直跑全走 127.0.0.1 代理（`-w '%{remote_ip}'` 实锤）——代理节点故障时表现为「线上接口挂 10s」假象，险些引发无谓回滚；生产验证一律 `export no_proxy="*"`（并 unset 代理变量）或 `--resolve api.idalanhai.com:443:8.210.145.212` 强制直连，先看 remote_ip != 127.0.0.1 自检再采信结果；SSH 22 超时先查安全组白名单是否还是旧 IP（动态 IP 会变，2026-12-24=112.10.221.199）。
33. **🚨 服务端 token TTL 参数先行 = 登录寿命回归**（2026-12-23 实锤）：已发版客户端（Android ≤2.0.6 / iOS 2.0.6）全代码**零 /api/refresh 调用**（`git log -S 'api/refresh' -- lib/` 仅 6c68aeb 引入；旧 H5 index.html 亦无）——**「7 天长期登录」从来不是客户端功能，全靠 access 7d 兜底**。因此 **ACCESS_TOKEN_EXPIRES 改短（7d→2h）必须在含 401 静默刷新的客户端全量覆盖后才可生效**，否则 = 全量用户登录寿命被砍（12-21 09:24 后端先行改 2h/90d、消费端 6c68aeb 未发版 → 全量用户 2h 重登，uid1027 首报；12-23 01:58 已应急回滚 7d，备份 `/opt/grandblue/.env.bak-20261223-revert-7d`）。**切回 2h 三绿灯**（全只读可验）：①OSS version.json 现网 latest=7/min=7；②nginx 出现真实用户（非 112.10.x 开发网）`POST /api/refresh` 200 流量；③sessions 表 revoked=1 旧行+新行成对出现（轮换链指纹）。三绿灯齐前维持 7d 零风险。**排查取证口径留档**：sessions 表（jti/user_id/expires_at/revoked/created_at）无法区分登录 vs 续期（/api/refresh 轮换也插新行），登录方式/IP/UA 表内没有，须 nginx access log 逐秒关联；生产 TTL 实值以 `/opt/grandblue/.env` 为准（代码默认 7d/30d，勿信 index.js 头注释）。另：publish/ 12-14 构建的 v2.0.7 APK（md5 0CC7F7…）**不含 6c68aeb**（非 31f15d9 祖先），直接传 OSS 不解决重登，必须重建。


---

## 8. 常用命令

```bash
# 安装依赖
flutter pub get

# 运行（Android 模拟器或真机）
flutter run

# 测试
flutter test
# 回归专项（v2.9.12：防抖写盘/签名分批/postId 防御/CDN 域名映射断言）
flutter test test/regression_fixes_test.dart

# 静态分析（修复 lint）
flutter analyze

# 生成双平台图标（改完 icon.png 后跑这个）
dart run flutter_launcher_icons

# 构建 Android Debug APK
flutter build apk --debug

# ── Release 打包规范（2026-11-22 起，双平台产物分流见 §13.14）──────────
# 安卓 release：apk（集成 tobias 支付宝 SDK，安卓渠道专用）
flutter build apk --release
# iOS release：ipa（不引入 tobias，走苹果原生 IAP 内购，见 §13.14）
flutter build ipa --release

# 打包顺序建议：先打安卓 apk → 模拟器/真机验证 H5 兜底链路（2026-11-22 已验证）
# → 再打 iOS ipa（IAP 商品配置 + 内购流程后续单独开发）
# 双平台同一套 Flutter 代码，靠平台分支自动分流（Android 走 tobias / iOS 跳过支付宝），
# 打包互不冲突，无需改代码切换
```

---

## 9. H5 → Flutter 迁移备忘

| H5 概念 | Flutter 对应 |
|---|---|
| `:root` CSS 变量 | `AppColors` 常量 |
| `localStorage` 三个键 | `Prefs` 封装（dalanhai_v2 / used_names / eula） |
| `render()` 函数 + 单一 `currentView` 状态 | IndexedStack + StatefulWidget（每个 Tab 独立状态） |
| `<div onclick>` | `GestureDetector(onTap:)` |
| `<input type="file">` (HEIC 转换) | `image_picker.pickImage` + `image` 包压缩 |
| `<svg>` 图标 | `CustomPaint`（不引入 flutter_svg 依赖） |
| `filter:grayscale(.4)` | `ColorFiltered` 矩阵 + `Opacity` |
| `background-clip:text` | `ShaderMask` + `LinearGradient.createShader` |

---

## 10. 待办清单（接手时检查）

**最高优先（2026-11-09 新增）**
- [x] dalanhai-app/ 已 git init（2026-11-10，此后所有改动逐 commit 可回滚；v2.9.9/v2.9.10 共 10+ commit：6c41381 归一化 / 553ffdf+cde8b0f 找回密码 / 98879fd 列表刷新 / d09ea56 消息中心 / c837ace 群聊）；[ ] 本地 master 待 user push 远程
- [x] **首次 push 前安全加固（2026-11-23 完成）**：.gitignore 补齐 iOS（Pods//DerivedData//.p12/.certSigningRequest/.mobileprovision/GoogleService-Info.plist）+ Android（.gradle//全局 build//local.properties 含 keystore 口令引用）+ .env 系（含 grandblue-server 侧已忽略）；已审计 `git ls-files` 确认**零敏感文件被跟踪**（jks/key.properties/local.properties 均在忽略态）。⚠️ 铁律：密钥/证书一旦 push 即永久写进 git 历史，只能 force push 重写历史 + 全部作废重发——新增敏感类文件时先补 .gitignore 再生成
- [ ] Codemagic 出包后真机回归：①岛屿 tab 发帖落点/金框 ②头像上传裁剪+昵称改后头像保持 ③多图预览捏合/下滑关闭手感（iOS 手势重点）④他人主页/日志详情关注按钮/···菜单（iOS 底部弹窗适配）⑤船长页双 Tab 与统计联动
- [ ] 上线前拆临时埋点（`[composer-post]/[shell-tab]/[feed-locate]/[feed-highlight]/[port-filter]/[feed-refresh]`，均为 debugPrint release 静默，可留观一轮再拆）

**代码健康**
- [x] `flutter analyze` = No issues found（2026-11-10 复核）
- [x] 新增联动回归测试 test/captain_stats_sync_test.dart 2 用例全过（MockClient 注入）
- [ ] `flutter test` 中 test/widget_test.dart「Check-in works and updates streak」用例**已过时**（写于本地打卡时代，未适配云端登录闸门——游客点打卡弹登录引导而非直接打卡）——要么改写为云端 mock 版要么删除，非产品 bug
- [ ] 点「发布」是否先弹 EULA（首次）→ 同意 → 进发帖页（回归验证）
- [ ] 船长页「重置本地数据」后，点「发布」是否重新弹 EULA（回归验证）

**iOS 合规与 CI**
- [ ] iOS Info.plist 5 项合规是否在位（加密/全屏/竖屏/相机/相册）
- [ ] codemagic.yaml 是否可工作（实际跑一次 ios-release workflow）

**Apple 个人→组织迁移（最高优先）**
- [ ] 双重认证是否已开启（appleid.apple.com 确认）
- [ ] 域名购买（阿里云，公司实名）
- [ ] 公司官网制作（静态站点，可由我生成代码）
- [ ] 官网部署到杭州 ECS
- [ ] ICP 备案启动（企业备案：营业执照+域名+ECS，1~2 周）
- [ ] 网站公开可访问后回复 Apple（案例 103004430882）开始迁移
- [ ] 迁移期间避开 iOS 构建；迁移后验证 Codemagic 签名/Profile

**软著补正（材料已就绪，~11/20 截止）**
- [ ] 申请表软件全称「大蓝海移动应用软件」+ V1.0（原填的「大蓝海1.0」不合规）
- [ ] 申请表著作权人 = 杭州浩海星辰数字科技有限公司（与两份 PDF 一致）
- [ ] 申请表"软件主要功能"照手册 1.3 节 7 条填
- [ ] 申请表"源程序量"填约 5800 行
- [ ] 提交申请表 + 两份 PDF + 企业营业执照副本
- [ ] `../copyright-materials/` 两份 PDF 是否为最新（代码大改后重跑生成脚本）

**Android**
- [ ] key.properties 是否配置（生成 keystore 后填入）
- [ ] Google Play 开发者账号是否已注册

**后端**
- [x] 阿里云 ECS 公网 IP / 安全组就绪，pm2 部署完成（香港节点 8.210.145.212，/opt/grandblue，pm2: grandblue）
- [x] `GET /health` 健康检查接口已加入 index.js
- [x] v2.4 OSS 直传 + 内容安全审核（真实直传已验证，两桶均 204）
- [x] v2.5 短信防刷风控 + v2.5.1 流水清理 + v2.5.2 P1 三项（本地 117 PASS/0 FAIL）
- [x] 真实短信链路验证（notify.js 3 bug 已修，13125557972 收码闭环）
- [x] **P0 v2.6：机器审核增强版文本+图片审核（真机验证 Code=200）+ OSS 时效签名防爬**（2026-11-07）
- [x] **v2.6.1 媒体上传规范：policy 前置校验 + 上传频控（5图/1视频每分钟）+ 多图帖 attachUrls + 视频 duration 必填 + 违规帖 reject 留存 + OSS 7 天清理任务**（2026-11-07，本地 162 PASS/4 FAIL/3 SKIP；test.sh 须以 `DEV_MODE=1 MODERATION_MOCK=1 node index.js` 启动跑全量，json_get undefined 污染 bug 已修）
- [x] **香港桶 dalanhai-app-check 已改【私有读】**（2026-11-07 实测无签名直访 403 ✓）
- [x] **RAM 已给共用 AK 补齐 `oss:GetObject` + `oss:DeleteObject`**（2026-11-07 10:20 实测通过：`node test-ram-perms.js` 上传→签名URL→删除全链路 ✓；本地 test.sh **166 PASS / 0 FAIL / 3 SKIP 全绿**，4 红项转绿）
- [x] **服务器部署 v2.6.2（2026-11-08 完成）**：代码上线香港 /opt/grandblue + mock 回归 166 PASS/1 FAIL/2 SKIP（唯一 FAIL=163 SMTP 授权失效，与代码无关，同日已修复）；v2.3→v2.6 老 DB 升级崩溃已修（db.js 幂等迁移块 posts 补 4 审核列）；test-ram-perms 三项权限过；测试残留已清（终态 founder+2 原帖）；回滚锚点 /opt/grandblue_bak_20261108_pre_v262
- [x] **生产化三件套完成（2026-11-08）**：①SMTP 修复（163 新授权码，适配代码键名 SMTP_*，发码验证 channel:email ✓）；②测试数据清理（备份后删 12 帖+6 用户+71 流水）；③**api.idalanhai.com 上线**：DNS→8.210.145.212 ✓ + nginx（开机自启，80→301 HTTPS，443 反代 127.0.0.1:3000，X-Real-IP/X-Forwarded-For/X-Forwarded-Proto，限流 10r/s burst20+并发20，client_max_body_size 40m，HSTS，旧版 nginx 用 listen 443 ssl http2 语法）+ acme.sh Let's Encrypt 证书（ec-256，/etc/nginx/ssl/api.idalanhai.com.{crt,key}，~2027-02-05，cron 自动续期+reloadcmd）+ TRUST_PROXY=1；外网 https://api.idalanhai.com/health 200（SSL 验证通过，~165ms）
- [x] **基座安全闭环复测（2026-11-08 07:30，五项全过）**：①index.js 固化 `LISTEN_HOST=127.0.0.1`（env 可覆盖，本地+服务器双核对）；②`ss -tlnp` → 仅监听 127.0.0.1:3000；③外网直连 :3000 → 连接失败（无公网监听，双保险）；④HTTPS 业务链路 200；⑤TRUST_PROXY 端到端铁证——走 nginx 的请求 sms_send_log 记录真实公网 IP（对比本机直连记录 127.0.0.1），IP 透传风控生效。**【域名 + Nginx 443 反代 + TRUST_PROXY】三件套部署完成、风险闭环**
- [x] **v2.7 P0 港口流七接口部署（2026-11-08）**：index.js + src/db.js 上线香港节点（⚠️ scp src 子目录必须单独传），db.js 幂等迁移自动执行；服务器真实审核模式 test-p0-api.sh **62 PASS / 0 FAIL**（瀑布流筛选/详情/评论分页/点赞切换/拉黑隔离/举报入库/标签统计全过）；本地全量回归 166 PASS 零回归；测试残留已清（终态 founder+2 原帖）；DB 备份锚点 grandblue.db.bak_p0_20261108；自测脚本 `test-p0-api.sh`（62 用例 + CLEANUP=1 清理模式）；详见 ../grandblue-server/部署文档.md §18
- [x] **v2.9.4 多岛屿分发（2026-11-09 已上线）**：`post_island` 多对多表（PK(post_id,island_id) + ON DELETE CASCADE + 存量回填）+ `POST /api/posts` 收 `islands[]`（≤4 枚举强校验，缺省回落单值 island）+ 列表过滤改 `EXISTS OR island 兜底`；详见部署文档 §28
- [x] **v2.9.5 头像/昵称审核闭环（2026-11-09 已上线）**：`PATCH /api/user/nickname` 补 Green 文本审核（此前只校验长度直接落库，违规昵称可绕过）；`POST /api/user/profile` 头像分支 +OSS HEAD 二次校验（≤10MB + content-type 白名单，防直传绕过）+ Green 图片增强版审核（与 UGC 图片同函数）；头像存储=users.avatar 存 OSS 对象 key（私有桶），渲染走 media/sign 900s 时效签名；详见部署文档 §39
- [x] **v2.9.6 社交关系全套（2026-11-10 已上线生产）**：users 补 bio/sail_level、新表 user_follow/app_settings、reports.type 扩展 +user（重建表迁移）；接口：`POST /api/user/follow`（幂等 toggle，双向拉黑 403）、`GET /api/user/follow-status`、`GET /api/user/:uid/followers|following`（分页 + followedByViewer）、`GET /api/user/:uid/profile`（stats=posts/following/followers/totalCheckins/maxStreak + certificates 打卡数据派生 + showSailLevelTag 开关）、`GET /api/user/:uid/posts`、`GET /api/user/liked-posts`（自动剔除双向拉黑）、`POST /api/user/unblock`、`GET /api/user/blocklist`、`POST /api/admin/settings`（enable_sail_level_tag）、`POST /api/admin/user/sail-level`（手工赋航级文本，无计算逻辑）；`POST /api/user/block` 升级**双向清空关注关系**（clearedFollows）+ `isBlockedPair` 全站双向拦截（详情/点赞/评论/关注/主页一律 404/403 不泄露细节）；`POST /api/user/profile` 支持 bio（≤100 字送审）；`POST /api/report` type 扩展 user；自测 `test-social-api.sh` 42 PASS（独立测试库自启服务）+ 生产 verify-prod-v296.sh 21 项全过 + 全量回归 181 PASS；DB 备份锚点 grandblue.db.bak-20261110
- [ ] 生产部署遗留：1 条测试举报记录（type=user，prodv 测试账号所提）留在审核队列可忽略；测试账号 prodv_a/prodv_b_*@test.com（uid 19/20，无内容无关系）无需处理
- [ ] 香港 bucket 控制台配 CORS（App/浏览器直传需要）✅ 已定读取方式=私有桶+时效签名（不再考虑公共读/CDN）
- [x] 配置 GREEN_* 审核 AK（2026-11-07 与 OSS 共用一组 AK，green+oss 权限已真机验证）
- [x] **v2.9.9 密码找回全栈 + 消息中心（2026-11-15 已上线生产）**：发码 purpose=reset（不自动注册）、POST /api/password/reset（验证码核身、复用登录风控口径）、notifications 4 类互动通知（赞/评论赞/回复/@mention 埋点+聚合展示前端做）、私信会话/消息、Email reset 发码豁免 captcha（限流兜底）；详见 §11.4 v2.9.9 增量
- [x] **v2.9.10 群聊第一版（2026-11-15 已上线生产）**：groups/group_msg/user_group_unread 三表 + 6 固定群 seed + list/info/msg/read 四接口 + Green 线上审核 + 本地敏感词兜底双闸；Flutter 闹市群列表云端渲染（未读角标时间右侧）+ 乐观发送 + 上拉分页 + 10s 轮询；⚠️ 上线前清群聊测试数据 `DELETE FROM group_msg; UPDATE groups SET member_count=0;`
- [ ] ⚠️ 上线稳定后 RAM 轮换 OSS/SMS/GREEN AK（Secret 出现过在对话明文）；轮换时同时补 GetObject/DeleteObject 授权
- [x] **Flutter 对接生产 API 完成（2026-11-10）**：域名统一锁定 `https://api.idalanhai.com`（session_store.defaultBaseUrl 单点；裸 IP 不可路由——3000 仅监听 127.0.0.1、80→301 且 IP 证书校验失败）；设备端持久化旧 baseUrl 键自动清除；Pixel7 模拟器实测港口流/打卡/社交全链路走线上
- [x] 生产化：域名 + Nginx 443 反代 + TRUST_PROXY=1 + 后端仅监听 127.0.0.1（2026-11-08 全部完成，安全闭环复测五项全过；安全组 3000 放行规则建议顺手删除，清理性质无实际风险）

**上架**
- [ ] 截图重出 6.5" iPhone（Flutter UI 与 H5 不同）

---

## 11. 后端部署文档（GrandBlue Node.js + SQLite + PM2）

> 项目：大蓝海 App 后端 **v2.9.6**（2026-11-10 已上线），Flutter App 全面对接。生产节点**香港 `8.210.145.212`（`/opt/grandblue`，pm2: `grandblue`，无需 ICP 备案），对外入口 `https://api.idalanhai.com`**（2026-11-08 上线 + 安全闭环；2026-11-10 v2.9.6 增量部署，备份锚点 `index.js.bak-v2.9.5` + `grandblue.db.bak-20261110`）。**备案域名单独国内节点（杭州 ECS 47.114.60.214），两套分离**。完整部署/运维细节见 `../grandblue-server/部署文档.md` 与 `.workbuddy/memory/2026-11-08.md`、`2026-11-10.md`。

### 11.1 服务器信息（当前）

| 项 | 值 |
|---|---|
| 生产节点 | 香港节点 `8.210.145.212`（无需 ICP 备案，UGC 合规架构的核心） |
| **对外入口** | **`https://api.idalanhai.com`**（Flutter CloudApi Base URL；nginx 443 SSL + 限流 10r/s + 80→301 + HSTS） |
| 项目路径 | `/opt/grandblue`（香港节点） |
| 后端入口 | `index.js`（本地源码 `../grandblue-server/`，当前 **v2.9.6**） |
| pm2 进程名 | `grandblue`（`pm2 restart grandblue --update-env`；开机自启已配） |
| 监听地址 | `127.0.0.1:3000`（index.js `LISTEN_HOST` 固化回环，公网流量只走 nginx 反代；env `LISTEN_HOST` 可覆盖） |
| nginx | `/etc/nginx/conf.d/api.idalanhai.com.conf`；证书 `/etc/nginx/ssl/api.idalanhai.com.{crt,key}`（Let's Encrypt ec-256，acme.sh cron 自动续期 ~2027-02-05） |
| Node 版本 | v20.20.2（Alibaba Cloud Linux 3） |
| 数据库 | SQLite `./grandblue.db`（**18 张表**：14 + v2.9.6 user_follow/app_settings，users 补 bio/sail_level，reports 重建含 user 类型；生产库含测试账号 prodv_*×3 无害，回滚备份锚点 grandblue.db.bak-20261110） |
| 部署状态 | ✅ **v2.9.8 + 2026-11-11 下午热修已上线**（media/sign 匿名化 bak-20261111-125211、users/search 排除 founder bak-20261111-144604；改代码后 scp 对应文件 + pm2 restart 即可，⚠️ 严禁上传 grandblue.db；本地验证 curl 必须 `export no_proxy=127.0.0.1,localhost`，生产验证走 `ssh → 127.0.0.1:3000`——安全组未放行 3000 公网） |
| SSH 通道 | 本机 `~/.ssh/id_ed25519`（workbuddy-deploy@dalanhai）已授权，可全自动 ssh/scp |
| 调试模式 | 变量名 **`DEV_MODE`**（1=验证码回显；**服务器必须 =0** 已确认；⚠️ `.env.example` 里曾误写 `DEV_GKLH`，复制模板后注意改对变量名） |

**src/ 模块结构**（改代码前先看职责边界）：

| 文件 | 职责 |
|---|---|
| `src/db.js` | 建表 + 自动迁移（users/sessions/video_whitelist/posts/comments/likes/verify_codes + sms_send_log/verify_fail_counters/risk_flags/captcha_challenges + moderation_logs/media_sign_log/upload_log 共 14 张；含 v2.3→v2.6 老库幂等迁移块 migratePostsFromV23） |
| `src/middleware.js` | 鉴权（JWT 双 Token 查 sessions）/权限/限流 |
| `src/notify.js` | 短信（阿里云 dysmsapi v3.x）/邮件（nodemailer，读 SMTP_* 键）；⚠️ 已修 3 个致命 bug，别回退成旧写法 |
| `src/moderation.js` | 内容安全统一栈（v2.6.2）：green-cip 2022-03-02 手写 RPC V1 签名——TextModerationPlus/ImageModeration 同步 + VideoModeration/VideoModerationResult 视频异步（旧版 green ROA 已删除）；MODERATION_MOCK=1 标记式 mock |
| `src/risk.js` | 防刷风控引擎（3 规则/滑块/看板/创始人管理接口/清理调度器/图片签名频控 media_sign/上传频控；TRUST_PROXY=1 时信任 XFF 首段取真实 IP） |
| `src/logger.js` | 结构化 JSON 日志 + 敏感字段打码（v2.5.2 新增） |

### 11.2 安全组配置（当前）

- 香港节点：入方向放行 `22/TCP`（SSH 运维）+ `80/TCP` + `443/TCP`（nginx）
- **3000 已无公网监听**（index.js 固定 127.0.0.1，双保险）；安全组里残留的 3000 放行规则建议删除（清理性质）
- 代码 CORS 已配 `app.use(cors())`，外网不通优先查安全组而非跨域
- `TRUST_PROXY=1` 已生效（端到端验证：走 nginx 请求记录真实公网 IP，本机直连记录 127.0.0.1）

### 11.3 PM2 部署与 .env（已上线，此为增量更新流程）

```bash
# 日常改代码后的增量部署（本机已配 SSH 密钥通道，全自动）：
scp index.js root@8.210.145.212:/opt/grandblue/            # 或 src/*.js → /opt/grandblue/src/
ssh root@8.210.145.212 "cd /opt/grandblue && pm2 restart grandblue --update-env"
# ⚠️ 严禁上传 grandblue.db / *.db-wal / *.db-shm（生产数据）
# 服务器 .env 关键项：DEV_MODE=0、无 MODERATION_MOCK、TRUST_PROXY=1、真实 OSS/GREEN AK、SMTP_*（163）、SMS 未配置走日志兜底

# 历史首次部署记录（2026-11-08 已完成，仅存档）：
# scp index.js src/ test.sh test-ram-perms.js package*.json → /opt/grandblue/ + npm install --omit=dev
# v2.3 老库自动迁移（db.js migratePostsFromV23 补 posts 审核四列）+ .env 补 17 个 v2.6 键
# 回滚锚点：/opt/grandblue_bak_20261108_pre_v262（部署前全量）+ /opt/grandblue_db_backup_before_cleanup_20261108.db（清库前）
```

服务器 `.env` 关键项：`PORT=3000`、`JWT_SECRET`（32 字节 hex，只存在服务器上）、**`DEV_MODE=0`**（⚠️ 变量名是 DEV_MODE，模板里曾有笔误）、`FOUNDER_USER/FOUNDER_PASS`（创始人账号，db.js 启动同步入库）、`OSS_UGC_BUCKET=dalanhai-app-check` + `OSS_WEB_BUCKET=dalanhai-website-cn`、`SMS_*`（签名「杭州浩海星辰数字科技」+ 模板已过审）、`GREEN_*`（审核 AK，2026-11-07 起与 OSS 共用一组 AK，green+oss 权限已真机验证）、`MODERATION_TEXT_SERVICE=ugc_moderation_byllm_pro` + `MODERATION_IMAGE_SERVICE=postImageCheckByVL`（增强版服务，勿改回 image_moderation_pro）、`OSS_SIGN_URL_EXPIRE_SECONDS=900` + `MEDIA_SIGN_LIMIT_USER_PER_MIN=120` + `MEDIA_SIGN_LIMIT_IP_PER_MIN=600`（v2.6 签名防爬）、**⚠️ 服务器严禁配置 `MODERATION_MOCK`（=1 时审核形同虚设，仅本地测试用）**。

**PM2 运维命令**

```bash
pm2 list                # 查看服务状态
pm2 logs grandblue       # 实时查看日志（v2.5.2 起为结构化 JSON 单行）
pm2 restart grandblue --update-env   # 修改代码/.env后重启
pm2 stop grandblue       # 停止服务
# nginx：nginx -t 校验 / systemctl reload nginx 重载（证书续期由 acme.sh cron 自动+reloadcmd）
# 外网连通性自测：curl https://api.idalanhai.com/health（应 200）
```

### 11.4 接口清单与连通性（v2.9.6，2026-11-10）

> **v2.9.7 增量（评论系统 v2，2026-11-10 已上线，备份锚点 index.js.bak-v2.9.6 + src/db.js.bak-v2.9.6）**：comments 表迁移 +`root_comment_id`（NULL=一级评论）/`reply_to_comment_id`（被回复评论 id）/`at_user_ids`（@预埋 JSON，通知后置）三列 + `comment_likes` 表（PK comment_id+user_id）；新接口 `DELETE /api/posts/:postId`（仅作者，事务级联清 comments/comment_likes/likes/post_island/reports）、`DELETE /api/comments/:commentId`（权限=评论本人∥帖主∥父一级评论作者；删一级连带全部子评论；posts.comment_count 同步扣减）、`POST /api/comments/:commentId/like`（toggle）、`GET /api/comments/:commentId/replies`（子评论分页，时间正序）、`GET /api/users/search?q=`（昵称模糊 ≤10，排除双向拉黑+founder 系统账号）；`POST /api/posts/:id/comment` 扩展入参 `replyToCommentId`+`atUserIds`（≤10 去重、过滤拉黑），**返回新评论 JSON+commentCount**（breaking：旧版返回帖子对象）；评论列表只返回一级评论（root IS NULL），条目含 replyCount/likeCount/liked/isPostAuthor/atUserIds/replyToNickname/replyToUid；统一序列化 `commentJSON`。自测脚本 `test-v297-comments.sh`。

> **2026-11-11 下午热修增量（已上线生产）**：①`POST /api/media/sign` authRequired→optionalAuth（游客可签名看图；匿名 media_sign_log 记哨兵 userId=0；checkMediaSignGate userId=0 跳过用户维度仅按 IP 频控，登录用户保持用户+IP 双闸；备份 index.js.bak-20261111-125211）；②`GET /api/users/search` 加 `AND account_type != 'founder'`（uid=1 系统账号与 uid=12 真实用户同名「大蓝海创始人」曾致 @ 列表重复；备份 index.js.bak-20261111-144604）；③登录入参注释/建表注释账号描述统一「手机/邮箱/大蓝海账号」（b2fd11d）；④`GET /api/users/search` authRequired→optionalAuth（游客点 @昵称跳主页属查看类可读权限，游客哨兵 userId=0、blocked 仅登录时算；app 侧同批删 MentionText/comment_section 的 @ 点击登录拦截，备份 index.js.bak-20261111-151506；⑤**2026-12-12 v2.9.18 封禁体系**（备份 bak-20261212012535/012737/140653，详见 §5 12-12 行与后端仓 AGENTS.md 同日行）：banned_accounts 黑名单三路闸口（注册/发码）+ users.status=banned 全登录路 403 + middleware status!==normal 即时踢下线 + ban_log 审计台账（解封流转留空待用）+ flashCodeLogin（POST /api/login/sms）closed/banned 漏洞修复；三案处置 498/563（键政）/431（侮辱昵称）事务化留痕 evidence/）。部署流程同 §11.3（scp + pm2 restart grandblue）。

> **2026-11-15 热修（已上线生产，server commit 9cabca3，备份 index.js.bak-20261115-090052）**：`GET /api/users/search` 去掉 `AND id != ?` 自我排除——登录 uid12 搜自己昵称「大蓝海创始人」被过滤（发帖@弹窗列表空 + 正文/评论区点 @ 解析失败 toast「未找到该船员」），搜其他用户正常所以此前未暴露；@自己属合法场景（运营号自指）。founder 排除与双向拉黑过滤保留；Pixel7 全清单 5 项验收过（uid12 登录态搜全名命中→选中回填→发帖→正文@高亮点击跳 uid12 主页→评论区@点击不受影响→搜「李」命中李雷），验收测试帖已删零残留。

> **v2.9.8 增量（日志置顶 + 批量删除，2026-11-11 已上线，备份锚点 index.js.bak-20261111-095542 + src/db.js.bak-20261111-095542）**：posts 表补 `is_top` 列（幂等迁移，启动日志 `[迁移 v2.4] posts 表补列 is_top`）；新接口 `PATCH /api/posts/:id/top`（仅日志作者 403，body `{wantTop:bool}`，置顶时同事务清同用户其他置顶=**单人上限 1 条**，返回 `{postId,isTop}`）、`POST /api/posts/batch-delete`（仅本人，body `{postIds:[1~100]}`，**任一非法 id 403 全量不删**，级联清 comments/comment_likes/likes/reports/post_island）；`GET /api/user/:uid/posts` 排序改 `is_top DESC, id DESC`、条目下发 `isTop`；**getUgcOssClient 加 `secure:true`**（签名 URL http→https，修 Android 9+ 明文禁用导致图片全占位，commit 41ff648）。部署通道：阿里云安全组对开发机 IP 加白 TCP 22 后 AI 可 SSH 直连执行备份/scp/pm2 restart 全流程（用完建议删白名单规则）。

> **v2.9.6 增量（社交关系，全部已上线）**：`POST /api/user/follow`（幂等 toggle，双向拉黑 403，不能关注自己）、`GET /api/user/follow-status?targetUid=N`（following/followedBy）、`GET /api/user/:uid/followers|following`（分页，条目含 followedByViewer）、`GET /api/user/:uid/profile`（uid/nickname/avatar/bio/sailLevel/showSailLevelTag/isSelf/following/stats{posts,following,followers,totalCheckins,maxStreak}/certificates[]——双向拉黑或用户不存在一律 404「用户不存在」）、`GET /api/user/:uid/posts`（pass 帖分页）、`GET /api/user/liked-posts`（点赞列表，自动剔除双向拉黑用户帖子）、`POST /api/user/unblock`、`GET /api/user/blocklist`（分页）、`POST /api/admin/settings`（key 白名单 enable_sail_level_tag，value 归一化 1/0）、`POST /api/admin/user/sail-level`（手工赋航级 ≤20 字，无计算逻辑）；`POST /api/user/profile` 增 bio（≤100 字送审，空串清空）；`POST /api/report` type 增 user；`POST /api/user/block` 拉黑时**双向清空关注关系**（返回 clearedFollows）+ 全站双向拦截（isBlockedPair：详情/点赞/评论/关注/主页统一 404/403）；`blockedIdsOf` 双向化（我拉黑的 ∪ 拉黑我的，UNION）。自测脚本：`test-social-api.sh`（42 用例，独立测试库自启服务）、`verify-prod-v296.sh`（生产 21 项，BASE 指 127.0.0.1）。以下为 v2.6~v2.7 存量清单：

- 业务接口 42 个（v2.6.1 +1）：`/health`、`POST /api/register`（密码注册，保留）、`POST /api/login`（密码，兼容 account/username 字段）、`POST /api/refresh`（v2.3 Token 续期）、`POST /api/logout`（v2.3 退出登录）、`POST /api/login/sms`（短信验证码登录）、`POST /api/login/email`（邮箱验证码登录）、`POST /api/sms/register`、`POST /api/email/register`（验证码自助注册，v2.3 password 选填）、`POST /api/sms/send`、`POST /api/email/send`（发码，purpose=login|register|reset）、`POST /api/password/reset`（type/target 命名，与旧 `/api/reset-password` 等价）、`POST /api/password/set`（v2.3 无密码账号补设密码）、`GET /api/me`、`POST /api/change-password`、`POST /api/send-code`（旧发码，purpose=reset）、`POST /api/posts`（type:text/image/video，video 校验白名单；v2.4 image 同步审核/video 异步审核 pending 入库；v2.6 所有类型正文文本同步送审 + attachUrl 只认本平台 UGC 桶、外部直链 400；**v2.6.1 支持 attachUrls 多图数组（1-4 张逐张送审）+ video 必带 duration≤30 + 附件扩展名白名单（图 jpg/jpeg/png/webp、视频 mp4）+ 违规有附件帖入库 reject 留存**）、`GET /api/posts`（v2.4 只返回 status=pass；创始人 `?includeAll=1&status=` 可查全部；**v2.6 附件只返回 attachKey 不再返回永久直链；v2.6.1 多图帖返回 attachKeys 数组**）、`POST /api/posts/:id/comment`（**v2.6 文本同步送审，违规/疑似/异常一律拦截**）、`POST /api/posts/:id/like`（toggle）、`POST /api/upload`（图，全员，**v2.6.1 仅 jpg/jpeg/png/webp（gif 拦截）+ 上传频控**）、`POST /api/upload/video`（白名单，**v2.6.1 仅 mp4 ≤30MB + 频控**）、`GET /api/oss/policy`（v2.4 直传签名 type=ugc/website + media=image/video；**v2.6.1 前置校验声明参数 ext/size/width/height/duration（视频必填），非法 400；上传频控 图片 5 张/分钟、视频 1 条/分钟，超限 429 写 upload_log+risk_flags**）、`POST /api/media/sign`（**v2.6 图片/视频访问签名：JWT + 单用户/单IP 频控 + 只签 status=pass 帖 + OSS_SIGN_URL_EXPIRE_SECONDS 默认 900s 时效 URL；v2.6.1 多图帖逐 key 签发 urls[postId]={url,urls[],expiresAt,expiresIn}，oss_purged=1 不签**）、`POST /api/admin/oss/purge`（**v2.6.1 手动触发 reject 资源 OSS 清理，创始人，days 0-365**）、`POST /api/moderation/callback`（v2.4 审核回调）、`POST /api/admin/moderation/poll`（v2.4 手动轮询）、`POST /api/admin/whitelist/add|remove`、`GET /api/admin/whitelist/list`、`POST /api/admin/token/revoke`（v2.3 创始人吊销会话踢下线）、`GET /api/captcha/challenge`（**v2.5 风控滑块**，算术题 5 分钟一次性）、`GET /api/admin/sms/stats`（**v2.5 风控看板**，仅创始人）、`POST /api/admin/sms/cleanup`（**v2.5.1 手动清理流水**，仅创始人，days 1-365）、`POST /api/admin/sms/risk/lock|unlock|clearFlag|blacklistAdd|blacklistRemove`（**v2.5.2 创始人风控管理 5 接口**，审计入 risk_flags.note）（管理员类仅创始人）；DEV 模式另有 `/api/__test/boom` 调试路由（生产不注册）
- **v2.5 风控响应约定**：命中风控的发码接口返回 `403 {needCaptcha:true, rules:[], captcha:"/api/captcha/challenge"}`，客户端先取挑战、再带 `captchaId/captchaAnswer` 重发；验证码连错 3 次锁 10 分钟（锁定期间禁发码禁校验）
- **v2.3 双 Token 机制**：登录/注册/续期返回 `{token, refreshToken, user}`；`/api/refresh` 轮换制（旧 token 对立即作废，滑动续期）；会话存 `sessions` 表（jti=sid 写进两种 token payload），authRequired 每次查会话吊销状态 → 踢下线即时生效；RefreshToken 不能当 AccessToken 用（typ 标记）。**2026-12-21 起生产参数：access=2h、refresh=90 天**（此前 7d/30d；由 .env ACCESS_TOKEN_EXPIRES/REFRESH_TOKEN_DAYS 控制，详见后端仓 AGENTS.md 12-21 行）；**App 端 401 静默刷新+原请求重放+single-flight 已实现（6c68aeb，随 v2.0.7）——本节旧文档「401 先试一次 refresh」的文档债就此清账**；超 90 天未打开 App 需重新登录（主动退出/封禁/注销/管理员吊销仍即时强制重认证）
- **v2.3 密码选填**：验证码注册不填密码 → `password_hash` 存 NULL（无密码账号仅验证码登录，密码登录 401「该账号未设置密码」）；个人中心 `/api/password/set` 补设后两种方式均可；首次重启自动迁移（旧库 NOT NULL 重建，日志打印 `[迁移 v2.3]`）
- **验证码规则**：三码隔离（login/register/reset 互不通用）；5 分钟有效、一次性；60s 冷却按「账号+用途」；login/register 码真实发送（不防枚举），仅 reset 码防枚举
- 存储：SQLite `grandblue.db`（v2.3 七表 + v2.5 风控四表 + v2.6 审核留存/签名流水 + v2.6.1 上传频控 = 14 表，重启不丢）；密码 bcrypt；限流：登录类 20 次/分钟/IP、refresh 30 次/分钟/IP（独立配额）、注册 10 次/小时/IP、发码 20 次/小时/IP；users 表字段 snake_case（account/password_hash/role/created_at），id 自增、创始人恒为 1
- **全局异常约定（v2.5.2）**：未捕获异常统一返回 `{code:-1, msg:'服务器内部错误', data:null}`（字段名是 `msg` 不是 `message`，与 Flutter 既有对接保持一致）；日志为单行 JSON `{time,level,type,msg,err,ctx}`，敏感字段自动打码
- 架构目标：后端 + OSS 部署香港服务器（大陆域名备案单独走杭州节点，两套分离）
- 自动化测试：`bash test.sh`（本地 **166 PASS / 0 FAIL / 3 SKIP 全绿**；香港服务器 2026-11-08 回归 166 PASS/1 FAIL/2 SKIP，唯一 FAIL=SMTP 授权失效已当日修复；⚠️ 须以 `DEV_MODE=1 MODERATION_MOCK=1 node index.js` 启动跑全量，连续重跑注意限流（registerLimiter 10次/h/IP），重启服务清计数；test.sh 启动时自动清理本机 127.0.0.1 发码流水，防 ip_multi_phone 跨次误伤；服务器跑真实模式预期 PASS≈13x，真实链路验收用 deploy-health-check.sh 9 项）
- 上传接口为二进制 body + `x-file-ext` 头（非 multipart）
- 登录入参兼容 `account` / `username` 两种字段名

> **v2.9.9 增量（消息中心 + 密码找回，2026-11-15 已上线生产，备份锚点 index.js.bak-20261115-182220 / -205815，server commit 6468697+5c155f0）**：新表 notifications（user_id/type like_post|like_comment|reply|mention/actor_id/post_id/comment_id/created_at/read）、dm_conversations（user_a<user_b UNIQUE）、dm_messages（conv_id/sender_id/content/read 收件方已读）；**发码接口 purpose 扩展**：`/api/sms/code`、`/api/email/code` 加 `purpose=reset`（reset 不自动注册、未注册 404「账号不存在，请先用短信/邮箱注册」、60s 冷却按 purpose 分桶；login 原逻辑含自动注册零变化）；**Email reset 发码豁免 captcha**（找回页无验证题 UI，由风控闸门+单邮箱 3条/h+单 IP 10条/h+60s 冷却兜底）；`POST /api/password/reset`（仅手机号/邮箱，accountTypeOf 拦截账号 ID；purpose=reset 码一次性核验，锁定期/连错计数/文案与登录完全一致；bcrypt 更新 password_hash；成功不自动登录）；通知埋点：帖子赞（⚠️ `/api/post/:postId/like` 与 `/api/posts/:postId/like` 双路由都埋）、评论赞、评论（reply→被回复评论作者；mention→atUserIds 逐个，与 reply 已通知者去重；自赞/自@上游过滤）；`GET /api/user/notifications/unread`（4 类计数）、`GET /api/user/notifications?type=&page=&size=`（平铺，聚合展示由前端按 postId/commentId 分组）、`POST /api/user/notifications/read`（ids 批量 ≤200）、`POST /api/user/notifications/read-all`；私信：`POST /api/user/dm`（拉黑 403、founder 拒收、≤500 字）、`GET /api/user/dm/conversations`、`GET /api/user/dm/:peerUid/messages`（打开即置对方消息已读）。Flutter 端聚合格式「磐石、南十字等4人点赞了你的航海日志」。

> **v2.9.10 增量（群聊第一版，2026-11-15 已上线生产，备份锚点 index.js.bak-20261115-220456 + src/db.js.bak 同时间戳，server commit e7e3b75）**：新表 groups（g001 清心岛·静水深流 island「冥想·静心·同行」/ g002 戒烟岛·无烟港 island / g003 健身岛·铁血船队 island / g004 早睡岛·熄灯号 island / g005 情感觉醒交流群 tavern「情感·觉察·成长」/ g006 AI学习交流群 tavern；db.js 启动 seed 幂等 INSERT OR IGNORE）、group_msg（sender_name/sender_avatar 冗余，仅 msg_type=text）、user_group_unread（PK uid+group_id，last_read_msg_id）；接口全 JWT（未登录无法进群/发消息）：`GET /api/group/list`（member_count=**发过言去重 uid 动态统计**、lastContent/lastAt、unread=**动态 COUNT(msg_id > last_read_msg_id) 无需推送**）、`GET /api/group/:groupId/info`、`GET /api/group/:groupId/msg?limit=&last_msg_id=`（进群不带 last_msg_id=最新 limit 条正序；带=更早 limit 条）、`POST /api/group/:groupId/msg`（≤500 字；Green 线上审核（生产 AK 已配置实测拦截生效）+ 本地敏感词兜底 `GROUP_LOCAL_BANNED_WORDS`（20 词，线上审核未启用时也保证拦截；命中 403「消息包含违规内容」不入库））、`POST /api/group/:groupId/read`（UPSERT last_read_msg_id）；权限模型：所有登录用户免邀请/申请/审核直接进全部 6 群。**上线前清测试数据**：`DELETE FROM group_msg; UPDATE groups SET member_count=0;`（g001-g003 有「训练日志第 N 条」等测试消息）。

> **v2.9.11 增量（账号注销 + closed 全链路，2026-11-17 已上线生产，备份锚点 index.js.bak-20261117-221020；打卡清除补丁同日二刷部署）**：
> - `POST /api/account/close`【JWT】：注销事务——status=closed、昵称落库改写【已注销用户】、avatar/bio/sail_level 清空、`account` 改名 `closed#<id>#<原值>`（**手机号/邮箱释放可重注册**）、user_follow 双向清空、sessions 全吊销、`DELETE FROM user_island_checkins WHERE user_id=?`；founder 拒注销；幂等（closed 再调报错）
> - **closed 全链路拦截**：`middleware.resolveAccessUser` 对 closed 用户返回 null（authRequired 全接口 401 + optionalAuth 按未登录）→ 等效于旧 token 全失效；`/api/login`、验证码登录、`/api/refresh` 三处显式 401「账号已注销」
> - `GET /api/users/search?q=` 默认排除 closed；`includeClosed=1` 参数仅供 @点击回查（命中 closed 下发 `closed:true`，前端静默不跳转）
> - `authorJSON` +`closed` 字段（帖子/评论作者全量下发）；`GET /api/user/:uid/profile` closed → 匿名占位（已注销用户/空头像/统计清零/closed:true）；`GET /api/user/:uid/posts` closed → 空列表；dm 收件人 / follow 目标 closed → 403「该用户已注销」；`groupMsgJSON` 对 closed 发送者**实时匿名覆盖**快照（senderName/senderAvatar/senderClosed）
> - **打卡数据归属定版**：云端真源一直按 `user_id` 绑定（user_island_checkins/checkinSummary），注销即清；同手机号重注册 = 全新 uid、数据从零（§12.2）

### 11.5 当前部署状态与账号（2026-11-07 实测）

**启动日志确认**：`[GrandBlue v2] 后端服务已启动：http://localhost:3000`、`数据库：./grandblue.db，用户 1 人`、`创始人账号已创建：dalanhai`、`DEV_MODE=开（验证码回显，仅调试！）`

**创始人账号**（服务器 .env 的 `FOUNDER_USER/FOUNDER_PASS` 同步入库）：

- 用户名 `dalanhai` / 密码 `gkt123456`（⚠️ 联调临时密码：上线前必须更换，且不得写入任何公开仓库或客户端代码）
- `isFounder: true` + `isVideoWhitelist: true`（创始人自动在视频白名单内）

**权限模型（按代码实际实现）**：

| 操作 | 普通登录用户 | 创始人 | 视频白名单用户 |
|---|---|---|---|
| 登录/注册/评论/点赞/浏览 | ✅ | ✅ | ✅ |
| 发图文帖（type:text/image）+ 传图 | ✅ | ✅ | ✅ |
| 发视频帖 + 传视频 | ❌ 403 | ✅ | ✅ |
| 白名单管理 `/api/admin/whitelist/*` | ❌ | ✅ | ❌ |

**已验证登录接口**：

```bash
curl -X POST http://127.0.0.1:3000/api/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"dalanhai","password":"gkt123456"}'
# → { "code":0, "msg":"登录成功", "data":{ "token":"...", "user":{ "id":1, "username":"dalanhai", "isFounder":true, "isVideoWhitelist":true } } }
```

后续需登录的接口统一带 Header：`Authorization: Bearer {token}`（JWT，有效期可配置，默认 7 天）。

### 11.6 Flutter 对接规范

- 统一响应格式：`{code:0|-1, msg, data}`，客户端以 `code===0` 判定成功
- 鉴权：登录后保存 token，所有需登录接口带 `Authorization: Bearer <token>`
- **v2.3 双 Token 对接**：登录/注册响应同时含 `token`（7 天，请求头用）和 `refreshToken`（30 天，本地持久化）；App 启动先调 `POST /api/refresh {refreshToken}` 续期，成功后**两个 token 都替换保存**（轮换制旧对已作废）；任意接口 401「登录已失效/已过期」→ 先试一次 refresh，再失败才引导重新登录；退出登录调 `POST /api/logout`（可带 refreshToken）并清空本地凭证
- 用户对象字段：`id`、`username`、`isFounder`、`isVideoWhitelist`（发布页据此控制视频入口：非白名单置灰 + 弹窗「如需发布视频，请添加客服微信 abccba978 申请开通视频发布权限」；**前端仅做体验控制，权限校验在后端**）
- 注册（验证码）：`POST /api/sms|email/register {phone|email, code, password?}`，password 选填——注册表单密码栏可留空；无密码账号个人中心提供 `/api/password/set` 补设入口
- 发帖参数：`{ "type": "text|image|video", "content": "...", "attachUrl": "..." }`
- **v2.4 OSS 直传对接**（替代 /api/upload 中转）：①`GET /api/oss/policy?type=ugc&media=image|video` 取 `{accessKeyId, policy, signature, host, dir, expire, maxSize}` → ②前端构造 multipart 表单 POST 直传 `host`（file 必须是最后一个字段）→ ③拿 OSS 返回的 Etag/URL 填 `attachUrl` 调 `POST /api/posts`（只认本平台 UGC 桶地址或 key）；视频帖后端入库 `status=pending`，列表不可见，前端需展示「审核中」状态提示
- **v2.6 图片/视频渲染对接**（防爬改造，替代旧 attachUrl 直连）：①帖子列表/详情响应只有 `attachKey`（无永久直链）→ ②渲染前调 `POST /api/media/sign {postIds:[...]}`（≤30/批，返回 `{urls:{"<postId>":{url,expiresAt,expiresIn}}, missing:[]}`）→ ③客户端按 `expiresAt` 缓存时效 URL，过期重取；missing 里的帖子不渲染附件（未过审/不存在）
- **v2.6 审核交互**：发帖/评论 403「未通过安全审核」→ 提示修改内容（block/review 话术统一，防探测）；500「审核服务异常」→ 提示稍后再试
- **v2.5 风控对接**：发码接口返回 `403 {needCaptcha:true}` → 调 `GET /api/captcha/challenge` 取算术题 → 用户作答后带 `captchaId/captchaAnswer` 重发；连错 3 次锁定 10 分钟（提示用户稍后再试）
- **BaseURL（✅ 已锁定）**：`https://api.idalanhai.com`（session_store.defaultBaseUrl 单点管理；裸 IP `http://8.210.145.212` 不可路由——3000 仅监听 127.0.0.1、80→301 且 IP 证书校验失败、iOS ATS 强制 HTTPS；2026-11-10 设备端旧 baseUrl 持久化键已自动清除）
- **支付宝支付对接**：预下单 `POST /api/pay/order` + 查单 `GET /api/pay/order/:no`，orderString 交 SDK 唤起——完整契约/红线/踩坑见 **§13**（后端已验收闭环，Flutter 端待开发）
- **Android 网络**：全 HTTPS 后无明文需求（manifest 无 usesCleartextTraffic 配置，勿加）；⚠️ **main/AndroidManifest.xml 必须保留 `<uses-permission android:name="android.permission.INTERNET"/>`**（Flutter 新模板只在 debug/profile manifest 给权限，删掉 release 包完全无法联网——v2.9.6 已修复过一次）

### 11.7 上线检查项与风险清单（2026-11-08 复核更新）

1. ✅ 服务器 `.env` 已确认 `DEV_MODE=0`（变量名是 `DEV_MODE`，`.env.example` 模板里曾误写 `DEV_GKLH`）
2. ⚠️ 创始人密码更换 + JWT_SECRET 不入库不入公开仓库（本文件不含密钥明文）
3. ⚠️ **上线稳定后 RAM 轮换 OSS/SMS/GREEN AK**（Secret 在历史对话明文出现过）；当前 OSS/GREEN 共用一组 AK（green + oss:PutObject/GetObject/DeleteObject 权限，服务器端 test-ram-perms 已验证），早期专用 `dalanhai-oss-app`（仅 PutObject）已被替代
4. ✅ `GREEN_ACCESS_KEY_ID/SECRET` 已配置并上线（与 OSS 共用 AK，green-cip 统一栈真机验证；服务器回归全过）
5. ✅ 香港桶 dalanhai-app-check 已改【私有读】（无签名直访 403）；读取方式=私有桶 + `POST /api/media/sign` 时效签名（审核送审走内部签名 URL，桶私有不影响审核）；CORS 待 App 直传联调时按需配置（规则见部署文档 §12.3）
6. ✅ 域名 + Nginx 443 反代上线（api.idalanhai.com，80→301，限流+HSTS）；后端仅监听 127.0.0.1:3000（公网直连已验证不可达）；`TRUST_PROXY=1` 已配置并端到端验证（走反代记录真实 IP）；安全组 3000 残留规则建议删除（无实际风险）
7. `/health` 接入监控告警（待办）；CC 防护（nginx 限流 + JWT + 风控三层已就位）
8. ✅ v2.6.2 已部署香港 `/opt/grandblue`（2026-11-08）：服务器 mock 回归 166 PASS + 安全闭环五项复测全过；增量部署流程见 §11.3
9. Flutter 联调期 `usesCleartextTraffic=true` 是临时配置，Google Play 对明文流量拒审（⚠️ 现在已有 HTTPS 域名，对接 `https://api.idalanhai.com` 后可移除该配置）
---

## 12. 账号注销规范（✅ 已实现 v2.9.11，2026-11-17 全栈上线生产——本章即实现依据）

> 2026-11-17 产品定版并**当日实现上线**。核心策略：**账号标记注销 + 匿名化，不删除历史 UGC 帖子/评论/私信**，避免 @、评论、私信链路断裂报错。
> 约束：仅用于注销场景；正常用户发帖/@/私信/关注/置顶/批量删除等业务逻辑、内容审核与敏感词过滤逻辑一律不动。
> ⚠️ **严禁直接删除用户帖子/评论**——注销是匿名化，不是数据清除。
>
> **实现落点（改注销相关代码前先看这里，避免重复踩坑）**：
> - 后端（已部署，备份锚点 index.js.bak-20261117-221020）：`users.status` 幂等迁移；`POST /api/account/close` 匿名化事务（status=closed、昵称落库改写【已注销用户】、avatar/bio/sail_level 清空、**account 改名 `closed#<id>#<原值>` 释放手机号**、user_follow 双向清空、sessions 全吊销、user_island_checkins 全清）；closed 拦截在 middleware.resolveAccessUser（authRequired 全接口 401 + optionalAuth 按未登录）+ 三处登录/续期入口；`users/search` 默认排除 closed、`includeClosed=1` 仅供 @点击回查（下发 closed:true）；authorJSON/profile/posts/dm/follow/groupMsgJSON 全部带 closed 口径
> - Flutter：account_settings_page【注销账号】双层弹窗（确认 → 身份校验输入账号 ID）；CloudAuthor/CloudUserProfile/CloudGroupMessage/CloudUserSearchItem 带 `closed` 字段；closed 渲染=点击无响应或静默（港口/详情/评论/私信/群聊作者头像昵称、@提及正文+评论）、详情页关注按钮隐藏、他人主页操作行隐藏
> - 已知边角：①注销/登出后 IndexedStack 常驻页重拉数据会弹一次「未登录，缺少 token」红 toast（登出既有伴随现象，待顺手修）；②account 改名出现 `closed#12.0#`（better-sqlite3 数字绑定行为，无功能影响）；③生产真实注销验收用 uid12 完成（用户授权），其手机号已释放
> - 本地自测脚本：`D:/WorkBuddyProject/tmp/test-close-account.js`（23/23 PASS；绕短信直接签 token，跑前须加载 .env 的 JWT_SECRET）

### 12.1 账号注销规则（匿名化方案）

1. **账号状态**：`user` 表增加 `status` 字段，`normal`=正常，`closed`=注销；注销后**禁止登录**、**不能再被搜索**
2. **用户展示信息**：昵称统一替换为**【已注销用户】**，头像清空，个人主页所有统计数字清零
3. **航海日志、评论**：内容保留，发布者展示为【已注销用户】，**不再跳转主页（点击无响应）**
4. **@提及记录**：帖子/评论里曾经 @该用户的文本保留，点击 @标签**不再跳转主页、不抛异常、不弹窗**
5. **私信会话**：双方聊天记录完整保留；注销方展示为【已注销用户】，头像为空
6. **粉丝/关注关系**：全部解除，双向清掉关注、粉丝数据
7. **打卡记录**：注销时**同步清除**该 uid 全部岛屿打卡/连续天数/征服计数（v2.9.11 补丁定版——打卡真源按 uid 绑定，防止同手机号新注册账号经任何旧口径读到旧数据）；打赏记录保留对账，对外展示身份匿名化
8. **数据留存**：按合规要求留存必要日志，**不可恢复**原账号身份信息

### 12.2 注销后同手机号/邮箱再次注册规则（配套 12.1）

核心原则：**旧注销账号与新账号完全隔离**，互不关联，旧数据不回滚、不迁移、不合并不恢复。

1. **手机号/邮箱释放**：账号标记 `closed` 后该手机号/邮箱解绑，允许重新注册**全新账号**（全新 uid）
2. **新旧数据隔离**：旧注销账号的日志/评论/私信/打赏全部留在旧 uid 下（保持【已注销用户】展示），**不绑定到新账号**；打卡记录注销即清（v2.9.11 补丁）；新账号粉丝/关注/日志/徽章/打卡全部从零开始
3. **历史关联内容**：历史帖子/评论/私信里的【已注销用户】标识保持不变，**不会**自动变成新注册用户的昵称
4. **登录校验**：旧 uid（closed）禁止登录；新注册走正常注册流程，独立权限
5. **重复注册限制**：无额外拦截，手机号/邮箱验证码校验通过即可注册

### 12.3 验收清单（✅ 2026-11-17 已按本清单完成生产真实注销验收——uid12 全链路 + 本地 API 23/23 PASS；后续改动注销相关代码时仍须按本清单回归）

1. 注销账号后无法登录该账号
2. 他人打开该用户主页：显示【已注销用户】，数据清零
3. 历史帖子/评论正常可见，作者显示【已注销用户】，点击作者无跳转
4. 历史 @该用户的标签：点击无跳转，页面不报错、不弹窗
5. 历史私信会话保留：对方头像为空、昵称【已注销用户】，聊天记录正常查看
6. 该账号不再出现在搜索列表、粉丝列表、关注列表
7. 注销后手机号释放，可正常走注册流程并得到**全新 uid**（主页空白，无旧数据）
8. 翻看历史旧帖子/私信，依然显示【已注销用户】，不会被新账号昵称顶替
9. 新账号发帖/私信/被 @ 与普通账号行为一致；旧注销账号无法再次登录

---

## 13. 支付宝支付对接规范（后端已就绪 ✅ 2026-11-21 全链路验收闭环；Flutter 端已接入 tobias ✅ 2026-11-22，见 §13.14）

> 后端（grandblue-server src/alipay.js）已稳定跑通：预下单 RSA2 签名、异步 notify 验签、幂等防重复回调、定时查单兜底，**0.01 元真实订单生产验收通过**（交易号 2026112123001470161403747523，0 验签报错）。**密钥、支付宝开放平台配置（AppId `2021007121620744`）全部就绪，不要再动。**

### 13.1 接口契约（Flutter 端调用）

1. **预下单** `POST /api/pay/order`（Bearer token）
   - 当前入参：`{ "productId": "makeup_card_1" }`（商品白名单在后端 PRODUCTS 常量：makeup_card_1=6.00 / makeup_card_5=25.00 / test_001=0.01 验收专用）
   - 返回：`{ outTradeNo, amount, orderString }`
   - **⚠️ 前端计划的入参形态是「金额 + 商品标题 + 订单来源标记」**——当前实现是 productId 查白名单表；开发支付页时需后端把下单接口扩展为动态入参版本（**金额必须做白名单/受控校验，绝不能开放任意金额**，防客户端篡价），小改动，对接前加
2. **查单** `GET /api/pay/order/:outTradeNo`（Bearer token）→ `{ status, trade_no, paid_at, ... }`
3. **异步回调** 固定 `https://api.idalanhai.com/api/pay/notify`（已在 orderString 内下发 + nginx 已豁免限流），前端无感知；**订单状态的权威来源是支付宝 notify 回调改库**，前端轮询查单只做 UI 弹窗兜底（1~2s 间隔轮到 PAID 展示成功弹窗），不等回调超时也以查单为准

### 13.2 Flutter 端唤起收银台（对接要点，防踩坑）

- `orderString` **原样**交给支付宝 SDK（✅ 2026-11-22 已实接 **tobias ^5.3.4**，仅 Android 调用；任何字符都不能改），后端零改动
- iOS：**不走支付宝、不调用 tobias 插件**（reward_sheet 平台分支直接拦截，见 §13.14）；Android：插件自带 Activity/Intent 过滤，manifest 零配置
- 端上**不依赖** SDK 支付结果回调也可以：以轮询查单 + 后端 notify 为准（端上回调只是加速 UI 反馈）

### 13.3 红线与坑（记牢，防返工）

- ❌ **当面付 precreate 未签约**（isv.insufficient-isv-permissions），**不要用这个接口**
- ✅ App 支付正式接入走 `alipay.trade.app.pay`：后端返回 orderString → SDK 唤起，后端代码不用改
- ⚠️ nginx 已对 `/api/pay/notify` 路径级豁免限流（支付宝重试风暴 4m/10m/10m/1h 不能被 429 拦），**别给这个路径加限流**；伪造通知由应用层 RSA2 验签拦截，与限流无关
- ⚠️ 幂等闸门在后端：`UPDATE ... WHERE status='UNPAID'` 原子变更 changes=1 才发货，支付宝重复通知/查单兜底重复补单都不会重复发货——前端无需去重
- ⚠️ 查单兜底每 5 分钟扫 UNPAID 单、>30 分钟未支付自动关单——前端展示「订单已关闭」场景对应 CLOSED 状态，引导用户重新下单

### 13.4 验收入口计划与复测

- 支付入口计划放在**开服公告**里（Flutter 端实现时接入）
- 链路复测：服务器跑 `node gen-accept-qr.js` 生成 0.01 元（test_001）扫码验收二维码 → 手机支付宝扫码付款 → `watch-acceptance.sh` 或直接查单看 PAID；本地全链路自测跑 `test-alipay-e2e.sh`（测试密钥对模拟支付宝，四场景：正常/幂等/伪造/篡改）

### 13.5 岛屿 Banner + 开服公告 + 赞赏链路（✅ 2026-11-21 已实现并 Pixel7 验收）

**后端**（grandblue-server）：
- `banners` 表（title/subtitle/button_text/icon/theme/action/action_value/sort/enabled）+ 幂等 seed（开服公告 reward sort=0 / 今日出海 none sort=1）
- `GET /api/banners` 公开（游客可读）；CRUD `POST/PATCH/DELETE /api/admin/banners`（founderOnly）
- `POST /api/pay/reward`（authRequired）动态金额赞赏下单：**金额受控**（正则两位小数 / >0 / ≤9999），orders.product_id='reward'，grantProduct reward 分支记账即交付；后端负例 5/5 拦截实测（0/-5/1.234/abc/10000）

**Flutter 端**：
- `lib/widgets/app_banner.dart`：PageView（viewportFraction 0.88）**仅手动拖拽无自动轮播** + 底部居中圆点指示器（金色长条高亮）+ action 分发（reward→公告页 / internal_page 预留无动作 / none→无任何动作）；今日出海卡片（action=none）自动追加 voyage 统计行
- `lib/pages/announcement_page.dart`：开服公告二级页（固定文案 + 自愿赞赏按钮）
- `lib/widgets/reward_sheet.dart`：档位 chips → `POST /api/pay/reward` → **tobias 原生唤起支付宝（2026-11-22 起，曾用 url_launcher scheme 已替换）** → 轮询查单 → PAID 成功流程；详见 §13.14
- `lib/tabs/islands_tab.dart`：改 StatefulWidget，RefreshIndicator 包全页，onRefresh → AppBannerState.refresh()（防抖 300ms 强拉最新配置）
- 数据模型 `BannerItem`（⚠️ 勿与顶栏 `AppBanner` widget 混淆——数据类叫 BannerItem）/ `PayOrderResult`（models.dart）
- 缓存：prefs `banner_cache_v1` 10 分钟 TTL；网络失败回退缓存，缓存也无 → 内置 fallback 卡片（保证顶部不空白）

**Pixel7 验收记录（2026-11-21）**：Banner 默认停开服公告 ✅ / 左拖切今日出海无自动翻页 ✅ / 指示器居中同步高亮 ✅ / 公告页文案+按钮 ✅ / 档位弹窗 ✅ / 30元档确认预下单成功（uid23 订单入库）✅ / 今日出海点击无反应 ✅ / 后台改排序→下拉刷新生效（今日出海变第一张）✅ / 已改回默认排序。⚠️ 自定义金额输入的 UI 层模拟器 adb 键盘交互未覆盖（sheet 键盘动画期坐标漂移），逻辑三重校验已就位（前端过滤+校验+后端拦截），真机手测即可。

### 13.6 Banner 卡片 v2（✅ 2026-11-21 20:35 二次迭代，Pixel7 验收全过）

- **卡片骨架统一**：`_HeroBannerCard` 1:1 复刻原版 H5 voyage hero（全宽 margin(14,4,14,4) + 圆角22 + eyebrow/title/desc 排版 + ⛵/📢 角标 + 底部 _WavePainter 波浪），两卡同一骨架 → 宽高完全一致；`_cardHeight=108` 固定（原版自然高度）
- **今日出海 = 原版视觉**：CHAPTER·{year} eyebrow（Cinzel）+ heroStart→deep→abyss 渐变 + 动态统计行 + ⛵44px；开服公告 = 同构金调（ANNOUNCEMENT eyebrow + 4A3A12→2A2410→abyss 渐变 + subtitle + 📢38px）
- **Banner 上不放按钮**：buttonText 字段不渲染，整卡点击按 action 分发
- **顺序保证**：后端 seed sort 0=开服公告 / 1=今日出海，前端按 ORDER BY sort 顺序渲染不重排 → 默认首屏必为开服公告
- **PageView viewportFraction 1.0**（原版全宽；不再露边 0.88），指示器收在 Banner 容器内部卡片正下方（SizedBox 16 居中）
- **adb 自测坑（重要）**：模拟器 1080×2400，截图看坐标要按比例换算；keyevent 111(ESC) 会连 modal bottom sheet 一起关，收键盘用 keyevent 4(BACK)（键盘弹起时 BACK 只收键盘不关 route）；sheet 无键盘态确认按钮 y≈2151、输入框 y≈1976、公告页自愿赞赏按钮 y≈1396
- 验收记录：默认开服公告✅/左拖切今日出海✅/两卡同尺寸✅/原版视觉✅/无按钮✅/指示器容器内居中✅/公告页✅/档位弹窗✅/自定义0拦截（赞赏金额必须大于0）✅/自定义6.5预下单入库（GB2611212032100099849, 6.50, reward）✅/今日出海点击无反应✅/后台改排序下拉刷新生效✅/15秒无自动翻页✅/默认排序已恢复

### 13.7 Banner 顺序强制修正（✅ 2026-11-21 20:55，仅改 app_banner.dart）
- **根因**：前端沿用后端数组顺序渲染 + PageView 缓存浏览位置（IndexedStack 常驻切 Tab 不销毁 State）→ 切 Tab 返回岛屿时可能停在上次的今日出海
- **修复**：①`_forceAnnouncementFirst`——`_load` 后本地重排，`action=='reward' || title=='开服公告'` 识别（后端无 type 字段且禁新增，用现有字段等价实现）挪到 index 0；②`PageController(initialPage:0, keepPage:false)`；③订阅全局 `appTabIndex`（lib/app.dart:15 ValueNotifier，`import '../app.dart' show appTabIndex` 有先例），切回岛屿 Tab（value==0）`jumpToPage(0)` 重置
- **验收（Pixel7）**：默认首屏开服公告✅ / 左滑今日出海→切港口→切回岛屿自动回开服公告✅ / 后端 sort 反转+下拉刷新首屏仍开服公告✅（已恢复默认排序）/ 视觉交互零改动✅

### 13.8 赞赏弹窗登录跳转修复（✅ 2026-11-21 21:15，仅改 announcement_page.dart）
- **逻辑前置**：登录闸门从 reward_sheet.showRewardSheet 前置到 announcement_page 的 `_onRewardTap`（约束只改公告页；reward_sheet 未动，其内部未登录分支成死代码但保留无害）
- 流程：已登录→直接 showRewardSheet；未登录→「需要登船」AlertDialog（文案原样）→「好的」→push `AuthPage(returnTo: 'island')`（三种登录方式成功后都 pop 回来源页且不跳船长 Tab）→回来后 hasToken 同步检查→已登录自动 showRewardSheet 唤起档位弹窗；用户直接返回则不打扰
- **验收（Pixel7，pm clear 未登录态）**：未登录点赞赏→「需要登船」弹窗✅/好的→登录页✅/登录成功→自动回公告页+档位弹窗✅/已登录再点→直弹档位✅/6元档预下单入库（GB2611212111180814220, 6.00）✅/页面文案样式零改动✅
- adb 坐标（1080×2400）：公告页自愿赞赏按钮 (540,1393)、登船弹窗「好的」(792,1284)、密码登录tab (870,690)、账号框 (540,993)、密码框 (540,1244)、登录按钮 (540,1402)、档位chips y≈1805、确认赞赏 (540,2151)

### 13.9 自愿资助定位改版（✅ 2026-11-21 23:20，合规风控）
- **定位变更**：自愿赞赏 → 自愿资助（非商品交易），规避大额恶意退款/苹果审核/支付风控；**不授予任何站内权益**（grantProduct reward 分支只记账，代码注释已声明）
- **reward_sheet.dart**：删自定义输入框；档位 1/6/30/68/256（原 98/648 删除）；副标题「选择金额支持项目运营成本，单笔最高256元」；底部温馨提示（理性支持/未成年勿资助/不对应权益/不退款）；按钮「确认自愿资助」；点确认直接拉起支付宝无二次确认弹窗
- **后端 alipay.js**：`REWARD_TIERS` 白名单硬闸（归一化 toFixed(2) 比对，非 5 档位一律 400 拒绝+warn 日志）；orders 表留存 UID/金额/订单号/下单时间 + 下单/交付双链路结构化举证日志；product_title 改「大蓝海-自愿资助」
- **验收（Pixel7 + 生产）**：弹窗 5 档位无输入框文案全对 ✅ / 68 元确认直接预下单（GB2611212317220564603, 68.00）✅ / 生产 curl 负例 98/648/6.5/9999 全 400 拦截 ✅ / 公告页主文案零改动 ✅ / 登录跳转链路不受影响 ✅

### 13.10 大蓝海支持者徽章（✅ 2026-11-22 00:45，Pixel7 开关验收全过）
- **定位**：reward 资助支付成功后发放的纯纪念徽章（无等级差异、重复支付不重复发、不附带任何特权/流量倾斜/审核优待/额度加成）
- **后端**：`user_badges` 表（user_id 主键幂等，awarded_at 留首次获取时间）；grantProduct reward 分支 `grantSupporterBadge`（INSERT ON CONFLICT DO NOTHING）；`GET /api/user/badge`（authRequired → has/badgeId/awardedAt）；`.env DEV_BADGE_UID` 调试开关（启动幂等 upsert，**生产验收后必须清空**，当前已置空）
- **Flutter**：`CloudSupporterBadge`（cloud_models，失败静默 none）+ `fetchSupporterBadge()`（与 fetchUserProfile 并行拉取）；徽章卡片 `_SupporterBadgeCard` 在 ProfileCertGallery 画廊第一位（badge 参数，150×96 羊皮纸+虚线内框+`_ShipWheelPainter` 船舵线条暗金+自愿资助纪念·时间）；点击跳 `SupporterLetterPage`（圆形徽章 asset 图 assets/images/supporter_badge.jpg + 敬语正文四段 + 获取时间回填 + 纯纪念装饰小字）
- **验收（Pixel7）**：开关开→uid23 证书区徽章卡+船舵装饰+时间回填 ✅ / 点击跳感谢信文案正常 ✅ / 关开关+清标记→下拉刷新回到占位不展示 ✅ / 幂等验证（重复发放 granted:false 保留首次时间）✅ / 生产 badge 接口 has:false ✅
- **真实支付验收待办（支付宝审核通过后）**：安卓真机支付 → 徽章自动出现；iOS IAP 后续接入时在 IAP 回调处调 grantSupporterBadge 即可共用

- **13.10 文案微调（2026-11-22 00:50）**：感谢信正文第三句更新为「您的支持，会用来支付服务器、存储、内容审核和项目运营成本，让这片海继续存在。」（Pixel7 渲染确认）

### 13.11 徽章 UI 自测专用账号（2026-11-22 00:58，仅内部使用勿外传）
- **uid=24**（nickname 徽章测试号，account badge-test-internal，bcrypt 密码 `666666`，走 uid 数字分支登录：账号输 `24`）
- 预置状态：user_badges 已预置 supporter 徽章（获取时间 2026-11-22 00:55:31），0 打卡 0 日志
- 用途：Pixel7 模拟器徽章页面 UI 自测（证书区徽章卡/感谢信/时间回填），登录即见徽章，无需真实支付
- **不对外提供给普通用户**；与 DEV_BADGE_UID 开关互不影响（该账号走真实表标记）
- 验收记录：uid24 登录→船长页徽章卡（certificates 为空时徽章独立展示）✅ / 点击进感谢信文案+时间回填 ✅

- **13.11 补充（2026-11-22 01:05）空白对照号**：**uid=25**（nickname 空白对照号，account badge-blank-internal，密码同 `666666`，账号输 `25`）——无徽章/无证书/无日志干净对照；badge 接口 has:false，船长页证书区显示「连续21天登岛即可获得证书」占位 ✅。与 uid24（徽章测试号，有徽章）成对用于 Pixel7 UI 对照验证，均仅内部使用勿外传

### 13.12 术语规范改版「支持开发者」（✅ 2026-11-22 02:40，Pixel7 验收）
- **术语红线**：全 lib 禁用词清零（赞赏/资助/打赏/捐赠/不支持退款）；后端注释同步清零；product_title=「大蓝海-支持开发者」
- **announcement_page**：按钮单行「支持开发者」（副文案已按用户要求删除，恢复 50 高）+ 底部小字「所有核心功能永久免费 · 支持行为完全自愿」；公告正文改定稿：「可以选择支持开发者」+「购买完全自愿，将获得一枚电子纪念徽章，暂无任何特权、回报…」
- **reward_sheet**：标题「支持开发者」/说明「选择金额，帮助项目持续运营」；温馨提示（理性消费/未成年人请勿消费/电子纪念徽章/不解锁任何额外功能权益曝光加成）；按钮双态（未选置灰「请选择金额」不可点 / 选中「确认支持 ¥N」）；结果流：PAID→pop+「感谢支持」toast(2s 不跳转)、CLOSED/超时→静默关面板、唤起/下单失败→「支付未完成，请重试」保留档位
- **感谢信**：+「您累计支持：{N}元」（badge 接口 totalSupported=PAID reward 单合计，uid24 实测 78 元）；iOS 退款提示行 Platform.isIOS 分支（安卓不渲染）
- **徽章卡**：副文案「支持开发者纪念 · 时间」；models fallback subtitle 同步
- **验收**：面板初始化无默认选中置灰 ✅/选档变「确认支持 ¥30.00」✅/失败态保留档位+无渠道名 ✅/感谢信累计支持 78 元 ✅/安卓无退款行 ✅/全文禁用词清零 ✅
- **待真机验收**：「感谢支持」toast 实图（模拟器无支付 App，launchUrl 失败走错误分支不进轮询——真机唤起成功后才走轮询 PAID→toast）；iOS IAP + Apple 退款提示渲染

- **13.12 感谢信视觉改版（2026-11-22 02:58）**：删除正文顶部重复金色大标题（导航栏承担定位）；徽章图换裁剪版 `supporter_badge_round.jpg`（PIL 自动检测金色 bbox 裁除图内「大蓝海支持者」小字，原图 1920² 徽章圆心(960,888) 半径336）并放大 190 占满原圆环尺寸；金色圆圈外环移除、阴影保留

### 13.13 徽章他人主页展示 + 隐私分视图（✅ 2026-11-22 03:15，Pixel7 验收）
- **后端**：新增 `GET /api/user/:uid/badge`（optionalAuth）——⚠️ **totalSupported 恒不下发（隐私保护从后端切断）**，仅本人接口 /api/user/badge 返回累计金额
- **Flutter**：user_profile_page 并行拉取 fetchUserBadge(uid) → ProfileCertGallery(badge, badgeIsSelf:false)；详情页 `isSelf` 分支：本人显示「您累计支持：N元」，他人隐藏（isSelf + 后端双保险）；导航栏标题统一「支持者徽章」
- **验收（uid25 看 uid24）**：他人主页证书区徽章卡展示 ✅ / 点击进他人详情**无累计行**（uid24 实际有 78 元但不显示）✅ / 本人视图累计 78 元正常 ✅ / uid23 测试标记已清除（用户实际未购买，不污染真实账号）✅

### 13.14 Flutter 端支付宝原生接入 tobias（✅ 2026-11-22 完成 + 模拟器全链路验证 + release 包已出）

**插件选型**：
- ❌ `flutter_alipay`（1.0.0，2020 年发布）6 年未更新、Dart 3 incompatible，**物理上装不进本项目**
- ✅ **tobias ^5.3.4**（106 likes / 36k 下载 / 原生支付宝 SDK 支持 alipay.trade.app.pay，API 即「传 orderString 唤起」）；6.0.0 要求 Dart ≥3.13（本项目 3.12.2 用不了），升级 Flutter 后可考虑
- ⚠️ AGP 9 + tobias consumer proguard 不兼容坑见 §7 末条（pub cache 修复，cache 重装会回退）

**代码改动（仅支付范围）**：
- `pubspec.yaml`：+ tobias ^5.3.4（url_launcher 保留未删）
- `lib/widgets/reward_sheet.dart` `_submit` 唤起段改造：`Platform.isAndroid` 分支调 `Tobias().pay(order.orderString)`；**iOS 分支不走支付宝、不调用插件**（提示「当前系统暂不支持在线支付」并复位按钮）；resultStatus **9000/8000 → 进入轮询**，**6001/4000/6002 → 「支付未完成，请重试」保留档位**；订单状态权威来源不变 = 后端 notify 改库 + 前端轮询 `GET /api/pay/order/:no`（**不依赖插件回调判定订单状态**）
- `android/app/proguard-rules.pro`（新建）：支付宝 SDK keep 规则（当前 release 未开 minify 无实际作用，未来开 R8 兜底）
- 后端 alipay.js 维持手写 RSA2，未引入 Node SDK ✅

**模拟器验证（emulator-554 Pixel x86_64 debug 包，2026-11-22）**：
- 无支付宝 App → tobias SDK **自动兜底拉起内置 H5PayActivity 收银台**（FLAG_SECURE 防截屏：screencap 0 字节即它的特征；`dumpsys activity activities | grep topResumedActivity` 可确认前台）
- 关闭收银台 → 回调 `resultStatus=6001`（用户取消）→ App 捕获 →「支付未完成，请重试」+ 档位保留，**不崩溃** ✅
- adb 自动化坑：ModalBottomSheet 内确认按钮实际 y=2208（物理 1080x2400），缩略截图估算偏差 100+px；用 PIL 扫金色像素带定位最准

**Release 打包规范（双平台产物分流）**：
| 产物 | 命令 | 支付逻辑 |
|---|---|---|
| 安卓 `.apk` | `flutter build apk --release` | 集成 tobias 支付宝 SDK（安卓渠道） |
| iOS `.ipa` | `flutter build ipa --release` | **不引入 tobias，走苹果原生 IAP 内购**（后续单独开发） |

- 同一套 Flutter 代码，靠 `Platform.isAndroid` 平台分支自动分流：Android 加载 tobias 支付逻辑，iOS 跳过支付宝进入 IAP 流程；**打包互不冲突，无需改代码切换**
- 打包顺序建议：先打安卓 apk（H5 兜底链路 2026-11-22 已模拟器验证；**原生 App 唤起分支待真机验收**：`app-release.apk` 54.1MB，正式签名 CN=dalanhai/浩海星辰，SHA-256 f527fe30…）→ 再配 IAP 商品打 iOS ipa
- 真机验收要点：装正式支付宝 App 的安卓机 → 登录 → 开服公告 → 支持开发者 → 选档位确认 → 应**原生唤起支付宝 App**（非 H5 收银台）→ 支付后 App 轮询查单 → 「感谢支持」toast

### 13.15 赞赏档位调整：256 → 198（✅ 2026-11-22 17:40，两端统一 + 生产部署 + 模拟器验证）

- **最终档位（安卓支付宝 / iOS IAP 共用一套）**：`1 / 6 / 30 / 68 / 198 元`（历史：§13.9 时期为 1/6/30/68/256，本次仅 256→198，68 保留）
- **前端**：`reward_sheet.dart` `_tiers = [1, 6, 30, 68, 198]` + 文件头注释同步；其余文案/UI 零改动
- **后端**：`src/alipay.js` `REWARD_TIERS = ['1.00','6.00','30.00','68.00','198.00']` + 白名单拒绝文案同步；已部署生产（scp alipay.js + pm2 restart，2026-11-22 17:41）
- **生产 curl 验证**：正例 1/6/30/68/198 全 200 + orderString；负例 98/256 全 400「仅支持固定档位：1 / 6 / 30 / 68 / 198 元」✅（curl 需 `--ssl-no-revoke` 绕过本机代理 schannel 吊销检查，见 §7 代理坑）
- **模拟器验证（Pixel7 debug 包）**：面板 5 chip 显示 1/6/30/68/198 ✅；68/198 两档实点下单 → H5PayActivity 拉起 ✅ → back → 6001 → 「支付未完成，请重试」不崩溃 ✅（5 chip 物理中心 x≈134/331/529/726/934，y≈1900；确认按钮 540,2208）
- 测试单均为 UNPAID，30 分钟后端自动关单，不污染数据
- **2026-11-23 IAP 产品 ID 更新**：ASC 实际配置为无点号 `support1/6/30/68/198`（原计划 support.N 带点号作废）——`iap_service.dart` productIds/productIdForTier、`src/appleiap.js` IAP_PRODUCTS 白名单、§13.16 表已三处同步，生产已重新部署

### 13.16 苹果 IAP 内购接入（✅ 2026-11-22 18:20 代码全量完成 + 生产后端上线；iOS 真机验收待用户 TestFlight）

**分工**：WorkBuddy 写码 + 编译保证 + 安卓链路回归；用户用本机证书打 IPA → TestFlight → iPhone 真机 + 沙盒账号全链路验收（唤起支付/上传凭证/后端验签/订单 PAID）。

**档位与产品 ID（iOS IAP 与安卓支付宝共用一套档位；⚠️ 产品 ID 以 ASC 实际配置为准——无点号 supportN，2026-11-23 由 support.N 更新）**：
| 档位 | 产品 ID（App Store Connect 需配置为消耗型） |
|---|---|
| 1 元 | `support1` |
| 6 元 | `support6` |
| 30 元 | `support30` |
| 68 元 | `support68` |
| 198 元 | `support198` |

**后端（grandblue-server，已部署生产 2026-11-22 18:10）**：
- `src/appleiap.js`（新增）：verifyReceipt 验签 + 幂等发货 + 补单轮询。**双地址自动分流**：先打生产 `buy.itunes.apple.com/verifyReceipt`，返回 status=21007（沙箱收据）→ 自动转 `sandbox.itunes.apple.com` 重试（Apple 官方推荐模式，沙盒账号无需配置区分）
- 安全闸：①bundle_id 必须匹配 `APPLE_BUNDLE_ID`（防他 App 收据冒充）②product_id 白名单映射金额（`IAP_PRODUCTS`，**服务端映射金额，客户端不传金额，杜绝篡价**）③transaction_id 防重放（同一苹果交易全局只发一次货）④订单归属强校验（userId 一致 + 商品一致）
- 幂等发货：`UPDATE ... WHERE status='UNPAID'` 原子变更 changes=1 才发货，与支付宝链路同口径；交付复用 product_id='reward' → 支持者徽章（user_badges 主键幂等）
- orders 表 v3.1 迁移（幂等）：+`pay_type`（默认 'alipay'，IAP 单='apple_iap'）+`iap_product_id`+`iap_transaction_id`+`iap_receipt`
- 新接口：`POST /api/pay/apple/order`（authRequired，{productId}→{outTradeNo,amount}）；`POST /api/pay/apple/verify`（authRequired，{receipt, outTradeNo?}→PAID；**outTradeNo 可选**——恢复购买/补单场景前端拿不到单号，后端验签拿 product_id 后自动定位该用户最近一笔同商品 UNPAID IAP 单）；查单复用 `GET /api/pay/order/:no`
- 补单兜底（双保险）：**后端定时轮询** `sweepAppleUnpaid`（默认 5 分钟，`APPLE_IAP_SWEEP_INTERVAL_MIN` 可调；用留档 iap_receipt 重试验签；网络临时失败不关单，>30min 未付自动关单）+ **前端恢复购买**（reward_sheet iOS 面板底部「已支付未到账？恢复购买」→ restorePurchases → 未完成交易重推 → 无单号验签补发）
- 生产 `.env` 已加 `APPLE_BUNDLE_ID=com.kaitengguan.dalanhai`；可选 `APPLE_IAP_SHARED_SECRET`（ASC App 专用密钥）未配——验签不依赖它，后续需要收据高级信息再补
- 生产 curl 验证：5 档正例全 200（金额映射 1/6/30/68/198.00）、负例 support.98 → 400；本地实例假 receipt 实测打到苹果生产验签地址得 status=21002（网络往返+状态解析全通）

**Flutter 端**：
- pubspec：+ `in_app_purchase ^3.3.1`（flutter.dev 官方）+ `in_app_purchase_storekit ^0.4.17`（显式声明，enableStoreKit1 直接调用）
- `lib/services/iap_service.dart`（新增）：IapService 单例。**⚠️ StoreKit1 回退是关键**：in_app_purchase 3.x iOS 默认 StoreKit2（verificationData=JWS 交易串），后端 verifyReceipt 老接口需要 SK1 base64 收据 → `ensureConfigured()` 里 `InAppPurchaseStoreKitPlatform.enableStoreKit1()`，**必须在 InAppPurchase.instance 首次访问前调用**（deprecated 警告属预期——SK1 未来会被 Apple 移除，届时需升级 App Store Server API JWS 验签路线）
- `lib/services/cloud_api.dart`：+ `createAppleIapOrder(productId)` / `verifyAppleIapReceipt({outTradeNo?, receipt})`
- `lib/widgets/reward_sheet.dart` iOS 分支：initState（仅 isIOS）订阅 purchaseStream；确认按钮 → 建本地单 → queryProducts → buyConsumable → stream 回调：purchased/restored → 上传收据验签 → PAID → completePurchase + pop + 「感谢支持」toast；error → complete + 「支付未完成，请重试」；pending → 静默等待；**验签失败不 complete**（交易保持未完成，后端轮询补单 + 面板重开自动重推）——restored 则 complete（历史重放交易，避免循环投递）
- Android 分支代码零改动（tobias 支付宝链路原样；Platform.isIOS 分支先行 return，Android 走原逻辑）

**验证状态（2026-11-22）**：
- analyze：三改动文件 0 error（1 个 enableStoreKit1 deprecated info 属预期）
- 回归专项 test/regression_fixes_test.dart：6/6 全过 ✅
- Pixel7 安卓回归：新包（含 IAP 代码）198 档支付宝链路完整拉起 H5PayActivity + 6001 处理，行为不变 ✅
- ⚠️ test/widget_test.dart 2 个断言失败为**历史遗留**（widget_test.dart 自 2026-08-07 未更新，其「今日出海」可见断言与 §13.7 banner 顺序修正「默认首屏必为开服公告」冲突；本次 IAP 改动与 banner 无交集），后续单独修复
- release APK 已出（54.5MB）；**iOS 验收前置条件**：ASC 配置 5 个消耗型 IAP 商品（support.1/6/30/68/198，对应价格等级 1/6/30/68/198 元）+ 沙盒测试账号

## 14. 数据收集与隐私清单（2026-11-22 建档，数据流变更时必读必更）

> 本章是 App 内「隐私政策」弹窗（`lib/pages/account_settings_page.dart` `_showPrivacy`）与各应用商店隐私政策申报的**唯一事实来源**。
> **同步纪律：任何涉及数据收集/第三方服务的改动，必须先更新本章，再同步隐私政策文案**（App 弹窗 + 商店隐私申报），防止申报与实现脱节。

### 14.1 我们收集的信息（服务端 grandblue.db 入库）

| 类别 | 内容 | 对应存储 |
|---|---|---|
| 账号信息 | 手机号或邮箱（登录标识）、账号类型、昵称、头像、uid、注册/登录时间、密码哈希（bcrypt 单向加密，不存明文） | users / sessions |
| 打卡记录 | 岛屿 ID、打卡日期、连续天数（用户主动打卡产生） | user_island_checkins |
| 发布内容 | 帖子文字/图片/视频、评论、@提及（用户主动发布；媒体文件存阿里云 OSS） | posts / comments |
| 互动数据 | 点赞、关注/粉丝关系、举报记录、拉黑名单、私信会话与消息、群聊消息 | posts/likes/follows/reports/blocks/dm/group |
| 订单信息 | 商户订单号、用户 uid、商品与金额、订单状态、支付渠道交易号；支付宝单额外存买家 ID 与通知原文留档；Apple 单额外存收据（base64，仅用于验签与补单）与苹果交易号 | orders |
| 支持记录 | 支持者徽章获取时间；累计支持金额（**仅本人可见，绝不下发他人**，§13.13） | user_badges / orders 聚合 |
| 安全风控 | IP 地址（限流、风控分级）、人机验证挑战记录、异常行为标记、验证码发送日志、登录会话令牌 | risk_flags / captcha / 各类 log / sessions |

### 14.2 信息的使用方式

- 仅用于：提供核心服务（打卡/社区/消息）、内容安全审核、防刷防攻击风控、支付订单发货与对账、账号找回与注销
- 不用于：用户画像广告、数据挖掘转售、任何与产品功能无关的场景

### 14.3 第三方服务与数据流转

| 第三方 | 用途 | 传输的数据 |
|---|---|---|
| 阿里云 OSS | 用户媒体文件存储（头像/帖子图片视频） | 媒体文件本身 |
| 阿里云内容安全（Green-cip） | UGC 文本/图片/视频合规审核 | 待审核的文本与媒体 |
| 阿里云短信 | 注册/找回密码验证码 | 手机号、验证码 |
| SMTP 邮件服务 | 邮箱验证码/密码找回 | 邮箱地址、验证码 |
| 支付宝 APP 支付客户端 SDK（Android，com.alipay.sdk/tobias） | 「支持开发者」App 支付 | 订单号、金额（SDK 直连支付宝，本服务端仅接收交易结果） |
| Apple App Store（iOS） | 「支持开发者」内购 | 收据（验签发货后留档） |

**SDK 目录公示（2026-12-29 OPPO 审核要求，12-30 随 V2.2 上主干）**：第三方共享清单外，隐私政策须单独公示 SDK 目录条目（OPPO 对 com.alipay.sdk 驳回后的定版口径，内容不得改动）：SDK 名称=APP 支付客户端 SDK / 开发者=支付宝（杭州）信息技术有限公司 / 链接=https://opendocs.alipay.com / 目的=实现支付宝支付能力，完成订单支付、支付结果校验 / 范围=设备信息、支付相关交易信息（遵循支付宝官方最小必要采集）。**当前唯一内容源=`lib/widgets/privacy_policy_content.dart`（14 章节，当前 V2.4）**，三处入口共用：首启同意页（app.dart 闸门）/ 登录页 AgreementPage.show(privacy:true) / 设置页 _showPrivacy——旧简版弹窗文案（_privacySpan 等）已删除，勿再建副本；网页版 privacy-policy.html 与之逐字同口径（**改 Dart 内容源必须同步网页并 push，小米要求三层一致**）。

### 14.4 承诺与用户权利

- 绝不出售、绝不为营销目的向第三方共享用户个人信息
- 存储于加密服务器（HTTPS 全链路 + 云端数据库）
- **账号注销**（§12）：closed 匿名化，账号标识/昵称/头像/内容脱钩
- 密码自助找回；举报 24 小时内响应（EULA 守则第 4 条）
- 未成年人：温馨提示不鼓励消费（§13.12）；无任何面向未成年人的营销设计

### 14.5 隐私政策文案同步位置（2026-12-30 重构后口径）

1. **App 内唯一内容源：`lib/widgets/privacy_policy_content.dart`（14 章节 V2.2）**——三处入口共用同一份全文，禁止各自维护副本：
   - 首启同意页：`app.dart` 闸门（`_privacyAccepted` 三态；同意持久化 dalanhai_eula；拒绝=弹提示停留，**不杀进程**，iOS/Android 统一）
   - 登录页《隐私政策》链接：`agreement_page.dart` → AgreementPage.show(privacy:true) → PrivacyPolicyView
   - 设置页：`account_settings_page.dart` → `_showPrivacy` → PrivacyPolicyView
2. 对外公示网页（**双托管，改一次推两处**）：**dalanhai-privacy-public** 独立仓库（github.com/g773831275-droid/dalanhai-privacy-public）——
   - **GitHub Pages**（push 自动部署）：https://g773831275-droid.github.io/dalanhai-privacy-public/privacy-policy.html——**App Store Connect「隐私政策 URL」指向该页**，URL 不变内容随版本更新
   - **dalanhaiapp.com**（备案域名，国内商店硬要求）：杭州 ECS 47.114.60.214 nginx 静态页 `/var/www/dalanhaiapp/{privacy-policy,support}.html`（与 API 服务器 8.210.145.212 两台分离）——**push 不自动同步，须手动 scp**：`git show <commit>:privacy-policy.html`（LF blob）→ scp → md5 对账 → curl grep「版本 V」验收；备份锚点惯例 `privacy-policy.html.bak-<日期>-v<旧版>`
   - 当前版本 **V2.4（2027-01-02）**与 App 全文逐字同口径（小米要求网页/弹窗/应用内三层一致，改 Dart 内容源必须同步两处网页并推送）；Apple/Huawei 两侧实测 V2.4 ✓
3. 三层分离纪律：**AGENTS.md §14 = 内部开发规范（唯一基准，含表名字段）** / **privacy-policy.html = 对外公示文案（用户可读，禁止出现内部路径/表名/实现细节）** / **App Store 隐私申报 = ASC 勾选表（按 14.6 映射填报）**。数据流变更时三层同步更新
4. **年龄分级口径（2026-12-30 评估留档）：保持 12+，不改 18+**——分级跟随各商店问卷结果（Apple 12+ / Google Play 全年龄），文本写 18+ 会与实际分级自相矛盾且损失国内商店分发；若未来商店问卷判 16+，则政策文本+商店分级+ASC 三处同步改

### 14.6 App Store「隐私详情」（App Privacy）申报勾选映射

> ASC 后台 App Privacy 页面按此表填报（2026-11-23 口径，替代旧版「未收集数据」声明）。
> 总原则：所有类别均 **不用于跟踪（Tracking = No）**（App 不接入任何广告/跨 App 追踪 SDK）；所有类别均 **与用户身份关联（Linked = Yes）**（账号体系实名化）；用途统一为 **App Functionality**。

| Apple 数据分类 | 数据类型 | Linked | Tracking | 用途 | 对应本项目数据 |
|---|---|---|---|---|---|
| Contact Info（联系信息） | Email Address | Yes | No | App Functionality | 邮箱登录标识、找回密码 |
| Contact Info | Phone Number | Yes | No | App Functionality | 手机号登录标识、短信验证码 |
| Identifiers（标识符） | User ID | Yes | No | App Functionality | 用户 uid（订单/内容归属） |
| User Content（用户内容） | Other User Content | Yes | No | App Functionality | 帖子文字/媒体、评论、私信、群聊、打卡记录 |
| Purchases（购买） | Purchase History | Yes | No | App Functionality | 订单号/商品/金额/交易号/IAP 收据 |
| Usage Data（使用数据） | Product Interaction | Yes | No | App Functionality | 点赞/关注/拉黑等互动记录 |
| Diagnostics（诊断） | Other Diagnostic Data | Yes | No | App Functionality | IP 地址（限流风控）、人机验证记录、异常行为标记 |

**不申报**（当前不收集）：Location、Health、Financial Info（我们接触不到支付宝/苹果侧的卡号余额等支付工具信息）、Browsing/Search History、Sensitive Info、Contacts、Crash Data（未接崩溃收集 SDK）。

**变更纪律**：接入崩溃收集 SDK、广告 SDK、统计 SDK 或新增收集类别时，先更新 14.1 → 同步 privacy-policy.html → 再按本表更新 ASC 申报。
| **2026-12-01 冲刺（私信列表头像跳主页，Pixel 7 AVD 实测）** | `dm_conversations_page.dart` `_buildEntry`：头像外包 InkWell（`customBorder: CircleBorder()` 圆形涟漪反馈，尺寸/样式/排版不动；内层命中优先，整项 InkWell 进聊天行为不变）；onTap 复用 UserProfilePage(uid: c.peerId)（与聊天页头像跳转同款写法），peerId≤0 静默不响应、已注销主页走现有兜底零新增；**自测**：uid23/密码 666666（用户误记 666666）登录生产，三条会话头像（火爆鸡翅翅翅翅/徽章测试号/船长27）分别跳对应主页且资料对得上，点会话项文字区仍进聊天、返回正常；`flutter analyze` 0 issues；commit 4dd793b 已推 GitHub main。⚠️ 环境实锤：自测在**本机** Android Studio 的 Pixel 7 AVD（emulator-5554，E:/Program/Android/SDK）——生产 ECS（8.210.145.212）无显示/KVM/SDK 跑不了 AVD，「服务器上的 AVD」不存在 |
| **2026-12-01 晚（iOS 2.0.1 版本号 + 官网落地页/APK + 图片闪烁修复，三连 commit）** | ①**iOS 版本号 2.0.0→2.0.1**（commit a4b5dbd）：Codemagic Build 6b0e1a05 IPA 成功但提交 ASC 被拒 90186（train '2.0.0' closed）+ 90062（ShortVersionString 须高于已批准 2.0.0）——已批准版本号占用，光升 build 无效；改 pubspec version 2.0.1+1（⚠️ codemagic.yaml 无 --build-name，短版本号读 pubspec；--build-number=$BUILD_NUMBER 全局覆盖 pubspec 的 +N，**build 号不用手动改**；Info.plist 走 $(FLUTTER_BUILD_NAME/NUMBER) 占位）；首推误改 build 1→2，amend 未推送提交修正为 +1；**未触发流水线，Codemagic 重跑由用户手动**；后续 90186/90062 修复提交仍卡 waiting（M1/M2 池紧张）→ 按客服建议 codemagic.yaml environment 段 pin `xcode: 26.5` 切有空位的机器池（commit 5ebf195，instance_type 实为 mac_mini_m1；yaml 无 triggering 段，重跑仍手动触发）；②**官网下载落地页 publish/index.html + release APK**（用户手动传 OSS idalanhai.top + ESA）：单文件零外部资源，**logo 必须用官方 App 图标 assets/images/icon.png（168px base64 内联，禁自造 SVG）**；苹果按钮固定 ASC 链接 target=_blank；安卓 href=/app/grandblue-v2.0.1.apk+download；`flutter build apk --release --build-name=2.0.1` 出包（dumpsys 实证 versionName 2.0.1 / versionCode 1，Android 未上架无重复）；publish/ 结构 1:1 对应 OSS 键（index.html 桶根 + app/ 子目录），**57MB 二进制不入 git**；③**评论区逐字输入图片闪烁修复**（commit f5d101a）：根因 = image_viewer.dart `SignedImageThumb`（StatelessWidget）FutureBuilder 的 future 在 build 里**每次新建实例**——详情页 `_onCommentChanged` 每字符 setState 整页 rebuild → FutureBuilder 回退 waiting → 图片闪占位符再重现；修复 = 改 StatefulWidget 在 initState/didUpdateWidget 持有同一 Future（postId/index 不变即复用）；AVD 实测三图帖输入 800 字全程图片稳定；**同类隐患全局预防 = MediaSignCache.urlFor Future 记忆化（未做，下轮可选）** |
| **2026-12-03（子回复末条空白 bug 根因+修复，commit 99e74b6）** | **根因**：详情页打开瞬间 `_prefetchReplies` 串行预热队列，末条一级评论（120）的 replies 请求排尾且无超时 → 挂起不返回（debugPrint 实证：无 got/无异常，纯 pending）→ thread 被建为空壳（total=3/list=0）→ **渲染条件 `comment_section.dart:712` 对「thread 存在但 list 空」完全失明**（两分支都不命中）→ 不渲染子回复也不渲染按钮 → 纯空白无重试入口。**修复**：①预热重写=并发限流≤3（worker 池）+ 单条 8s 硬超时（TimeoutException 捕获，on ApiException 之外单列）+ 预热中 thread.loading=true（渲染转圈）+ 失败/超时 `_threads.remove` 交兜底按钮接管（不留空壳）②渲染条件补第三分支 `t!=null && t.total>0 && t.list.isEmpty`（空壳也渲染加载圈/按钮）。**AVD 验证**：末条 120 折叠显示前 2 条+「查看余下 N 条回复」按钮 ✓；其余评论不受影响 ✓；analyze 0 issues。**教训**：①「fire-and-forget 队列」尾项最易挂死，逐条 await 串行队列 + 无超时 = 高危组合 ②「空集合态」渲染分支漏写是列表类 UI 的经典盲区——凡 thread/page/list 三态（有数据/空/加载中/失败）都要显式分支 ③dart http 包不走系统代理（mitm 抓包对 App 失效），App 报文证据只能靠代码内日志 |
| **2026-12-02（远程版本检查 + 强制更新弹窗，commit fc795f6）** | 新增 `lib/services/version_gate.dart`：启动匿名 GET `https://idalanhai.top/version.json`（OSS 桶根公共读单对象，用户自管上传/ACL），**整数 versionCode**（package_info_plus buildNumber，pubspec +N）比对 `minSupportedVersionCode`，低于则返回更新链接；**fail-open**：网络失败/超时 5s/非 200/解析失败/字段缺失一律 null 放行；策略调整只改 OSS JSON 无需发版。app.dart initState 挂检查 → 弹**不可关闭**更新框（barrierDismissible=false + PopScope canPop=false 拦返回键、无关闭按钮），「立即更新」按平台 launchUrl externalApplication（iOS=App Store id6794131987 / Android=官网）；**弹窗拆同步函数**（navigatorKey context 与 State.mounted 无关，避开 use_build_context_synchronously）。pubspec +package_info_plus ^8.3.0。**测试基建**：_configUrl 支持 --dart-define=VERSION_CONFIG_URL 覆盖（kDebugMode 守卫，release 恒生产）；publish/version.json 为生产值模板（min=2/latest=2，**改策略直接改这个再上传，勿传 min 异常值锁死用户**）。AVD 实测三轮：min=99 弹窗必现+不可关闭（点空白/返回键）+立即更新跳官网 ✓；min=1 正常进入 ✓；检查服务不可达 fail-open 正常进入 ✓；analyze 0 issues |
| **2026-12-01 冲刺（发帖正文上限 800→1500）** | composer_page.dart：maxLength 800→1500（:422）+ hint「最多1500字」+ 注释同步（:407/:425）；后端同步新增 1500 兜底（此前 800 是前端单点闸门，后端无校验）；Pixel_7 AVD 实测：计数器 0/1500、分段输入 1750 字截断停在 1500/1500；API 直调 1600 字→400「正文最多1500字」、1499 字发布成功落库后已删零脏数据；analyze 0 issues。commit 4dd8 见 git log |
| **2026-12-03 凌晨（远程版本检查 2.0.2 重打落地 + 子回复末条空白 bug 根因修复，commits 99e74b6/71c2bdc）** | ①**版本检查链路全绿**：生产 version.json 已上线（min=2/latest=2，AVD Chrome 实证），Android release 重打 versionCode=3/versionName=2.0.2（dumpsys 实证）覆盖 publish/app/grandblue-v2.0.2.apk；AVD 三轮实测（min=2 生产链路不弹 / min=99 mock 弹窗+返回键拦截+跳官网 / 死端口 fail-open）全过；**生产库测试账号体系**：uid 68+79~88 共 11 个测试号（昵称「测试号/测试号01-10」，密码 bcrypt 666666），清单已登记 §16，统计/画像/清理一律排除；②**子回复末条空白 bug 根因+修复（99e74b6）**：根因=详情页打开瞬间 `_prefetchReplies` 串行预热队列，末条一级评论（id=120）的 replies 请求排尾且无超时 → 挂起不返回（debugPrint 实证：无 got/无异常纯 pending）→ thread 空壳（total=3/list=0）→ 渲染条件 :712 对「thread 存在但 list 空」失明 → 纯空白无重试入口。修复：预热并发限流≤3（worker 池）+ 单条 8s 硬超时 + 预热中 loading=true 渲染转圈 + 失败/超时 `_threads.remove` 交兜底按钮接管 + 渲染补第三分支（空壳也渲染加载圈/按钮）。AVD 验证：末条 120 折叠显示前 2 条 +「查看余下 N 条回复」按钮，其余评论不受影响；analyze 0 issues。详见 §7 同日行 |
| **2026-12-03（强制更新弹窗复制链接兜底，iOS/安卓分治）** | `_showForceUpdateDialog`（app.dart）改造：①更新地址行**常显**在弹窗 content 内（sky 色小字 + 📄「复制」按钮），随时可复制不等跳转失败才出现——地址由 VersionGate 按平台分流（iOS=App Store 链接 https://apps.apple.com/cn/app/id6794131987 / Android=官网 https://idalanhai.top），iOS 天然不显示官网；②复制走 `Clipboard.setData` + 轻量 floating SnackBar（iOS「已复制，请在浏览器或 App Store 中打开」/ Android「已复制，请打开浏览器粘贴下载」），不弹大窗；③「立即更新」主按钮先 `canLaunchUrl` 再 `launchUrl(externalApplication)`，失败/异常兜底提示按平台区分（iOS「未能打开 App Store，请复制链接手动打开，或在 App Store 搜索本应用名更新」/ Android「未自动打开浏览器，请复制地址手动打开」，红色警示 SnackBar），地址行+复制按钮不受影响；④async gap 后用 `navCtx.mounted` 守卫（analyze lint 要求，勿用 State.mounted——root Navigator context 与 State 无关会被判 unrelated）。**版本比对逻辑/forceUpdate 不可关闭规则/后端零改动**；2.0.3-beta 私发包不接此逻辑，待正式发版随版本启用。AVD 验收：code=1 临时包触发弹窗（min=2），地址行常显 ✓、弹窗不可关闭 ✓、复制 SnackBar 与跳转见验收记录；analyze 0 issues |
| **2026-12-03（群聊轮询合并顺序错乱定位+修复，commit 152eec5）** | **根因**（只读排查，adb run-as pull 本地库直读实证）：`_pollNew` 拉最新20条 known-diff 后直接 `addAll(fresh)` 尾部追加，不校验 fresh 是否大于内存 max——服务端最新-20窗口下滑（消息被删/本地库碎片化空洞/换设备任一）时，窗口内本地缺失的旧消息被当 fresh 追加到尾部，破坏 msg_id 单调性（旧消息跑到列表最底部）。**修复**：①`_pollNew` 合并后整体 `sort(_msgIdOrder)`（未用「fresh>max 过滤」方案——会丢合法旧消息）②`_loadOlder` prepend 加保险重排③**哨兵比较器**：乐观发送 temp 气泡 msgId 为负数（-timestamp），直接 sort 会把「发送中」气泡拽到顶端，比较器用 int64 max 哨兵让 temp 恒排最后。**验收（AVD uid79 六条全过）**：错乱态重进+轮询后旧消息归位（…185→187残留→188残留→189→190 严格升序）；上滑旧消息带无重复无错位；uid80 API 发 192 轮询落底；发送回执原位（193）；杀进程重进 1.5s 秒出升序。**排查手法沉淀**：Flutter 本地库调试不必加临时日志——`adb exec-out run-as <pkg> cat app_flutter/xxx.db > f.db` pull 出来本地 python sqlite3 直读，更快更硬。**本地库清理 SOP**：force-stop → `run-as <pkg> rm -f app_flutter/group_chat_<uid>.db{,-journal,-wal,-shm}`（路径是 app_flutter/ 非 files/databases/）→ 重启进群自动重建拉最新20条。**生产善后**：验收消息 187/188、192/193 两轮定点删除（详见后端仓 AGENTS.md §6），本地库重建后无残留 |
| **2026-12-03（头像上传静默失败修复，commit 4435572）** | 华为 nova15 Pro/鸿蒙 7 报「选完图无转圈、无报错、不成功」（视频帧取证：相册 Photo Picker 正常弹出、裁剪页图片正常、点确认后回船长页无任何反馈）。根因：`compressAvatarBytes` 的 `compressWithList` 在该设备返回 null，代码 `if(out.isEmpty)` 对 null 调用抛 NoSuchMethodError 被宽 catch 吞掉，且「头像上传中…」SnackBar 在压缩阶段就未出现。修复（无机型特判）：①`compressAvatarBytes` 补 `out == null ||` 容错（与发帖链路 compressImage 统一）+ 防御性 `as Uint8List?` ②catch 拆分：MediaValidationException（图片处理失败文案）与网络/未知（上传失败文案）区分 ③裁剪页 `_decode` 失败的页内 12px 灰字升级为红底醒目 SnackBar。**未做（单独评估）**：pickImage imageQuality（透明 PNG 丢底）、permission_handler。AVD 动态验收受阻于 Photo Picker 拉起不稳定（pm clear 后权限残留），待真机复测。发帖「请求超时」（bug2）为独立故障点，待单独排查 |
| **2026-12-03（群聊消息本地 SQLite 持久化 v1，commit a947b6b）** | 进群先读本地秒渲染 + 后台补新，消除 0.5s 全网络转圈。**依赖**：+sqflite ^2.4.x +path_provider ^2.1.x（弃 drift/hive，与后端同栈）。**新组件 `lib/data/group_message_db.dart`**：messages 表（**msg_id 服务端全局自增直接作主键**，跨群唯一 append-only；无撤回无删除，deleted_at 留待撤回功能）+ group_meta 水位表（last_msg_id/last_content/last_at）+ idx_msg_group(group_id,msg_id)；**⚠️ group_id 是 TEXT**（服务端 'g001'~'g006' 字符串，任何按 INTEGER 建表的说法都是错的）。**账号隔离 = 按 uid 分库** `group_chat_<uid>.db`（path_provider 文档目录）：换账号天然隔离零串号，登出不删文件（同 uid 重登/杀进程重进秒命中）。**group_page.dart 重构**：_init 本地毫秒级先渲染（全屏转圈已删，本地空走轻量空态文案「正在打捞海域消息…」，_loading 语义=后台首拉未完成）；fetchGroupInfo 后台异步局部更新标题区；10s 轮询拉最新20条→INSERT OR REPLACE 落库→内存合并（断网静默保留本地）；上拉历史 before 游标结果落库；发送回执 upsertOne 落库（乐观气泡保留）。CloudGroupMessage 补 msgType 字段（服务端当前仅 text，图片/撤回留位）。**验收（AVD uid79 七条全过）**：首进本地空→空态→6s 渲染；杀进程重进 **1.5s 消息全出**（对比 6s）；断网进群零报错；发消息重进仍在；uid80 curl 发 msgId=188 → 10s 轮询自动合并不重复；上拉历史无错位。**TODO**：每群 500 条软上限清理（代码留 TODO）；after_msg_id 服务端增量接口（本期不做，服务端零改动）。**生产遗留**：验收产生的两条测试消息（msg_id 187/188）已当天定点删除（详见后端仓 AGENTS.md §6 同日行） |
| **2026-12-03（生产 g001 两条验收测试消息定点删除，仅删库不改代码）** | 群聊本地缓存验收在生产 g001 留两条测试消息（群无撤回接口）→ SSH root@8.210.145.212（~/.ssh workbuddy-grandblue-root 密钥）操作 sqlite3。**环境实锤：生产目录是 `/opt/grandblue`（grandblue.db + -wal/-shm），部署文档 §15.5 写的 `/opt/ugc-backend` 已过时不存在**；sqlite3 在服务器 /usr/bin/sqlite3。**流程**：①备份用 sqlite3 `.backup` 一致性快照（WAL 在线库勿裸 cp）→ /opt/grandblue/grandblue_20261203_114224.bak ②SELECT 核对 g001+uid79/80 仅 msg_id 187/188 两条 ③`DELETE FROM group_msg WHERE msg_id IN (187,188)` 写死数字 ④校验：残留零行、g001 总数 82→80、最新 6 条真实对话完好（189 黑水泽未受影响）；user_group_unread 未动（服务端动态 COUNT 自动重算）。**运维备忘**：本机 curl 打生产 API 需 `--ssl-no-revoke`（Windows schannel 吊销检查 CRYPT_E_REVOCATION_OFFLINE）；ssh 输出带 post-quantum 警告属正常噪音 |
| **2026-12-03（强制更新弹窗收尾点验：SnackBar 被遮挡修复 + canLaunchUrl 误杀主路径，commit 3d50f6a）** | **覆盖 fc795f6 行的②③两处（该行 SnackBar/canLaunchUrl 描述已过时勿照抄）**：①真问题 = 强制更新弹窗是压在 Scaffold 之上的 modal 路由，ScaffoldMessenger 的 SnackBar 画在 Scaffold 层被 dialog 盖住，用户实际看不到「已复制」→ 全部反馈改弹窗内呈现：复制按钮文字「复制」→「已复制 ✓」1.5s 还原（StatefulBuilder 弹窗内自持 copied/launchFailed 状态），跳转失败改 content 内红色警示文字（地址行+复制按钮保持可见），ScaffoldMessenger snack() 已删；②**真 bug**：12-03 加的 `canLaunchUrl` 前置在 Android 11+ 包可见性限制下对 https 恒 false（manifest `<queries>` 只有 PROCESS_TEXT，无 ACTION_VIEW+scheme https 声明）→「立即更新」主路径被误杀进失败分支（12-02 直调 launchUrl 能成功的原因）→ 修复 = 去 canLaunchUrl 前置，直调 launchUrl 用返回值判断（**勿再前置 canLaunchUrl，除非补 queries 声明**）。AVD 铁证：复制 logcat 双命中 + Chrome 地址栏粘贴实证 https://idalanhai.top；立即更新 launchUrl ok → Chrome 打开官网；返回键拦截弹窗仍在；失败分支红字可见。测试手法教训：Flutter 控件不进 uiautomator dump（无 TalkBack 时仅 1 节点），按预案改 debugPrint 命中验证 + 截图目测 tap。`--build-number=1` 测试包不提交；本改动不进 2.0.3-beta 私发包；analyze 0 issues |
| **2026-12-03 港口页图片磁盘缓存优化（commit ce37340）** | **选包**：cached_network_image_ce ^4.13.2（活跃维护社区分支，API 99% 兼容 drop-in，缓存层 hive_ce 替代 sqflite 免 platform channel，重列表零 jank）；未选原版 cached_network_image——2024-08 起约 2 年无人维护、300+ issue 堆积，虽近日发 4.1.1 复活但零社区浸泡时间。**通用组件** `lib/widgets/net_image.dart`（PostNetworkImage + AvatarNetworkImage 共用 _CachedNetImage 基座），接入 signed_image.dart / image_viewer.dart（含全屏预览器）/ user_avatar.dart 共 4 处渲染点；memCacheWidth 只传单轴（显示宽×DPR，LayoutBuilder 动态取，clamp 16~2048）避双轴变形，磁盘配图长边 1080、头像 128（CE 磁盘双轴同给按 max(resizeFactor) 比例缩放不变形，源码 default_cache_manager.dart:1026-1036 实证）。**签名 URL 已由 MediaSignCache._mapRenderUrl 剥 query，渲染 URL 恒为 https://img.idalanhai.com/\<path\>，cacheKey 直接用渲染 URL 无需二次去签名**；换头像靠 OSS 新 key（ugc/yyyyMMdd/时间戳-随机.ext）天然失效，无需主动 evict。自己帖图/自己头像与列表同一网络组件，「常驻不重载」来自 IndexedStack 保活（app.dart:302）+ ImageCache live 区，本次为增强不改路径。**铁证流程（Pixel 7 AVD，uid79 只读零写操作）**：①在线 4 屏下滑+4 屏回滑，已看图零转圈零占位；②断网往返，已看过的图直接显示（无网络仍显示即无重复请求，比 logcat 更硬——dart http 本不打 logcat）；③杀进程（内存 ImageCache 清零）→重进→列表拉到后立即断网→滑回之前看过的帖子全部正常显示，无网络+无内存缓存只能来自磁盘。analyze 0 issues，grandblue-server 零改动。**两个未实测项（留待后续，勿在只读验收里碰）**：①errorWidget 未现场命中（feed 第一轮全看过全有缓存），下次清一次磁盘缓存或找未缓存帖断网补验破损占位；②换头像新图立即显示仅走查 uploadAvatarFlow 全链路，留待专门写操作验证。**已知限制**：全屏预览器放大 2.5x 时按屏宽×DPR 降采样（磁盘副本 1080 上限），极放大清晰度略低于原 2048 解码，属流畅度换清晰度取舍，真机放大大图主观确认后再发版 |

| **2026-12-03（闹市五入口加载体验优化：内存保活 + SWR 快照 + 已读回写 + 红点解耦，commit 8deb6de）** | 日志获赞/评论获赞/评论回复/被@/私信五入口原来每次点击 push 新实例全屏转圈 0.5s。**新组件 `lib/services/notification_cache.dart`**：内存 Map\<uid:type\> 保活（同会话切入口秒开零转圈，不动路由）+ prefs SWR 快照（键 `dalanhai_notif_snap_<uid>_<type>` / `dalanhai_dm_conv_snap_<uid>`，**存完整列表项含 read + fetchedAt**，杀进程重开毫秒级先渲染）+ uid 分键隔离（换号不可见）+ `clearMem` 登出挂钩（session_store.clear）。**notification_list_page**：_hydrate 水合优先（内存→快照→首拉转圈）；静默刷新失败不清空不 toast；**已读本地回写**（markNotifRead/withRead 红点即时消不等重拉）；全部已读不再全量重拉。**dm_conversations_page** 同款水合沿用 15s 静默轮询（私信独立会话结构不套通知合并）。cloud_models 补 CloudNotification/CloudConversation toJson + withRead。**边界**：服务端通知接口无 after 游标（page/size offset 分页）→ 退化全量拉取 + id 去重合并，after_id 增量留 TODO；红点本就独立（unread 计数接口分离）仅确认。**验收（AVD uid23）**：来回切 1.2s 秒开/杀进程快照渲染（逐像素一致）/断网快照显示/uid79-80 真实点赞+@+私信增量插头无重复/点开消红即时+入口联动；测试互动验收后全清（取赞/删评/定点删通知 207,208+DM 42/会话 11，备份 grandblue_20261203_131427.bak，历史通知 105 核对时间戳后保留） |
| **2026-12-03（多图查看器滑动切页深色空帧闪烁 + 双指下滑黑屏修复，commit 0248940）** | **根因**（只读勘查：AVD 录屏 adb screenrecord + python cv2 逐帧 Laplacian/sat 分析，空帧=整帧纯色 lap≈0，**滑回已看页也闪**=销毁重建非纯预加载）：①PageView.builder 未开 allowImplicitScrolling（缓存宽 0）离屏页立即 dispose 滑回重建 ②每页 FutureBuilder future 在 build 内联 new（**f5d101a 只修了 SignedImageThumb，查看器页内漏修**）重建即回 waiting 深色占位+fadeIn 150ms ③无 precacheImage 邻页预取 ④onPageChanged 整页 setState 放大。**修复五件套**：①进查看器一次性 await 全部签名 URL 存 List，页内直取灭 waiting 帧 ②页码/缩放/拖拽改 ValueNotifier+ValueListenableBuilder 局部刷新 ③allowImplicitScrolling 保活 ±1 页 ④URL 就绪后 precacheImage 预取 ±1 页 ⑤查看器大图区占位改纯黑。**net_image.dart 加 viewerMode**：查看器内关 fadeIn、占位纯黑、不用 memCacheWidth（磁盘副本≤1080）——precache provider key 与渲染侧一致直接命中 ImageCache。**双指下滑黑屏**：Listener onPointerUp/Cancel 每根手指各触发一次，第一根 pop 关查看器后第二根再 pop 弹掉底下页面 → `_closing` 防重入只关一次 + `onPointerDown` 清零 _dragN（logcat 实证短滑残留 dragN=184 污染下次判定）。**验收（AVD uid23）**：连滑/滑回 117 帧零空帧（修复前同场景 4 次）；短滑\<130 弹回、全滑\>130 关闭回 feed；页码正确；双指场景 adb 无法注入靠防重入走查+用户手测。**手法沉淀**：录屏逐帧 cv2 定量分析比截图抓帧可靠；adb 双指手势无法 input 注入 |

| **2026-12-04（Android 2.0.3 发版：纯 OSS 自分发 + 路线 A 强制更新，commit 7c51eff）** | pubspec `2.0.3+4 → 2.0.3+5`（**code=4 被 2.0.3-beta 占用，正式发版用 5**；aapt 实证 versionCode=5 / versionName=2.0.3，59,063,368 字节）。**version.json schema 实锤（勿自造字段）**：字段仅 `latestVersionCode / minSupportedVersionCode / androidDownloadUrl / iosAppStoreUrl` 四个——客户端 VersionGate **只读 minSupportedVersionCode**（本地 code 低于才弹不可关闭强制窗），latestVersionCode 客户端不读纯档案值；无 versionName/changelog/forceUpdate/文件大小字段（changelog 无载体）。**路线 A 零代码改版**：生产 min 2→5（latest=5），code<5 安卓用户（2.0.2=3 / beta=4）启动即弹窗；**fail-open 固有边界 = 断网启动可绕过强制窗**（VersionGate 拉取失败/超时/解析失败一律放行，真阻断需改代码）；iOS 不受影响（TestFlight build 20 → code=20 ≥ 5）。**物料（publish/ 不入 git）**：`publish/app/grandblue-v2.0.3.apk` + `publish/version.json`（本地模板曾残留测试值 99/99 勿传生产）+ `publish/index.html`（三处 v2.0.2→v2.0.3，备份 index.html.bak-20261204）——**OSS 上传用户手动**（本机无 ossutil；APK 桶 dalanhai-apk-download 与官网桶分两个，勿传反）。**curl 三条验证全绿**（首页 302→index.html 含 2.0.3 零残留 / version.json latest=5 min=5 / APK 200 + Content-Length 精确一致，全加 --ssl-no-revoke）。**AVD 链路闭环**：code3 在线弹窗（返回键/点外部均不可关）→ 立即更新 → Chrome 官网 → 下载安装 code5；code3+飞行模式 fail-open 放行 → 恢复网络弹窗回归；AVD 最终态 2.0.3(code5)。**产品空白（待决策）**：VersionGate 无软提醒通道，min=5 时 2.0.2 用户收不到更新提示只能主动上官网；路线 B「latestVersionCode 软引导（安卓阻断/iOS 跳商店）」留档下期。**弹窗形态时间线澄清**：2.0.2 包（12-02 21:00 构建）早于地址行常显（79c7e0d 12-03 07:24 / 3d50f6a 07:37）→ 旧包精简弹窗属正确历史形态；兜底链接随 2.0.3 生效（code5≥min5 不弹窗，新 UI 为未来抬 min 时被锁用户准备）。**排障教训：AVD ping 100% loss 是宿主网络过滤 ICMP 的误诊**（路由表 table 1015 default via 10.0.2.2 正常，ping 8.8.8.8/百度全丢≠断网）——App 层 HTTPS 拉取成功才是网络真判据，别被 ping 骗着重启模拟器。同日 uid23 内容审核白名单上线（纯后端 f6903f1，前端零改动，详见后端仓 AGENTS.md §6） |
| **2026-12-05（查看器长按保存图片带水印，commits db21d5a + 18069ca 修正）** | **全内存合成+gal 入库**：新组件 `lib/services/image_save_service.dart`——下载原图（ESA 渲染直链，不用磁盘缓存副本保画质）→ dart:ui PictureRecorder+TextPainter 合成右下角水印（**中文水印必须 TextPainter 系统字体，image 包位图字体不支持 CJK**；描边层+填充层双写保深浅底可见）→ `gal ^3.0.1`（pub.dev 活跃维护，Android API 30+ MediaStore 免权限 / 29- 自动请求；iOS 仅需 NSPhotoLibraryAddUsageDescription，已配）`putImageBytes` 存相册，**无水印原图不落盘**。image_viewer.dart 内层 GestureDetector 挂 onLongPress（独立识别器与双击缩放/下滑关闭/横滑切页零冲突）→ BottomSheet「保存图片/取消」+ `_savingN` 遮罩防重入 + url null →「图片未加载完成」Toast；`_saveImage` 全失败路径映射中文提示（权限/存储不足/下载/合成，GalException 类型化）。**水印 =「大蓝海 · 发帖人昵称」（commit 18069ca 修正：禁止取保存人/fetchMe，作者信息由 PostImageGrid/showImageViewer 全链必填参数 authorUid+authorNickname 从 post.author 传入——勘查结论：评论无图（CloudComment 纯文本）、群聊/私信无查看器入口，作者恒为帖子作者；昵称空回退「船长+uid」与 displayName 同口径）**。**实测（uid80/uid23 AVD）**：深浅图水印可见不挡主体、保存人改名水印逐字节不变、双击/下滑/横滑手势零回归；相册测试图已清。**ADB 坑新增**：应用启动组件名 = applicationId `com.haohaixingchen.dalanhai`/类路径 namespace `com.kaitengguan.dalanhai` 双前缀缺一不可；`content delete` where 引号整条包 adb shell 双引号；改昵称测试走 API PATCH /api/user/nickname 免中文 IME。alert_toast.dart 补 `showSuccessToast`（绿色成功 Toast，showAlertToast 重构共用 `_showAccentToast` 行为不变） |
| **2026-12-05（双击底部 Tab 回顶+刷新：港口 d1bf4d2 + 船长 93605a0，航海志清辉 2026-12-04 提议，借鉴 X）** | **判定在导航回调层** app.dart `_onTabSelected`（唯一同时持有点击事件与选中态 `_tabIndex`；IndexedStack 下页面层收不到「已选中时重复点击」）——选中态 ≤300ms 二连击（时间戳窗口，消费后置 null 防三击拆两次）→ 并行发回顶+刷新两个全局信号；**严格只做已上线两 Tab**：港口 = `kPortScrollTopSignal`（新增）+ `kCloudFeedRefreshSignal`（既有，PortTab 已监听 → _refreshCloud 零新请求代码）；船长 = `kCaptainScrollTopSignal` + `kCaptainRefreshSignal`（均新增 cloud_feed.dart，与 kPostDeletedSignal 信号家族同款 ValueNotifier 自增——自增值恒变不漏触发）。页面侧：PortTab `_onScrollTopSignal` / CaptainTab `_onScrollTopSignal` 均守卫 `hasClients && offset>0` 才 animateTo(0, 300ms, easeOut)（顶部/无附着静默跳过，刷新信号独立互不阻塞）；船长刷新 = `Future.wait([_loadProfile(), _loadPosts()])` 与下拉 RefreshIndicator 完全同源（**勿把港口 kCloudFeedRefreshSignal 硬塞给船长**）。单击切换逻辑原样未动（未选中切换/选中停留零变化）。**验收（uid23/uid80 AVD，全程只读）**：中部双击回顶+刷新日志、顶部双击只刷新无报错、未选中仅切换、严格版单击截图逐字节不变、互测港口/船长无回归；analyze 0 issues。**测试手法教训：截图 md5 对比会被状态栏时钟跨分钟干扰**——同分钟内逐字节可比，跨分钟需人工比对内容（或裁掉状态栏再 hash） |

| **2026-12-07（群聊 v2 全量落地：阶段 1-6 + 只读勘查 + 图片磁盘缓存 + 生产部署联动 + Android 2.0.6 构建，commits 312e1af…e980ead + 6de1e47）** | ①**图片消息（先审后发）**：选图→双分支压缩（photo q65≤150KB / screenshot q80≤200KB，长边≤1080）→「审核中」占位气泡→PUT 直传 chat/（put-sign type=chat）→moderateImage 通过才落库，失败转失败态可重试/删除；气泡缩略图 thumbKey（300px/q60）/查看器大图 key（原图）分链路；`chat_image_service.dart` 上传管线 + `chat_link_util.dart` 外链白名单（25 主域，非白名单弹窗确认，尾部标点剥除）。②**撤回**：本人+2 分钟入口、服务端置空 content、本地渲染墓碑「xx 撤回了一条消息」。③**引用回复**：服务端 digest + 输入条上方引用条（图片用 thumbKey 小缩略图）+ 气泡内引用块 + 点引用块滚动定位高亮闪烁。④**仅自己可见删除**：纯本地 hidden 表（group_message_db 扩展），不落服务端。⑤**sticker 表情**：内置 Twemoji 14.0.2 两组×16=32 张共 118KB（assets/stickers + LICENSE CC-BY 4.0 署名齐全），`sticker_manifest.dart` 分组清单，协议只存 `{packageId,stickerId}` 零图片存储；面板=自定义嵌入式（Column 内 if(_showEmojiPanel)）。⑥**图片磁盘缓存（commit 6de1e47）**：`net_image.dart` 新增 ChatImageCacheManager（cached_network_image_ce DefaultCacheManager 子类，**CE 无 cacheKey 概念→独立 cacheDirectoryProvider/metadataDirectoryProvider 目录隔离**，不外溢帖子链路 TTL；stalePeriod=4 天兜底淘汰 + maxNrOfCacheObjects 500）+ ChatNetworkImage（thumb 磁盘副本 300px/viewer 1080px）；4 处 Image.network 全量替换；**硬约束（如实写明禁止误述）**：4 天 TTL 是兜底淘汰非精确过期——OSS chat/ 7 天真删不回写 expired，对象已删+本地有副本+TTL 未到窗口内（最坏≤4 天）显示旧图属已知行为非 bug；TTL 到期 validTill 失效→按 miss 真网络重校验→404→errorBuilder 灰块；本期不加 HEAD 严格校验；**技术坑：CE 主入口条件导出在分析期解析到 stub 分支（stub 构造缺 provider 参数）→ 直连 src/cache/default_cache_manager.dart + hide DefaultCacheManager 消歧义**。⑦**只读勘查 + 旧端复现**：迁移幂等（.backup 副本实测）/生产 schema 无冲突；线上全量旧端（Android v2.0.3+5 libapp.so 无 GroupImagePayload/stickerPayload 标记、iOS 2.0.1 同——VersionGate 仅 fc795f6 后构建内置）；旧端收新类型实测：sticker=1-2 行 JSON 直出、image=6 行 JSON 直出（气泡变高不撑爆）、撤回=空米色气泡、引用=丢引用块正文正常，**全不崩不白屏（观感问题）**；服务端按版本屏蔽不可行（无版本上报）；**ESA 边缘缓存发现：OSS 删对象后边缘节点数分钟仍吐旧图（节点间驱逐不同步）**。⑧**生产部署 d86403d**：备份 *.bak-20261207_215022 + DB 快照 → scp index.js+src/db.js 双文件同版本 → pm2 restart 自动迁移（559 条完整）→ 路由冒烟 401 拦截正常；业务级冒烟因生产无测试账号以本地 E2E 替代。⑨**Android 2.0.6+6 release 构建 + 签名升级链路实测**（v2.0.3 覆盖安装 2.0.6 成功=同签名；release 版游客态拉生产真实数据）。⑩**发版策略走法 A 拍板（详见仓 .workbuddy/memory/MEMORY.md）**：versionCode 锁 6——全功能定型+测试通过前本地反复构建均用 6（已构建 APK 未上传官网桶=code 6 未消耗）；**红线：code 6 上传 dalanhai-apk-download/app/ 前禁任何渠道分发，上传即锁定**；正式发版序=全功能定型→首次上传 code 6→下载链接实测可达→version.json latest=6+minSupported=6 一起抬（强制 Android code 3/5 升级；iOS 旧端无 VersionGate 不受影响）；当前 version.json 维持 latest=5/min=5（线上 code 5 放行）。**OSS 权限实锤：dalanhai-apk-download（官网桶=index.html+version.json+app/*.apk，香港）与 dalanhai-website-cn 均为只读凭证——APK 上传/version.json 更新历来用户手动**。AVD 验收：磁盘缓存首载落盘（缩略图 6995B×2+大图 44340B@485x1080 run-as 实查）/冷启动 mtime 未变零重下秒显/滚动回看内存命中/expired 短路灰块/404→灰块/TTL 到期清 metadata 后 thumb 200 重下成功，全过；analyze 0 issues |
| **2026-12-08（交互完善一批：版本号迁移 + 表情面板点空白关闭 + 长按复制 + 私信引用回复全链路 + 滚动修复，commits 1732ce7/9720699/da11f7c + 服务端 3c942c1）** | ①**版本号展示迁移**：captain_tab.dart 移除硬编码 'GRAND BLUE · V1.3'（恒显 1.3 根因=纯写死字符串）→ account_settings_page.dart 列表末尾（注销账号下）新增 _AppVersionFooter：FutureBuilder + PackageInfo.version 动态读 pubspec versionName（package_info_plus 既有依赖零新增），样式同原（textTertiary/11px/letterSpacing 2 居中），不显示 versionCode；AVD 联动实测（pubspec 临时 2.0.7→显示跟随→改回）。②**表情面板点空白关闭**：核查结论=自定义嵌入式面板非 ModalBottomSheet → 消息列表 Expanded(ListView) 外包 GestureDetector(onTap: 面板开时收起, behavior: translucent)——translucent 子手势优先：气泡 tap/查看器/长按不被抢夺、滑动=drag 不触发 onTap 不强制关闭；实测点空白收起✓点表情发送后面板保持✓滑动保持✓。③**消息长按菜单新增复制（群聊+私信）**：仅 msgType=text 且 content 非空白时显示（图片/表情/墓碑无复制项）；Clipboard.setData + showSuccessToast('已复制')，flutter services 原生零新依赖；群聊菜单序=复制/引用回复/撤回（本人2分钟）/删除（仅自己可见）。④**私信引用回复全链路（用户拍板「一起做」，打破「不改接口/存储」限制）**：服务端 v2.9.17（见后端仓 AGENTS.md，**已 push master 未部署生产**）+ 客户端：CloudDmMessage 加 replyToMsgId/replyTo（旧缓存/旧服务端兜底 null 不渲染）+ sendDm 可选参数 + dm_chat_page 引用条（missing 降级「原消息已被删除」）+ 气泡内引用块（样式对齐群聊 _quoteBlock 文本分支）+ _resolveDmReply 内存回查（本地缓存消息按 id 重建 digest，senderName=orig.mine?'我':peerNickname）+ 发送带 replyToMsgId 成功清引用条 + 本地缓存持久化 replyToMsgId（digest 不持久化）；API 实测：reply 落库+digest 下发✓伪造 replyToMsgId=999999 静默 null✓；**私信协议纯文本无图片消息，「私信图片仅引用」场景结构性不存在**。⑤**滚动修复（da11f7c）**：群聊 _loadOlder 旧补偿公式 jumpTo(maxExtent - pixels + 80) 在顶部触发时（pixels<60）≈新列表底部=「加载历史后自动跳至最新消息」bug → 换私信同款视口补偿（插入前记 oldPixels/oldMax，插入后 jumpTo(newMax - oldMax + oldPixels)）；**私信同族 bug 在 _reload**：10s 轮询无条件 _jumpBottom 把读历史用户拽底 → 改为仅合并后 last id 增大（真新消息）才滚底，空轮询保持阅读位置；_loadMore 补偿本就正确未动、群聊 _pollNew 仅 fresh.isNotEmpty 才滚底未动；AVD 验收：群聊历史加载前后视口逐内容一致✓群聊/私信新消息滚底✓私信滚顶 25s 空轮询原位保持✓分页边界 _reachedEnd 生效✓。**环境坑（复用价值高）**：仓库部分文件 CRLF——node 按行处理时行尾带 \r，字面锚点匹配/trim() 比较会静默失配（批量改代码先 strip \r 或行级扫描）；AVD input text 输入管道偶发系统性冻结（键盘弹不出，重启 App 无效，token 注入 run-as 直写 FlutterSharedPreferences.xml 是可靠替代）；AVD 滚动方向=**input swipe y小→y大（500→1900 手指下滑）才是滚向顶部看更早消息**；剪贴板内容验证用「长按输入框→粘贴气泡→回读」实锤（adb shell cmd clipboard 不可用）。全任务 analyze 0 issues |

---

## 15. 远期技术债：苹果 2027-04 合规（2026-12-02 记录，本次 2.0.2 不处理）

背景：2.0.2 (17)/(18) 上传 ASC 时弹出两条远期警告，现为 Warning，不影响本次审核，2027 年 4 月起变硬门槛，需在此之前完成。

### 15.1 ITMS-90725 — SDK 版本

- 现状：Codemagic 用 xcode: 26.5 / iOS 26.5 SDK 构建。
- 要求：2027-04 起须用 iOS 27 SDK（Xcode 27+）构建才能上传/提交。
- 动作：
  1. workflow environment.xcode 升到 27（或届时最新稳定版）。
  2. 升完本机 + Codemagic 双跑 release 验证。
  3. 注意：iOS 27 SDK 强制校验启动屏，Info.plist 须含 UILaunchStoryboardName / UILaunchScreen 等，缺失会报 ITMS-90870 Missing launch screen 直接拒收，升级前先核对。

### 15.2 ITMS-90068 — 最低部署目标

- 现状：部署目标 iOS 13.0。
- 要求：2027-04 起最低须 iOS 15.0+。
- 动作：
  1. ios/Runner 的 IPHONEOS_DEPLOYMENT_TARGET 从 13.0 改为 15.0。
  2. 检查 iOS 13/14 专属 API 是否需降级处理。
  3. 安卓侧不动。

时间节点：建议 2027-03 前完成留缓冲；本次 2.0.2 继续用 Xcode 26.5 提交，不要现在升。

---

## 16. 测试账号清单（非真实用户，2026-12-02 建档）

> 以下 uid 均为开发/测试用测试账号，**不是真实用户**。数据统计、用户画像、清理及线上操作时**一律排除**，避免被当作真实用户统计或误删。

| uid | 昵称（数据库实值） | 说明 |
|---|---|---|
| 24 | 杨笠 | 早期徽章内部测试号（account=badge-test-internal） |
| 25 | 邓紫棋 | 早期徽章内部测试号（account=badge-blank-internal） |
| 68 | 测试号 | 单建测试号，密码 666666 |
| 79 | 测试号01 | 批量测试号，密码 666666 |
| 80 | 测试号02 | 批量测试号，密码 666666 |
| 81 | 测试号03 | 批量测试号，密码 666666 |
| 82 | 测试号04 | 批量测试号，密码 666666 |
| 83 | 测试号05 | 批量测试号，密码 666666 |
| 84 | 测试号06 | 批量测试号，密码 666666 |
| 85 | 测试号07 | 批量测试号，密码 666666 |
| 86 | 测试号08 | 批量测试号，密码 666666 |
| 87 | 测试号09 | 批量测试号，密码 666666 |
| 88 | 测试号10 | 批量测试号，密码 666666 |

**汇总**：uid 24、25、68、79–88 共 **13 个**全部为测试账号（非真实用户）。

**备注**：
- 密码存储：bcryptjs `hashSync('666666', 10)`，与生产现有用户同款，非明文。
- 登录方式：密码登录页账号框输入 **uid 数字**（纯数字走 uid 分支，见 index.js 登录 isUidBranch）+ 密码 666666；account 字段占位值不作为登录账号。
- 后续新建测试号：优先**不指定 id**、由数据库自增分配，插完按昵称回查实际 uid，并**同步更新本清单**。
- 删除/清理测试号时按 **uid 与昵称双重核对**，严禁误伤真实用户。
