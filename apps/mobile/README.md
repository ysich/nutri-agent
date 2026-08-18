# Nutri Agent Flutter 客户端

Nutri Agent 的 Flutter 客户端，当前支持 Web，并为 Android 和 iOS 预留扩展空间。
客户端通过本地 Node.js API 注册和登录，业务数据在 Hive 离线缓存与服务器 SQLite
之间同步。

## 运行 Web 版本

先在仓库根目录启动 API：

```powershell
npm run dev
```

然后在本目录运行客户端：

```powershell
flutter pub get
flutter run -d chrome --dart-define=AGENT_API_URL=http://localhost:8787
```

## 构建 Web 版本

```powershell
flutter build web --release --dart-define=AGENT_API_URL=https://你的域名/api
```

构建产物位于 `build/web`。公网环境必须通过 HTTPS 访问 API。
