/*
 * 素笺手作 · 导出字体页
 * 填写字体信息、调整笔画粗细与动态笔迹开关，本机直接生成 TrueType 字体。
 */

import { ModePill } from './ModePill';

@Component
export struct FontExportView {
  @Prop busy: boolean = false;
  @Prop fontCount: number = 0;
  @Link fontFamily: string;
  @Link fontAuthor: string;
  @Link fontLicense: string;
  @Link fontWeight: number;
  @Link fontDynamic: boolean;
  @Prop exportHint: string = '';
  onBack: () => void = () => {
  };
  onExportFont: () => void = () => {
  };

  build() {
    Column() {
      Row({ space: 6 }) {
        ModePill({ label: '返回', usable: !this.busy, onTap: () => { this.onBack(); } })
        Text('导出手写字体')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Blank()
        Text('已有 ' + this.fontCount.toString() + ' 个字')
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width('100%')
      .height(54)
      .padding({ left: 8, right: 16 })

      Scroll() {
        Column() {
          Text('本机直接生成 TrueType 字体（.ttf），不需要电脑、Python 或其它外部程序。')
            .fontSize(13)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .margin({ bottom: 16 })

          Text('字体名称')
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
          TextInput({ text: this.fontFamily, placeholder: '我的手写体' })
            .maxLength(48)
            .fontSize(15)
            .fontColor($r('app.color.text_primary'))
            .placeholderColor($r('app.color.text_hint'))
            .caretColor($r('app.color.accent'))
            .backgroundColor($r('app.color.input_background'))
            .border({ width: 1, color: $r('app.color.input_border') })
            .borderRadius(10)
            .height(44)
            .padding({ left: 12, right: 12 })
            .width('100%')
            .margin({ top: 6, bottom: 14 })
            .onChange((value: string) => {
              this.fontFamily = value;
            })

          Text('作者（可选，写入版权信息）')
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
          TextInput({ text: this.fontAuthor, placeholder: '你的名字' })
            .maxLength(64)
            .fontSize(15)
            .fontColor($r('app.color.text_primary'))
            .placeholderColor($r('app.color.text_hint'))
            .caretColor($r('app.color.accent'))
            .backgroundColor($r('app.color.input_background'))
            .border({ width: 1, color: $r('app.color.input_border') })
            .borderRadius(10)
            .height(44)
            .padding({ left: 12, right: 12 })
            .width('100%')
            .margin({ top: 6, bottom: 14 })
            .onChange((value: string) => {
              this.fontAuthor = value;
            })

          Text('授权说明（可选，例如 SIL OFL 1.1）')
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
          TextInput({ text: this.fontLicense, placeholder: '不填则不写入授权声明' })
            .maxLength(512)
            .fontSize(15)
            .fontColor($r('app.color.text_primary'))
            .placeholderColor($r('app.color.text_hint'))
            .caretColor($r('app.color.accent'))
            .backgroundColor($r('app.color.input_background'))
            .border({ width: 1, color: $r('app.color.input_border') })
            .borderRadius(10)
            .height(44)
            .padding({ left: 12, right: 12 })
            .width('100%')
            .margin({ top: 6, bottom: 14 })
            .onChange((value: string) => {
              this.fontLicense = value;
            })

          Row() {
            Text('笔画粗细')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
            Slider({ value: this.fontWeight, min: 100, max: 200, step: 10 })
              .layoutWeight(1)
              .margin({ left: 10, right: 10 })
              .selectedColor($r('app.color.accent'))
              .trackColor($r('app.color.slider_track'))
              .blockColor($r('app.color.slider_block'))
              .onChange((value: number) => {
                this.fontWeight = Math.round(value);
              })
            Text((this.fontWeight / 100).toFixed(1) + '×')
              .fontSize(12)
              .fontColor($r('app.color.text_tertiary'))
              .width(44)
          }
          .width('100%')
          .height(46)

          Row() {
            Text('动态笔迹（写入 SJHW，可按笔顺播放）')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
            Blank()
            ModePill({
              label: this.fontDynamic ? '开启' : '关闭',
              active: this.fontDynamic,
              usable: !this.busy,
              onTap: () => {
                this.fontDynamic = !this.fontDynamic;
              }
            })
          }
          .width('100%')
          .height(44)

          Text('字体名称、作者和授权说明由你填写；修改他人字体前请先确认原字体许可。')
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .margin({ top: 8, bottom: 18 })

          Button(this.busy ? '正在生成字体…' : '导出 .ttf', {
            type: ButtonType.Capsule,
            buttonStyle: ButtonStyleMode.EMPHASIZED
          })
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.busy
              ? $r('app.color.text_on_accent_disabled')
              : $r('app.color.text_on_accent'))
            .backgroundColor(this.busy ? $r('app.color.accent_disabled') : $r('app.color.accent'))
            .height(48)
            .padding({ left: 32, right: 32 })
            .onClick(() => {
              if (!this.busy) {
                this.onExportFont();
              }
            })

          Text(this.exportHint)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .margin({ top: 12 })
            .maxLines(3)
        }
        .width('100%')
        .padding({ left: 22, right: 22, bottom: 24 })
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
  }
}
