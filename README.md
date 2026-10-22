# LifeLens

LifeLens 的 Android Flutter 工程。当前完成阶段 A：项目骨架与真机运行。产品需求见上级目录的 `开发文档1.md`，实现顺序和数据模型草案见 [架构与开发计划](docs/架构与开发计划.md)。

## 在本机运行

在 PowerShell 中：

```powershell
cd F:\TECH\lifelens\LifeLensApp
. ..\开发环境.ps1
flutter run
```

若连接多个设备，先运行 `flutter devices` 查看设备 ID，再使用 `flutter run -d <设备ID>`。

## 检查与打包

```powershell
. ..\开发环境.ps1
flutter analyze
flutter test
flutter build apk --debug
```

调试版 APK 位于 `build\app\outputs\flutter-apk\app-debug.apk`。当前记录、统计与 AI 页面是阶段 A 的入口和空状态，实际本地记录会在阶段 B 接入。
