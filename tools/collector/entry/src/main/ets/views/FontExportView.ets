/*
 * 素笺手作 · 导出字体页
 * 填写字体信息、调整笔画粗细与动态笔迹开关，本机直接生成 TrueType 字体。
 */

import { CalmButton, CalmWideButton } from './CalmButton';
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
  @Prop bottomInset: number = 12;
  onBack: () => void = () => {
  };
  onExportFont: () => void = () => {
  };

  build() {
    Column() {
      Row({ space: 6 }) {
        ModePill({ label: '返回', usable: !this.busy, onTap: () => { this.onBack(); } })
        Column() {
          Text('导出手写字体')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text('TrueType · 本机生成')
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 4 })

        Blank()

        Text('已有 ' + this.fontCount.toString() + ' 个字')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.accent'))
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .borderRadius(14)
          .backgroundColor($r('app.color.surface_selected'))
      }
      .width('100%')
      .padding({ left: 12, right: 16, top: 10, bottom: 10 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          Text('本机直接生成 TrueType 字体（.ttf），不需要电脑、Python 或其它外部程序。')
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .lineHeight(20)
            .width('100%')
            .padding({ left: 14, right: 14, top: 12, bottom: 12 })
            .margin({ bottom: 16 })
            .borderRadius(16)
            .backgroundColor($r('app.color.surface_selected'))

          Column() {
            Text('字体名称')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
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
              .borderRadius(12)
              .height(44)
              .padding({ left: 12, right: 12 })
              .width('100%')
              .margin({ top: 6, bottom: 14 })
              .onChange((value: string) => {
                this.fontFamily = value;
              })

            Text('作者（可选，写入版权信息）')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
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
              .borderRadius(12)
              .height(44)
              .padding({ left: 12, right: 12 })
              .width('100%')
              .margin({ top: 6, bottom: 14 })
              .onChange((value: string) => {
                this.fontAuthor = value;
              })

            Text('授权说明（可选，例如 SIL OFL 1.1）')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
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
              .borderRadius(12)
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
                .fontColor($r('app.color.text_secondary'))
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
              .lineHeight(18)
              .width('100%')
              .margin({ top: 8, bottom: 16 })
          }
          .width('100%')
          .padding(16)
          .borderRadius(18)
          .backgroundColor($r('app.color.surface'))
          .border({ width: 1, color: $r('app.color.border') })
          .shadow({
            radius: 10,
            color: $r('app.color.card_shadow'),
            offsetX: 0,
            offsetY: 4
          })

          CalmWideButton({
            label: this.busy ? '正在生成字体…' : '导出 .ttf',
            primary: true,
            usable: !this.busy,
            buttonHeight: 48,
            fontSize: 17,
            paddingH: 32,
            marginTop: 18,
            onTap: () => {
              this.onExportFont();
            }
          })

          if (this.exportHint.length > 0) {
            Text(this.exportHint)
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .lineHeight(18)
              .margin({ top: 12 })
              .maxLines(3)
          }
        }
        .width('100%')
        .padding({ left: 18, right: 18, bottom: 24 + this.bottomInset })
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
  }
}
