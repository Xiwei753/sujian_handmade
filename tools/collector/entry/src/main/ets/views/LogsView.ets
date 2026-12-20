/*
 * 素笺手作 · 运行日志页
 */

import { Log } from '../common/Logger';
import { CalmButton } from './CalmButton';
import { ModePill } from './ModePill';

@Component
export struct LogsView {
  @Prop exportHint: string = '';
  @Prop bottomInset: number = 12;
  onBack: () => void = () => {
  };
  onExport: () => void = () => {
  };

  build() {
    Column() {
      Row() {
        ModePill({ label: '返回', usable: true, onTap: () => { this.onBack(); } })

        Column() {
          Text('运行日志')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text('本机运行记录')
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 6 })

        Blank()

        CalmButton({
          label: '导出日志',
          primary: true,
          compact: true,
          usable: true,
          buttonHeight: 34,
          fontSize: 13,
          paddingH: 16,
          onTap: () => {
            this.onExport();
          }
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 10 })
      .alignItems(VerticalAlign.Center)

      if (this.exportHint.length > 0) {
        Text(this.exportHint)
          .fontSize(12)
          .fontColor($r('app.color.link'))
          .width('100%')
          .maxLines(2)
          .padding({ left: 18, right: 18, bottom: 6 })
      }

      List() {
        ListItem() {
          Text(Log.recent(400))
            .fontSize(11)
            .fontColor($r('app.color.text_secondary'))
            .lineHeight(17)
            .width('100%')
            .textAlign(TextAlign.Start)
            .copyOption(CopyOptions.LocalDevice)
            .padding(14)
            .borderRadius(16)
            .backgroundColor($r('app.color.surface'))
            .border({ width: 1, color: $r('app.color.border') })
        }

        ListItem() {
          Row()
            .width('100%')
            .height(this.bottomInset)
        }
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .padding({ left: 16, right: 16, top: 4 })
    }
    .width('100%')
    .height('100%')
  }
}
