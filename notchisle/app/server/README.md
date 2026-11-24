# NotchIsle API（M3）

Node 26 + Hono + node:sqlite。模拟支付版（payments.provider = 'simulated'）。

## 运行

```bash
pnpm api          # http://127.0.0.1:5174（dist 存在时同端口托管静态站）
pnpm test:api     # 18 个契约冒烟测试（内存库，零网络）
```

环境变量：

| 变量 | 说明 |
|---|---|
| `PORT` | 监听端口，默认 5174 |
| `NOTCHISLE_DB` | SQLite 路径，默认 `server/data/notchisle.db`；测试用 `:memory:` |
| `NOTCHISLE_DEV` | 默认开发模式：send-otp 响应带 `devCode`；设为 `0` 关闭 |
| `NOTCHISLE_MAIL` | 默认控制台打印验证码；`smtp` 为生产预留 |

## 端点（/api 前缀）

鉴权：`send-otp` → `verify-otp`（或 `register-free-customer`）→ `sessionToken`（90 天）。
Portal 端点统一 `{email, sessionToken}` 双字段。

- 鉴权：send-otp / verify-otp / register-free-customer
- 面板：get-dashboard-data
- 设备：update-devices / portal-deregister-device / delete-revoked-device
- 许可证：regenerate-license-key
- 资料：send-profile-otp / update-profile / send-action-otp
- 订阅：cancel-subscription / upgrade-plan / preview-proration
- 支付方式：add-payment-method / set-default-payment-method / delete-payment-method / update-billing
- 反馈：submit-priority-feedback
- 结账：preview-invoice / create-subscription（模拟即时成功）

价格表见 `server/plans.js`（分）：免费 0 / 基础 ¥68 / 专业 ¥98 / 旗舰 ¥128 每月，加设备 +¥20/25/30。
