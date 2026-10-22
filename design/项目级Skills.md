# 本项目的设计 Skills

安装位置：`LifeLensApp/.agents/skills/`，不改动用户级或全局 Codex 目录。下载的原仓库临时保存在 `skill-repos/`，已由项目 `.gitignore` 排除，正式使用的 Skill 文件保存在项目内。

| Skill | 来源与检查时版本 | 项目内目录 | 用途 |
| --- | --- | --- | --- |
| Impeccable | [qualixdigital/impeccable-ui-skills](https://github.com/qualixdigital/impeccable-ui-skills) `e587004` | `.agents/skills/impeccable/` | 设计评审、层级与视觉打磨 |
| Mobile Design | [RubenGlez/mobile-design](https://github.com/RubenGlez/mobile-design) `97474ed` | `.agents/skills/mobile-design/` | 手机界面、导航、触控与状态设计 |
| Visual App Skills（Flutter） | [lukas-hinterleitner/visual-app-skills](https://github.com/lukas-hinterleitner/visual-app-skills) `632a1f7` | `.agents/skills/flutter-test-android-visually/` | 后续真机截图、日志与视觉验收 |

安装前检查了各仓库的 `SKILL.md`、许可证与安装说明。Visual App Skills 的 `install.sh` 默认写到用户目录，且会移除目标 Skill 目录；因此本项目使用 PowerShell 将 Flutter 专用 Skill、共享参考文件及脚本逐项复制到项目目录，**未执行第三方安装脚本**。其 shell 脚本在 Windows 环境下也未作为本轮原型的运行依赖。原型图片由 `design/render_concepts.py` 在本地生成。

注意：项目级 Skill 文件已就位；当前 Codex 会话是否自动刷新 Skill 列表取决于客户端。后续可直接读取项目目录下的 `SKILL.md` 使用。
