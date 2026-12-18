# 私有字形样本（不发布）

本目录不再收录真机笔迹。作者的真实采集数据保存在**仓库之外**的私有目录，例如：

```
~/sujian-private/glyphs/samples/
```

该目录同时保存所有原始文件名、采集元数据和一份带 SHA-256 的备份清单，见私有目录里的
`MANIFEST.json`。公开仓库不跟踪这些文件；仓库里的 `glyphs/samples/u*.json` 已被根
`.gitignore` 忽略，即使临时放在这里也不会误提交。

- 不要删除平板 `filesDir/glyphs/` 里的采集记录。
- 不要用 `fonts/` 里的成品字体覆盖源 JSON。
- 公开联调只用 [`examples/synthetic-glyphs/`](../../examples/synthetic-glyphs/) 的人工合成样本；
  采集器导出的 `sujian-glyphs-<时间戳>.zip` 是私有备份，不是发布成品。

发布字体时由编译器从仓库外私有目录或导出 ZIP 生成，输出到 `fonts/`。笔迹作者为
Xiwei753；笔迹源数据授权以作者声明为准，仓库代码的 Apache-2.0 和 `fonts/OFL.txt`
的字体许可都不自动覆盖未随仓库发布的笔迹源数据。
