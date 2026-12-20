/*
 * 素笺手作 · 导出后的好评 / 星标提示弹窗
 */

import { AppLinks } from '../common/AppLinks';
import { CalmButton, CalmWideButton } from './CalmButton';

@CustomDialog
export struct RateDialog {
  controller?: CustomDialogController;
  onOpenReview: () => void = () => {
  };
  onOpenRepo: () => void = () => {
  };
  onMuteChange: (mute: boolean) => void = (mute: boolean) => {
  };
  @State dontShow: boolean = false;

  private closeDialog(): void {
    if (this.controller !== undefined) {
      this.controller.close();
    }
  }

  private openReview(): void {
    this.closeDialog();
    this.onOpenReview();
  }

  private openRepo(): void {
    this.closeDialog();
    this.onOpenRepo();
  }

  private toggleMute(): void {
    this.dontShow = !this.dontShow;
    this.onMuteChange(this.dontShow);
  }

  build() {
    Column() {
      Row() {
        Stack({ alignContent: Alignment.Center }) {
          Text('笺')
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_on_hero'))
        }
        .width(40)
        .height(40)
        .borderRadius(13)
        .linearGradient({
          angle: 135,
          colors: [
            [$r('app.color.hero_gradient_start'), 0],
            [$r('app.color.hero_gradient_end'), 1]
          ]
        })

        Text('喜欢素笺手作吗？')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .margin({ left: 10 })
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text('每次导出后都会轻声问一句。如果这个小工具帮到了你，欢迎去应用市场好评，或到 GitHub 点亮一颗 Star。')
        .fontSize(14)
        .fontColor($r('app.color.text_secondary'))
        .lineHeight(22)
        .margin({ top: 12 })
        .width('100%')

      Row() {
        Column() {
          Text('GitHub 开源仓库')
            .fontSize(12)
            .fontColor($r('app.color.link'))
            .width('100%')
          Text(AppLinks.repositoryLabel())
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .margin({ top: 4 })
            .width('100%')
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text('›')
          .fontSize(22)
          .fontColor($r('app.color.link'))
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .margin({ top: 14 })
      .backgroundColor($r('app.color.surface_selected'))
      .borderRadius(14)
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.openRepo();
      })

      CalmWideButton({
        label: '去应用市场好评',
        primary: true,
        usable: true,
        buttonHeight: 44,
        fontSize: 15,
        paddingH: 18,
        marginTop: 16,
        onTap: () => {
          this.openReview();
        }
      })

      CalmWideButton({
        label: '去 GitHub 星标',
        primary: false,
        usable: true,
        buttonHeight: 44,
        fontSize: 15,
        paddingH: 18,
        marginTop: 10,
        onTap: () => {
          this.openRepo();
        }
      })

      Row() {
        Checkbox({ name: 'rateMute', group: 'rate' })
          .select(this.dontShow)
          .selectedColor($r('app.color.accent'))
          .unselectedColor($r('app.color.text_secondary'))
          .mark({ strokeColor: $r('app.color.text_on_accent') })
          .width(20)
          .height(20)
          .onChange((value: boolean) => {
            if (value !== this.dontShow) {
              this.dontShow = value;
              this.onMuteChange(value);
            }
          })
        Text('此版本不再弹出')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .margin({ left: 6 })
          .layoutWeight(1)
          .onClick(() => {
            this.toggleMute();
          })
        CalmButton({
          label: '关闭',
          compact: true,
          usable: true,
          buttonHeight: 34,
          fontSize: 13,
          paddingH: 16,
          onTap: () => {
            this.closeDialog();
          }
        })
      }
      .width('100%')
      .margin({ top: 14 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 24, right: 24, top: 24, bottom: 20 })
    .alignItems(HorizontalAlign.Start)
  }
}
