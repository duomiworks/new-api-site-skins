# new-api-site-skins

在官方 [QuantumNous/new-api](https://github.com/QuantumNous/new-api) 前端上增加「界面风格」外观参数轴的修改版前端，
以及复现构建所需的全部材料。本仓库是该修改版按 **AGPL-3.0 第 13 条**向网络用户提供的对应源码（Corresponding Source）。

对应源码由固定的上游提交、本仓库补丁及构建材料组成。当前补丁的完整修改说明见 [CHANGELOG.md](CHANGELOG.md)。

## 基于哪个版本

| 项 | 值 |
| --- | --- |
| 上游仓库 | https://github.com/QuantumNous/new-api |
| 上游标签 | `v1.0.0-rc.52`（提交 `04dfcbb7128982d78b63a2ecb15f6d20c7305f44`） |
| 补丁 | `patches/frontend-v1.0.0-rc.52.patch`（109 个文件，+4302 / −583） |
| 补丁 SHA-256 | `22afddd3cf8fd4e77102551a43d6e18541c188313966ed8031da6d0f6c740d0b` |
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
2. **抽屉分区**：自定义皮肤下显示「风格 / 配色 / 排版 / 布局」分区；`official` 隐藏附加分区标签，保留原版外观。「恢复默认」一并重置风格。
3. **风格快捷入口与手机导航**：公开页面桌面及手机顶栏加入风格快捷选择，头像菜单加入风格子菜单与手机端「主题设置」；移动导航补充风格、语言、滚动及键盘关闭支持。
4. **独立皮肤层与 official 外观恢复**：首页 hero / CTA 保留原版 Tailwind 类、明暗配色与渐变；新增皮肤钩子仅对 `mono`、`aurora`、`paper` 生效，避免影响 `official` 的颜色、字号和排版。
5. **图表颜色跟随风格**：`useThemeColor` 额外监听 `data-theme-skin`。
6. **统一版权与源码链接**：使用共享 `SiteCopyright` 组件统一公开页、登录/注册页、后台布局和鉴权错误页的版权、上游链接及 AGPL 源码入口；主题设置抽屉继续提供源码链接，地址由 `web/src/lib/site-source.ts` 集中维护。
7. **多语言**：7 种语言各新增 12 个文案键。
8. **主题启动与外观修复**：在 React 渲染前同步恢复已保存的风格、配色、字体、圆角、密度与内容布局；保留显式 `official` 选择，修正极光背景所在画布与浅色半透明效果、黑白深色顶栏高度。
9. **前端加载与语言**：后台页面及分区注册表按需加载，多语言 JSON 按需加载，等待语言初始化后挂载 React，并同步文档语言、在前端缓存清理时保留语言选择。
10. **测试源码**：主题偏好测试增加风格读写、回退、与预设互不干扰等用例，并新增启动脚本测试；本轮同步未运行测试。
11. **前端鉴权守卫修复**：明确匿名结果才跳转登录；网络失败、限流或未决会话保留当前地址，显示可重试错误页，避免把暂时性错误当成未登录。
12. **iPad 与桌面布局**：按 CSS 视口宽度统一判断布局，低于 48rem（默认字号下 768px）使用手机布局，48–64rem 使用紧凑桌面布局，64rem 起使用宽桌面布局；JS 与 CSS 断点同用 rem 并采用兼容旧版 Safari 的 Media Queries Level 3 写法；iPad 在相应宽度沿用桌面结构，不按 UA、触摸或指针类型切换。旋转或调整尺寸离开手机布局时关闭手机菜单并释放滚动锁。
13. **外层页面共享页头**：认证页面通过 `PublicLayout` 复用公开页的 `PublicHeader`，统一导航、语言与风格入口；认证模式避免重复显示登录入口，版权通过布局开关避免重复渲染。

版权展示统一到共享组件，保留 New API 署名与原项目链接；上游附加要求见 [NOTICE.upstream](NOTICE.upstream)。
路由文件包含前端按需加载与鉴权守卫修复，不修改后端接口或数据库。

## 构建

依赖：`git`、`docker`、`tar`、`python3`（仅标准库，macOS/Linux），以及 `sha256sum` 或 `shasum`。宿主机不需要 Node 或 bun。

```bash
./build.sh ./dist                    # 默认 v1.0.0-rc.52
FULL_TESTS=1 ./build.sh ./dist       # 另外跑前端全量 Vitest
```

脚本做的事：克隆上游标签 → **核对固定提交** → `git apply --check` 并应用补丁 → 校验官方 bun 镜像带固定摘要 →
`bun install --frozen-lockfile`、`tsc -b --force`、外观测试、`bun run build` → 输出静态文件及 JSON 发布清单。
`v1.0.0-rc.52` 只接受提交 `04dfcbb7128982d78b63a2ecb15f6d20c7305f44`；标签提交不符或新标签未登记即拒绝构建。

`dist/.build-meta` 符合 [release/schema.json](release/schema.json)，记录上游标签与提交、补丁 SHA-256、构建镜像及摘要、
补丁后的锁文件 SHA-256、构建配方 SHA-256、类型检查与主题测试状态、UTC 构建时间及每个产物文件的 SHA-256。
构建配方包括 `build.sh`、`release/manifest.py` 与 schema；清单自身不参与文件哈希。该清单用于完整性校验，不是发布者签名。
`theme_tests: passed` 仅代表主题测试，额外的 `FULL_TESTS=1` 也通过时才代表本次全量测试通过。

```bash
python3 release/manifest.py verify ./dist   # 离线核对清单及逐文件 SHA-256
bash -n build.sh
```

每次执行重新构建，使用独立临时目录和容器；同一仓库通过 `.cache/site-theme-build.lock` 串行构建。
锁文件不可在任务运行时删除，等待上限 30 分钟。产物校验后在目标父目录暂存并整体替换，替换失败时恢复旧目录。

手工应用补丁也可以：

```bash
git clone --depth 1 --branch v1.0.0-rc.52 https://github.com/QuantumNous/new-api.git
cd new-api && git apply ../patches/frontend-v1.0.0-rc.52.patch
cd web && bun install --frozen-lockfile && bun run build
```

历史验证记录（2026-12-02 首次发布，23 文件旧补丁）：官方镜像内类型检查通过、前端全量测试 238 个文件 2930 项通过；
旧产物与当时部署的前端逐字节一致（1851 个文件，主包 `index.8339f4dc8e.js`）。这些结果不代表当前补丁。
当前补丁（SHA-256 `66eeb28e…b3ac`，2026-12-03）在本地断网容器内验证：官方类型检查（1513 个文件 0 错误）、主题测试 26 项、
构建通过；前端全量测试 238 个文件 2933 项通过；本地隔离浏览器验收（公开页、主题抽屉、后台 10 页 × 明暗）全部通过。
未部署。

## 部署

产物是纯静态文件，接口回源官方后端即可。`examples/nginx.conf` 是一份通用 Nginx 示例，要点：

- 后端前缀（`/api`、`/v1`、`/v1beta`、`/pg`、`/mj`、`/<单段>/mj`、`/dashboard/billing`）照常反代后端；
- `/static/` 长缓存、缺文件直接 404；入口 `index.html` 不缓存；其余路径交给 SPA；
- 浏览器直接打开后端地址（`Sec-Fetch-Dest: document`）时返回本前端，避免后端内置前端的 chunk 在本站不存在而白屏。

同步产物时请**整体替换**，不要与旧构建混放。

## 升级

补丁绑定上游标签。官方发布新版本后，需要在新标签上重新应用补丁（冲突时手工合并），通过类型检查与测试后另存为
`patches/frontend-<新标签>.patch`，并在 `build.sh` 登记新标签对应的上游提交；在此之前后端不要先升级，或先切回官方内置前端，避免前后端版本不一致。

## 许可证

- 本仓库内容（补丁、脚本、示例、文档）以 **GNU AGPL-3.0** 发布，见 [LICENSE](LICENSE)。
- 补丁修改的是 QuantumNous/new-api 的源码，其版权归原作者，许可证为 AGPL-3.0；上游的附加条款（AGPLv3 第 7 条）
  见 [NOTICE.upstream](NOTICE.upstream)，修改版必须保留其中要求的署名与原项目链接。
- 本仓库的修改按 AGPLv3 第 7(c) 条在上文「与官方的区别」中逐项标明。
