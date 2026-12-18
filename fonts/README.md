# 素笺手作字体样本

`sujian-test-dynamic.ttf` 由 Xiwei753 的真机笔迹 0、1 编译，供动态字体联调；标准字体应用仍可读取普通字形。原始笔迹保存在仓库外的私有目录，不随仓库发布。

本目录字体按 [SIL Open Font License 1.1](OFL.txt) 授权，与仓库代码的 Apache-2.0 分开。保留字体名为 `Sujian Hand`、`SujianHand`、`Sujian Handmade`、`素笺手作`：哪怕只改一笔轮廓，也属于修改版，不得使用这些保留名称，也不得单独出售字体；修改版同样必须以 OFL 1.1 分发。笔迹源数据及手写资源另行授权。

    python3 tools/compiler/build_font.py --input ~/sujian-private/glyphs/samples --output fonts/sujian-test-dynamic.ttf --family 'Sujian Hand Dynamic Sample' --dynamic \
      --license 'SIL Open Font License 1.1; Reserved Font Names: Sujian Hand, SujianHand, Sujian Handmade, 素笺手作' \
      --license-url https://openfontlicense.org

## SujianHand-Regular.ttf

作者在平板上写的 102 个字（数字 `0`–`9`、一级字表前 92 字），从仓库外私有源数据编译，按新格（基线 0.88、格子 1 em）生成，笔宽随压感变化，默认按 1.5 倍笔宽加粗。原始 JSON 不在仓库里，见 [glyphs/samples/README.md](../glyphs/samples/README.md)。可直接安装试用；字体适用 [OFL.txt](OFL.txt) 的 SIL OFL 1.1（含保留字体名），不适用工具源码的 Apache-2.0。

    python3 tools/compiler/build_font.py --input ~/sujian-private/glyphs/samples --output fonts/SujianHand-Regular.ttf --weight 1.5 \
      --license 'SIL Open Font License 1.1; Reserved Font Names: Sujian Hand, SujianHand, Sujian Handmade, 素笺手作' \
      --license-url https://openfontlicense.org

## SujianHand-Dynamic.ttf

同一个字体的动态版：TTF 里多一张私有 `SJHW` 表，带笔顺、速度、压感和时间轴，供素笺按手写过程播放；普通字体软件忽略这张表，显示与 `SujianHand-Regular.ttf` 一致。

    python3 tools/compiler/build_font.py --input ~/sujian-private/glyphs/samples --output fonts/SujianHand-Dynamic.ttf --dynamic --weight 1.5 \
      --license 'SIL Open Font License 1.1; Reserved Font Names: Sujian Hand, SujianHand, Sujian Handmade, 素笺手作' \
      --license-url https://openfontlicense.org

发布成品只带渲染所需的轮廓、处理后几何和相对时间，不写原始采样、设备信息或实际采集时间。重新生成时把 `--input` 指向你的私有目录；仓库里的 `glyphs/samples/u*.json` 会被 `.gitignore` 忽略。
