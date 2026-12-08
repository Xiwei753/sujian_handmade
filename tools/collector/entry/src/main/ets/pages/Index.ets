/*
 * 素笺手作 · 平板字形采集
 * 按字帖逐字书写，字迹以归一化笔迹保存，导出 zip 交给电脑端生成字体。
 */

import { fileIo as fs } from '@kit.CoreFileKit';
import { picker } from '@kit.CoreFileKit';
import { GlyphStore } from '../common/GlyphStore';
import { Log } from '../common/Logger';
import { buildCharGroups, CharGroup } from '../common/Charset';
import { GlyphPoint, GlyphRecord, GlyphStroke } from '../model/GlyphModel';

const INK: string = '#2F2A24';
const PAPER: string = '#F4F1EA';
const GRID_LINE: string = '#E9E3D7';
const GRID_BASE: string = '#DED6C6';

@Component
struct ModePill {
  @Prop label: string = '';
  @Prop active: boolean = false;
  @Prop usable: boolean = true;
  onTap: () => void = () => {
  };

  build() {
    Text(this.label)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.usable ? (this.active ? '#FFFFFF' : '#4B4540') : '#C6C0B6')
      .padding({ left: 14, right: 14, top: 7, bottom: 7 })
      .borderRadius(16)
      .backgroundColor(this.active && this.usable ? INK : '#FFFFFF')
      .border({ width: 1, color: this.active && this.usable ? INK : '#E7E3DA' })
      .margin({ right: 6 })
      .onClick(() => {
        if (this.usable) {
          this.onTap();
        }
      })
  }
}

@Entry
@Component
struct Index {
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  @State screen: string = 'home';
  @State groups: CharGroup[] = buildCharGroups();
  @State counts: number[] = [0, 0, 0, 0, 0, 0];
  @State totalWritten: number = 0;
  @State groupIndex: number = 0;
  @State charIndex: number = 0;
  @State traceMode: boolean = false;
  @State eraserOn: boolean = false;
  @State gridSize: number = 300;
  @State viewWidth: number = 360;
  @State viewHeight: number = 780;
  @State hasInk: boolean = false;
  @State canUndo: boolean = false;
  @State canRedo: boolean = false;
  @State exportHint: string = '';
  @State busy: boolean = false;
  @State penPercent: number = 7;

  private store: GlyphStore | null = null;
  private strokes: GlyphStroke[] = [];
  private undoStack: GlyphStroke[][] = [];
  private redoStack: GlyphStroke[][] = [];
  private currentStroke: GlyphStroke | null = null;
  private activeId: number = -1;
  private canvasReady: boolean = false;
  private lastMidX: number = 0;
  private lastMidY: number = 0;
  private saveTimer: number = -1;
  private readonly eraserRadiusVp: number = 14;

  aboutToAppear(): void {
    const filesDir: string | undefined = AppStorage.get<string>('filesDir');
    const cacheDir: string | undefined = AppStorage.get<string>('cacheDir');
    if (filesDir === undefined || cacheDir === undefined) {
      return;
    }
    this.store = new GlyphStore(filesDir, cacheDir);
    Log.init(filesDir);
    Log.i('app', 'start pen=' + this.penPercent.toString());
    this.traceMode = AppStorage.get<boolean>('traceMode') ?? false;
    this.penPercent = AppStorage.get<number>('penPercent') ?? 7;
    this.refreshCounts();
  }

  build() {
    Column() {
      if (this.screen === 'home') {
        this.Home()
      } else if (this.screen === 'logs') {
        this.Logs()
      } else {
        this.Writer()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PAPER)
    .onAreaChange((oldArea: Area, newArea: Area) => {
      const w: Length = newArea.width;
      const h: Length = newArea.height;
      if (typeof w === 'number') {
        this.viewWidth = w;
      }
      if (typeof h === 'number') {
        this.viewHeight = h;
      }
      this.updateGridSize();
    })
  }

  onBackPress(): boolean {
    if (this.screen === 'writer') {
      this.leaveWriter();
      return true;
    }
    if (this.screen === 'logs') {
      this.screen = 'home';
      return true;
    }
    return false;
  }

  // ---------------------------------------------------------------- 首页

  @Builder
  Home() {
    Column() {
      Column() {
        Row() {
          Text('素笺手作')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor(INK)
          Text('手写字形采集')
            .fontSize(13)
            .fontColor('#A8A29A')
            .margin({ left: 12, bottom: 4 })
          Blank()
          Text('已写 ' + this.totalWritten.toString() + ' 字')
            .fontSize(13)
            .fontColor('#8A8378')
        }
        .width('100%')

        Text('照着字格写，写完点「导出字形包」，把 zip 拷到电脑就能生成字体。')
          .fontSize(13)
          .fontColor('#9A9388')
          .margin({ top: 10 })
          .width('100%')
      }
      .width('100%')
      .padding({ left: 22, right: 22, top: 22, bottom: 14 })

      Scroll() {
        Column() {
          ForEach(this.groups, (group: CharGroup, index: number) => {
            this.GroupCard(group, index)
          }, (group: CharGroup) => group.key)
        }
        .width('100%')
        .padding({ left: 22, right: 22, bottom: 8 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)

      Row() {
        Text('日志')
          .fontSize(13)
          .fontColor('#4B4540')
          .padding({ left: 14, right: 14, top: 9, bottom: 9 })
          .borderRadius(18)
          .border({ width: 1, color: '#E2DCD1' })
          .margin({ right: 10 })
          .onClick(() => {
            Log.i('ui', 'open logs');
            this.screen = 'logs';
          })

        Text(this.busy ? '正在导出…' : '导出字形包')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .padding({ left: 22, right: 22, top: 11, bottom: 11 })
          .borderRadius(22)
          .backgroundColor(this.busy ? '#8C877F' : INK)
          .onClick(() => {
            if (!this.busy) {
              this.exportAll();
            }
          })

        Text(this.exportHint)
          .fontSize(12)
          .fontColor('#8A8378')
          .margin({ left: 14 })
          .maxLines(2)
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 22, right: 22, top: 8, bottom: 18 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  Logs() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(15)
          .fontColor('#4B4540')
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .borderRadius(16)
          .border({ width: 1, color: '#E2DCD1' })
          .onClick(() => {
            this.screen = 'home';
          })

        Text('运行日志')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(INK)
          .margin({ left: 14 })

        Blank()

        Text('导出')
          .fontSize(13)
          .fontColor('#FFFFFF')
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .borderRadius(16)
          .backgroundColor(INK)
          .onClick(() => {
            this.exportLogs();
          })
      }
      .width('100%')
      .height(58)
      .padding({ left: 18, right: 18 })
      .alignItems(VerticalAlign.Center)

      Text(this.exportHint)
        .fontSize(12)
        .fontColor('#8A8378')
        .width('100%')
        .padding({ left: 22, right: 22 })

      List() {
        ListItem() {
          Text(Log.recent(400))
            .fontSize(11)
            .fontColor('#3A352F')
            .lineHeight(16)
            .width('100%')
            .textAlign(TextAlign.Start)
            .copyOption(CopyOptions.LocalDevice)
        }
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .padding({ left: 16, right: 16, top: 6, bottom: 12 })
    }
    .width('100%')
    .height('100%')
  }

  private async exportLogs(): Promise<void> {
    const cacheDir: string | undefined = AppStorage.get<string>('cacheDir');
    if (cacheDir === undefined) {
      return;
    }
    const name: string = 'sujian-log-' + Date.now().toString() + '.txt';
    const src: string = Log.copyTo(cacheDir, name);
    if (src.length === 0) {
      this.exportHint = '日志还没有生成';
      return;
    }
    const host: Context | undefined = this.getUIContext().getHostContext();
    if (host === undefined) {
      return;
    }
    try {
      const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(host);
      const uris: string[] = await docPicker.save({ newFileNames: [name] });
      if (uris.length === 0) {
        this.exportHint = '已取消';
        return;
      }
      this.copyToUri(src, uris[0]);
      this.exportHint = '日志已导出：' + name;
      Log.i('log', 'exported ' + name);
    } catch (err) {
      this.exportHint = '日志导出失败';
      Log.e('log', 'export failed ' + JSON.stringify(err));
    }
  }

  @Builder
  GroupCard(group: CharGroup, index: number) {
    Row() {
      Column() {
        Row() {
          Text(group.title)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(group.chars.length > 0 ? INK : '#B7B1A6')
          Text(group.hint)
            .fontSize(12)
            .fontColor('#A8A29A')
            .margin({ left: 10, bottom: 2 })
        }
        .width('100%')

        if (group.chars.length > 0) {
          Progress({
            value: this.counts[index],
            total: group.chars.length,
            type: ProgressType.Linear
          })
            .width('100%')
            .height(6)
            .color(INK)
            .backgroundColor('#EDE8DD')
            .margin({ top: 12 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column() {
        Text(group.chars.length > 0 ? (this.counts[index].toString() + ' / ' + group.chars.length.toString()) : '待导入')
          .fontSize(13)
          .fontColor(group.chars.length > 0 ? '#6F6960' : '#B7B1A6')
        if (group.chars.length > 0) {
          Text(this.counts[index] >= group.chars.length ? '已完成' : '继续写')
            .fontSize(12)
            .fontColor('#FFFFFF')
            .padding({ left: 12, right: 12, top: 5, bottom: 5 })
            .borderRadius(12)
            .backgroundColor(INK)
            .margin({ top: 8 })
        }
      }
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 16, bottom: 16 })
    .margin({ bottom: 10 })
    .borderRadius(16)
    .backgroundColor('#FFFFFF')
    .border({ width: 1, color: '#E7E3DA' })
    .opacity(group.chars.length > 0 ? 1 : 0.7)
    .onClick(() => {
      if (group.chars.length > 0) {
        this.openGroup(index);
      }
    })
  }

  // ---------------------------------------------------------------- 书写页

  @Builder
  Writer() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(14)
          .fontColor('#6F6960')
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .borderRadius(16)
          .backgroundColor('#FFFFFF')
          .border({ width: 1, color: '#E7E3DA' })
          .onClick(() => {
            this.leaveWriter();
          })

        Text(this.groupTitle())
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(INK)
          .margin({ left: 14 })

        Text((this.charIndex + 1).toString() + ' / ' + this.groupChars().length.toString())
          .fontSize(13)
          .fontColor('#8A8378')
          .margin({ left: 8 })

        if (this.hasInk) {
          Text('已写')
            .fontSize(11)
            .fontColor('#FFFFFF')
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(10)
            .backgroundColor('#2E9E5B')
            .margin({ left: 10 })
        }

        Blank()

        ModePill({
          label: '参考',
          active: !this.traceMode,
          usable: true,
          onTap: () => {
            this.setTraceMode(false);
          }
        })
        ModePill({
          label: '描改',
          active: this.traceMode,
          usable: true,
          onTap: () => {
            this.setTraceMode(true);
          }
        })
      }
      .width('100%')
      .height(58)
      .padding({ left: 18, right: 18 })
      .alignItems(VerticalAlign.Center)

      this.PenRow()

      Column() {
        if (!this.traceMode) {
          Text(this.currentChar())
            .fontSize(64)
            .fontColor(INK)
            .margin({ bottom: 14 })
        }
        Stack() {
          Canvas(this.ctx)
            .width(this.gridSize)
            .height(this.gridSize)
            .backgroundColor('#FFFFFF')
            .onReady(() => {
              this.canvasReady = true;
              this.redraw();
            })
            .onAreaChange((oldArea: Area, newArea: Area) => {
              if (this.canvasReady) {
                this.redraw();
              }
            })
            .onTouch((event: TouchEvent) => {
              this.handleTouch(event);
            })

          if (this.traceMode) {
            Text(this.currentChar())
              .fontSize(this.gridSize * 0.72)
              .fontColor('#F0EBE0')
              .hitTestBehavior(HitTestMode.None)
          }
        }
        .width(this.gridSize)
        .height(this.gridSize)
        .borderRadius(10)
        .border({ width: 1, color: '#E4DFD5' })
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
          usable: this.charIndex > 0,
          onTap: () => {
            this.prevChar();
          }
        })
        ModePill({
          label: this.eraserOn ? '橡皮中' : '橡皮',
          active: this.eraserOn,
          usable: true,
          onTap: () => {
            this.eraserOn = !this.eraserOn;
          }
        })
        ModePill({
          label: '撤销',
          active: false,
          usable: this.canUndo,
          onTap: () => {
            this.undo();
          }
        })
        ModePill({
          label: '重做',
          active: false,
          usable: this.canRedo,
          onTap: () => {
            this.redo();
          }
        })
        ModePill({
          label: '清空',
          active: false,
          usable: this.hasInk,
          onTap: () => {
            this.clearGlyph();
          }
        })
        ModePill({
          label: '下一字',
          active: false,
          usable: this.charIndex < this.groupChars().length - 1,
          onTap: () => {
            this.nextChar();
          }
        })
      }
      .width('100%')
      .padding({ left: 8, right: 8, top: 6, bottom: 14 })


    }
    .width('100%')
    .height('100%')
  }

  @Builder
  PenRow() {
    Row() {
      Text('笔粗')
        .fontSize(12)
        .fontColor('#8A8378')
      Slider({ value: this.penPercent, min: 3, max: 14, step: 1 })
        .width(150)
        .margin({ left: 10, right: 12 })
        .onChange((value: number) => {
          this.penPercent = Math.round(value);
          AppStorage.setOrCreate<number>('penPercent', this.penPercent);
        })
      Text(this.penPercent.toString() + '%')
        .fontSize(12)
        .fontColor('#8A8378')
        .width(34)

      Blank()

      Circle({ width: this.penPercent * this.gridSize / 100, height: this.penPercent * this.gridSize / 100 })
        .fill(INK)
      Text('笔头')
        .fontSize(11)
        .fontColor('#B7B1A6')
        .margin({ left: 8 })
    }
    .width('100%')
    .height(42)
    .padding({ left: 18, right: 18 })
    .alignItems(VerticalAlign.Center)
  }

  // ---------------------------------------------------------------- 状态与导航

  private groupChars(): string[] {
    if (this.groupIndex < 0 || this.groupIndex >= this.groups.length) {
      return [];
    }
    return this.groups[this.groupIndex].chars;
  }

  private groupTitle(): string {
    if (this.groupIndex < 0 || this.groupIndex >= this.groups.length) {
      return '';
    }
    return this.groups[this.groupIndex].title;
  }

  private currentChar(): string {
    const chars: string[] = this.groupChars();
    if (this.charIndex < 0 || this.charIndex >= chars.length) {
      return '';
    }
    return chars[this.charIndex];
  }

  private refreshCounts(): void {
    if (this.store === null) {
      return;
    }
    const next: number[] = [];
    let total: number = 0;
    const written: Set<number> = this.store.writtenCodes();
    for (let i = 0; i < this.groups.length; i++) {
      const chars: string[] = this.groups[i].chars;
      let n: number = 0;
      for (let j = 0; j < chars.length; j++) {
        const code: number | undefined = chars[j].codePointAt(0);
        if (code !== undefined && written.has(code)) {
          n++;
        }
      }
      next.push(n);
      total += n;
    }
    this.counts = next;
    this.totalWritten = total;
  }

  private openGroup(index: number): void {
    this.groupIndex = index;
    const chars: string[] = this.groups[index].chars;
    let start: number = 0;
    if (this.store !== null) {
      const written: Set<number> = this.store.writtenCodes();
      for (let i = 0; i < chars.length; i++) {
        const code: number | undefined = chars[i].codePointAt(0);
        if (code === undefined || !written.has(code)) {
          start = i;
          break;
        }
      }
    }
    this.openChar(start);
    this.screen = 'writer';
    this.canvasReady = false;
    this.updateGridSize();
  }

  private openChar(index: number): void {
    this.flushSave();
    this.charIndex = index;
    this.undoStack = [];
    this.redoStack = [];
    this.strokes = [];
    this.currentStroke = null;
    this.activeId = -1;
    this.eraserOn = false;
    const ch: string = this.currentChar();
    if (this.store !== null && ch.length > 0) {
      const rec: GlyphRecord | null = this.store.load(ch);
      if (rec !== null) {
        this.strokes = rec.strokes;
        Log.i('glyph', 'load ' + ch + ' strokes=' + rec.strokes.length.toString());
      } else {
        Log.i('glyph', 'empty ' + ch);
      }
    }
    this.syncInkState();
    if (this.canvasReady) {
      this.redraw();
    }
  }

  private prevChar(): void {
    if (this.charIndex <= 0) {
      return;
    }
    this.openChar(this.charIndex - 1);
  }

  private nextChar(): void {
    if (this.charIndex >= this.groupChars().length - 1) {
      return;
    }
    this.openChar(this.charIndex + 1);
  }

  private leaveWriter(): void {
    this.flushSave();
    this.screen = 'home';
    this.canvasReady = false;
    this.currentStroke = null;
    this.activeId = -1;
    this.refreshCounts();
  }

  private setTraceMode(trace: boolean): void {
    this.traceMode = trace;
    AppStorage.setOrCreate<boolean>('traceMode', trace);
  }

  private updateGridSize(): void {
    const byWidth: number = this.viewWidth - 80;
    const byHeight: number = this.viewHeight - 350;
    let size: number = Math.min(byWidth, byHeight);
    size = Math.min(size, 560);
    this.gridSize = Math.max(180, Math.round(size));
  }

  private syncInkState(): void {
    this.hasInk = this.strokes.length > 0;
    this.canUndo = this.undoStack.length > 0;
    this.canRedo = this.redoStack.length > 0;
  }

  // ---------------------------------------------------------------- 书写

  private handleTouch(event: TouchEvent): void {
    if (!this.canvasReady) {
      return;
    }
    const changed: TouchObject[] = event.changedTouches;
    if (changed.length === 0) {
      return;
    }
    const touch: TouchObject = changed[0];
    if (event.type === TouchType.Down) {
      this.handleDown(touch, event);
    } else if (event.type === TouchType.Move) {
      this.handleMove(touch, event);
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.handleUp(event);
    }
  }

  private handleDown(touch: TouchObject, event: TouchEvent): void {
    if (this.activeId !== -1) {
      return;
    }
    this.activeId = touch.id;
    if (this.eraserOn) {
      this.eraseAt(touch.x, touch.y);
      return;
    }
    const stroke: GlyphStroke = new GlyphStroke(this.penPercent / 100);
    stroke.penType = event.sourceTool === SourceTool.Pen ? 'stylus' : 'touch';
    this.currentStroke = stroke;
    const press: number = this.pressureOf(touch, event);
    Log.i('pen', 'tool=' + event.sourceTool.toString() + ' pressure=' + press.toFixed(3) +
      ' tilt=' + event.tiltX.toFixed(1) + ',' + event.tiltY.toFixed(1));
    this.appendPoint(stroke, touch.x / this.gridSize, touch.y / this.gridSize,
      press, event.tiltX, event.tiltY,
      event.rollAngle ?? 0, event.timestamp);
  }

  private handleMove(touch: TouchObject, event: TouchEvent): void {
    if (this.activeId === -1 || touch.id !== this.activeId) {
      return;
    }
    if (this.eraserOn) {
      this.eraseAt(touch.x, touch.y);
      return;
    }
    const stroke: GlyphStroke | null = this.currentStroke;
    if (stroke === null) {
      return;
    }
    try {
      const historical: HistoricalPoint[] = event.getHistoricalPoints();
      // 部分设备的历史点是倒序返回的，先按时间排好再补，否则笔迹会来回折
      historical.sort((a: HistoricalPoint, b: HistoricalPoint): number => a.timestamp - b.timestamp);
      for (let i = 0; i < historical.length; i++) {
        const hp: HistoricalPoint = historical[i];
        if (hp.touchObject.id !== this.activeId) {
          continue;
        }
        let pressure: number = this.pressureOf(hp.touchObject, event);
        if (hp.force > 0) {
          pressure = this.normalizePressure(hp.force);
        }
        this.appendPoint(stroke, hp.touchObject.x / this.gridSize,
          hp.touchObject.y / this.gridSize, pressure, event.tiltX, event.tiltY,
          event.rollAngle ?? 0, hp.timestamp);
      }
    } catch (err) {
      // 历史点不可用时忽略
    }
    this.appendPoint(stroke, touch.x / this.gridSize, touch.y / this.gridSize,
      this.pressureOf(touch, event), event.tiltX, event.tiltY,
      event.rollAngle ?? 0, event.timestamp);
  }

  private handleUp(event: TouchEvent): void {
    if (this.activeId === -1) {
      return;
    }
    this.activeId = -1;
    if (this.eraserOn) {
      return;
    }
    if (event.type === TouchType.Cancel) {
      this.currentStroke = null;
      this.redraw();
      return;
    }
    this.finishStroke();
  }

  private appendPoint(stroke: GlyphStroke, x: number, y: number, pressure: number,
    tiltX: number, tiltY: number, roll: number, t: number): void {
    const pts: GlyphPoint[] = stroke.points;
    if (pts.length > 0) {
      const last: GlyphPoint = pts[pts.length - 1];
      const dx: number = x - last.x;
      const dy: number = y - last.y;
      if (dx * dx + dy * dy < 0.000004) {
        return;
      }
    }
    const point: GlyphPoint = new GlyphPoint(x, y, pressure);
    point.tiltX = tiltX;
    point.tiltY = tiltY;
    point.roll = roll;
    if (pts.length > 0) {
      const prevPoint: GlyphPoint = pts[pts.length - 1];
      const dt: number = t - prevPoint.t;
      if (dt > 0) {
        const dxs: number = x - prevPoint.x;
        const dys: number = y - prevPoint.y;
        // event.timestamp 单位是纳秒
        point.speed = Math.sqrt(dxs * dxs + dys * dys) * 1000000000 / dt;
      }
    }
    point.t = t;
    pts.push(point);
    const n: number = pts.length;
    if (n === 1) {
      return;
    }
    if (n === 2) {
      const mx: number = (pts[0].x + pts[1].x) / 2;
      const my: number = (pts[0].y + pts[1].y) / 2;
      const w01: number = (this.wAt(stroke, pts[0].pressure) + this.wAt(stroke, pts[1].pressure)) / 2;
      this.drawLine(pts[0].x, pts[0].y, mx, my, w01, INK);
      this.lastMidX = mx;
      this.lastMidY = my;
      return;
    }
    const prev: GlyphPoint = pts[n - 2];
    const cur: GlyphPoint = pts[n - 1];
    const mx: number = (prev.x + cur.x) / 2;
    const my: number = (prev.y + cur.y) / 2;
    this.drawQuad(this.lastMidX, this.lastMidY, prev.x, prev.y, mx, my,
      this.wAt(stroke, prev.pressure), INK);
    this.lastMidX = mx;
    this.lastMidY = my;
  }

  private finishStroke(): void {
    const stroke: GlyphStroke | null = this.currentStroke;
    this.currentStroke = null;
    if (stroke === null) {
      return;
    }
    const pts: GlyphPoint[] = stroke.points;
    const n: number = pts.length;
    if (n === 1) {
      this.drawDot(pts[0].x, pts[0].y, this.wAt(stroke, pts[0].pressure) / 2, INK);
    } else if (n >= 2) {
      const last: GlyphPoint = pts[n - 1];
      this.drawLine(this.lastMidX, this.lastMidY, last.x, last.y,
        this.wAt(stroke, last.pressure), INK);
    }
    if (n === 0) {
      return;
    }
    this.undoStack.push(this.strokes);
    this.redoStack = [];
    this.strokes = this.strokes.concat([stroke]);
    this.syncInkState();
    this.scheduleSave();
  }

  private eraseAt(xVp: number, yVp: number): void {
    const x: number = xVp / this.gridSize;
    const y: number = yVp / this.gridSize;
    const radius: number = this.eraserRadiusVp / this.gridSize;
    const keep: GlyphStroke[] = [];
    let hit: boolean = false;
    for (let i = 0; i < this.strokes.length; i++) {
      if (!hit && this.hitStroke(this.strokes[i], x, y, radius)) {
        hit = true;
        continue;
      }
      keep.push(this.strokes[i]);
    }
    if (!hit) {
      return;
    }
    this.undoStack.push(this.strokes);
    this.redoStack = [];
    this.strokes = keep;
    this.syncInkState();
    this.redraw();
    this.scheduleSave();
  }

  private hitStroke(stroke: GlyphStroke, x: number, y: number, radius: number): boolean {
    const pts: GlyphPoint[] = stroke.points;
    const n: number = pts.length;
    if (n === 0) {
      return false;
    }
    if (n === 1) {
      return this.distance(x, y, pts[0].x, pts[0].y) <= radius;
    }
    for (let i = 0; i < n - 1; i++) {
      if (this.segmentDistance(x, y, pts[i].x, pts[i].y, pts[i + 1].x, pts[i + 1].y) <= radius) {
        return true;
      }
    }
    return false;
  }

  private distance(x0: number, y0: number, x1: number, y1: number): number {
    const dx: number = x0 - x1;
    const dy: number = y0 - y1;
    return Math.sqrt(dx * dx + dy * dy);
  }

  private segmentDistance(px: number, py: number, x0: number, y0: number, x1: number, y1: number): number {
    const dx: number = x1 - x0;
    const dy: number = y1 - y0;
    const len2: number = dx * dx + dy * dy;
    if (len2 <= 0.0000001) {
      return this.distance(px, py, x0, y0);
    }
    let t: number = ((px - x0) * dx + (py - y0) * dy) / len2;
    if (t < 0) {
      t = 0;
    }
    if (t > 1) {
      t = 1;
    }
    return this.distance(px, py, x0 + t * dx, y0 + t * dy);
  }

  private undo(): void {
    if (this.undoStack.length === 0) {
      return;
    }
    const prev: GlyphStroke[] | undefined = this.undoStack.pop();
    if (prev === undefined) {
      return;
    }
    this.redoStack.push(this.strokes);
    this.strokes = prev;
    this.syncInkState();
    this.redraw();
    this.scheduleSave();
  }

  private redo(): void {
    if (this.redoStack.length === 0) {
      return;
    }
    const next: GlyphStroke[] | undefined = this.redoStack.pop();
    if (next === undefined) {
      return;
    }
    this.undoStack.push(this.strokes);
    this.strokes = next;
    this.syncInkState();
    this.redraw();
    this.scheduleSave();
  }

  private clearGlyph(): void {
    if (this.strokes.length === 0) {
      return;
    }
    this.undoStack.push(this.strokes);
    this.redoStack = [];
    this.strokes = [];
    this.syncInkState();
    this.redraw();
    this.scheduleSave();
  }

  // ---------------------------------------------------------------- 绘制

  private redraw(): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const size: number = this.gridSize;
    if (size <= 0) {
      return;
    }
    ctx.clearRect(0, 0, ctx.width, ctx.height);
    this.drawGrid(size);
    for (let i = 0; i < this.strokes.length; i++) {
      this.drawWholeStroke(this.strokes[i]);
    }
  }

  private drawGrid(size: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    ctx.beginPath();
    ctx.strokeStyle = GRID_LINE;
    ctx.lineWidth = 1;
    ctx.moveTo(size / 2, 0);
    ctx.lineTo(size / 2, size);
    ctx.moveTo(0, size / 2);
    ctx.lineTo(size, size / 2);
    ctx.stroke();

    // 拉丁字母用的基线（0.82）与 x 高度线（0.5）
    ctx.beginPath();
    ctx.strokeStyle = GRID_BASE;
    ctx.setLineDash([6, 6]);
    ctx.moveTo(0, size * 0.78);
    ctx.lineTo(size, size * 0.78);
    ctx.moveTo(0, size * 0.28);
    ctx.lineTo(size, size * 0.28);
    ctx.moveTo(0, size * 0.08);
    ctx.lineTo(size, size * 0.08);
    ctx.stroke();
    ctx.setLineDash([]);
  }

  private drawWholeStroke(stroke: GlyphStroke): void {
    const pts: GlyphPoint[] = stroke.points;
    const n: number = pts.length;
    if (n === 0) {
      return;
    }
    if (n === 1) {
      this.drawDot(pts[0].x, pts[0].y, this.wAt(stroke, pts[0].pressure) / 2, INK);
      return;
    }
    let lastMidX: number = (pts[0].x + pts[1].x) / 2;
    let lastMidY: number = (pts[0].y + pts[1].y) / 2;
    const w01: number = (this.wAt(stroke, pts[0].pressure) + this.wAt(stroke, pts[1].pressure)) / 2;
    this.drawLine(pts[0].x, pts[0].y, lastMidX, lastMidY, w01, INK);
    for (let i = 1; i < n - 1; i++) {
      const mx: number = (pts[i].x + pts[i + 1].x) / 2;
      const my: number = (pts[i].y + pts[i + 1].y) / 2;
      this.drawQuad(lastMidX, lastMidY, pts[i].x, pts[i].y, mx, my,
        this.wAt(stroke, pts[i].pressure), INK);
      lastMidX = mx;
      lastMidY = my;
    }
    this.drawLine(lastMidX, lastMidY, pts[n - 1].x, pts[n - 1].y,
      this.wAt(stroke, pts[n - 1].pressure), INK);
  }

  private drawLine(x0: number, y0: number, x1: number, y1: number, width: number, color: string): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const s: number = this.gridSize;
    ctx.beginPath();
    ctx.strokeStyle = color;
    ctx.lineWidth = Math.max(width * s, 0.8);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.moveTo(x0 * s, y0 * s);
    ctx.lineTo(x1 * s, y1 * s);
    ctx.stroke();
  }

  private drawQuad(x0: number, y0: number, cx: number, cy: number, x1: number, y1: number,
    width: number, color: string): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const s: number = this.gridSize;
    ctx.beginPath();
    ctx.strokeStyle = color;
    ctx.lineWidth = Math.max(width * s, 0.8);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.moveTo(x0 * s, y0 * s);
    ctx.quadraticCurveTo(cx * s, cy * s, x1 * s, y1 * s);
    ctx.stroke();
  }

  private drawDot(x: number, y: number, radius: number, color: string): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const s: number = this.gridSize;
    ctx.beginPath();
    ctx.fillStyle = color;
    ctx.arc(x * s, y * s, Math.max(radius * s, 0.8), 0, Math.PI * 2);
    ctx.fill();
  }

  /** 笔宽随压力变化：最轻约 40%，压满 100%。 */
  private wAt(stroke: GlyphStroke, pressure: number): number {
    let p: number = pressure;
    if (p < 0) {
      p = 0;
    }
    if (p > 1) {
      p = 1;
    }
    return stroke.width * (0.4 + 0.6 * p);
  }

  private pressureOf(touch: TouchObject, event: TouchEvent): number {
    if (touch.pressure !== undefined && touch.pressure > 0.001) {
      return this.normalizePressure(touch.pressure);
    }
    if (event.pressure !== undefined && event.pressure > 0.001) {
      return this.normalizePressure(event.pressure);
    }
    // 没有压力数据：笔按半压，手指按满压
    return event.sourceTool === SourceTool.Pen ? 0.5 : 1;
  }

  private normalizePressure(raw: number): number {
    let p: number = raw;
    if (p > 1.2) {
      p = p / 65535;
    }
    if (p < 0.01) {
      p = 0.01;
    }
    if (p > 1) {
      p = 1;
    }
    return p;
  }

  // ---------------------------------------------------------------- 保存与导出

  private scheduleSave(): void {
    if (this.saveTimer !== -1) {
      clearTimeout(this.saveTimer);
    }
    this.saveTimer = setTimeout(() => {
      this.saveTimer = -1;
      this.saveCurrent();
    }, 400);
  }

  private flushSave(): void {
    if (this.saveTimer !== -1) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
    }
    this.saveCurrent();
  }

  private saveCurrent(): void {
    const store: GlyphStore | null = this.store;
    const ch: string = this.currentChar();
    if (store === null || ch.length === 0) {
      return;
    }
    const record: GlyphRecord = new GlyphRecord();
    record.ch = ch;
    record.strokes = this.strokes;
    const ok: boolean = store.save(record);
    if (!ok) {
      Log.e('save', 'failed ch=' + ch + ' strokes=' + this.strokes.length.toString());
    }
  }

  private async exportAll(): Promise<void> {
    const store: GlyphStore | null = this.store;
    if (store === null) {
      return;
    }
    Log.i('export', 'start');
    this.busy = true;
    this.exportHint = '正在打包…';
    try {
      const written: number = store.writtenCount();
      if (written === 0) {
        this.exportHint = '还没有写过字';
        this.busy = false;
        return;
      }
      const zipPath: string = await store.exportZip();
      const name: string = 'sujian-glyphs-' + Date.now().toString() + '.zip';
      const host: Context | undefined = this.getUIContext().getHostContext();
      if (host === undefined) {
        this.exportHint = '已打包：' + zipPath;
        this.busy = false;
        return;
      }
      const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(host);
      const uris: string[] = await docPicker.save({ newFileNames: [name] });
      if (uris.length === 0) {
        this.exportHint = '已取消（包仍在应用内）';
        Log.i('export', 'cancelled');
        this.busy = false;
        return;
      }
      this.copyToUri(zipPath, uris[0]);
      this.exportHint = '已导出 ' + name + '（' + written.toString() + ' 字）';
      Log.i('export', 'ok ' + name + ' count=' + written.toString());
    } catch (err) {
      this.exportHint = '导出失败，请重试';
      Log.e('export', 'failed ' + JSON.stringify(err));
    }
    this.busy = false;
  }

  private copyToUri(srcPath: string, uri: string): void {
    const stat = fs.statSync(srcPath);
    const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
    const src = fs.openSync(srcPath, fs.OpenMode.READ_ONLY);
    fs.readSync(src.fd, buffer);
    fs.closeSync(src);
    const dst = fs.openSync(uri, fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    fs.writeSync(dst.fd, buffer);
    fs.closeSync(dst);
  }
}
