# 图标说明

`icon_*.png` 由 `tools/gen_icon.py` 生成（CI 也会现场生成）。

设置面板的图标需要放在 `Prefs/` 目录下才会被打进 `JiboThemePrefs.bundle`。
CI 在编译前会执行：

```sh
python3 v2/tools/gen_icon.py
cp -f v2/JiboTheme/Resources/icon.png v2/JiboTheme/Prefs/icon.png
```

所以仓库里不放 PNG 二进制也能编译通过（图标会缺省，不影响功能）。
