/*
 * 素笺手作 · 书写页
 * 照着字格逐字书写，支持参考/描改、橡皮、撤销/重做、清空与切换字。
 */

import { CalmButton } from './CalmButton';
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
  @Prop bottomInset: number = 8;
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
        CalmButton({
          label: '返回',
          compact: true,
          usable: true,
          buttonHeight: 34,
          fontSize: 14,
          paddingH: 15,
          onTap: () => {
            this.onBack();
          }
        })

        Column() {
          Row() {
            Text(this.groupTitle)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            if (this.hasInk) {
              Text('已写')
                .fontSize(11)
                .fontColor($r('app.color.text_on_success'))
                .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                .borderRadius(10)
                .backgroundColor($r('app.color.success'))
                .margin({ left: 8 })
            }
          }
          .alignItems(VerticalAlign.Center)

          Text(this.posText)
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 10 })
        .layoutWeight(1)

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
      .padding({ left: 16, right: 16, top: 10, bottom: 10 })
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
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          Text(this.pinyinLabel)
            .fontSize(18)
            .fontColor($r('app.color.link'))
            .margin({ top: 2, bottom: 12 })
        } else {
          Text(this.sceneLabel)
            .fontSize(15)
            .fontColor($r('app.color.link'))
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
        .borderRadius(16)
        .border({ width: 1, color: $r('app.color.canvas_border') })
        .shadow({
          radius: 16,
          color: $r('app.color.card_shadow'),
          offsetX: 0,
          offsetY: 6
        })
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
      .padding({ left: 12, right: 12, top: 8, bottom: 14 + this.bottomInset })
    }
    .width('100%')
    .height('100%')
  }
}
