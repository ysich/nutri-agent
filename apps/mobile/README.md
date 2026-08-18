# Nutri Agent Flutter 客户端

Nutri Agent 的 Flutter 客户端，当前支持 Web，并为 Android 和 iOS 平台预留扩展空间。

## 运行 Web 版本

先在仓库根目录启动 API：

```powershell
npm run dev
```

然后在本目录运行客户端：

```powershell
flutter pub get
flutter run -d chrome --dart-define=AGENT_API_URL=http://localhost:8787 --dart-define=SUPABASE_URL=https://你的项目.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=你的PublishableKey
```

不传 Supabase 参数时会进入本地访客模式，数据只保存在当前浏览器或设备。传入参数后，
应用要求邮箱登录，并把 Hive 本地缓存与账号对应的 Supabase 云端快照同步。

## 构建 Web 版本

```powershell
flutter build web --dart-define=AGENT_API_URL=https://你的API域名 --dart-define=SUPABASE_URL=https://你的项目.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=你的PublishableKey
```

构建产物位于 `build/web`。
