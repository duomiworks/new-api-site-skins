# new-api-site-skins

在官方 [QuantumNous/new-api](https://github.com/QuantumNous/new-api) 前端上增加「界面风格」外观参数轴的修改版前端，
以及复现构建所需的全部材料。本仓库是该修改版按 **AGPL-3.0 第 13 条**向网络用户提供的对应源码（Corresponding Source）。

*A modified New API frontend that adds an "interface skin" appearance axis (Official / Monochrome / Aurora / Paper).
This repository is the Corresponding Source offered under AGPL-3.0 section 13: an upstream release tag plus the
patch in `patches/` and the build script reproduce the deployed frontend byte for byte.*

## 基于哪个版本

| 项 | 值 |
| --- | --- |
| 上游仓库 | https://github.com/QuantumNous/new-api |
| 上游标签 | `v1.0.0-rc.52`（提交 `04dfcbb7128982d78b63a2ecb15f6d20c7305f44`） |
| 补丁 | `patches/frontend-v1.0.0-rc.52.patch`（23 个文件，+835 / −31） |
| 构建镜像 | 官方 Dockerfile 锁定的 `oven/bun:1.4.4@sha256:1d22548f177f4ff38e0c15baa3c2c46c6c2060ba2d1bc573bb4720b407548f1d` |
| 后端 | 官方镜像，未修改、未重新构建 |

**对应源码 = 上游 `v1.0.0-rc.52` 源码 + 本仓库补丁**。只改前端（`web/`），后端与数据库不受影响。

## 与官方的区别

1. **界面风格（第 9 条外观参数轴）**：在官方「主题设置」抽屉最上方新增「界面风格」分组，四选一：
   - `official` 官方默认（不加任何属性，与官方一致）
   - `mono` 黑白简约（黑白、直角、无阴影无动效，含深色模式）
   - `aurora` 极光玻璃（半透明卡片、背景光晕、大圆角）
   - `paper` 纸页（米白纸底、衬线标题、细分隔线、零阴影）

   风格写在 `<body data-theme-skin>`，存于浏览器 `localStorage` 的 `newapi:theme:v1:skin`，切换不刷新页面、
   不写 cookie，与官方已有的明暗、10 个配色预设、字体、圆角、密度、侧边栏、布局任意组合。
   级联顺序：`theme.css`（基线）→ `theme-skins.css`（风格只定「形」）→ `theme-presets.css`（配色预设定「色」）
   → 用户显式选择的圆角/密度（永远优先）。说明写在 `web/src/styles/theme-skins.css` 文件头。
2. **抽屉分区**：抽屉分为「风格 / 配色 / 排版 / 布局」四区，原「主题」改名为「外观（明暗）」；「恢复默认」一并重置风格。
3. **手机端入口**：官方调色板按钮在小屏隐藏，这里在头像菜单里加了「主题设置」（仅小屏显示）。
4. **首页渐变变量化**：首页 hero / CTA 中硬编码的品牌渐变抽成 CSS 变量（默认值与官方相同），以便跟随风格。
5. **图表颜色跟随风格**：`useThemeColor` 额外监听 `data-theme-skin`。
6. **源码链接**（AGPL 第 13 条）：登录/注册页、默认首页页脚和主题设置抽屉底部加了指向本仓库的「源码」链接
   （`web/src/lib/site-source.ts`）。
7. **多语言**：7 种语言各新增 12 个文案键。
8. **测试**：`src/context/__tests__/theme-preferences.test.tsx` 增加风格的读写、回退、与预设互不干扰等用例。

官方的署名与原项目链接（页脚 `© New API … Designed and developed by the project contributors.`）及 NOTICE 要求全部保留，未做任何删改。
不包含任何筛选、路由、接口或业务逻辑改动。

## 构建

依赖：`git`、`docker`。宿主机不需要 Node 或 bun。

```bash
./build.sh ./dist                    # 默认 v1.0.0-rc.52
FULL_TESTS=1 ./build.sh ./dist       # 另外跑前端全量 Vitest
```

脚本做的事：克隆上游标签 → `git apply` 补丁 → 在官方锁定的 bun 镜像里 `bun install --frozen-lockfile`、
`tsc -b`、外观测试、`bun run build` → 输出 `dist/index.html`、`dist/static/…`、`dist/.build-meta`。

手工应用补丁也可以：

```bash
git clone --depth 1 --branch v1.0.0-rc.52 https://github.com/QuantumNous/new-api.git
cd new-api && git apply ../patches/frontend-v1.0.0-rc.52.patch
cd web && bun install --frozen-lockfile && bun run build
```

验证记录（2026-12-02）：上述构建在官方镜像内类型检查通过、前端全量测试 238 个文件 2930 项通过；
产物与线上部署的前端逐字节一致（1851 个文件，主包 `index.8339f4dc8e.js`）。

## 部署

产物是纯静态文件，接口回源官方后端即可。`examples/nginx.conf` 是一份通用 Nginx 示例，要点：

- 后端前缀（`/api`、`/v1`、`/v1beta`、`/pg`、`/mj`、`/<单段>/mj`、`/dashboard/billing`）照常反代后端；
- `/static/` 长缓存、缺文件直接 404；入口 `index.html` 不缓存；其余路径交给 SPA；
- 浏览器直接打开后端地址（`Sec-Fetch-Dest: document`）时返回本前端，避免后端内置前端的 chunk 在本站不存在而白屏。

同步产物时请**整体替换**，不要与旧构建混放。

## 升级

补丁绑定上游标签。官方发布新版本后，需要在新标签上重新应用补丁（冲突时手工合并），通过类型检查与测试后另存为
`patches/frontend-<新标签>.patch`；在此之前后端不要先升级，或先切回官方内置前端，避免前后端版本不一致。

## 许可证

- 本仓库内容（补丁、脚本、示例、文档）以 **GNU AGPL-3.0** 发布，见 [LICENSE](LICENSE)。
- 补丁修改的是 QuantumNous/new-api 的源码，其版权归原作者，许可证为 AGPL-3.0；上游的附加条款（AGPLv3 第 7 条）
  见 [NOTICE.upstream](NOTICE.upstream)，修改版必须保留其中要求的署名与原项目链接。
- 本仓库的修改按 AGPLv3 第 7(c) 条在上文「与官方的区别」中逐项标明。
