import 'package:flutter/material.dart';
import '../theme/colors.dart';

/// 隐私政策全文 — 唯一内容源（xiaomi/vivo 审核合规 V2.2）
///
/// 三处入口共用本文件，禁止各自维护副本：
/// 1. 首次启动同意页（privacy_consent_gate.dart，consentMode）
/// 2. 登录页《隐私政策》链接（agreement_page.dart → PrivacyPolicyPage）
/// 3. 账号设置页「隐私政策」入口（account_settings_page.dart）
/// 4. 对外公示网页：github Pages（Apple/华为口径）与 dalanhaiapp.com（OPPO/小米/vivo 口径，自有备案域名）双部署，均与本文件逐字同口径
///    内容逐字同口径——网页是商店申报链接，小米要求三者一致。
/// 改动本文件后必须同步网页版并重新提交商店。
class PrivacySection {
  final String title;
  final List<String> paragraphs;
  const PrivacySection(this.title, this.paragraphs);
}

const String kPrivacyPolicyMeta = '生效日期：2027年1月2日 · 版本 V2.4';

const String kPrivacyPolicyOnlineUrl =
    'https://dalanhaiapp.com/privacy-policy.html';

const List<PrivacySection> kPrivacyPolicySections = [
  PrivacySection('App 基本信息', [
    'App 名称：大蓝海（GRAND BLUE）',
    '开发者：杭州浩海星辰数字科技有限公司',
    '联系方式：客服微信 abccba978 · 邮箱 gktvipyx@163.com',
  ]),
  PrivacySection('一、我们收集的信息', [
    '1. 账号信息：登录标识（手机号或邮箱）、账号类型、昵称、头像、用户编号、注册与登录时间。密码仅以单向加密（bcrypt）形式存储，我们无法看到您的明文密码。',
    '2. 打卡记录：各岛屿的打卡日期与连续天数（您主动打卡产生）。',
    '3. 发布内容：您主动发布的帖子文字与图片/视频、评论、@提及等用户生成内容。',
    '4. 互动数据：点赞、关注/粉丝关系、举报记录、拉黑名单、私信与群聊消息。',
    '5. 订单信息：使用「支持开发者」功能时产生的订单号、商品与金额、订单状态、支付渠道交易号（详见「九、支付与订单」）。',
    '6. 支持记录：支持者纪念徽章的获取时间；您的累计支持金额仅您本人可见，绝不向其他用户展示。',
    '7. 安全风控：IP 地址（访问限流与风控分级）、人机验证记录、异常行为标记、验证码发送日志、登录会话令牌。',
  ]),
  PrivacySection('二、信息的使用方式', [
    '1. 上述信息仅用于：提供核心服务（打卡与社区功能）、内容安全审核、防刷防攻击风控、支付订单发货与对账、账号找回与注销。',
    '2. 我们不会将您的信息用于：用户画像广告、数据挖掘转售、任何与产品功能无关的场景。我们绝不出售您的个人信息。',
  ]),
  PrivacySection('三、收集方式与范围', [
    '1. 以上信息经 HTTPS 加密传输，存储于加密服务器。',
    '2. 收集范围以实现上述功能所必需为限，遵循最小必要原则。',
  ]),
  PrivacySection('四、个人信息保护措施', [
    '1. 身份鉴别：密码采用 bcrypt 单向加密存储，我们无法查看您的明文密码；登录采用双 Token 会话机制（访问令牌 7 天 + 刷新令牌 30 天），支持令牌吊销与异常登录退出。',
    '2. 数据加密：全部数据经 HTTPS 加密传输，敏感信息（如密码）以加密哈希形式存储。',
    '3. 访问控制：接口按登录态严格鉴权（未登录仅开放只读的媒体签名通道），用户间数据双向拉黑隔离，功能权限按最小必要原则授予。',
    '4. 恶意代码防范：上传文件严格校验类型与大小，用户生成内容先审后发（接入专业内容安全服务），服务端依赖受控管理并保持更新。',
    '5. 安全审计：记录验证码发送日志、登录会话令牌与异常行为标记（访问限流与风控分级），封禁等处置全程留痕并定期核查。',
  ]),
  PrivacySection('五、本地存储说明', [
    '1. 为记住您的打卡进度，App 同时会在您的设备本地保存打卡进度镜像与显示偏好设置。',
    '2. 退出登录、切换账号或注销账号时，账号维度的本地数据会自动清空。卸载 App 或清除 App 数据将清除所有本地信息。',
  ]),
  PrivacySection('六、App 运行所需权限及用途', [
    '1. 联网权限（INTERNET）：访问服务器、加载内容与完成支付。',
    '2. 网络状态（ACCESS_NETWORK_STATE / ACCESS_WIFI_STATE）：检测网络连接，保障请求正常。',
    '3. 通知权限（POST_NOTIFICATIONS，Android 13+）：接收私信与互动提醒。',
    '4. 存储写（WRITE_EXTERNAL_STORAGE，仅 Android 10 及以下）：保存图片到相册。',
    '5. 振动（VIBRATE）：系统震动反馈。',
    '6. 支付组件（com.android.vending.BILLING）：支付组件基础声明，安卓实际支付由支付宝 SDK 完成。',
    '7. 相册读取（READ_MEDIA_IMAGES / READ_MEDIA_VISUAL_USER_SELECTED，Android 13+；READ_EXTERNAL_STORAGE，Android 12 及以下；iOS 为相册访问权限）：在发帖选择图片、设置头像时，读取您在 App 内选图器中主动选中的照片，不扫描、不上传整个相册。',
    '8. 我们不申请定位、相机、通讯录等敏感权限。拒绝相册授权不影响您使用基础打卡与浏览功能，发帖仍可通过系统相册选择器选择图片。',
  ]),
  PrivacySection('七、第三方服务与数据流转', [
    '1. 阿里云对象存储（OSS）：用户媒体文件存储（头像、帖子图片/视频）——传输媒体文件本身。',
    '2. 阿里云内容安全：用户生成内容的文本/图片/视频合规审核——传输待审核的文本与媒体。',
    '3. 阿里云短信：注册与找回密码验证码——传输手机号、验证码。',
    '4. 邮件服务（SMTP）：邮箱验证码与密码找回——传输邮箱地址、验证码。',
    '5. 支付宝 APP 支付客户端 SDK（仅 Android）：「支持开发者」App 支付——传输订单号、金额（由支付宝 SDK 直连支付宝完成支付）。',
    '6. Apple App Store（仅 iOS）：「支持开发者」App 内购——传输支付收据（用于验签发货后留档）。',
    '除完成上述功能所必需外，我们不会向任何第三方共享您的个人信息。',
  ]),
  PrivacySection('八、第三方 SDK 目录', [
    'SDK 名称：APP 支付客户端 SDK',
    '开发者：支付宝（杭州）信息技术有限公司',
    'SDK 隐私政策链接：https://opendocs.alipay.com/open/54/01g6qm#%E6%94%AF%E4%BB%98%E5%AE%9D%20App%20%E6%94%AF%E4%BB%98%E5%AE%A2%E6%88%B7%E7%AB%AF%20SDK%20%E9%9A%90%E7%A7%81%E6%94%BF%E7%AD%96',
    '收集信息目的：实现支付宝支付能力，完成订单支付、支付结果校验',
    '收集信息范围：设备信息、支付相关交易信息（遵循支付宝官方最小必要采集）',
  ]),
  PrivacySection('九、支付与订单（「支持开发者」功能）', [
    '1. 「支持开发者」为完全自愿的公益支持入口，支付成功后仅发放一枚电子纪念徽章，不解锁任何额外功能、权益或曝光加成。',
    '2. Android 端通过支付宝 App 支付完成，支付结果由支付宝服务器异步通知我们的服务器；iOS 端通过 Apple App Store 内购（IAP）完成，购买完成后 App 会将苹果生成的支付收据上传至我们的服务器，向苹果官方验签接口核实后为您发放纪念徽章。',
    '3. 我们收集的订单数据：商户订单号、用户编号、商品标识与金额、订单状态、支付渠道交易号；苹果内购额外保存支付收据原文与苹果交易号（仅用于验签、防重放与补单）。',
    '4. 订单数据仅用于发货（发放纪念徽章）、对账与异常补单；您在支付宝/苹果侧的账户余额、银行卡等支付工具信息，我们完全接触不到。',
    '5. 超过 30 分钟未支付的订单将自动关闭；重复的支付通知与收据将被幂等拦截，不会重复发放或重复扣费。',
    '6. 我们强烈建议未成年人不进行任何消费；若您是未成年人的监护人并发现异常消费，请通过「联系我们」与我们沟通。',
  ]),
  PrivacySection('十、内容安全与社区管理', [
    '1. 为维护社区环境，您发布的内容会经过自动过滤技术与人工巡查相结合的方式管理（详见 App 内「航海守则」）。违规内容将被移除，违规账号将被封禁。举报会在 24 小时内响应。',
  ]),
  PrivacySection('十一、账号注销', [
    '1. 您可在 App 内（船长 Tab → 账号设置 → 注销账号）随时注销。注销后您的账号将进行匿名化处理：账号标识、昵称、头像与发布内容脱钩，无法再关联到您本人。',
  ]),
  PrivacySection('十二、未成年人保护', [
    '1. 本 App 定位为习惯记录工具，年龄分级 12+。我们不会故意收集未成年人的个人信息，也不设任何面向未成年人的营销设计。监护人可通过「联系我们」提出处理请求。',
  ]),
  PrivacySection('十三、政策变更与首次启动同意', [
    '1. 您首次打开 App 时，我们会弹出本隐私政策全文供您阅读：点击「同意」后我们才开始提供在线服务并处理您的个人信息；点击「拒绝」将退出 App。',
    '2. 若后续数据处理方式发生变化（新增第三方服务、新增收集类别等），我们会修订本政策并再次通过弹窗或 App 内通知征求您的同意。',
  ]),
  PrivacySection('十四、你的权利', [
    '1. 随时注销账号并获得匿名化处理；',
    '2. 自助找回密码；',
    '3. 通过举报/拉黑功能保护自己；',
    '4. 就本政策任何内容向我们提问，我们将在 15 个工作日内回复。',
  ]),
  PrivacySection('十五、联系我们', [
    '1. 客服微信：abccba978',
    '2. 邮箱：gktvipyx@163.com',
    '3. 在线版本：$kPrivacyPolicyOnlineUrl',
  ]),
];

/// 隐私政策全文渲染体（首启同意页与浏览页共用）
/// consentMode=true 时在底部提供「同意/拒绝」并拦截返回键（拒绝即退出）
class PrivacyPolicyView extends StatelessWidget {
  final bool consentMode;
  final VoidCallback? onAgree;
  final VoidCallback? onRefuse;

  const PrivacyPolicyView({
    super.key,
    required this.consentMode,
    this.onAgree,
    this.onRefuse,
  });

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return PopScope(
      // 同意闸门：返回键等同「拒绝」——不允许绕过同意进入 App
      canPop: !consentMode,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop && consentMode) onRefuse?.call();
      },
      child: Scaffold(
        backgroundColor: AppColors.abyss,
        appBar: AppBar(
          centerTitle: true,
          automaticallyImplyLeading: !consentMode,
          leading: consentMode
              ? null
              : IconButton(
                  icon: const Icon(Icons.arrow_back, color: AppColors.gold),
                  onPressed: () => Navigator.of(context).pop(),
                ),
          title: const Text('隐私政策',
              style: TextStyle(
                color: AppColors.gold,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              )),
        ),
        body: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Text(kPrivacyPolicyMeta,
                          style: const TextStyle(
                              color: AppColors.textTertiary, fontSize: 12)),
                    ),
                    const SizedBox(height: 16),
                    for (final section in kPrivacyPolicySections) ...[
                      Text(section.title,
                          style: const TextStyle(
                              color: AppColors.gold,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              height: 1.5)),
                      const SizedBox(height: 6),
                      for (final p in section.paragraphs)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(p,
                              style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 13,
                                  height: 1.7)),
                        ),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ),
            if (consentMode)
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xFF04101F)],
                    stops: [0, 0.25],
                  ),
                ),
                padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + bottomInset),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onRefuse,
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.sub),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('拒绝',
                            style: TextStyle(
                                color: AppColors.textSecondary, fontSize: 15)),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: FilledButton(
                        onPressed: onAgree,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: const Color(0xFF1A1208),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: const Text('同意',
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
