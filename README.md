# 素笺手作 · sujian-handmade

把鸿蒙平板上的手写字迹、图标与笔触，做成可用的字体、图标库和 UI / 动画资源。

## 目录

```
fonts/        字体成品
glyphs/       原始字形与矢量轮廓
icons/        手绘图标
components/   手绘 UI 组件
animations/   手绘动画资源
tools/
  collector/  鸿蒙平板采集器
  compiler/   Python 字体和手绘资源构建工具
```

## 流程

1. 平板上打开采集器，按字帖逐字书写（参考 / 描改两种模式）。
2. 点「导出字形包」，把 zip 存到「文件」。
3. 电脑上执行 `tools/compiler/build_font.py`，把 zip 变成 `.ttf`。

## 书写格标准

格子就是 **1 em**（字体 1000 单位），这样同一字号下和系统字体一样大。

- 横向：格宽 0–1000 单位
- 纵向：基线在格子 88% 处；字顶可到 4% 左右，下探到 96%（给「十」这类高字留出空间）
- 参考字按 1 em 渲染，基线与 88% 线对齐；「描改」里照着描即可
- 编译：`font_x = x × 1000`，`font_y = (0.88 - y) × 1000`，字宽 1000

按参考字描满的汉字，字形高度约 0.86–0.9 em，和思源黑体、HarmonyOS Sans 等标准字体同一比例；拉丁字母落在 x 高度线（0.28）和大写高线（0.08）之间。早期样本（`glyphs/samples/` 的 31 个字）是用旧格（0.72 em 参考、0.78 基线）写的，偏小，只作联调样本；用它们重建字体要加 `--baseline 0.78`。正式字形请用当前采集器重写。

## tools/collector

鸿蒙平板采集器（Stage 模型，ArkTS/ArkUI），包括「按字帖采集」和「自由手绘」，不含笔记功能。

- 字表：数字、大写字母、小写字母；通用规范汉字表全表 8105 字（一级 3500 / 二级 3000 / 三级 1605）已内置
- 书写格：田字格 + 基线（0.78）+ x 高度线（0.28）+ 大写字高线（0.08）
- 笔：圆头，笔粗滑杆 3%–14%（默认 7%）；线宽随压感变化（最轻约为设定值的 40%，压满 100%）
- 笔的硬件事件：捏一下笔杆 = 橡皮开/关，双击笔杆 = 撤销（需要设备带手写笔服务，没有时自动忽略）
- 每个点记录 `x / y / pressure / tiltX / tiltY / roll / speed / t`，坐标按格宽归一化；`speed` 为格宽/秒，`roll` 为笔杆旋转角，`t` 是开机以来的纳秒
- 每个字自动保存为 `filesDir/glyphs/uXXXX.json`
- 支持断点续写、橡皮、撤销、重做、清空
- 导出：系统文件保存框 → zip（字形 JSON + meta.json）
- 运行日志：`filesDir/logs/sujian.log`（超过 512KB 轮转），记录启动、每次落笔的笔型/压感、字形读写、导出结果；首页「日志」可查看和导出
- 包名 `com.xiwei.sujianhandmade`，SDK `5.0.0(12)`
- 自由手绘：填写语义 ID，按需调整高宽比、类型和动态开关；可自由绘制、试用线段/圆或椭圆/矩形/箭头/闭合轮廓的识别候选，然后预览或保存 SJART。原笔迹留在本机草稿及导出文件中；已有草稿在导入新包前保留一份备份。
- 签名材料（p12 / 证书 / profile / 口令）不入库，放本地 `signing/`

构建：

```bash
cd tools/collector
hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug
```

产物：`tools/collector/entry/build/default/outputs/default/entry-default-signed.hap`

## tools/compiler

字形包 → TrueType 字体。笔迹是「中心线 + 笔宽」，构建时按每个点的压感算出半径（与 App 一致的 40%–100%），沿中心线扩成变宽轮廓并合并，再交给 fontTools 组装。

```bash
python3 -m pip install --user fonttools shapely pillow
python3 tools/compiler/build_font.py \
  --input sujian-glyphs.zip \
  --output fonts/SujianHand-Regular.ttf \
  --preview fonts/preview.png \
  --svg-dir glyphs/svg
```

`--svg-dir` 会把每个字的笔迹轨迹额外导出一份 SVG（1000 单位 em），方便在矢量软件里检查或手改。
默认就是照原样还原：只按压感决定粗细，不加收锋、不按速度改笔形。
`--taper` 起笔/收笔收锋（实验）。
`--speed-ink` 快笔变细（实验）。
`--tilt-ink` 按笔身倾角做侧锋（椭圆笔尖，法线方向变宽，默认关）。
`--weight 0.6 / 1.0 / 1.5` 同一份数据出细体/常规/粗体。

加 `--dynamic` 即在同一 TTF 写入 [SJHW 时间轴](tools/compiler/SJHW.md)。普通字体应用仍按标准 TrueType 显示；支持 SJHW 的素笺可以按笔顺、速度、压感播放。可用 `--author` 指定笔迹作者（默认 Xiwei753），`--license`、`--license-url` 按作者授权填写字体 name 表；默认不附加许可。可从 [fonts/](fonts/) 取数字 0、1 的联调样本。

配套脚本：

```bash
# 笔迹回放（GIF / MP4 / 采样拼图）
python3 tools/compiler/replay.py --input u0030.json --gif out/0.gif --mp4 out/0.mp4 --sheet out/0-sheet.png

# 从动态 TTF 回放 1
python3 tools/compiler/replay.py --input fonts/sujian-test-dynamic.ttf --char 1 --gif out/1.gif

# 书写质量检查（抖动 / 速度突变 / 重复描）
python3 tools/compiler/quality.py --input sujian-glyphs.zip --verbose
```

- 基线映射：格子纵向 `0.78` 处为基线，格宽对应 1000 单位 em
- 外轮廓顺时针、内洞逆时针，符合 TrueType 非零环绕规则

工具源码采用 [Apache-2.0](tools/LICENSE)，见 [NOTICE](tools/NOTICE)。字体、手写字形及其他美术资源的授权另由作者决定。

## 字体文件与 PR

本仓库不接收字体文件（`.ttf` / `.otf` / `.woff2`）和字迹数据的 Pull Request：二进制字形没法逐行评审，授权归属也容易混。

- 字体由作者本人用采集器书写、`build_font.py` 生成，直接提交到 `fonts/`，需要分发的走 release
- 代码、文档、构建脚本欢迎 PR；工具源码的 Apache-2.0 不覆盖字体和笔迹

Issue 也不受理笔画、字形类反馈（比如“这个字某一笔不对”“字形不好看”）：笔画就是作者本人的手写，改了就不是这个字体了。仓库里的文字内容写错（错别字、说明有误）欢迎提 issue。

`fonts/SujianHand-Regular.ttf` 是从 `glyphs/samples/` 里作者在平板写的 31 个字（数字 0–9 和 21 个汉字）直接编译的样本，可以装到系统里先看看效果；`fonts/SujianHand-Dynamic.ttf` 是同一份数据的动态版，多一张私有 [SJHW](tools/compiler/SJHW.md) 表，供素笺播放笔顺。


## 自由手绘交付

[公开协议 SJART v1](tools/compiler/SJART.md) · [跨仓联调样本](examples/handdrawn-v1/paired.sjart)

采集器可选导入包中的任一资源继续编辑，单次导出当前项。用编译器生成一组统一的资源和可选静态 SVG：

```bash
python3 tools/compiler/build_art.py \
  --input examples/handdrawn-v1/paired-source.json \
  --output theme.sjart --svg-dir svg
```

可重复指定 `--input` 批量合并独立导出；用 `--name` 设置新包名。字体构建与现有 SJHW v1 TTF 不受影响。

测试：`python3 -m unittest discover -s tools/compiler` 回归字体和手绘编译器；安装 TypeScript 和 Node 后运行 `tools/collector/tests/test-handdrawn-model.sh`，验证编辑草稿、原始笔迹保留、识别及动态时间轴。ArkUI 触控、文件选择和打包仍需 DevEco SDK 或实际鸿蒙设备验证。
