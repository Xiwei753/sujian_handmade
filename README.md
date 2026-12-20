# 素笺手作 · sujian-handmade

把鸿蒙平板上的手写字迹、图标与笔触，做成可用的字体、图标库和 UI / 动画资源。

## 目录

```
fonts/        字体成品
glyphs/       私有字形目录说明（真实笔迹不入库）与处理后的矢量
icons/        手绘图标
components/   手绘 UI 组件
animations/   手绘动画资源
examples/     合成联调样本与格式样本
tools/
  collector/  鸿蒙平板采集器
  compiler/   Python 字体和手绘资源构建工具
```

## 流程

1. 平板上打开采集器，按字帖逐字书写（参考 / 描改两种模式）。
2. 点「导出字体（.ttf）」，采集器在平板上直接用内置的纯 ArkTS 字体引擎生成 TrueType 字体并保存；不需要电脑端、Python 或外部程序。
3. 需要继续加工、生成仓库发布字体或写动态笔迹表时，可用「原始备份」导出 zip，再在电脑上执行 `tools/compiler/build_font.py`；公开联调样本见 `examples/synthetic-glyphs/`。

## 书写格标准

格子就是 **1 em**（字体 1000 单位），这样同一字号下和系统字体一样大。

- 横向：格宽 0–1000 单位
- 纵向：基线在格子 88% 处；字顶可到 4% 左右，下探到 96%（给「十」这类高字留出空间）
- 参考字按 1 em 渲染，基线与 88% 线对齐；「描改」里照着描即可
- 编译：`font_x = x × 1000`，`font_y = (0.88 - y) × 1000`，字宽 1000

按参考字描满的汉字，字形高度约 0.86–0.9 em，和思源黑体、HarmonyOS Sans 等标准字体同一比例；拉丁字母落在 x 高度线（0.38）和大写高线（0.18）之间。更早的 0.72 em / 0.78 基线数据仍可用 `--baseline 0.78` 重建；公开联调样本在 `examples/synthetic-glyphs/`，真实源数据在仓库外私有目录。

## 私有源数据与发布

真实采集数据（`uXXXX.json`）由作者本地或私有存储保管，不进入公开仓库。本仓库只发布字体、处理后的矢量资源、格式规范和工具源码。

- 作者私有目录示例：`~/sujian-private/`，含 `glyphs/samples/u*.json`、原始文件名和 `MANIFEST.json`（SHA-256、字数、采样点数）。可自行备份或加密同步。
- 根 `.gitignore` 已忽略 `/glyphs/private/`、`/art/private/`、`/exports/`、`/glyphs/samples/u*.json` 和采集器导出的 `sujian-glyphs-*.zip`。
- 公开联调样本在 [`examples/synthetic-glyphs/`](examples/synthetic-glyphs/)：`generate.py` 用椭圆、线段和人工时间轴生成 0、1，不含真实笔迹。`examples/handdrawn-v1/` 仍是人工构造的手绘联调包。
- 正式编译的输入是仓库外私有目录或采集器备份 ZIP，输出写到 `fonts/`、`icons/`、`components/`、`animations/`。构建器不会改写输入。
- 发布成品只携带渲染所需的轮廓、处理后几何和相对时间；不携带原始采样、设备信息或实际采集时间。编译器生成的发布 SJART 默认不写可编辑 `source`，本地草稿或合成联调用 `--keep-source`。
- 采集器的「导出字体（.ttf）」在本机直接生成字体；「原始备份」只导出私有笔迹 zip，供电脑端继续加工。不要在平板上删除 `filesDir/glyphs/` 的采集记录，也不要用成品字体覆盖源 JSON。

历史清理已在所有者授权后执行：`glyphs/samples/u*.json` 已从全部可达历史移除，并强制更新 `main`。旧提交和已合并 PR 的 `refs/pull/*` 仍可能按 SHA 访问，直到按 [GitHub 官方文档](https://docs.github.com/zh/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository) 联系 GitHub Support 清除缓存视图和不可达对象；外部克隆、fork 和缓存无法保证撤回。未经所有者明确授权，不再改写历史或强制推送。

## tools/collector

鸿蒙平板采集器（Stage 模型，ArkTS/ArkUI），包括「按字帖采集」和「自由手绘」，不含笔记功能。

- 字表：数字、大写字母、小写字母；通用规范汉字表全表 8105 字（一级 3500 / 二级 3000 / 三级 1605）已内置
- 书写格：田字格 + 基线（0.88）+ x 高度线（0.38）+ 大写字高线（0.18）
- 笔：圆头，笔粗滑杆 3%–14%（默认 7%）；线宽随压感变化（最轻约为设定值的 40%，压满 100%）
- 笔的硬件事件：捏一下笔杆 = 橡皮开/关，双击笔杆 = 撤销（需要设备带手写笔服务，没有时自动忽略）
- 每个点记录 `x / y / pressure / tiltX / tiltY / roll / speed / t`，坐标按格宽归一化；`speed` 为格宽/秒，`roll` 为笔杆旋转角，`t` 是开机以来的纳秒
- 每个字自动保存为 `filesDir/glyphs/uXXXX.json`
- 支持断点续写、橡皮、撤销、重做、清空
- 导出字体：系统文件保存框 → `.ttf`（本机纯 ArkTS 生成，不依赖电脑端或第三方字体库；可选动态 SJHW 表、字重、字体名、作者和授权说明）
- 导出原始笔迹（私有备份）：系统文件保存框 → zip（原始字形 JSON + meta.json）
- 运行日志：`filesDir/logs/sujian.log`（超过 512KB 轮转），记录启动、每次落笔的笔型/压感、字形读写、导出结果；首页「日志」可查看和导出
- 包名 `com.xiwei.sujianhandmade`，compatible SDK `5.0.0(12)`，target SDK `26.0.0(26)`（API 26 开启系统沉浸光感，低版本自动回退为普通布局）
- 自由手绘：填写语义 ID，按需调整高宽比、类型和动态开关；可自由绘制、试用线段/圆或椭圆/矩形/箭头/闭合轮廓的识别候选，然后预览或保存 SJART。原笔迹只留在本机草稿与私有导出中，发布包由编译器另出；已有草稿在导入新包前保留一份备份。
- 签名材料（p12 / 证书 / profile / 口令）不入库，放本地 `signing/`

构建：

```bash
cd tools/collector
hvigorw assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug
```

产物：`tools/collector/entry/build/default/outputs/default/entry-default-signed.hap`

正式版（`store` 产品、release 签名）：

```bash
cd tools/collector
hvigorw assembleApp --mode project -p product=store -p buildMode=release --no-daemon
```

产物：`tools/collector/build/outputs/store/collector-store-signed.app`（单 HAP 为 `tools/collector/entry/build/store/outputs/default/entry-default-signed.hap`）

## tools/compiler

字形包 → TrueType 字体。输入是仓库外私有目录或采集器备份 zip，笔迹是「中心线 + 笔宽」，构建时按每个点的压感算出半径（与 App 一致的 40%–100%），沿中心线扩成变宽轮廓并合并，再交给 fontTools 组装。

```bash
python3 -m pip install --user fonttools shapely pillow
python3 tools/compiler/build_font.py \
  --input ~/sujian-private/glyphs/samples \
  --output fonts/SujianHand-Regular.ttf \
  --preview fonts/preview.png \
  --svg-dir glyphs/svg \
  --license 'SIL Open Font License 1.1; Reserved Font Names: Sujian Hand, SujianHand, Sujian Handmade, 素笺手作' \
  --license-url https://openfontlicense.org
```

`--svg-dir` 会把每个字的笔迹轨迹额外导出一份 SVG（1000 单位 em），方便在矢量软件里检查或手改。
默认就是照原样还原：只按压感决定粗细，不加收锋、不按速度改笔形。
`--taper` 起笔/收笔收锋（实验）。
`--speed-ink` 快笔变细（实验）。
`--tilt-ink` 按笔身倾角做侧锋（椭圆笔尖，法线方向变宽，默认关）。
`--weight 0.6 / 1.0 / 1.5` 同一份数据出细体/常规/粗体。

加 `--dynamic` 即在同一 TTF 写入 [SJHW 时间轴](tools/compiler/SJHW.md)。普通字体应用仍按标准 TrueType 显示；支持 SJHW 的素笺可以按笔顺、速度、压感播放。该表只写轮廓、处理后几何和相对毫秒，不写原始采样、设备信息或实际采集时间。可用 `--author` 指定笔迹作者（默认 Xiwei753），`--license`、`--license-url` 填写字体 name 表；本仓库字体按 [fonts/OFL.txt](fonts/OFL.txt) 的 SIL OFL 1.1 发布并保留字体名，构建脚本本身不预设许可。可从 [fonts/](fonts/) 取数字 0、1 的联调样本。

配套脚本：

```bash
# 笔迹回放（GIF / MP4 / 采样拼图）
python3 tools/compiler/replay.py --input examples/synthetic-glyphs/u0030.json --gif out/0.gif --mp4 out/0.mp4 --sheet out/0-sheet.png

# 从动态 TTF 回放 1
python3 tools/compiler/replay.py --input fonts/sujian-test-dynamic.ttf --char 1 --gif out/1.gif

# 书写质量检查（抖动 / 速度突变 / 重复描）
python3 tools/compiler/quality.py --input ~/sujian-private/glyphs/samples --verbose
```

- 基线映射：格子纵向 `0.88` 处为基线，格宽对应 1000 单位 em
- 外轮廓顺时针、内洞逆时针，符合 TrueType 非零环绕规则

## 许可

- 仓库中的代码、文档和构建脚本采用 [Apache-2.0](LICENSE)，见 [NOTICE](tools/NOTICE)。
- `fonts/` 中的字体采用 [SIL Open Font License 1.1](fonts/OFL.txt)，保留字体名为 `Sujian Hand`、`SujianHand`、`Sujian Handmade`、`素笺手作`。可以修改和再分发，但只要改了（哪怕只改一笔轮廓），就属于修改版，不得再使用这些保留名称，也不得单独出售字体；修改版同样必须按 OFL 1.1 分发。
- 手写字形、原始笔迹、图标和其他美术资源不由 Apache-2.0 覆盖，授权另行声明；`fonts/` 的字体许可也不自动覆盖未随仓库发布的笔迹源数据。

## 字体文件与 PR

本仓库不接收字体文件（`.ttf` / `.otf` / `.woff2`）和字迹数据的 Pull Request：二进制字形没法逐行评审，授权归属也容易混。

- 字体由作者本人用采集器书写、`build_font.py` 生成，直接提交到 `fonts/`，需要分发的走 release
- 代码、文档、构建脚本欢迎 PR；Apache-2.0 不覆盖字体、笔迹和美术资源，字体适用 `fonts/OFL.txt` 的 OFL 1.1

Issue 也不受理笔画、字形类反馈（比如“这个字某一笔不对”“字形不好看”）：笔画就是作者本人的手写，改了就不是这个字体了。仓库里的文字内容写错（错别字、说明有误）欢迎提 issue。

`fonts/SujianHand-Regular.ttf` 是从作者在平板写的 102 个字（数字 0–9 和 92 个汉字）编译的样本，源 JSON 在仓库外私有目录，字体可以直接装到系统里看效果；`fonts/SujianHand-Dynamic.ttf` 是同一份数据的动态版，多一张私有 [SJHW](tools/compiler/SJHW.md) 表，供素笺播放笔顺。


## 自由手绘交付

[公开协议 SJART v1](tools/compiler/SJART.md) · [跨仓联调样本](examples/handdrawn-v1/paired.sjart)

采集器可选导入包中的任一资源继续编辑，单次导出当前项；采集器导出的 `.sjart` 是带原始笔迹的私有草稿。发布用的成品由编译器从私有源文件生成，默认不写原始 `source`：

```bash
# 发布成品：只带轮廓、处理后几何和相对时间
python3 tools/compiler/build_art.py \
  --input ~/sujian-private/art/icon.search.json \
  --output icons/icon.search.sjart --svg-dir icons/svg

# 合成联调样本保留可编辑源记录（仅供私有草稿/联调）
python3 tools/compiler/build_art.py \
  --input examples/handdrawn-v1/paired-source.json \
  --output examples/handdrawn-v1/paired.sjart --keep-source
```

可重复指定 `--input` 批量合并独立导出；用 `--name` 设置新包名。混合来源的 `author` / `license` 按资源记录，不提升为整包声明。字体构建与现有 SJHW v1 TTF 不受影响。

测试：`python3 -m unittest discover -s tools/compiler` 用 `examples/synthetic-glyphs/` 和 `examples/handdrawn-v1/` 的人工数据回归字体与手绘编译器；安装 TypeScript 和 Node 后运行 `tools/collector/tests/test-handdrawn-model.sh`（编辑草稿、原始笔迹保留、识别及动态时间轴）和 `tools/collector/tests/test-font-export.sh`（本机 TTF 表、校验和、cmap 4/12、轮廓与 SJHW）。ArkUI 触控、文件选择和打包仍需 DevEco SDK 或实际鸿蒙设备验证。
