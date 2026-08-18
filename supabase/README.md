# Supabase 免费账号与数据持久化

## 1. 创建项目

在 Supabase 控制台创建项目。开发和小规模试用可以先使用 Free 套餐，但免费额度、
暂停策略和价格可能调整，请以 Supabase 当时的官方页面为准。

## 2. 创建数据表和 RLS

打开项目的 SQL Editor，执行：

`migrations/202608180001_user_snapshots.sql`

该迁移只创建 `user_snapshots` 表。每行主键都是 Supabase Auth 的用户 ID，四条 RLS
策略分别限制查询、新增、更新和删除只能操作当前登录用户自己的记录。

## 3. 配置邮箱登录

在 Authentication → Providers 中启用 Email。开发时可以关闭邮箱确认；正式环境建议
开启确认邮件，并配置正确的 Site URL 和 Redirect URLs。

## 4. 配置后端

从 Project Settings → API 复制 Project URL 和 Publishable Key，写入仓库根目录 `.env`：

```env
SUPABASE_URL=https://你的项目.supabase.co
SUPABASE_PUBLISHABLE_KEY=你的PublishableKey
AUTH_REQUIRED=true
```

后端使用 Publishable Key 调用 Supabase Auth 校验 Bearer Token，不需要 `service_role`。

## 5. 启动客户端

```powershell
cd apps/mobile
flutter run -d chrome --dart-define=AGENT_API_URL=http://localhost:8787 --dart-define=SUPABASE_URL=https://你的项目.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=你的PublishableKey
```

Supabase 会在客户端持久化登录会话。业务数据同时写入按用户 ID 隔离的 Hive 本地缓存和
`user_snapshots` 云端表。同步失败时本地数据仍会保留，可在设置页手动重试。

## 安全提醒

- Publishable Key 是供客户端使用的公开标识，不是管理员密钥。
- 永远不要把 `service_role` Key、OpenAI Key 或其他模型密钥写入 Flutter 或提交到 Git。
- 正式环境应设置 `AUTH_REQUIRED=true`，并只通过 HTTPS 暴露 API。
