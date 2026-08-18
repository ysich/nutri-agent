# Nutri Agent MVP

一个受 OpenNutriTracker 启发、以本地数据为核心的营养追踪应用，并通过受限 Agent
提供饮食规划与分析能力。

## 已实现功能

- 根据家中现有食材生成每日饮食计划草案。
- 使用确定性算法计算营养数据，并核对计划与实际摄入。
- 晚间复盘计划内已完成、替换和额外摄入的食物。
- 支持 Agent 对话和经用户确认的长期记忆。
- 通过支持视觉能力的模型解析营养成分表图片。
- 使用本机 SQLite 提供邮箱密码注册、登录和 30 天会话。
- 每个账号拥有独立的 SQLite 数据快照。
- Hive 作为设备离线缓存，连接 API 后自动同步。
- 用户设置页可维护目标热量、饮食目标、过敏和忌口。
- Flutter 客户端当前支持 Web，并为 Android、iOS 预留平台能力。

## 数据存储方式

Node.js API 启动时会自动创建 SQLite 数据库，默认位置为仓库根目录下的
`data/nutri-agent.sqlite`。数据库保存用户、密码哈希、登录会话和用户数据快照；原始
密码不会入库。客户端仍会在当前设备保留按用户 ID 隔离的 Hive 缓存。

## 仓库结构

```text
apps/api       Node.js + TypeScript API、Agent、本地账号和 SQLite
apps/mobile    Flutter 客户端（当前支持 Web）
contracts      HTTP 接口契约与示例请求
docs           部署文档
```

## 本地运行 API

环境要求：Node.js 22.19 或更高版本。

```powershell
Copy-Item .env.example .env
npm install
npm run dev
```

如果暂时没有 AI API Key，请设置 `AGENT_DISABLED=true`。饮食规划和晚间复盘仍可通过
确定性降级逻辑运行。

首次打开客户端时选择“创建本地账号”。如 `.env` 配置了 `REGISTRATION_CODE`，注册时
还需要输入相同的邀请码。创建所需账号后可设置 `ALLOW_REGISTRATION=false` 并重启 API。

健康检查：

```powershell
Invoke-RestMethod http://localhost:8787/health
```

## 运行 Flutter Web

环境要求：Flutter 3.32+ 和 Dart 3.8+。

```powershell
cd apps/mobile
flutter pub get
flutter run -d chrome --dart-define=AGENT_API_URL=http://localhost:8787
```

构建 Web 版本：

```powershell
flutter build web --release --dart-define=AGENT_API_URL=https://你的域名/api
```

Android 模拟器使用 `http://10.0.2.2:8787` 访问宿主机；真机使用运行 API 的电脑局域网
地址。不同设备登录同一个账号后会与同一台 SQLite 服务器同步。

## 部署

Ubuntu、systemd、Nginx、HTTPS、数据库备份和升级步骤见
[云服务器部署指南](docs/deployment.md)。

## 费用说明

- Flutter、Node.js、SQLite 和项目代码免费。
- 数据库运行在自己的电脑或云服务器上，没有额外数据库订阅费。
- 云服务器、域名和备份存储可能产生费用。
- OpenAI 等商业模型通常按调用量收费；设置 `AGENT_DISABLED=true` 可完全关闭模型调用。

## 安全边界

- 密码使用随机盐的 `scrypt` 哈希，登录令牌只以 SHA-256 哈希形式存入 SQLite。
- AI 接口和数据同步接口都要求有效登录令牌。
- 公网部署应配置注册邀请码，创建账号后关闭注册，并只通过 HTTPS 提供服务。
- AI 密钥只存在服务端 `.env`，不会下发到 Flutter 客户端。
- Agent 不具备 Shell、文件系统、浏览器、网络或数据库工具权限。
- 热量和营养总量由应用代码重新计算，不信任模型生成的数值。
- 本项目不是医疗器械，不应提供诊断或治疗建议。

## 许可证说明

本项目脚手架为全新编写，未复制 OpenNutriTracker 的源代码。如果后续复制或修改
OpenNutriTracker 的 GPLv3 代码，分发的衍生应用必须遵守 GPLv3。Pi SDK 包采用
MIT 许可证。
