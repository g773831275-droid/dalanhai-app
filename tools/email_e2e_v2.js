// 邮箱登录长期在线端到端复核 v2（真实 Gmail 送达链路 + 轮换/防重放 + 清理，2026-12-21）
// 在 /opt/grandblue 下执行: node email_e2e_v2.js
const { execSync } = require('child_process');
const BASE = 'https://api.idalanhai.com/api';
const CURL = `curl -sk --resolve api.idalanhai.com:443:127.0.0.1 --max-time 40`;
const EMAIL = 'g773831275@gmail.com'; // uid18 雷神（考研版），既有账号不会自动建号

function sh(cmd) { return execSync(cmd, { encoding: 'utf8' }); }
function curl(args) { return sh(`${CURL} ${args}`).trim(); }
function db(q) { return sh(`sqlite3 /opt/grandblue/grandblue.db "${q}"`).trim(); }
function decJwt(t) {
  const p = t.split('.')[1].replace(/-/g, '+').replace(/_/g, '/');
  return JSON.parse(Buffer.from(p, 'base64').toString('utf8'));
}
const TEST_START = db("SELECT datetime('now','localtime','-3 minutes')"); // 时间窗起点（会话清理用）

// ① 人机验证：取算术题并自动作答
const cap = JSON.parse(curl(`-X GET ${BASE}/captcha/challenge`)).data;
const m = cap.question.match(/(\d+)\s*([+\-])\s*(\d+)/);
if (!m) { console.error('算术题解析失败:', cap.question); process.exit(1); }
const answer = m[2] === '+' ? Number(m[1]) + Number(m[3]) : Number(m[1]) - Number(m[3]);
console.log(`== ① 人机验证 ${cap.question} = ${answer} ==`);

// ② 发码（真实 Gmail 送达）
const sendRaw = curl(`-X POST ${BASE}/email/code -H 'Content-Type: application/json' -d '{"email":"${EMAIL}","captchaId":"${cap.captchaId}","captchaAnswer":"${answer}"}'`);
console.log('== ② 发码 ==', sendRaw);
const send = JSON.parse(sendRaw);
if (send.code !== 200 && send.code !== 0) { console.error('发码失败:', send.msg); process.exit(2); }

// ③ 从 DB 读码（免收信人转告）
const code = db(`SELECT code FROM verify_codes WHERE account='${EMAIL}' AND purpose='login' ORDER BY id DESC LIMIT 1`);
console.log('== ③ DB 读码 ==', code ? '取到' : '未取到');
if (!code) process.exit(3);

// ④ 邮箱验证码登录
console.log('\n== ④ POST /api/email/login ==');
const loginRaw = curl(`-X POST ${BASE}/email/login -H 'Content-Type: application/json' -d '{"email":"${EMAIL}","code":"${code}"}'`);
console.log('resp:', loginRaw.slice(0, 160) + ' ...');
const login = JSON.parse(loginRaw);
if (login.code !== 200 && login.code !== 0) { console.error('[FAIL] 登录失败:', login.msg); process.exit(4); }
const d = login.data || {};
console.log('data keys:', Object.keys(d).join(','));
if (!d.token || !d.refreshToken) { console.error('[FAIL] token/refreshToken 缺失'); process.exit(5); }
console.log('[PASS] 响应含 token + refreshToken');
const acc = decJwt(d.token), ref = decJwt(d.refreshToken);
const accMin = (acc.exp - acc.iat) / 60, refDay = (ref.exp - ref.iat) / 86400;
console.log(`access: ${accMin.toFixed(0)}min uid=${acc.uid || acc.id} | refresh: typ=${ref.typ} ${refDay.toFixed(1)}d sid=${ref.sid}`);
console.log(Math.abs(accMin - 120) < 5 && Math.abs(refDay - 90) < 1 && ref.typ === 'refresh' ? '[PASS] 120min/90d/typ=refresh 全对' : '[FAIL] token 参数异常');
console.log('captain uid/nickname:', d.captain && (d.captain.id ?? d.captain.uid), d.captain && d.captain.nickname);
const origRefresh = d.refreshToken;
const origAcc = d.token;

// ⑤ refresh 轮换（打印原始响应，兼容 ok() 未知 code 字段）
console.log('\n== ⑤ POST /api/refresh 轮换 ==');
const r1Raw = curl(`-X POST ${BASE}/refresh -H 'Content-Type: application/json' -d '{"refreshToken":"${origRefresh}"}'`);
console.log('resp:', r1Raw.slice(0, 200));
const r1 = JSON.parse(r1Raw);
const r1Data = r1.data || {};
if (!r1Data.token || !r1Data.refreshToken) { console.error('[FAIL] refresh 未返回新 token 对'); process.exit(6); }
const acc2 = decJwt(r1Data.token), ref2 = decJwt(r1Data.refreshToken);
console.log(`[PASS] 轮换成功: 新 access ${(acc2.exp - acc2.iat) / 60}min, 新 refresh typ=${ref2.typ} ${((ref2.exp - ref2.iat) / 86400).toFixed(1)}d sid=${ref2.sid}`);
console.log(ref2.sid !== ref.sid ? `[PASS] 会话轮换: ${ref.sid} → ${ref2.sid}` : '[FAIL] sid 未轮换');

// ⑥ 旧 refreshToken 重放（防重放）
console.log('\n== ⑥ 旧 refreshToken 重放 ==');
const r2Raw = curl(`-X POST ${BASE}/refresh -H 'Content-Type: application/json' -d '{"refreshToken":"${origRefresh}"}'`);
console.log('resp:', r2Raw.slice(0, 160));
const r2 = JSON.parse(r2Raw);
const r2Data = r2.data || {};
console.log(!(r2Data.token && r2Data.refreshToken) ? '[PASS] 旧 refreshToken 重放被拒' : '[FAIL] 旧 refreshToken 重放成功=严重漏洞');

// ⑦ 新 access 打业务接口
console.log('\n== ⑦ 新 access 打 /api/user/me ==');
const meRaw = curl(`${BASE}/user/me -H 'Authorization: Bearer ${r1Data.token}'`);
console.log('resp:', meRaw.slice(0, 200));
let me; try { me = JSON.parse(meRaw); } catch (e) {}
console.log(me && me.data ? '[PASS] 新 access 业务可用 uid=' + (me.data.id ?? me.data.uid) : '[FAIL] 业务接口失败');
// 旧 access 是否已随轮换失效
const meOld = curl(`${BASE}/user/me -H 'Authorization: Bearer ${origAcc}'`);
let meOldJ; try { meOldJ = JSON.parse(meOld); } catch (e) {}
console.log(!(meOldJ && meOldJ.data) ? '[PASS] 旧 access 已失效（轮换即作废）' : '[WARN] 旧 access 仍可用（7d/2h exp 内滑动？需结合语义判断）');

// ⑧ 会话落库核对 + 清理（登出 + 测试窗内会话全部吊销）
console.log('\n== ⑧ 会话核对与清理 ==');
console.log('测试窗内 sessions(user_id IN 18,604):');
console.log(db(`SELECT jti, user_id, revoked, created_at, datetime(expires_at/1000,'unixepoch','localtime') FROM sessions WHERE user_id IN (18,604) AND created_at >= '${TEST_START}' ORDER BY created_at`));
curl(`-X POST ${BASE}/logout -H 'Authorization: Bearer ${r1Data.token}' -H 'Content-Type: application/json' -d '{"refreshToken":"${r1Data.refreshToken}"}'`);
db(`UPDATE sessions SET revoked=1 WHERE user_id IN (18,604) AND created_at >= '${TEST_START}' AND revoked=0`);
console.log('清理后（全部 revoked=1）:');
console.log(db(`SELECT jti, user_id, revoked, created_at FROM sessions WHERE user_id IN (18,604) AND created_at >= '${TEST_START}' ORDER BY created_at`));
console.log(db(`UPDATE verify_codes SET used=1 WHERE account IN ('${EMAIL}','modtest_210109@test.com') AND purpose='login' AND used=0; SELECT 'codes marked used' AS x`));
console.log('\n== 完成 ==');
