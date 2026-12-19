/*
 * 素笺手作 · 沉静光感按钮
 * 胶囊按钮带轻微顶部受光渐变、柔和外发光与按压缩放；颜色全部来自深浅色资源。
 */

@Component
export struct CalmButton {
  @Prop label: string = '';
  @Prop primary: boolean = false;
  @Prop compact: boolean = true;
  @Prop usable: boolean = true;
  @Prop buttonHeight: number = 0;
  @Prop fontSize: number = 0;
  @Prop paddingH: number = 14;
  @Prop marginRight: number = 0;
  @Prop marginTop: number = 0;
  onTap: () => void = () => {
  };
  @State pressed: boolean = false;
  @State focused: boolean = false;

  private heightValue(): number {
    if (this.buttonHeight > 0) {
      return this.buttonHeight;
    }
    return this.compact ? 34 : 44;
  }

  private fontValue(): number {
    if (this.fontSize > 0) {
      return this.fontSize;
    }
    return this.compact ? 13 : 15;
  }

  build() {
    Button(this.label, {
      type: ButtonType.Capsule,
      buttonStyle: ButtonStyleMode.NORMAL,
      controlSize: this.compact ? ControlSize.SMALL : ControlSize.NORMAL,
      stateEffect: false
    })
      .fontSize(this.fontValue())
      .fontWeight(this.primary ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.primary
        ? (this.usable ? $r('app.color.text_on_accent') : $r('app.color.text_on_accent_disabled'))
        : (this.usable ? $r('app.color.text_secondary') : $r('app.color.text_disabled')))
      .backgroundColor(this.primary && !this.usable
        ? $r('app.color.accent_disabled')
        : (this.primary ? $r('app.color.accent') : $r('app.color.surface')))
      .linearGradient({
        angle: 180,
        colors: [
          [this.primary && this.usable
            ? $r('app.color.button_primary_top')
            : (this.primary ? $r('app.color.accent_disabled') : $r('app.color.button_surface_top')), 0],
          [this.primary && this.usable
            ? $r('app.color.accent')
            : (this.primary ? $r('app.color.accent_disabled') : $r('app.color.button_surface_bottom')), 1]
        ]
      })
      .border({
        width: this.focused ? 2 : 1,
        color: this.primary && this.usable
          ? $r('app.color.accent')
          : (this.focused ? $r('app.color.accent') : $r('app.color.border'))
      })
      .shadow({
        radius: this.usable ? (this.pressed ? 4 : (this.primary ? 14 : 9)) : 0,
        color: this.usable
          ? (this.pressed ? $r('app.color.button_glow_soft') : $r('app.color.button_glow'))
          : $r('app.color.button_glow_soft'),
        offsetX: 0,
        offsetY: this.pressed ? 1 : 4
      })
      .scale({ x: this.pressed && this.usable ? 0.97 : 1, y: this.pressed && this.usable ? 0.97 : 1 })
      .animation({ duration: 140, curve: Curve.Sharp })
      .height(this.heightValue())
      .padding({ left: this.paddingH, right: this.paddingH })
      .margin({ right: this.marginRight, top: this.marginTop })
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

@Component
export struct CalmWideButton {
  @Prop label: string = '';
  @Prop primary: boolean = false;
  @Prop usable: boolean = true;
  @Prop buttonHeight: number = 44;
  @Prop fontSize: number = 15;
  @Prop paddingH: number = 18;
  @Prop marginTop: number = 0;
  @Prop marginBottom: number = 0;
  onTap: () => void = () => {
  };
  @State pressed: boolean = false;
  @State focused: boolean = false;

  build() {
    Button(this.label, {
      type: ButtonType.Capsule,
      buttonStyle: ButtonStyleMode.NORMAL,
      controlSize: ControlSize.NORMAL,
      stateEffect: false
    })
      .fontSize(this.fontSize)
      .fontWeight(this.primary ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.primary
        ? (this.usable ? $r('app.color.text_on_accent') : $r('app.color.text_on_accent_disabled'))
        : (this.usable ? $r('app.color.text_secondary') : $r('app.color.text_disabled')))
      .backgroundColor(this.primary && !this.usable
        ? $r('app.color.accent_disabled')
        : (this.primary ? $r('app.color.accent') : $r('app.color.surface')))
      .linearGradient({
        angle: 180,
        colors: [
          [this.primary && this.usable
            ? $r('app.color.button_primary_top')
            : (this.primary ? $r('app.color.accent_disabled') : $r('app.color.button_surface_top')), 0],
          [this.primary && this.usable
            ? $r('app.color.accent')
            : (this.primary ? $r('app.color.accent_disabled') : $r('app.color.button_surface_bottom')), 1]
        ]
      })
      .border({
        width: this.focused ? 2 : 1,
        color: this.primary && this.usable
          ? $r('app.color.accent')
          : (this.focused ? $r('app.color.accent') : $r('app.color.border'))
      })
      .shadow({
        radius: this.usable ? (this.pressed ? 4 : (this.primary ? 14 : 9)) : 0,
        color: this.usable
          ? (this.pressed ? $r('app.color.button_glow_soft') : $r('app.color.button_glow'))
          : $r('app.color.button_glow_soft'),
        offsetX: 0,
        offsetY: this.pressed ? 1 : 4
      })
      .scale({ x: this.pressed && this.usable ? 0.97 : 1, y: this.pressed && this.usable ? 0.97 : 1 })
      .animation({ duration: 140, curve: Curve.Sharp })
      .width('100%')
      .height(this.buttonHeight)
      .padding({ left: this.paddingH, right: this.paddingH })
      .margin({ top: this.marginTop, bottom: this.marginBottom })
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
