/*
 * 素笺手作 · 首页
 * 字表分组入口、自由手绘入口、日志/字体导出/原始备份操作。
 */

import { CharGroup } from '../common/Charset';
import { CalmButton } from './CalmButton';
import { ModePill } from './ModePill';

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
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.group.chars.length > 0
              ? $r('app.color.text_primary')
              : $r('app.color.text_disabled'))
          Text(this.group.hint)
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ left: 8, bottom: 2 })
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
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_on_accent'))
            .padding({ left: 12, right: 12, top: 5, bottom: 5 })
            .borderRadius(13)
            .backgroundColor(this.count >= this.group.chars.length
              ? $r('app.color.success')
              : $r('app.color.accent'))
            .margin({ top: 8 })
        }
      }
      .alignItems(HorizontalAlign.End)
      .margin({ left: 12 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .margin({ bottom: 10 })
    .borderRadius(18)
    .backgroundColor($r('app.color.surface'))
    .border({ width: 1, color: $r('app.color.border') })
    .shadow({
      radius: 10,
      color: $r('app.color.card_shadow'),
      offsetX: 0,
      offsetY: 4
    })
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
  @Prop themeLabel: string = '跟随系统';
  @Prop bottomInset: number = 12;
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
  onCycleTheme: () => void = () => {
  };

  build() {
    Column() {
      Column() {
        Stack({ alignContent: Alignment.Center }) {
          Column() {
          Row() {
            Column() {
              Text('素笺手记')
                .fontSize(30)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_on_hero'))
              Text('手写字形采集')
                .fontSize(13)
                .fontColor($r('app.color.hero_subtitle'))
                .margin({ top: 4 })
            }
            .alignItems(HorizontalAlign.Start)

            Blank()

            ModePill({
              label: this.themeLabel,
              active: false,
              usable: true,
              onTap: () => {
                this.onCycleTheme();
              }
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row({ space: 10 }) {
            Row() {
              Text('已写')
                .fontSize(12)
                .fontColor($r('app.color.accent'))
              Text(this.totalWritten.toString() + ' 字')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.accent'))
                .margin({ left: 5 })
            }
            .padding({ left: 14, right: 14, top: 6, bottom: 6 })
            .borderRadius(15)
            .backgroundColor($r('app.color.surface'))

            Text('本机生成 · 完全离线')
              .fontSize(12)
              .fontColor($r('app.color.hero_subtitle'))
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .borderRadius(15)
              .border({ width: 1, color: $r('app.color.hero_subtitle') })
          }
          .width('100%')
          .margin({ top: 16 })

          Text('照着字格写。写完点「导出字体（.ttf）」可在本机直接生成字体；「原始备份」导出私有笔迹 zip。')
            .fontSize(12)
            .fontColor($r('app.color.hero_subtitle'))
            .lineHeight(19)
            .margin({ top: 12 })
            .width('100%')
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 18, bottom: 18 })
        .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .borderRadius(26)
        .linearGradient({
          angle: 135,
          colors: [
            [$r('app.color.hero_gradient_start'), 0],
            [$r('app.color.hero_gradient_end'), 1]
          ]
        })
        .shadow({
          radius: 18,
          color: $r('app.color.hero_shadow'),
          offsetX: 0,
          offsetY: 8
        })
        .clip(true)
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 10 })

      Scroll() {
        Column() {
          Row() {
            Stack({ alignContent: Alignment.Center }) {
              Text('绘')
                .fontSize(21)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_on_accent'))
            }
            .width(44)
            .height(44)
            .borderRadius(14)
            .linearGradient({
              angle: 135,
              colors: [
                [$r('app.color.button_primary_top'), 0],
                [$r('app.color.accent'), 1]
              ]
            })

            Column() {
              Text('自由手绘')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
              Text('采集草稿（私有），也可以识别成图标资源')
                .fontSize(12)
                .fontColor($r('app.color.text_tertiary'))
                .margin({ top: 4 })
            }
            .alignItems(HorizontalAlign.Start)
            .margin({ left: 12 })
            .layoutWeight(1)

            Text('›')
              .fontSize(26)
              .fontColor($r('app.color.link'))
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 12, bottom: 12 })
          .margin({ top: 14, bottom: 10 })
          .borderRadius(18)
          .backgroundColor($r('app.color.surface'))
          .border({ width: 1, color: $r('app.color.border') })
          .shadow({
            radius: 10,
            color: $r('app.color.card_shadow'),
            offsetX: 0,
            offsetY: 4
          })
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
        .padding({ left: 18, right: 18, bottom: 8 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)

      Column() {
        if (this.exportHint.length > 0) {
          Text(this.exportHint)
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .maxLines(2)
            .margin({ bottom: 8 })
        }
        Row({ space: 8 }) {
          CalmButton({
            label: '日志',
            compact: true,
            usable: true,
            buttonHeight: 36,
            paddingH: 14,
            onTap: () => {
              this.onOpenLogs();
            }
          })

          CalmButton({
            label: '导出字体（.ttf）',
            primary: true,
            compact: false,
            usable: !this.busy,
            buttonHeight: 40,
            fontSize: 15,
            paddingH: 18,
            onTap: () => {
              this.onOpenFontExport();
            }
          })

          CalmButton({
            label: this.busy ? '正在打包…' : '原始备份',
            compact: true,
            usable: !this.busy,
            buttonHeight: 36,
            paddingH: 14,
            onTap: () => {
              this.onExportAll();
            }
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 8, bottom: 10 })
    }
    .width('100%')
    .height('100%')
    .padding({ bottom: this.bottomInset })
  }
}
