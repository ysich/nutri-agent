# Nutri Agent MVP

一个受 OpenNutriTracker 启发、以本地数据为核心的营养追踪应用，并通过受限 Agent
提供饮食规划与分析能力。

## 已实现功能

- 根据家中现有食材生成每日饮食计划草案。
- 使用确定性算法计算营养数据，并核对计划与实际摄入。
- 晚间复盘计划内已完成、替换和额外摄入的食物。
- 支持 Agent 对话，并以“建议”的形式更新长期记忆，绝不自动写入。
- 通过支持视觉能力的模型解析营养成分表图片。
- 提供支持 Web 的 Flutter 客户端骨架，预留加密和本地存储边界。
- 提供基于 `@earendil-works/pi-agent-core` 和 `pi-ai` 的 Node.js API。

移动应用是数据的唯一事实来源。API 本身不保存状态：每次请求只携带当前操作所需的
用户资料、家中食材、饮食计划和实际摄入记录。

## 仓库结构

```text
apps/api       Node.js + TypeScript Agent API
apps/mobile    Flutter 客户端（当前支持 Web）
contracts      HTTP 接口契约与示例请求
```

## 运行 API

环境要求：Node.js 22.19 或更高版本。

```powershell
Copy-Item .env.example .env
npm install
npm run dev
```

如果暂时没有 API Key，请设置 `AGENT_DISABLED=true`。饮食规划和晚间复盘仍可通过
确定性降级逻辑正常工作，自动化测试使用的也是这套逻辑。

健康检查：

```powershell
Invoke-RestMethod http://localhost:8787/health
```

## 运行 Flutter 应用

环境要求：Flutter 3.32+ 和 Dart 3.8+。

```powershell
cd apps/mobile
flutter pub get
flutter run --dart-define=AGENT_API_URL=http://10.0.2.2:8787
```

Android 模拟器使用 `10.0.2.2` 访问宿主机。iOS 模拟器请使用
`http://127.0.0.1:8787`；真机请使用宿主机的局域网地址。

运行 Web 版本：

```powershell
cd apps/mobile
flutter run -d chrome --dart-define=AGENT_API_URL=http://localhost:8787
```

构建 Web 版本：

```powershell
flutter build web --dart-define=AGENT_API_URL=https://你的API域名
```

## 安全边界

- 不使用 Pi coding-agent 包，只安装最精简的 Agent 与模型 SDK。
- Agent 不具备 Shell、文件系统、浏览器、网络或数据库工具权限。
- Agent 每次生成草案后，应用代码都会重新计算营养总量。
- 数据写入和记忆变更只会作为建议返回，必须由用户明确确认。
- 本项目不是医疗器械，不应提供诊断或治疗建议。

## 许可证说明

本项目脚手架为全新编写，未复制 OpenNutriTracker 的源代码。如果后续复制或修改
OpenNutriTracker 的 GPLv3 代码，分发的衍生应用必须遵守 GPLv3。Pi SDK 包采用
MIT 许可证。
