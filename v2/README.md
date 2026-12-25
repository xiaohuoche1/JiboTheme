# 季伯主题 JiboTheme v2

微信图标 / 界面主题引擎。导入 `.jbt` 主题包即换皮肤。

- **插件名**：季伯主题
- **作者**：季伯腾
- **支持**：iOS 15.0 – 17.3.1，全系列机型（arm64 / arm64e）
- **打包**：无根（rootless）+ 隐根（roothide）双方案

目录：`v2/JiboTheme/` 是插件源码，`v2/tools/` 是主题包工具，`v2/themes/` 是示例主题。
（仓库根目录的 `Tweak.xm` 是旧版，实现较简，保留作参考。）

---

## 一、它怎么工作（原理）

微信所有贴图最终都经过 5 个入口，插件全部接管：

| # | 入口 | 覆盖范围 |
|---|---|---|
| 1 | `+[UIImage imageNamed:]` | xcassets / 主包资源，覆盖面最广 |
| 2 | `+[UIImage imageNamed:inBundle:compatibleWithTraitCollection:]` | 子 bundle 里的图 |
| 3 | `+[UIImage imageWithContentsOfFile:]` | 路径加载（背景图最常见） |
| 4 | `MMImageLoader` / `WCAssetBundle` / `WBWebImage` | 微信自家封装，**运行时查存在性后再挂**，不存在就跳过 |
| 5 | `UITabBarItem.image` / 自绘槽位 | **底栏四宫格不走资源名**，单独走 `JBTBottomBar` 兜底 |

每个 hook 只做一件事：问 `JBTThemeManager`「这张图换不换」，拿不到就 `%orig` 原图兜底 —— **永不破坏原逻辑**。

三层匹配优先级：

```
微信资源名  →  ① 主题包精确名（images/ 文件名）
            →  ② 逻辑别名（tab.wechat → icons_outlined_chats / TabBar_MainFrame_1 ...）
            →  ③ 颜色染色表（colors 里给某个资源名指定 #hex）
            →  ④ 都不命中 → nil → 走微信原图
```

### 为什么这套方案在 iOS 15–17.3.1 全版本通用
不依赖任何微信私有类名，只 hook **公开的 UIImage 类方法**。这三个方法从 iOS 2 到 18 语义没变过。微信版本更新只会换资源名，不会绕开 UIImage —— 所以换名只需重新导一次清单，插件本体不用动。

---

## 二、安装

前提：已越狱（Dopamine / palera1n / unc0ver）或 TrollStore + 越狱环境。

```bash
# 1. 下载对应 deb（见 GitHub Actions 产物）
#    JiboTheme-1.0.0-rootless.deb  ← 无根（Dopamine / palera1n rootless）
#    JiboTheme-1.0.0-roothide.deb  ← 隐根（roothide 系）
# 2. 传到手机，用 Sileo / Filza 安装
# 3. 装完 respring
# 4. 设置 → 季伯主题 → 启用主题 + 打开「底栏图标兜底」
# 5. 从后台彻底关闭微信，重新打开
```

随包自带示例主题「季伯绿」，装完就能看到效果。

---

## 三、做主题包（核心流程）

### 第一步：抓微信真实资源名（关键）
微信资源名各版本不同，**猜不如抓**：

1. 设置 → 季伯主题 → 打开 **学习模式**
2. 回微信正常用 1–2 分钟（切 4 个 Tab、进聊天、开朋友圈、看我页）
3. 微信里点悬浮球「主」→ **导出资源名清单**
4. 文件落在 `微信沙盒/Documents/微信资源名清单.txt`

内容长这样：
```
# 资源名	出现次数	来源类
icons_outlined_chats	12	UIImage
icons_filled_chats	12	UIImage
ChatBackground	3	UIImage.file
...
```

### 第二步：做图
把图片按清单里的名字命名，丢进 `images/`：

```
我的主题/
  manifest.json
  colors.json
  cover.png
  images/
    icons_outlined_chats.png
    icons_filled_chats.png
    ChatBackground.png
    ChatBubble_Self.png
    ...
```

**命名会被归一化**，所以这些都等价：
- `TabBar_MainFrame_1@3x.png`
- `TabBar_MainFrame_1.png`
- `tabbar_mainframe_1.png`

（去扩展名 → 去 `@2x/@3x` → 去 `~iphone` → 转小写）

### 第三步：写 manifest
```json
{
  "id": "my-theme",
  "name": "我的主题",
  "author": "季伯腾",
  "version": "1.0.0",
  "desc": "说明文字",
  "cover": "cover.png",
  "images": {
    "tab.wechat": "images/my_tab1.png",
    "chat.background": "images/bg.jpg"
  },
  "colors": {
    "nav.bar": "#1AAD19",
    "tab.tint": "#1AAD19"
  }
}
```

`images` 里可以写**逻辑名**（插件自动展开成多个微信命名），也可以写资源名。`images/` 目录下的文件会按其文件名自动注册，所以多数时候 `images` 留空也行。

### 第四步：打包
```bash
python3 tools/jbt.py new  "我的主题"        # 生成模板
python3 tools/jbt.py check "我的主题"        # 校验
python3 tools/jbt.py pack   "我的主题"       # → 我的主题.jbt
python3 tools/jbt.py list   "我的主题.jbt"   # 看内容
```
或者直接在手机上：微信悬浮球 → **导出当前主题为 .jbt**。

### 第五步：导入
- 微信悬浮球 → **导入 .jbt 主题包** → 选包 → 自动应用
- 或 设置 → 季伯主题 → 导入 .jbt 主题包
- 或 把包丢进 `/var/mobile/Documents/` 再点「重新扫描」

> 应用后要**从后台彻底关闭微信**再打开（hook 在进程启动时装配置）。

---

## 四、逻辑名别名表

写 `images` 时用这些键，插件自动映射到微信可能的多个命名。**加粗的是真机实测真名**，优先命中。

| 逻辑名 | 映射到的微信资源名 |
|---|---|
| `tab.wechat` / `.sel` | **`icons_outlined_chats` / `icons_filled_chats`**、`TabBar_MainFrame_1`, `tabbar_main` |
| `tab.contacts` / `.sel` | **`icons_outlined_contacts` / `icons_filled_contacts`**、`TabBar_MainFrame_2`, `tabbar_contacts` |
| `tab.discover` / `.sel` | **`icons_outlined_discover` / `icons_filled_discover`**、`TabBar_MainFrame_3`, `tabbar_discover` |
| `tab.me` / `.sel` | **`icons_outlined_me` / `icons_filled_me`**、`TabBar_MainFrame_4`, `tabbar_me` |
| `chat.background` | `ChatBackground`, `chat_background` |
| `chat.bubble.self` | `ChatBubble_Self`, `chat_bubble_self`, `SenderBg_Text` |
| `chat.bubble.other` | `ChatBubble_Other`, `chat_bubble_other`, `ReceiverBg_Text` |
| `chat.input.bg` | `ChatInput_Background`, `chat_input_bg` |
| `nav.background` / `nav.bar` | `NavigationBar_Background` |
| `nav.tint` | `NavigationBar_Tint`, `NavigationBar_BackButton` |
| `nav.back` / `.hl` | `NavigationBar_BackButton` / `_HL` |
| `sns.cover` | `Sns_Cover`, `sns_cover` |
| `me.header.bg` / `me.header` | `Me_Header_Background`, `me_header_bg` |
| `me.qrcode` | `Me_MyQRCode` |
| `launch.background` | `Launch_Background` |
| `login.background` | `Login_Background` |
| `cell.background` | `Cell_Background`, `cell_background` |
| `cell.separator` | `Cell_Separator`, `cell_separator` |
| `search.bar` / `search.icon` | `SearchBar_Background` / `_SearchIcon` |
| `tab.bar` / `tab.tint` | `TabBar_Background` / `TabBar_Tint` |
| `icon.app` | `AppIcon` |

颜色键支持三种写法：`nav.tint` / `navtint` / `nav_tint`。

---

## 四·五、底栏四宫格（最坑的一块）

**微信底栏四宫格不走 `imageNamed:`** —— 8.0.50 官方 Assets 里根本没有那四个图标，它是运行时拼的。所以纯图片替换盖不住底栏，插件为此单独做了 `JBTBottomBar`：

```
路线 A（优先）找到 UITabBar
        → 直接改 items[0..3].image / .selectedImage
        → 强制 UIImageRenderingModeAlwaysOriginal（否则被 tint 洗成单色）

路线 B（自绘版）找不到 UITabBar
        → 按几何找底部横条：宽 ≥ 屏宽 90%、高 36~110、贴底、正好 4 个子槽
        → 每槽判定选中态（UIControl.selected 或 KVC "selected"）
        → 槽里【所有】UIImageView 全换（只换一个会出现"半套"）
```

真机实测真名（已在别名表里）：

| 位置 | 未选中 | 选中 |
|---|---|---|
| 微信 | `icons_outlined_chats` | `icons_filled_chats` |
| 通讯录 | `icons_outlined_contacts` | `icons_filled_contacts` |
| 发现 | `icons_outlined_discover` | `icons_filled_discover` |
| 我 | `icons_outlined_me` | `icons_filled_me` |

**做法**：把这 8 张图直接按真名命名放进 `images/`，或者用 `tab.wechat` 等逻辑名让插件展开。
**开关**：设置 → 季伯主题 → 底栏图标兜底（默认关，建议开）。

> 兜底会重试 4 次（0.6s / 1.6s / 3.0s / 5.0s），并在**回到前台**和**切 Tab**时各补一次 —— 微信底栏是首屏渲染完才建的，早贴会丢。

### 底栏做图规格
- 尺寸 **75×75**（@3x，微信底栏图标实际渲染约 25pt）
- 单色最好，靠 `colors` 里的 `tab.tint` 统一染色
- 必须 PNG 带 alpha，背景透明

---

## 五、图片规格建议

| 类型 | 尺寸 | 说明 |
|---|---|---|
| 底栏图标 | 75×75 | 单色最佳，选中态用亮色 |
| 聊天气泡 | 200×120 | **必须做九宫格**，左右各留 20px 不拉伸区 |
| 聊天背景 | 1125×2436 | 别太花，文字要能看清 |
| 朋友圈封面 | 1200×800 | |
| 我页头图 | 1200×320 | |
| 全部格式 | PNG 带 alpha | 图标不要用 JPG |

---

## 六、自己编译

### 本地（已装 Theos）
```bash
cd v2/JiboTheme

# 无根
make clean package THEOS_PACKAGE_SCHEME=rootless THEOS_PACKAGE_DEBUG=0

# 隐根
make clean package THEOS_PACKAGE_SCHEME=roothide THEOS_PACKAGE_DEBUG=0
```
产物在 `v2/JiboTheme/packages/`。

### GitHub Actions（推荐）
推送后 `.github/workflows/build.yml` 自动跑，**matrix 双 scheme 并行**：

| scheme | Theos 源 | 产物 |
|---|---|---|
| `rootless` | `theos/theos`（官方） | `JiboTheme-1.0.0-rootless.deb` |
| `roothide` | `roothide/theos` | `JiboTheme-1.0.0-roothide.deb` |

> roothide 必须用 `roothide/theos` 才能正确打隐根包，官方 Theos 打不出来。

手动触发：仓库 → Actions → Build JiboTheme v2 → Run workflow

---

## 七、目录结构

```
v2/
  JiboTheme/
    control                    deb 元信息
    Makefile                   Theos 构建
    JiboTheme.plist            注入过滤（只注入 com.tencent.xin）
    API/
      JBTCommon.{h,m}          日志 / 路径（rootless+roothide）/ 配置 / 提示
      JBTZip.{h,m}             零依赖 zip 读写（DEFLATE 读，STORE 写，CRC，zip-slip 防护）
      JBTTheme.{h,m}           主题模型 + 别名表 + 资源名归一化 + 校验
      JBTImageUtil.{h,m}       染色 / 圆角 / 九宫格 / 缓存
      JBTThemeManager.{h,m}    中心调度：匹配、缓存、学习模式、统计
      JBTBottomBar.{h,m}       底栏兜底（UITabBar 直改 + 自绘槽位）
    Hooks/
      JBTHooks.xm              4 类图片入口 hook + 可选类动态挂载 + 底栏重试
    UI/
      JBTThemeCenter.{h,m}     悬浮球 + 主题中心面板
    Prefs/
      JiboThemePrefs.m         设置面板（自包含 zip 解包，不链接 tweak）
      Info.plist / .plist      面板注册
      include/Preferences.h    PSListController 桩头
    layout/DEBIAN/             postinst / prerm
  themes/
    gen_demo_images.py         示例主题 PNG 生成（CI 现场跑，不进仓库）
    demo-green/manifest.json   示例主题元信息
  tools/
    jbt.py                     主题包工具（new/pack/unpack/check/list）
    gen_icon.py                插件图标生成
```

---

## 八、常见问题

**Q: 换完没反应？**
- 必须**从后台彻底关闭**微信再开（不是切后台）
- 检查 设置→季伯主题 里「启用主题」+ 已选主题
- 打开 debug：配置文件加 `debug=1`，然后 `log stream | grep JBT` 看日志

**Q: 底栏图标没变？**
打开「底栏图标兜底」，然后**切一次 Tab** 让它补上。还不行就开学习模式导清单，看真实资源名。

**Q: 只有部分图生效？**
微信资源名没猜对。走**学习模式**抓真实名。

**Q: 用 roothide 装完没效果？**
确认装的是 `roothide` 包（Actions 里的 `JiboTheme-roothide`），不是 rootless。插件会自动识别 `JBROOT` 环境变量和 `.jbroot-*` 目录，但包本身要选对。

**Q: 会不会被微信检测？**
只 hook 了 `UIImage` 的公开类方法，不改任何微信私有逻辑，不动内存数据，没有网络行为。

**Q: 颜色改了但图片没换？**
`colorize` 开关要打开。它给原图染色，适合只改配色不做图的情况。

**Q: 主题包多大合适？**
图压一压，一般 2–8 MB。插件内存缓存上限 64MB / 300 张。

**Q: 和别的主题插件冲突吗？**
会。多个插件同时改 `imageNamed:` 会互相抢图。装本插件前先卸掉 ThemeBox / 酸果 / ThemePro 之类。

---

## 九、示例主题「季伯绿」

随 deb 一起安装到 `themes/jibo-green`：

- 4 个底栏图标 × 2 态（真机真名，未选中灰 / 选中白）
- 聊天背景（深绿渐变）
- 聊天气泡 × 2（自己绿色 / 对方白色描边）
- 朋友圈封面（绿色渐变）
- 我页头图
- 13 项颜色表

也是做新主题的参考模板（`v2/themes/demo-green/manifest.json`）。

---

季伯主题 1.0.0 · 季伯腾
