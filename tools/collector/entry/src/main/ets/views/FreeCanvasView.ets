/*
 * 素笺手作 · 自由手绘
 * 手绘笔迹、导入/导出私有草稿、识别候选与动态预览。
 */

import { ModePill } from './ModePill';
import { PenRowView } from './PenRowView';

@Component
export struct FreeCanvasView {
  @Prop busy: boolean = false;
  @Prop hasInk: boolean = false;
  @Prop eraserOn: boolean = false;
  @Prop canUndo: boolean = false;
  @Prop canRedo: boolean = false;
  @Link artName: string;
  @Link artId: string;
  @Link artKind: number;
  @Prop artAnimated: boolean = true;
  @Link artRatioText: string;
  @Prop artImportCount: number = 0;
  @Prop artImportIndex: number = 0;
  @Prop artPreviewing: boolean = false;
  @Prop exportHint: string = '';
  @Prop artFitLabel: string = '';
  @Prop artSelectedFit: boolean = false;
  @Prop showFitControl: boolean = false;
  @Prop penPercent: number = 7;
  @Prop gridSize: number = 300;
  @Prop artRatio: number = 0.7;
  @Prop bottomInset: number = 8;
  ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  onBack: () => void = () => {
  };
  onImport: () => void = () => {
  };
  onExportArt: () => void = () => {
  };
  onScheduleSave: () => void = () => {
  };
  onSubmitRatio: () => void = () => {
  };
  onToggleAnimated: () => void = () => {
  };
  onCycleImport: () => void = () => {
  };
  onPenChange: (value: number) => void = (value: number) => {
  };
  onEraserToggle: () => void = () => {
  };
  onUndo: () => void = () => {
  };
  onRedo: () => void = () => {
  };
  onClear: () => void = () => {
  };
  onRecognize: () => void = () => {
  };
  onToggleFit: () => void = () => {
  };
  onPreviewToggle: () => void = () => {
  };
  onCanvasReady: () => void = () => {
  };
  onCanvasAreaChange: () => void = () => {
  };
  onCanvasTouch: (event: TouchEvent) => void = (event: TouchEvent) => {
  };

  build() {
    Column() {
      Row({ space: 6 }) {
        ModePill({ label: '返回', usable: !this.busy, onTap: () => { this.onBack(); } })
        Text('自由手绘')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Blank()
        ModePill({ label: '导入', usable: !this.busy, onTap: () => { this.onImport(); } })
        ModePill({ label: '导出原始笔迹（私有备份）', active: true, usable: !this.busy && this.hasInk,
          onTap: () => { this.onExportArt(); } })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        TextInput({ text: this.artName, placeholder: '资源包名称' })
          .maxLength(128)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_hint'))
          .caretColor($r('app.color.accent'))
          .backgroundColor($r('app.color.input_background'))
          .border({ width: 1, color: $r('app.color.input_border') })
          .borderRadius(12)
          .height(40)
          .padding({ left: 12, right: 12 })
          .layoutWeight(1)
          .onChange((value: string) => {
            this.artName = value;
            this.onScheduleSave();
          })
        TextInput({ text: this.artId, placeholder: 'icon.search' })
          .maxLength(128)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_hint'))
          .caretColor($r('app.color.accent'))
          .backgroundColor($r('app.color.input_background'))
          .border({ width: 1, color: $r('app.color.input_border') })
          .borderRadius(12)
          .height(40)
          .padding({ left: 12, right: 12 })
          .layoutWeight(1)
          .onChange((value: string) => {
            this.artId = value;
            this.onScheduleSave();
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12 })

      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
        Select([{ value: '图标' }, { value: '装饰' }, { value: '动画' }, { value: '组件' }])
          .selected(this.artKind)
          .value(['图标', '装饰', '动画', '组件'][this.artKind])
          .fontColor($r('app.color.text_primary'))
          .selectedOptionFontColor($r('app.color.accent'))
          .optionFontColor($r('app.color.text_primary'))
          .selectedOptionBgColor($r('app.color.surface_selected'))
          .optionBgColor($r('app.color.surface'))
          .backgroundColor($r('app.color.surface'))
          .borderRadius(12)
          .height(38)
          .onSelect((index: number) => {
            this.artKind = index;
            this.onScheduleSave();
          })
        Text('高 / 宽').fontSize(12).fontColor($r('app.color.text_secondary')).margin({ left: 6 })
        TextInput({ text: this.artRatioText, placeholder: '0.7' })
          .width(64)
          .maxLength(6)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_hint'))
          .caretColor($r('app.color.accent'))
          .backgroundColor($r('app.color.input_background'))
          .border({ width: 1, color: $r('app.color.input_border') })
          .borderRadius(12)
          .height(38)
          .padding({ left: 8, right: 8 })
          .onChange((value: string) => {
            this.artRatioText = value;
          })
          .onSubmit(() => {
            this.onSubmitRatio();
          })
        ModePill({
          label: this.artAnimated ? '动态' : '静态',
          active: this.artAnimated,
          usable: !this.busy,
          onTap: () => {
            this.onToggleAnimated();
          }
        })
        if (this.artImportCount > 1) {
          ModePill({
            label: '导入项 ' + (this.artImportIndex + 1).toString() + '/' + this.artImportCount.toString(),
            usable: !this.busy,
            onTap: () => {
              this.onCycleImport();
            }
          })
        }
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8, bottom: 8 })

      PenRowView({
        penPercent: this.penPercent,
        gridSize: this.gridSize,
        onPenChange: (value: number) => {
          this.onPenChange(value);
        }
      })

      Column() {
        Canvas(this.ctx)
          .width(this.gridSize)
          .height(this.gridSize * this.artRatio)
          .backgroundColor($r('app.color.canvas_background'))
          .border({ width: 1, color: $r('app.color.canvas_border') })
          .borderRadius(16)
          .shadow({
            radius: 14,
            color: $r('app.color.card_shadow'),
            offsetX: 0,
            offsetY: 5
          })
          .clip(true)
          .onReady(() => {
            this.onCanvasReady();
          })
          .onAreaChange((_old: Area, _new: Area) => {
            this.onCanvasAreaChange();
          })
          .onTouch((event: TouchEvent) => {
            this.onCanvasTouch(event);
          })
      }
      .layoutWeight(1)
      .width('100%')
      .justifyContent(FlexAlign.Center)

      Text(this.exportHint.length ? this.exportHint : this.artFitLabel)
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .maxLines(2)
        .width('100%')
        .padding({ left: 14, right: 14 })
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
        ModePill({ label: '橡皮', active: this.eraserOn, usable: !this.busy,
          onTap: () => { this.onEraserToggle(); } })
        ModePill({ label: '撤销', usable: !this.busy && this.canUndo, onTap: () => { this.onUndo(); } })
        ModePill({ label: '重做', usable: !this.busy && this.canRedo, onTap: () => { this.onRedo(); } })
        ModePill({ label: '清空', usable: !this.busy && this.hasInk, onTap: () => { this.onClear(); } })
        ModePill({ label: '识别', usable: !this.busy && this.hasInk, onTap: () => { this.onRecognize(); } })
        if (this.showFitControl) {
          ModePill({
            label: this.artSelectedFit ? '保留原样' : '应用候选',
            active: this.artSelectedFit,
            usable: !this.busy,
            onTap: () => { this.onToggleFit(); }
          })
        }
        ModePill({
          label: this.artPreviewing ? '停止预览' : '预览',
          usable: !this.busy && this.hasInk,
          onTap: () => { this.onPreviewToggle(); }
        })
      }
      .width('100%')
      .padding({ left: 12, right: 12, bottom: 12 + this.bottomInset, top: 6 })
    }
    .width('100%')
    .height('100%')
  }
}
