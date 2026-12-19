/*
 * 素笺手作 · 书写页
 * 照着字格逐字书写，支持参考/描改、橡皮、撤销/重做、清空与切换字。
 */

import { ModePill } from './ModePill';
import { PenRowView } from './PenRowView';

@Component
export struct WriterView {
  @Prop groupTitle: string = '';
  @Prop posText: string = '';
  @Prop hasInk: boolean = false;
  @Prop traceMode: boolean = false;
  @Prop penPercent: number = 7;
  @Prop gridSize: number = 300;
  @Prop currentChar: string = '';
  @Prop pinyinLabel: string = '';
  @Prop sceneLabel: string = '';
  @Prop eraserOn: boolean = false;
  @Prop canUndo: boolean = false;
  @Prop canRedo: boolean = false;
  @Prop canPrev: boolean = false;
  @Prop canNext: boolean = false;
  ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  onBack: () => void = () => {
  };
  onTraceMode: (trace: boolean) => void = (trace: boolean) => {
  };
  onPrev: () => void = () => {
  };
  onToggleEraser: () => void = () => {
  };
  onUndo: () => void = () => {
  };
  onRedo: () => void = () => {
  };
  onClear: () => void = () => {
  };
  onNext: () => void = () => {
  };
  onPenChange: (value: number) => void = (value: number) => {
  };
  onCanvasReady: () => void = () => {
  };
  onCanvasAreaChange: () => void = () => {
  };
  onCanvasTouch: (event: TouchEvent) => void = (event: TouchEvent) => {
  };

  build() {
    Column() {
      Row() {
        Button('返回', {
          type: ButtonType.Capsule,
          buttonStyle: ButtonStyleMode.NORMAL,
          controlSize: ControlSize.SMALL
        })
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
          .backgroundColor($r('app.color.surface'))
          .border({ width: 1, color: $r('app.color.border') })
          .height(34)
          .padding({ left: 14, right: 14 })
          .onClick(() => {
            this.onBack();
          })

        Text(this.groupTitle)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .margin({ left: 14 })

        Text(this.posText)
          .fontSize(13)
          .fontColor($r('app.color.text_tertiary'))
          .margin({ left: 8 })

        if (this.hasInk) {
          Text('已写')
            .fontSize(11)
            .fontColor($r('app.color.text_on_success'))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(10)
            .backgroundColor($r('app.color.success'))
            .margin({ left: 10 })
        }

        Blank()

        ModePill({
          label: '参考',
          active: !this.traceMode,
          usable: true,
          onTap: () => {
            this.onTraceMode(false);
          }
        })
        ModePill({
          label: '描改',
          active: this.traceMode,
          usable: true,
          onTap: () => {
            this.onTraceMode(true);
          }
        })
      }
      .width('100%')
      .height(58)
      .padding({ left: 18, right: 18 })
      .alignItems(VerticalAlign.Center)

      PenRowView({
        penPercent: this.penPercent,
        gridSize: this.gridSize,
        onPenChange: (value: number) => {
          this.onPenChange(value);
        }
      })

      Column() {
        if (!this.traceMode) {
          Text(this.currentChar)
            .fontSize(64)
            .fontColor($r('app.color.text_primary'))
          Text(this.pinyinLabel)
            .fontSize(18)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ top: 4, bottom: 12 })
        } else {
          Text(this.sceneLabel)
            .fontSize(15)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ bottom: 8 })
        }
        Stack() {
          if (this.traceMode) {
            Text(this.currentChar)
              .fontSize(vp2px(this.gridSize).toString() + 'px')
              .fontColor($r('app.color.canvas_guide'))
              .offset({ y: -0.049 * this.gridSize })
              .hitTestBehavior(HitTestMode.None)
          }
          Canvas(this.ctx)
            .width(this.gridSize)
            .height(this.gridSize)
            .onReady(() => {
              this.onCanvasReady();
            })
            .onAreaChange((oldArea: Area, newArea: Area) => {
              this.onCanvasAreaChange();
            })
            .onTouch((event: TouchEvent) => {
              this.onCanvasTouch(event);
            })
        }
        .width(this.gridSize)
        .height(this.gridSize)
        .backgroundColor($r('app.color.canvas_background'))
        .borderRadius(10)
        .border({ width: 1, color: $r('app.color.canvas_border') })
        .clip(true)
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)

      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center, alignItems: ItemAlign.Center }) {
        ModePill({
          label: '上一字',
          active: false,
          usable: this.canPrev,
          onTap: () => {
            this.onPrev();
          }
        })
        ModePill({
          label: this.eraserOn ? '橡皮中' : '橡皮',
          active: this.eraserOn,
          usable: true,
          onTap: () => {
            this.onToggleEraser();
          }
        })
        ModePill({
          label: '撤销',
          active: false,
          usable: this.canUndo,
          onTap: () => {
            this.onUndo();
          }
        })
        ModePill({
          label: '重做',
          active: false,
          usable: this.canRedo,
          onTap: () => {
            this.onRedo();
          }
        })
        ModePill({
          label: '清空',
          active: false,
          usable: this.hasInk,
          onTap: () => {
            this.onClear();
          }
        })
        ModePill({
          label: '下一字',
          active: false,
          usable: this.canNext,
          onTap: () => {
            this.onNext();
          }
        })
      }
      .width('100%')
      .padding({ left: 8, right: 8, top: 6, bottom: 14 })
    }
    .width('100%')
    .height('100%')
  }
}
