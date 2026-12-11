# 🎯 NameplateSCT 简繁汉化 & 中文搜索增强版

基于 **AcidBomb** 维护的 [`NameplateSCT`](https://www.curseforge.com/wow/addons/nsct-scrolling-combat-text)（`v1.75`，MIT 协议）制作，适用于 **正式服 (Retail) / 经典怀旧服 (Classic) / Forever (Camelot)** 全客户端。

> 原版英文文档见 [README.md](README.md) · 变更记录见 [CHANGELOG.md](CHANGELOG.md)

---

## ✨ 汉化与增强特性

1. **全量简繁本地化（`zhCN` / `zhTW` 自动识别）**
   - 接入 `AceLocale-3.0`，在简体中文与繁体中文客户端自动显示对应中文界面，英文等其他客户端保持原版英文不变。
   - 覆盖全部 9 个设置页、分组标题、下拉选项、24 色预设、悬停提示（Tooltip）、仪表盘实时诊断自检与未绘制原因（Drop Reasons）、暴雪插件页入口以及 7 个 `.toc` 插件列表描述。
   - 统一魔兽标准术语（**姓名板**、**暴击**、**框体层级**），修正旧版错译与撞词（`Fountain` 喷泉 / `Arc` 弧形、`Text Shadow` 文字阴影），技能过滤说明保留代码实际匹配的 `melee` / `missed`。
   - **排障兼容**：仪表盘「复制详情」生成的单行诊断报告串保留英文键名格式，不影响向原作者反馈问题；`STRATAS`、`BACKUP_HEADER` 等内部协议常量保持原样。

2. **中英双语全量搜索索引（并修复原版搜索 Bug）**
   - **修复冷启动漏页**：刚打开 `/nsct` 直接在顶部搜索框输入，即可检索全部 101 个设置项（无需预先逐个点开左侧页面）。
   - **修复重复路径**：合并仪表盘快捷设置与功能页的共享路径，消除搜索结果重复。
   - **支持多行过滤框直搜编辑**：在搜索页编辑技能/NPC 过滤列表可正常保留换行符。
   - **中英双语 + 俗称同义词检索**：支持直接搜中文、英文或常见玩家俗称（如 `血条`、`爆击`、`平砍`、`白字`、`dot`、`描边`、`万`、`暴雪` 等）。

---

## 📥 安装方式

1. 前往本仓库右侧 [**Releases**](../../releases) 下载最新的 `NameplateSCT-v*.zip`。
2. 解压后将 **`NameplateSCT`** 文件夹复制到魔兽世界插件目录（例如 `World of Warcraft\_retail_\Interface\AddOns\` 或 `_classic_` / `_forever_`）。
   - ⚠️ **重要**：插件文件夹名称必须保持为 **`NameplateSCT`**（不要改成 `NameplateSCT-zhCN`），否则会导致图标与资源路径加载失败。
3. 重启游戏或输入 `/reload`，游戏内输入 **`/nsct`** 打开设置面板。

---

## 🌿 仓库分支与上游同步维护说明

本仓库采用纯净三分支结构，方便持续跟进原作者 `AcidBomb` 的后续版本：

- `upstream`：原封不动存放官方原版代码（基线标签 `upstream-v1.75`）。
- `pr/upstream-i18n`：基于 `upstream` 的纯净代码改动分支（仅含插件本体文件改动，可直接导出标准 Patch 投递给上游作者）。
- `main`：主维护分支，包含完整汉化代码、中文文档与 GitHub Actions 自动校验打包工作流。

**上游更新跟进步骤：**
1. 将官方新版解压覆盖到 `upstream` 分支并提交打标；
2. 切回 `main`（或先同步到 `pr/upstream-i18n`）执行 `git merge upstream` 合并新特性并补齐新增词条；
3. 推送 `v*-zhCN.*` 标签即可由 GitHub Actions 自动完成 `luac5.1` 校验并发布新版安装包。

---

## 📜 协议与致谢

- 本项目遵循 **MIT License**（详见 [LICENSE](LICENSE)）。
- 原作：**Nameplate Scrolling Combat Text** by **mpstark** / **justw8**（[CurseForge](https://www.curseforge.com/wow/addons/nameplate-scrolling-combat-text)）。
- 重制与跨版本维护：**AcidBomb**（[nSCT | Scrolling Combat Text |](https://www.curseforge.com/wow/addons/nsct-scrolling-combat-text)）。
