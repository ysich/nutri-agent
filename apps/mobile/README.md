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
flutter run -d chrome --dart-define=AGENT_API_URL=http://localhost:8787
```

## 构建 Web 版本

```powershell
flutter build web --dart-define=AGENT_API_URL=https://你的API域名
```

构建产物位于 `build/web`。
