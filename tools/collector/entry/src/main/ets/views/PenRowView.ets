/*
 * 素笺手作 · 笔粗调节行
 * 书写页与自由手绘共用。
 */

@Component
export struct PenRowView {
  @Prop penPercent: number = 7;
  @Prop gridSize: number = 300;
  onPenChange: (value: number) => void = (value: number) => {
  };

  build() {
    Row() {
      Text('笔粗')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
      Slider({ value: this.penPercent, min: 3, max: 14, step: 1 })
        .width(150)
        .margin({ left: 8, right: 12 })
        .selectedColor($r('app.color.accent'))
        .trackColor($r('app.color.slider_track'))
        .blockColor($r('app.color.slider_block'))
        .onChange((value: number) => {
          this.onPenChange(Math.round(value));
        })
      Text(this.penPercent.toString() + '%')
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .width(34)

      Blank()

      Circle({ width: this.penPercent * this.gridSize / 100, height: this.penPercent * this.gridSize / 100 })
        .fill($r('app.color.accent'))
      Text('笔头')
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .margin({ left: 8 })
    }
    .width('100%')
    .height(46)
    .padding({ left: 18, right: 18 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.surface'))
    .border({ width: { top: 1, bottom: 1 }, color: $r('app.color.border') })
  }
}
