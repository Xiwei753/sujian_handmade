/*
 * 素笺手作 · 首次启动隐私政策同意页
 */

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

  build() {
    Column() {
      Text('隐私政策')
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .margin({ top: 28 })
      Text('素笺手记是一款完全离线的手写字形采集工具。使用前请阅读并同意《隐私政策》。')
        .fontSize(15)
        .fontColor($r('app.color.text_secondary'))
        .lineHeight(24)
        .margin({ top: 12 })
      Scroll() {
        Column({ space: 12 }) {
          Text('● 本应用不联网，不收集、不上传任何个人信息，也不申请网络、存储等系统权限。')
            .fontSize(14)
            .fontColor($r('app.color.text_secondary'))
            .lineHeight(22)
            .width('100%')
          Text('● 你的字形笔迹、字体和备份只保存在本机；只有你主动导出时，才会通过系统文件保存界面写到自选位置。')
            .fontSize(14)
            .fontColor($r('app.color.text_secondary'))
            .lineHeight(22)
            .width('100%')
          Text('● 本应用不接入广告、统计或第三方数据服务，不会与任何第三方共享你的数据。')
            .fontSize(14)
            .fontColor($r('app.color.text_secondary'))
            .lineHeight(22)
            .width('100%')
          Text('● 你可以随时清除应用数据或卸载应用，删除本机保存的全部数据。')
            .fontSize(14)
            .fontColor($r('app.color.text_secondary'))
            .lineHeight(22)
            .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 16 })
      }
      .width('100%')
      .layoutWeight(1)
      .backgroundColor($r('app.color.surface'))
      .borderRadius(12)
      .border({ width: 1, color: $r('app.color.border') })
      .margin({ top: 16 })
      .align(Alignment.Top)

      Text('查看《隐私政策》全文')
        .fontSize(14)
        .fontColor($r('app.color.link'))
        .decoration({ type: TextDecorationType.Underline })
        .margin({ top: 12 })
        .onClick(() => {
          this.onShowPolicy();
        })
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
      .margin({ top: 16 })

      Button('同意并继续', {
        type: ButtonType.Capsule,
        buttonStyle: ButtonStyleMode.EMPHASIZED
      })
        .fontSize(16)
        .fontColor(this.privacyChecked
          ? $r('app.color.text_on_accent')
          : $r('app.color.text_on_accent_disabled'))
        .backgroundColor(this.privacyChecked
          ? $r('app.color.accent')
          : $r('app.color.accent_disabled'))
        .width('100%')
        .height(46)
        .margin({ top: 14 })
        .onClick(() => {
          this.onAgree();
        })
      Button('不同意并退出', {
        type: ButtonType.Capsule,
        buttonStyle: ButtonStyleMode.NORMAL
      })
        .fontSize(14)
        .fontColor($r('app.color.text_secondary'))
        .backgroundColor($r('app.color.surface'))
        .border({ width: 1, color: $r('app.color.border') })
        .width('100%')
        .height(44)
        .margin({ top: 10, bottom: 20 })
        .onClick(() => {
          this.onExit();
        })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24 })
    .backgroundColor($r('app.color.page_background'))
  }
}
