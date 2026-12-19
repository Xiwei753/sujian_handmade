/*
 * 素笺手作 · 胶囊模式按钮
 * 统一使用系统 Button 控件与深浅色颜色资源，保证文字对比度。
 */

@Component
export struct ModePill {
  @Prop label: string = '';
  @Prop active: boolean = false;
  @Prop usable: boolean = true;
  onTap: () => void = () => {
  };

  build() {
    Button(this.label, {
      type: ButtonType.Capsule,
      buttonStyle: ButtonStyleMode.NORMAL,
      controlSize: ControlSize.SMALL
    })
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.usable
        ? (this.active ? $r('app.color.text_on_accent') : $r('app.color.text_secondary'))
        : $r('app.color.text_disabled'))
      .backgroundColor(this.active && this.usable ? $r('app.color.accent') : $r('app.color.surface'))
      .border({
        width: 1,
        color: this.active && this.usable ? $r('app.color.accent') : $r('app.color.border')
      })
      .height(32)
      .padding({ left: 14, right: 14 })
      .margin({ right: 6 })
      .onClick(() => {
        if (this.usable) {
          this.onTap();
        }
      })
  }
}
