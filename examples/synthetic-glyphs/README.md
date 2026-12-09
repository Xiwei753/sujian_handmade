# 合成字形样本

公开仓库里用于编译器回归的字形数据。`u0030.json`（0）与 `u0031.json`（1）由
[`generate.py`](generate.py) 用椭圆、线段和正弦压感参数生成，时间轴也是人工构造的
相对毫秒；不含作者真实笔迹、设备信息或实际采集时间。

```bash
python3 examples/synthetic-glyphs/generate.py
python3 tools/compiler/build_font.py \
  --input examples/synthetic-glyphs \
  --output /tmp/synthetic.ttf --dynamic \
  --family 'Synthetic Fixture' --author 'Synthetic fixture'
python3 -m unittest discover -s tools/compiler
```

真实字形只保存在仓库外的作者私有目录，不在此目录，也不提交到 Git。私有工作流见
[根 README](../../README.md) 的「私有源数据与发布」。
