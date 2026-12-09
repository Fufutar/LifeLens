# LifeLens

LifeLens 的 Android Flutter 工程。当前版本为 **1.0.1（构建号 2）**，已支持五类本地记录、个人档案与目标、趋势统计，以及可配置模型服务的助手。查看[当前开发进度](docs/开发进度.md)和[架构与开发计划](docs/架构与开发计划.md)。产品需求见工作区根目录的 `开发文档1.md`。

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
flutter --no-version-check pub get --offline
flutter --no-version-check analyze --no-pub
flutter --no-version-check test --no-pub --concurrency=1
flutter --no-version-check build apk --release --no-pub
```

依赖缓存缺失时，执行 `flutter pub get`。Release APK 位于 `build\app\outputs\flutter-apk\app-release.apk`，课程测试版沿用本机 debug 签名。使用 `adb install -r` 覆盖安装时，需沿用手机旧版的签名证书以保留数据。
