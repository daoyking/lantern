// server/mail.js — OTP 投递抽象
//
// 开发/测试：打印到控制台。生产：替换为 SMTP/API（保留同一函数签名），
// 调用点只有 issueOtp → deliverOtp，替换时无需改路由。

export function deliverOtp(email, code, purpose) {
  const line = `[mail] to=${email} purpose=${purpose} code=${code}`;
  if (process.env.NOTCHISLE_MAIL === 'smtp') {
    // TODO(M5+)：接 SMTP / 邮件服务商；当前先落日志，保证调用链完整。
    console.log(line);
    return;
  }
  console.log(line);
}
