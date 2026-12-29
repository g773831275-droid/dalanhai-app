import 'package:flutter/material.dart';
import '../theme/colors.dart';

/// 协议详情页 — 纯展示（华为合规：登录页可点文本进入，仅浏览全文）
/// 无「同意并继续」/「不同意」按钮，唯一同意入口 = 登录页勾选框
class AgreementPage extends StatelessWidget {
  /// true = 隐私政策；false = 航海守则
  final bool isPrivacy;

  const AgreementPage({super.key, required this.isPrivacy});

  static Future<void> show(BuildContext context, {required bool privacy}) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AgreementPage(isPrivacy: privacy)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.gold),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          isPrivacy ? '隐私政策' : '航海守则',
          style: const TextStyle(
            color: AppColors.gold,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(10),
            ),
            child: isPrivacy
                ? const Text.rich(
                    _privacySpan,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textPrimary,
                      height: 1.8,
                    ),
                  )
                : const Text.rich(
                    _eulaSpan,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textPrimary,
                      height: 1.8,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// 守则全文（与 H5 #maskEULA / eula_dialog 文案逐字一致，勿改动）
const TextSpan _eulaSpan = TextSpan(
  children: [
    TextSpan(text: '欢迎使用大蓝海。使用港口、发帖、评论等功能即表示你同意以下守则：'),
    TextSpan(text: '\n\n'),
    TextSpan(
      text: '1. 内容规范',
      style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
    ),
    TextSpan(text: '：本应用对色情、暴力、歧视、骚扰及违法内容持零容忍态度。严禁发布此类信息及他人隐私。'),
    TextSpan(text: '\n\n'),
    TextSpan(
      text: '2. 用户行为',
      style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
    ),
    TextSpan(text: '：尊重其他船员，禁止辱骂、人身攻击、刷屏骚扰。'),
    TextSpan(text: '\n\n'),
    TextSpan(
      text: '3. 内容管理与过滤',
      style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
    ),
    TextSpan(text: '：为了维护社区环境，本 App 采用自动过滤技术与人工巡查相结合的方式对内容进行管理。'),
    TextSpan(text: '\n\n'),
    TextSpan(
      text: '4. 举报与拉黑',
      style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
    ),
    TextSpan(text: '：遇到不良内容或用户，请使用举报或拉黑功能。我们承诺在 24 小时内响应举报，核实后移除违规内容并封禁违规账号。'),
    TextSpan(text: '\n\n'),
    TextSpan(
      text: '5. 违规处理',
      style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
    ),
    TextSpan(text: '：违规用户将被立即拉黑、内容移除，严重者永久封禁。'),
  ],
);

/// 隐私政策全文（与 account_settings_page §14 版文案逐字一致，勿改动）
const TextSpan _privacySpan = TextSpan(
  children: [
    TextSpan(text: 'App 名称：大蓝海\n'),
    TextSpan(text: '开发者：杭州浩海星辰数字科技有限公司\n\n'),
    TextSpan(text: '我们仅收集运行为您提供服务所必需的信息：\n'),
    TextSpan(text: '· 账号信息：登录标识（手机号/邮箱）、昵称、头像\n'),
    TextSpan(text: '· 使用数据：打卡记录、您主动发布的日志与互动内容\n'),
    TextSpan(text: '· 订单信息：「支持开发者」的订单号、金额与支付交易号（仅用于发货与对账）\n'),
    TextSpan(text: '· 安全信息：IP 地址与异常行为记录（仅用于防刷防攻击）\n\n'),
    TextSpan(text: '收集方式与范围：以上信息经 HTTPS 加密传输，存储于加密服务器，'),
    TextSpan(text: '仅用于内容审核、风控与支付发货，绝不出售您的个人信息，也不将其用于广告营销。\n\n'),
    TextSpan(text: 'App 运行所需权限及用途：\n'),
    TextSpan(text: '· 联网权限（INTERNET）：访问服务器、加载内容与完成支付\n'),
    TextSpan(text: '· 网络状态（ACCESS_NETWORK_STATE / ACCESS_WIFI_STATE）：检测网络连接，保障请求正常\n'),
    TextSpan(text: '· 通知权限（POST_NOTIFICATIONS，Android 13+）：接收私信与互动提醒\n'),
    TextSpan(text: '· 存储读写（READ/WRITE_EXTERNAL_STORAGE，仅 Android 10 及以下）：保存图片到相册\n'),
    TextSpan(text: '· 振动（VIBRATE）：系统震动反馈\n'),
    TextSpan(text: '· 支付组件（com.android.vending.BILLING）：支付组件基础声明，安卓实际支付由支付宝 SDK 完成\n'),
    TextSpan(text: '· 相册选图经系统选择器完成，无需额外权限；我们不申请定位、相机、通讯录等敏感权限\n\n'),
    TextSpan(text: '第三方服务：阿里云（文件存储/内容安全审核/短信验证码）、'),
    TextSpan(text: '支付宝 APP 支付客户端 SDK（安卓支付；开发者：支付宝（杭州）信息技术有限公司；'),
    TextSpan(text: 'SDK 隐私政策：opendocs.alipay.com；收集设备信息与支付交易信息，用于订单支付与结果校验）、'),
    TextSpan(text: '苹果（iOS 内购）。我们绝不向第三方出售您的个人信息；您的累计支持金额仅您本人可见。\n\n'),
    TextSpan(text: '您可随时注销账号（数据将匿名化处理），也可使用举报与拉黑功能保护自己。'),
  ],
);
