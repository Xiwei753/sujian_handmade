/*
 * 素笺手作 · 首次启动隐私政策同意页
 */

import { AppLinks } from '../common/AppLinks';
import { CalmWideButton } from './CalmButton';

@Component
export struct PrivacyConsentView {
  @Link privacyChecked: boolean;
  @Prop privacyHint: string = '';
  onAgree: () => void = () => {
  };
  onExit: () => void = () => {
  };
  onShowPolicy: () => void = () => {
  };
  onOpenRepo: () => void = () => {
  };

  @Builder
  private Bullet(text: string) {
    Row() {
      Circle({ width: 6, height: 6 })
        .fill($r('app.color.accent'))
        .margin({ top: 7 })
      Text(text)
        .fontSize(14)
        .fontColor($r('app.color.text_secondary'))
        .lineHeight(22)
        .margin({ left: 8 })
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  build() {
    Column() {
      Row() {
        Stack({ alignContent: Alignment.Center }) {
          Text('笺')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_on_hero'))
        }
        .width(52)
        .height(52)
        .borderRadius(16)
        .linearGradient({
          angle: 135,
          colors: [
            [$r('app.color.hero_gradient_start'), 0],
            [$r('app.color.hero_gradient_end'), 1]
          ]
        })
        .shadow({
          radius: 14,
          color: $r('app.color.hero_shadow'),
          offsetX: 0,
          offsetY: 6
        })

        Column() {
          Text('素笺手记')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text('隐私政策')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.link'))
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 12 })
      }
      .width('100%')
      .margin({ top: 18 })

      Text('素笺手记是一款完全离线的手写字形采集工具。使用前请阅读并同意《隐私政策》。')
        .fontSize(14)
        .fontColor($r('app.color.text_secondary'))
        .lineHeight(22)
        .margin({ top: 14 })

      Scroll() {
        Column({ space: 12 }) {
          this.Bullet('本应用不联网，不收集、不上传任何个人信息，也不申请网络、存储等系统权限。')
          this.Bullet('你的字形笔迹、字体和备份只保存在本机；只有你主动导出时，才会通过系统文件保存界面写到自选位置。')
          this.Bullet('本应用不接入广告、统计或第三方数据服务，不会与任何第三方共享你的数据。')
          this.Bullet('你可以随时清除应用数据或卸载应用，删除本机保存的全部数据。')
        }
        .width('100%')
        .padding(16)
      }
      .width('100%')
      .layoutWeight(1)
      .backgroundColor($r('app.color.surface'))
      .borderRadius(18)
      .border({ width: 1, color: $r('app.color.border') })
      .shadow({
        radius: 10,
        color: $r('app.color.card_shadow'),
        offsetX: 0,
        offsetY: 4
      })
      .margin({ top: 14 })
      .align(Alignment.Top)

      Column() {
        Text('查看《隐私政策》全文')
          .fontSize(14)
          .fontColor($r('app.color.link'))
          .decoration({ type: TextDecorationType.Underline })
          .onClick(() => {
            this.onShowPolicy();
          })
        Text('GitHub 开源仓库：' + AppLinks.repositoryLabel())
          .fontSize(13)
          .fontColor($r('app.color.link'))
          .decoration({ type: TextDecorationType.Underline })
          .margin({ top: 8 })
          .onClick(() => {
            this.onOpenRepo();
          })
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .margin({ top: 12 })

      if (this.privacyHint.length > 0) {
        Text(this.privacyHint)
          .fontSize(12)
          .fontColor($r('app.color.error'))
          .margin({ top: 6 })
      }

      Row() {
        Checkbox({ name: 'privacyAgree', group: 'privacy' })
          .select(this.privacyChecked)
          .selectedColor($r('app.color.accent'))
          .unselectedColor($r('app.color.text_secondary'))
          .mark({ strokeColor: $r('app.color.text_on_accent') })
          .width(20)
          .height(20)
          .onChange((value: boolean) => {
            this.privacyChecked = value;
          })
        Text('我已阅读并同意《隐私政策》')
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .margin({ left: 6 })
          .onClick(() => {
            this.privacyChecked = !this.privacyChecked;
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.Start)
      .margin({ top: 14 })

      CalmWideButton({
        label: '同意并继续',
        primary: true,
        usable: this.privacyChecked,
        buttonHeight: 46,
        fontSize: 16,
        paddingH: 18,
        marginTop: 12,
        onTap: () => {
          this.onAgree();
        }
      })
      CalmWideButton({
        label: '不同意并退出',
        primary: false,
        usable: true,
        buttonHeight: 44,
        fontSize: 14,
        paddingH: 18,
        marginTop: 10,
        marginBottom: 12,
        onTap: () => {
          this.onExit();
        }
      })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }
}
