/*
 * 素笺手作 · 首页
 * 字表分组入口、自由手绘入口、日志/字体导出/原始备份操作。
 */

import { CharGroup } from '../common/Charset';

@Component
struct GroupCard {
  group: CharGroup = new CharGroup('', '', '', []);
  @Prop count: number = 0;
  onOpen: () => void = () => {
  };

  build() {
    Row() {
      Column() {
        Row() {
          Text(this.group.title)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.group.chars.length > 0
              ? $r('app.color.text_primary')
              : $r('app.color.text_disabled'))
          Text(this.group.hint)
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ left: 10, bottom: 2 })
        }
        .width('100%')

        if (this.group.chars.length > 0) {
          Progress({
            value: this.count,
            total: this.group.chars.length,
            type: ProgressType.Linear
          })
            .width('100%')
            .height(6)
            .color($r('app.color.accent'))
            .backgroundColor($r('app.color.progress_track'))
            .margin({ top: 12 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column() {
        Text(this.group.chars.length > 0
          ? (this.count.toString() + ' / ' + this.group.chars.length.toString())
          : '待导入')
          .fontSize(13)
          .fontColor(this.group.chars.length > 0
            ? $r('app.color.text_secondary')
            : $r('app.color.text_disabled'))
        if (this.group.chars.length > 0) {
          Text(this.count >= this.group.chars.length ? '已完成' : '继续写')
            .fontSize(12)
            .fontColor($r('app.color.text_on_accent'))
            .padding({ left: 12, right: 12, top: 5, bottom: 5 })
            .borderRadius(12)
            .backgroundColor($r('app.color.accent'))
            .margin({ top: 8 })
        }
      }
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 16, bottom: 16 })
    .margin({ bottom: 10 })
    .borderRadius(16)
    .backgroundColor($r('app.color.surface'))
    .border({ width: 1, color: $r('app.color.border') })
    .onClick(() => {
      if (this.group.chars.length > 0) {
        this.onOpen();
      }
    })
  }
}

@Component
export struct HomeView {
  groups: CharGroup[] = [];
  @Prop counts: number[] = [];
  @Prop totalWritten: number = 0;
  @Prop busy: boolean = false;
  @Prop exportHint: string = '';
  onOpenArt: () => void = () => {
  };
  onOpenGroup: (index: number) => void = (index: number) => {
  };
  onOpenLogs: () => void = () => {
  };
  onOpenFontExport: () => void = () => {
  };
  onExportAll: () => void = () => {
  };

  build() {
    Column() {
      Column() {
        Row() {
          Text('素笺手记')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text('手写字形采集')
            .fontSize(13)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ left: 12, bottom: 4 })
          Blank()
          Text('已写 ' + this.totalWritten.toString() + ' 字')
            .fontSize(13)
            .fontColor($r('app.color.text_tertiary'))
        }
        .width('100%')

        Text('照着字格写。写完点「导出字体（.ttf）」可在本机直接生成字体；「原始备份」导出私有笔迹 zip。')
          .fontSize(13)
          .fontColor($r('app.color.text_tertiary'))
          .margin({ top: 10 })
          .width('100%')
      }
      .width('100%')
      .padding({ left: 22, right: 22, top: 22, bottom: 14 })

      Scroll() {
        Column() {
          Text('自由手绘 · 采集草稿（私有）')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
            .padding(16)
            .backgroundColor($r('app.color.surface'))
            .borderRadius(12)
            .border({ width: 1, color: $r('app.color.border') })
            .margin({ bottom: 10 })
            .onClick(() => {
              this.onOpenArt();
            })
          ForEach(this.groups, (group: CharGroup, index: number) => {
            GroupCard({
              group: group,
              count: this.counts[index],
              onOpen: () => {
                this.onOpenGroup(index);
              }
            })
          }, (group: CharGroup) => group.key)
        }
        .width('100%')
        .padding({ left: 22, right: 22, bottom: 8 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)

      Row() {
        Button('日志', {
          type: ButtonType.Capsule,
          buttonStyle: ButtonStyleMode.NORMAL,
          controlSize: ControlSize.SMALL
        })
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .backgroundColor($r('app.color.surface'))
          .border({ width: 1, color: $r('app.color.border') })
          .height(36)
          .padding({ left: 14, right: 14 })
          .margin({ right: 10 })
          .onClick(() => {
            this.onOpenLogs();
          })

        Button('导出字体（.ttf）', {
          type: ButtonType.Capsule,
          buttonStyle: ButtonStyleMode.EMPHASIZED
        })
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.busy
            ? $r('app.color.text_on_accent_disabled')
            : $r('app.color.text_on_accent'))
          .backgroundColor(this.busy ? $r('app.color.accent_disabled') : $r('app.color.accent'))
          .height(40)
          .padding({ left: 18, right: 18 })
          .margin({ right: 10 })
          .onClick(() => {
            if (!this.busy) {
              this.onOpenFontExport();
            }
          })

        Button(this.busy ? '正在打包…' : '原始备份', {
          type: ButtonType.Capsule,
          buttonStyle: ButtonStyleMode.NORMAL,
          controlSize: ControlSize.SMALL
        })
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .backgroundColor($r('app.color.surface'))
          .border({ width: 1, color: $r('app.color.border') })
          .height(36)
          .padding({ left: 14, right: 14 })
          .onClick(() => {
            if (!this.busy) {
              this.onExportAll();
            }
          })

        Text(this.exportHint)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .margin({ left: 14 })
          .maxLines(2)
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 22, right: 22, top: 8, bottom: 18 })
    }
    .width('100%')
    .height('100%')
  }
}
