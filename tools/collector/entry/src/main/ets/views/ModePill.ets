/*
 * 素笺手作 · 胶囊模式按钮
 * 蓝白胶囊：未选中为白底品牌蓝文字，选中为品牌蓝渐变白字，带柔和蓝色投影与按压反馈。
 */

@Component
export struct ModePill {
  @Prop label: string = '';
  @Prop active: boolean = false;
  @Prop usable: boolean = true;
  onTap: () => void = () => {
  };
  @State pressed: boolean = false;
  @State focused: boolean = false;

  build() {
    Button(this.label, {
      type: ButtonType.Capsule,
      buttonStyle: ButtonStyleMode.NORMAL,
      controlSize: ControlSize.SMALL,
      stateEffect: false
    })
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.usable
        ? (this.active ? $r('app.color.text_on_accent') : $r('app.color.link'))
        : $r('app.color.text_disabled'))
      .backgroundColor(this.usable && this.active
        ? $r('app.color.accent')
        : $r('app.color.surface'))
      .linearGradient({
        angle: 180,
        colors: [
          [this.usable && this.active
            ? $r('app.color.button_primary_top')
            : $r('app.color.button_surface_top'), 0],
          [this.usable && this.active
            ? $r('app.color.accent')
            : $r('app.color.button_surface_bottom'), 1]
        ]
      })
      .border({
        width: this.focused ? 2 : 1,
        color: this.usable && this.active
          ? $r('app.color.accent')
          : (this.focused ? $r('app.color.accent') : $r('app.color.border'))
      })
      .shadow({
        radius: this.usable ? (this.pressed ? 3 : (this.active ? 10 : 6)) : 0,
        color: this.usable
          ? (this.pressed ? $r('app.color.button_glow_soft') : $r('app.color.button_glow'))
          : $r('app.color.button_glow_soft'),
        offsetX: 0,
        offsetY: this.pressed ? 1 : 3
      })
      .scale({ x: this.pressed && this.usable ? 0.97 : 1, y: this.pressed && this.usable ? 0.97 : 1 })
      .animation({ duration: 130, curve: Curve.Sharp })
      .height(32)
      .padding({ left: 14, right: 14 })
      .margin({ right: 6 })
      .focusable(this.usable)
      .focusOnTouch(true)
      .onFocus(() => {
        this.focused = true;
      })
      .onBlur(() => {
        this.pressed = false;
        this.focused = false;
      })
      .onTouch((event: TouchEvent) => {
        if (!this.usable) {
          return;
        }
        if (event.type === TouchType.Down) {
          this.pressed = true;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.pressed = false;
        }
      })
      .onClick(() => {
        if (this.usable) {
          this.onTap();
        }
      })
  }
}
