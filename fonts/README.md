# 素笺手作字体样本

`sujian-test-dynamic.ttf` 由 Xiwei753 的 [真机笔迹 0、1](../glyphs/samples/) 编译，供动态字体联调；标准字体应用仍可读取普通字形。笔迹与字体的著作权归作者。工具 Apache-2.0 不覆盖此处的字体或笔迹，字体具体授权以作者另行声明为准。

    python3 tools/compiler/build_font.py --input glyphs/samples --output fonts/sujian-test-dynamic.ttf --family 'Sujian Hand Dynamic Sample' --dynamic
