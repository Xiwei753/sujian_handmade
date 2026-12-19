/*
 * 素笺手作 · 运行日志页
 */

import { Log } from '../common/Logger';

@Component
export struct LogsView {
  @Prop exportHint: string = '';
  onBack: () => void = () => {
  };
  onExport: () => void = () => {
  };

  build() {
    Column() {
      Row() {
        Button('返回', {
          type: ButtonType.Capsule,
          buttonStyle: ButtonStyleMode.NORMAL,
          controlSize: ControlSize.SMALL
        })
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .backgroundColor($r('app.color.surface'))
          .border({ width: 1, color: $r('app.color.border') })
          .height(34)
          .padding({ left: 14, right: 14 })
          .onClick(() => {
            this.onBack();
          })

        Text('运行日志')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .margin({ left: 14 })

        Blank()

        Button('导出', {
          type: ButtonType.Capsule,
          buttonStyle: ButtonStyleMode.EMPHASIZED,
          controlSize: ControlSize.SMALL
        })
          .fontSize(13)
          .fontColor($r('app.color.text_on_accent'))
          .backgroundColor($r('app.color.accent'))
          .height(34)
          .padding({ left: 14, right: 14 })
          .onClick(() => {
            this.onExport();
          })
      }
      .width('100%')
      .height(58)
      .padding({ left: 18, right: 18 })
      .alignItems(VerticalAlign.Center)

      Text(this.exportHint)
        .fontSize(12)
        .fontColor($r('app.color.text_tertiary'))
        .width('100%')
        .padding({ left: 22, right: 22 })

      List() {
        ListItem() {
          Text(Log.recent(400))
            .fontSize(11)
            .fontColor($r('app.color.text_secondary'))
            .lineHeight(16)
            .width('100%')
            .textAlign(TextAlign.Start)
            .copyOption(CopyOptions.LocalDevice)
        }
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .padding({ left: 16, right: 16, top: 6, bottom: 12 })
    }
    .width('100%')
    .height('100%')
  }
}
