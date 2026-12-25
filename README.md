# 季伯主题

微信主题导入器。装完默认挂上内置的「液态玻璃」，也支持放自己的主题进去选。

- 包名：`com.jiboteng.jibozhuti`
- 版本：1.0.0
- 作者 / 维护者：winaviation-tweaks—季伯腾
- 入口：微信 → 我 → 设置 → **季伯主题**
- 内置主题：液态玻璃（48 张素材，亮/暗、普通/选中、@2x/@3x 全配齐）

## 做什么

| 层 | 做法 |
|---|---|
| 图片 | hook `+[UIImage imageNamed:]` 与带 bundle/trait 的重载；主题里同名的 PNG 直接顶掉微信原图，自动挑 `@2x`/`@3x`，暗色优先取 `_Dark` |
| 底栏 | 微信底栏四宫格图标不走资源名加载（8.0.50 官方 Assets 里没有），改在首页 `viewDidAppear` 时按 `UITabBar` 顺序贴 `tabbar_main` / `tabbar_contacts` / `tabbar_discover` / `tabbar_me`，选中态取同名 `HL` |
| 主题切换 | 设置页里列目录下所有含 `config.json` 的文件夹，选中写 `local.jiboteng.jibozhuti` 域并提示重启微信 |

只有这三件事，没有面板、没有悬浮球、没有增强功能。

## 主题目录

```
/var/mobile/Library/WeChatTheme/
└── LiquidGlass/          # 随 deb 安装
    ├── config.json
    ├── color.css
    ├── png/              # 底栏图标 + 背景/顶栏/输入框/红包/启动图
    └── Assets/           # 微信原生名素材（本版留空）
```

`/var/mobile/Library/WeChatTheme` 读不到时（沙盒拦），自动退回微信容器的 `Documents/WeChatTheme`，结构一致。

自定义主题：新建文件夹，放 `config.json` + `png/`，命名规则见素材清单，扔进上面的目录就会出现在列表里。

## 出包

```
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide
```

或推 GitHub 跑 `.github/workflows/build.yml`（macos-14，双 scheme），产物：
`JiboTheme-1.0.0-test-rootless.deb` / `JiboTheme-1.0.0-test-roothide.deb`

## 边界

- 只换图。`config.json` 里的底栏文字色、角标色这版不生效（那是颜色层，需 hook 微信内部颜色接口）。
- 底栏兜底依赖你的微信版本底栏是 `UITabBar`；完全自绘的版本四宫格不会变，其余图照常。
- 主 dylib 只编 arm64，靠 ellekit / TweakInject 注入微信进程。
- 与 ThemeBox / 酸果 / ThemePro **不能同装**，多套同时改 `imageNamed` 会互相抢图。
- 代码未编译验证，首次 CI 以编译日志为准。
