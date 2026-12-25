#!/usr/bin/env python3
"""
季伯主题 · 主题包制作工具
用法：
  python3 jbt.py new <名字> [输出目录]      生成一套空白模板
  python3 jbt.py pack <主题目录> [输出.jbt]  打包成 .jbt
  python3 jbt.py unpack <x.jbt> [输出目录]   解包
  python3 jbt.py check <主题目录|x.jbt>      校验
  python3 jbt.py list <主题目录|x.jbt>       列出包内容
"""
import json, os, sys, zipfile, shutil, hashlib, re

MANIFEST_TEMPLATE = {
    "id": "", "name": "", "author": "季伯腾", "version": "1.0.0",
    "desc": "", "cover": "cover.png", "images": {},
    "colors": {
        "nav.bar": "#1AAD19", "nav.tint": "#FFFFFF",
        "tab.bar": "#F7F7F7", "tab.tint": "#1AAD19",
        "tab.tint.unselected": "#7F7F7F",
        "chat.background": "#EDEDED",
        "chat.bubble.self": "#95EC69", "chat.bubble.other": "#FFFFFF",
        "chat.input.bg": "#F7F7F7",
        "cell.background": "#FFFFFF", "cell.separator": "#E5E5E5",
        "me.header": "#FFFFFF", "search.bar": "#EEEEEE",
    },
}


def norm(n):
    n = os.path.basename(str(n))
    n = os.path.splitext(n)[0]
    if "@" in n:
        a, b = n.rsplit("@", 1)
        if b.lower().rstrip("x").isdigit():
            n = a
    n = n.split("~")[0]
    return n.lower()


def cmd_new(name, outdir=None):
    tid = name.strip().replace(" ", "_")
    root = outdir or tid
    os.makedirs(os.path.join(root, "images"), exist_ok=True)
    os.makedirs(os.path.join(root, "icons"), exist_ok=True)
    m = dict(MANIFEST_TEMPLATE)
    m["id"] = tid
    m["name"] = name
    json.dump(m, open(os.path.join(root, "manifest.json"), "w", encoding="utf-8"),
              ensure_ascii=False, indent=2)
    json.dump(m["colors"], open(os.path.join(root, "colors.json"), "w", encoding="utf-8"),
              ensure_ascii=False, indent=2)
    readme = f"""# 主题制作说明

## 目录结构
```
{root}/
  manifest.json     元信息 + images 映射 + 可选 colors
  colors.json       颜色表
  cover.png         封面
  images/           按微信资源名命名的图片
  icons/            App 图标 / 启动图
```

## 最省事的做法：学习模式
1. 装插件 → 设置或悬浮球打开「学习模式」
2. 正常用一遍微信（切 Tab、进聊天、开朋友圈……）
3. 悬浮球 →「导出资源名清单」→ 微信真实资源名列表
4. 图片按这些名字命名，丢进 images/
5. `python3 jbt.py pack {root}` → .jbt → 导入插件

## 命名规则
文件名归一化后作为匹配键：去扩展名、去 @2x/@3x、去 ~iphone、转小写。
所以 `TabBar_MainFrame_1@3x.png` 与 `tabbar_mainframe_1.png` 等价。

## 图片尺寸建议
- Tab 图标：60×60（@3x），单色最佳
- 聊天气泡：九宫格，左右各留 20px 不拉伸，建议 200×120
- 背景图：1125×2436
- 全部 PNG（带 alpha），图标不要用 JPG
"""
    open(os.path.join(root, "README.md"), "w", encoding="utf-8").write(readme)
    print(f"已生成模板：{root}")
    return 0


def cmd_pack(src, out=None):
    src = src.rstrip("/")
    if not os.path.isdir(src):
        print("不是目录：", src); return 1
    mf = os.path.join(src, "manifest.json")
    if not os.path.exists(mf):
        print("缺少 manifest.json"); return 1
    try:
        man = json.load(open(mf, encoding="utf-8"))
    except Exception as e:
        print("manifest.json 解析失败：", e); return 1
    tid = man.get("id") or os.path.basename(src)
    out = out or (tid + ".jbt")

    refs = list((man.get("images") or {}).values()) + list((man.get("icons") or {}).values())
    if man.get("cover"):
        refs.append(man["cover"])
    missing = [r for r in refs if r and not os.path.exists(os.path.join(src, r))]
    if missing:
        print("⚠️  引用了不存在的文件：")
        for x in missing:
            print("   ", x)

    files = []
    for base, dirs, names in os.walk(src):
        dirs[:] = [d for d in dirs if not d.startswith(".")]
        for n in names:
            if n.startswith("."):
                continue
            if n == "README.txt" and base.rstrip("/").endswith("images"):
                continue
            full = os.path.join(base, n)
            files.append((full, os.path.relpath(full, src)))
    if not files:
        print("目录里没有文件"); return 1

    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for full, rel in sorted(files, key=lambda x: x[1]):
            z.write(full, rel.replace(os.sep, "/"))

    size = os.path.getsize(out)
    h = hashlib.sha256(open(out, "rb").read()).hexdigest()
    print(f"已打包 {out}")
    print(f"  文件 {len(files)} 个 / {size:,} 字节")
    print(f"  sha256 {h}")
    print(f"  包ID {tid} / 名字 {man.get('name')} / 作者 {man.get('author')}")
    return 0


def cmd_unpack(path, out=None):
    if not zipfile.is_zipfile(path):
        print("不是 zip：", path); return 1
    out = out or os.path.splitext(os.path.basename(path))[0]
    os.makedirs(out, exist_ok=True)
    base = os.path.realpath(out)
    n = 0
    with zipfile.ZipFile(path) as z:
        for zi in z.infolist():
            if zi.is_dir():
                continue
            name = zi.filename.replace("\\", "/")
            if name.startswith("__MACOSX") or os.path.basename(name).startswith("._"):
                continue
            target = os.path.realpath(os.path.join(out, name))
            if not target.startswith(base):
                print("跳过越界路径：", name); continue
            os.makedirs(os.path.dirname(target), exist_ok=True)
            with z.open(zi) as f, open(target, "wb") as o:
                shutil.copyfileobj(f, o)
            n += 1
    print(f"已解包 {n} 个文件到 {out}")
    return 0


def cmd_check(target):
    errs, warns, infos = [], [], []
    if zipfile.is_zipfile(target):
        z = zipfile.ZipFile(target)
        names = [n for n in z.namelist() if not n.endswith("/")]
        if "manifest.json" not in names:
            errs.append("缺 manifest.json"); man = {}
        else:
            try:
                man = json.loads(z.read("manifest.json").decode("utf-8"))
            except Exception as e:
                errs.append(f"manifest.json 不是合法 JSON：{e}"); man = {}
        imgs = [n for n in names if n.lower().endswith((".png", ".jpg", ".jpeg", ".gif", ".webp"))]
        infos.append(f"zip 条目 {len(names)} / 图片 {len(imgs)}")
        keys = {norm(n) for n in imgs}
    else:
        mf = os.path.join(target, "manifest.json")
        man = {}
        if not os.path.exists(mf):
            errs.append("缺 manifest.json")
        else:
            try:
                man = json.load(open(mf, encoding="utf-8"))
            except Exception as e:
                errs.append(f"manifest.json 不是合法 JSON：{e}"); man = {}
        keys = set()
        for base, dirs, fns in os.walk(target):
            for f in fns:
                if f.lower().endswith((".png", ".jpg", ".jpeg", ".gif", ".webp")):
                    keys.add(norm(f))
        infos.append(f"图片 {len(keys)} 张")

    for k in ("id", "name"):
        if not man.get(k):
            errs.append(f"manifest 缺 {k}")
    if not man.get("author"):
        warns.append("manifest 缺 author（主题中心会显示未知作者）")
    if not man.get("version"):
        warns.append("manifest 缺 version")

    imgs_map = man.get("images") or {}
    cols = man.get("colors") or {}
    matched = 0
    for logical, path in imgs_map.items():
        if norm(path) in keys:
            matched += 1
        else:
            warns.append(f"{logical} -> {path}（图片不存在）")

    for k, v in cols.items():
        if not re.match(r'^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$', str(v)):
            warns.append(f"颜色格式可疑：{k}={v}")

    print(f"=== 检查 {target}")
    for i in infos:
        print(f"  · {i}")
    for e in errs:
        print(f"  ✗ {e}")
    for w in warns:
        print(f"  ! {w}")
    print(f"  images 映射命中 {matched}/{len(imgs_map)}，颜色 {len(cols)} 项")
    if errs:
        print(f"\n结论：{len(errs)} 个错误，需修正"); return 1
    print("\n结论：可以打包 ✓")
    return 0


def cmd_list(target):
    if zipfile.is_zipfile(target):
        z = zipfile.ZipFile(target)
        items = [x for x in z.infolist() if not x.is_dir()]
        for zi in sorted(items, key=lambda x: x.filename):
            print(f"{zi.file_size:>10,}  {zi.filename}")
        print(f"\n共 {len(items)} 个文件, {os.path.getsize(target):,} 字节")
    else:
        for base, dirs, fns in os.walk(target):
            for f in sorted(fns):
                full = os.path.join(base, f)
                print(f"{os.path.getsize(full):>10,}  {os.path.relpath(full, target)}")
    return 0


def main():
    if len(sys.argv) < 3:
        print(__doc__); return 1
    cmd = sys.argv[1]
    if cmd == "new":
        return cmd_new(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
    if cmd == "pack":
        return cmd_pack(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
    if cmd == "unpack":
        return cmd_unpack(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
    if cmd == "check":
        return cmd_check(sys.argv[2])
    if cmd == "list":
        return cmd_list(sys.argv[2])
    print(__doc__); return 1


if __name__ == "__main__":
    sys.exit(main() or 0)
