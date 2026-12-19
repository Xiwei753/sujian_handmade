/*
 * 素笺手作 · 运行日志页
 */

import { Log } from '../common/Logger';
import { CalmButton } from './CalmButton';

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
        CalmButton({
          label: '返回',
          compact: true,
          usable: true,
          buttonHeight: 34,
          fontSize: 14,
          paddingH: 14,
          onTap: () => {
            this.onBack();
          }
        })

        Text('运行日志')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .margin({ left: 10 })

        Blank()

        CalmButton({
          label: '导出',
          primary: true,
          compact: true,
          usable: true,
          buttonHeight: 34,
          fontSize: 13,
          paddingH: 14,
          onTap: () => {
            this.onExport();
          }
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
