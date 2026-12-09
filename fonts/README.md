# 素笺手作字体样本

`sujian-test-dynamic.ttf` 由 Xiwei753 的 [真机笔迹 0、1](../glyphs/samples/) 编译，供动态字体联调；标准字体应用仍可读取普通字形。笔迹与字体的著作权归作者。工具 Apache-2.0 不覆盖此处的字体或笔迹，字体具体授权以作者另行声明为准。

    python3 tools/compiler/build_font.py --input glyphs/samples --output fonts/sujian-test-dynamic.ttf --family 'Sujian Hand Dynamic Sample' --dynamic

## SujianHand-Regular.ttf

作者在平板上写的 31 个字（数字 `0`–`9`，汉字 `一丁七乂乙乜九二人儿兀入八几匕十卜厂孑孓弋`），由 [glyphs/samples/](../glyphs/samples/) 编译，笔宽随压感变化。可直接安装试用；字体授权以作者声明为准，不适用工具源码的 Apache-2.0。

    python3 tools/compiler/build_font.py --input glyphs/samples --output fonts/SujianHand-Regular.ttf --baseline 0.78  # 旧格样本

## SujianHand-Dynamic.ttf

同一个字体的动态版：TTF 里多一张私有 `SJHW` 表，带笔顺、速度、压感和时间轴，供素笺按手写过程播放；普通字体软件忽略这张表，显示与 `SujianHand-Regular.ttf` 一致。

    python3 tools/compiler/build_font.py --input glyphs/samples --output fonts/SujianHand-Dynamic.ttf --dynamic --baseline 0.78
