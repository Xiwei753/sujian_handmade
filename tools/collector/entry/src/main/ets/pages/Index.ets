/*
 * 素笺手作 · 平板字形采集
 * 按字帖逐字书写，字迹以归一化笔迹保存；可在本机直接生成 TrueType 字体，
 * 也可导出 zip 作为私有笔迹备份。
 */

import { fileIo as fs } from '@kit.CoreFileKit';
import { picker } from '@kit.CoreFileKit';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { AppLinks } from '../common/AppLinks';
import { CanvasPainter, CanvasTheme } from '../common/CanvasPainter';
import { ExportTask } from '../common/ExportTask';
import { GlyphStore } from '../common/GlyphStore';
import { ImmersiveUi } from '../common/ImmersiveUi';
import { Log } from '../common/Logger';
import { pinyinOf } from '../common/Pinyin';
import { PrivacyStore } from '../common/PrivacyStore';
import { RatePromptStore } from '../common/RatePromptStore';
import { StrokeMath } from '../common/StrokeMath';
import { ThemeStore } from '../common/ThemeStore';
import { buildCharGroups, CharGroup } from '../common/Charset';
import { GlyphPoint, GlyphRecord, GlyphStroke } from '../model/GlyphModel';
import { ArtDraft, ArtPack, ArtResource, artDuration, compileDraft, editResource,
  packDraft, parsePack, readDraft } from '../model/HanddrawnPack';
import { Recognition, recognize } from '../model/ArtRecognition';
import { encodeArtFile, readArtFile, writeArtFile } from '../common/ArtFile';
import { FontExportView } from '../views/FontExportView';
import { FreeCanvasView } from '../views/FreeCanvasView';
import { HomeView } from '../views/HomeView';
import { LogsView } from '../views/LogsView';
import { PrivacyConsentView } from '../views/PrivacyConsentView';
import { RateDialog } from '../views/RateDialog';
import { WriterView } from '../views/WriterView';

@Entry
@Component
struct Index {
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private painter: CanvasPainter = new CanvasPainter(this.ctx);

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
  @State artName: string = '我的手绘资源';
  @State artId: string = 'icon.search';
  @State artRatio: number = 0.7;
  @State artRatioText: string = '0.7';
  @State artKind: number = 0;
  @State artAnimated: boolean = true;
  @State artFitLabel: string = '';
  @State artSelectedFit: boolean = false;
  @State artImportIndex: number = 0;
  @State artImportCount: number = 0;
  @State artPreviewing: boolean = false;
  @State fontFamily: string = '我的手写体';
  @State fontAuthor: string = '';
  @State fontLicense: string = '';
  @State fontWeight: number = 150;
  @State fontDynamic: boolean = true;
  @State fontCount: number = 0;
  @State consent: boolean = false;
  @State privacyChecked: boolean = false;
  @State privacyHint: string = '';
  @State themeMode: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  @State materialReady: boolean = false;
  @StorageProp('colorMode') @Watch('onColorModeChange') colorMode: ConfigurationConstant.ColorMode =
    ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  @StorageProp('avoidTop') avoidTopPx: number = 0;
  @StorageProp('avoidBottom') avoidBottomPx: number = 0;
  @StorageProp('avoidLeft') avoidLeftPx: number = 0;
  @StorageProp('avoidRight') avoidRightPx: number = 0;

  private artDraft: ArtDraft = new ArtDraft();
  private artRecognition: Recognition | null = null;
  private artPack: ArtPack | null = null;
  private artPreview: ArtResource | null = null;
  private artPreviewTimer: number = -1;
  private artPreviewStart: number = 0;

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
  private rateDialog: CustomDialogController | null = null;

  aboutToAppear(): void {
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    this.materialReady = ImmersiveUi.supported();
    Log.i('ui', 'material=' + this.materialReady.toString());
    this.themeMode = ThemeStore.getMode(context);
    this.syncCanvasColors();
    this.checkPrivacyConsent();
  }

  private cycleThemeMode(): void {
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    const next: ConfigurationConstant.ColorMode = ThemeStore.nextMode(this.themeMode);
    ThemeStore.setMode(context, next);
    ThemeStore.applyMode(context, next);
    this.themeMode = next;
  }

  private showLinkFailure(): void {
    this.getUIContext().getPromptAction().showToast({ message: '无法打开链接，请稍后重试' });
  }

  private openRepository(): void {
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    AppLinks.openRepository(context).then((ok: boolean) => {
      if (!ok) {
        this.showLinkFailure();
      }
    }).catch(() => {
      this.showLinkFailure();
    });
  }

  private openReview(): void {
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    AppLinks.openReview(context).then((ok: boolean) => {
      if (!ok) {
        this.showLinkFailure();
      }
    }).catch(() => {
      this.showLinkFailure();
    });
  }

  private setRatePromptMuted(mute: boolean): void {
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    RatePromptStore.setSuppressed(context, mute);
  }

  private ensureRateDialog(): void {
    if (this.rateDialog !== null) {
      return;
    }
    if (this.materialReady) {
      this.rateDialog = new CustomDialogController({
        builder: RateDialog({
          onOpenReview: () => {
            this.openReview();
          },
          onOpenRepo: () => {
            this.openRepository();
          },
          onMuteChange: (mute: boolean) => {
            this.setRatePromptMuted(mute);
          }
        }),
        autoCancel: false,
        alignment: DialogAlignment.Center,
        width: 360,
        cornerRadius: 28,
        systemMaterial: ImmersiveUi.dialogMaterial()
      });
    } else {
      this.rateDialog = new CustomDialogController({
        builder: RateDialog({
          onOpenReview: () => {
            this.openReview();
          },
          onOpenRepo: () => {
            this.openRepository();
          },
          onMuteChange: (mute: boolean) => {
            this.setRatePromptMuted(mute);
          }
        }),
        autoCancel: false,
        alignment: DialogAlignment.Center,
        width: 360,
        cornerRadius: 28,
        backgroundColor: $r('app.color.surface'),
        backgroundBlurStyle: BlurStyle.NONE
      });
    }
  }

  private maybePromptRate(): void {
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    if (RatePromptStore.isSuppressed(context)) {
      return;
    }
    this.ensureRateDialog();
    if (this.rateDialog !== null) {
      this.rateDialog.open();
    }
  }

  private safeTopVp(): number {
    return px2vp(this.avoidTopPx);
  }

  private safeBottomVp(): number {
    return px2vp(this.avoidBottomPx);
  }

  private safeLeftVp(): number {
    return px2vp(this.avoidLeftPx);
  }

  private safeRightVp(): number {
    return px2vp(this.avoidRightPx);
  }

  private currentTabIndex(): number {
    if (this.screen === 'font') {
      return 1;
    }
    if (this.screen === 'logs') {
      return 2;
    }
    return 0;
  }

  private onTabChange(index: number): void {
    if (index === 1) {
      this.screen = 'font';
    } else if (index === 2) {
      this.screen = 'logs';
    } else {
      this.screen = 'home';
    }
  }

  private tabBarBottomMargin(): number {
    return this.safeBottomVp() + 8;
  }

  private tabContentBottomInset(): number {
    if (this.materialReady) {
      return this.safeBottomVp() + 8 + 58 + 6;
    }
    return this.safeBottomVp() + 10;
  }

  private fullBottomInset(): number {
    return this.safeBottomVp() + 6;
  }

  private updateViewArea(w: Length, h: Length): void {
    if (typeof w === 'number') {
      this.viewWidth = w;
    }
    if (typeof h === 'number') {
      this.viewHeight = h;
    }
    this.updateGridSize();
  }

  private onColorModeChange(): void {
    this.syncCanvasColors();
    if (this.canvasReady) {
      this.redraw();
    }
  }

  /** Canvas 接口需要颜色字符串，从颜色资源按当前深浅色模式取值。 */
  private resourceColor(res: Resource): string {
    let value: number = 0;
    try {
      const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      value = ctx.resourceManager.getColorSync(res.id);
    } catch (err) {
      value = 0;
    }
    const hex: string = (value & 0xFFFFFF).toString(16).padStart(6, '0');
    return '#' + hex;
  }

  private syncCanvasColors(): void {
    const theme: CanvasTheme = new CanvasTheme();
    theme.ink = this.resourceColor($r('app.color.canvas_ink'));
    theme.gridLine = this.resourceColor($r('app.color.grid_line'));
    theme.gridBase = this.resourceColor($r('app.color.grid_base'));
    theme.artAccent = this.resourceColor($r('app.color.art_accent'));
    this.painter.setTheme(theme);
  }

  private checkPrivacyConsent(): void {
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    this.consent = PrivacyStore.isAgreed(context);
    if (this.consent) {
      this.initAfterConsent();
    }
  }

  private initAfterConsent(): void {
    if (this.store !== null) {
      return;
    }
    const filesDir: string | undefined = AppStorage.get<string>('filesDir');
    const cacheDir: string | undefined = AppStorage.get<string>('cacheDir');
    if (filesDir === undefined || cacheDir === undefined) {
      return;
    }
    this.traceMode = AppStorage.get<boolean>('traceMode') ?? false;
    this.penPercent = AppStorage.get<number>('penPercent') ?? 7;
    this.store = new GlyphStore(filesDir, cacheDir);
    Log.init(filesDir);
    Log.i('app', 'start pen=' + this.penPercent.toString());
    this.refreshCounts();
  }


  @Builder
  private HomeTab() {
    HomeView({
      groups: this.groups,
      counts: this.counts,
      totalWritten: this.totalWritten,
      busy: this.busy,
      exportHint: this.exportHint,
      themeLabel: '主题·' + ThemeStore.label(this.themeMode),
      bottomInset: this.tabContentBottomInset(),
      onCycleTheme: () => {
        this.cycleThemeMode();
      },
      onOpenArt: () => {
        this.openArt();
      },
      onOpenGroup: (index: number) => {
        this.openGroup(index);
      },
      onOpenLogs: () => {
        Log.i('ui', 'open logs');
        this.screen = 'logs';
      },
      onOpenFontExport: () => {
        this.openFontExport();
      },
      onExportAll: () => {
        this.exportAll();
      }
    })
  }

  @Builder
  private FontTab() {
    FontExportView({
      busy: this.busy,
      fontCount: this.fontCount,
      fontFamily: $fontFamily,
      fontAuthor: $fontAuthor,
      fontLicense: $fontLicense,
      fontWeight: $fontWeight,
      fontDynamic: $fontDynamic,
      exportHint: this.exportHint,
      bottomInset: this.tabContentBottomInset(),
      onBack: () => {
        this.screen = 'home';
      },
      onExportFont: () => {
        if (!this.busy) {
          this.exportFont();
        }
      }
    })
  }

  @Builder
  private LogsTab() {
    LogsView({
      exportHint: this.exportHint,
      bottomInset: this.tabContentBottomInset(),
      onBack: () => {
        this.screen = 'home';
      },
      onExport: () => {
        this.exportLogs();
      }
    })
  }

  @Builder
  private TabBarItem(label: string, index: number) {
    Column() {
      Text(label)
        .fontSize(15)
        .fontWeight(this.currentTabIndex() === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.currentTabIndex() === index
          ? $r('app.color.link')
          : $r('app.color.text_secondary'))
      Row()
        .width(this.currentTabIndex() === index ? 20 : 6)
        .height(3)
        .borderRadius(2)
        .backgroundColor(this.currentTabIndex() === index
          ? $r('app.color.accent')
          : $r('app.color.progress_track'))
        .margin({ top: 5 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private ImmersiveTabs() {
    Tabs({ barPosition: BarPosition.End, index: this.currentTabIndex() }) {
      TabContent() {
        this.HomeTab()
      }.tabBar(this.TabBarItem('字帖', 0))

      TabContent() {
        this.FontTab()
      }.tabBar(this.TabBarItem('字体', 1))

      TabContent() {
        this.LogsTab()
      }.tabBar(this.TabBarItem('日志', 2))
    }
    .width('100%')
    .height('100%')
    .barMode(BarMode.Fixed)
    .barHeight(58)
    .barOverlap(true)
    .barFloatingStyle({
      barSideMargin: 24,
      barBottomMargin: this.tabBarBottomMargin(),
      systemMaterial: ImmersiveUi.tabBarMaterial()
    })
    .scrollable(false)
    .animationDuration(180)
    .backgroundColor(Color.Transparent)
    .onChange((index: number) => {
      this.onTabChange(index);
    })
  }

  @Builder
  private LegacyPages() {
    Column() {
      if (this.screen === 'font') {
        this.FontTab()
      } else if (this.screen === 'logs') {
        this.LogsTab()
      } else {
        this.HomeTab()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private FreeCanvasScreen() {
    FreeCanvasView({
      busy: this.busy,
      hasInk: this.hasInk,
      eraserOn: this.eraserOn,
      canUndo: this.canUndo,
      canRedo: this.canRedo,
      artName: $artName,
      artId: $artId,
      artKind: $artKind,
      artAnimated: this.artAnimated,
      artRatioText: $artRatioText,
      artImportCount: this.artImportCount,
      artImportIndex: this.artImportIndex,
      artPreviewing: this.artPreviewing,
      exportHint: this.exportHint,
      artFitLabel: this.artFitLabel,
      artSelectedFit: this.artSelectedFit,
      showFitControl: this.artFitLabel.length > 0 && (this.artRecognition !== null || this.artSelectedFit),
      penPercent: this.penPercent,
      gridSize: this.gridSize,
      artRatio: this.artRatio,
      bottomInset: this.fullBottomInset(),
      ctx: this.ctx,
      onBack: () => {
        this.leaveWriter();
      },
      onImport: () => {
        this.importArt();
      },
      onExportArt: () => {
        this.exportArt();
      },
      onScheduleSave: () => {
        this.scheduleSave();
      },
      onSubmitRatio: () => {
        this.setArtRatio(Number(this.artRatioText));
      },
      onToggleAnimated: () => {
        this.artAnimated = !this.artAnimated;
        this.stopArtPreview(true);
        this.scheduleSave();
      },
      onCycleImport: () => {
        this.chooseArtResource((this.artImportIndex + 1) % this.artImportCount);
      },
      onPenChange: (value: number) => {
        this.updatePenPercent(value);
      },
      onEraserToggle: () => {
        this.eraserOn = !this.eraserOn;
      },
      onUndo: () => {
        this.undo();
      },
      onRedo: () => {
        this.redo();
      },
      onClear: () => {
        this.clearGlyph();
      },
      onRecognize: () => {
        this.recognizeArt();
      },
      onToggleFit: () => {
        this.toggleArtFit();
      },
      onPreviewToggle: () => {
        if (this.artPreviewing) {
          this.stopArtPreview(true);
        } else {
          this.previewArt();
        }
      },
      onCanvasReady: () => {
        this.canvasReady = true;
        this.redraw();
      },
      onCanvasAreaChange: () => {
        if (this.canvasReady) {
          this.redraw();
        }
      },
      onCanvasTouch: (event: TouchEvent) => {
        if (!this.busy) {
          this.handleTouch(event);
        }
      }
    })
  }

  @Builder
  private WriterScreen() {
    WriterView({
      groupTitle: this.groupTitle(),
      posText: (this.charIndex + 1).toString() + ' / ' + this.groupChars().length.toString(),
      hasInk: this.hasInk,
      traceMode: this.traceMode,
      penPercent: this.penPercent,
      gridSize: this.gridSize,
      currentChar: this.currentChar(),
      pinyinLabel: this.pinyinLabel(),
      sceneLabel: this.sceneLabel(),
      eraserOn: this.eraserOn,
      canUndo: this.canUndo,
      canRedo: this.canRedo,
      canPrev: this.charIndex > 0,
      canNext: this.charIndex < this.groupChars().length - 1,
      bottomInset: this.fullBottomInset(),
      ctx: this.ctx,
      onBack: () => {
        this.leaveWriter();
      },
      onTraceMode: (trace: boolean) => {
        this.setTraceMode(trace);
      },
      onPrev: () => {
        this.prevChar();
      },
      onToggleEraser: () => {
        this.eraserOn = !this.eraserOn;
      },
      onUndo: () => {
        this.undo();
      },
      onRedo: () => {
        this.redo();
      },
      onClear: () => {
        this.clearGlyph();
      },
      onNext: () => {
        this.nextChar();
      },
      onPenChange: (value: number) => {
        this.updatePenPercent(value);
      },
      onCanvasReady: () => {
        this.canvasReady = true;
        Log.i('canvas', 'ctxW=' + this.ctx.width.toString() + ' ctxH=' + this.ctx.height.toString()
          + ' vp2px=' + vp2px(this.gridSize).toString() + ' grid=' + this.gridSize.toString());
        this.redraw();
      },
      onCanvasAreaChange: () => {
        if (this.canvasReady) {
          this.redraw();
        }
      },
      onCanvasTouch: (event: TouchEvent) => {
        this.handleTouch(event);
      }
    })
  }

  @Builder
  private BackgroundLayer() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 172,
          colors: [
            [$r('app.color.page_gradient_top'), 0],
            [$r('app.color.page_background'), 0.42],
            [$r('app.color.page_background'), 1]
          ]
        })
      Circle({ width: 360, height: 360 })
        .fill($r('app.color.background_orb'))
        .align(Alignment.TopEnd)
        .offset({ x: 120, y: -140 })
      Circle({ width: 420, height: 420 })
        .fill($r('app.color.background_orb_soft'))
        .align(Alignment.BottomStart)
        .offset({ x: -150, y: 160 })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack() {
      this.BackgroundLayer()

      if (!this.consent) {
        Column() {
          PrivacyConsentView({
            privacyChecked: $privacyChecked,
            privacyHint: this.privacyHint,
            onAgree: () => {
              this.agreePrivacy();
            },
            onExit: () => {
              this.exitApp();
            },
            onShowPolicy: () => {
              this.showPrivacyPolicy();
            },
            onOpenRepo: () => {
              this.openRepository();
            }
          })
        }
        .width('100%')
        .height('100%')
        .padding({
          top: this.safeTopVp(),
          bottom: this.safeBottomVp(),
          left: this.safeLeftVp(),
          right: this.safeRightVp()
        })
        .onAreaChange((oldArea: Area, newArea: Area) => {
          this.updateViewArea(newArea.width, newArea.height);
        })
      } else if (this.screen === 'home' || this.screen === 'font' || this.screen === 'logs') {
        Column() {
          if (this.materialReady) {
            this.ImmersiveTabs()
          } else {
            this.LegacyPages()
          }
        }
        .width('100%')
        .height('100%')
        .padding({ top: this.safeTopVp(), left: this.safeLeftVp(), right: this.safeRightVp() })
        .onAreaChange((oldArea: Area, newArea: Area) => {
          this.updateViewArea(newArea.width, newArea.height);
        })
      } else if (this.screen === 'free') {
        Column() {
          this.FreeCanvasScreen()
        }
        .width('100%')
        .height('100%')
        .padding({ top: this.safeTopVp(), left: this.safeLeftVp(), right: this.safeRightVp() })
        .onAreaChange((oldArea: Area, newArea: Area) => {
          this.updateViewArea(newArea.width, newArea.height);
        })
      } else {
        Column() {
          this.WriterScreen()
        }
        .width('100%')
        .height('100%')
        .padding({ top: this.safeTopVp(), left: this.safeLeftVp(), right: this.safeRightVp() })
        .onAreaChange((oldArea: Area, newArea: Area) => {
          this.updateViewArea(newArea.width, newArea.height);
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }

  onBackPress(): boolean {
    if (!this.consent) {
      return false;
    }
    if (this.screen === 'writer' || this.screen === 'free') {
      if (!this.busy) {
        this.leaveWriter();
      }
      return true;
    }
    if (this.screen === 'logs' || this.screen === 'font') {
      this.screen = 'home';
      return true;
    }
    return false;
  }

  // ---------------------------------------------------------------- 隐私同意

  private agreePrivacy(): void {
    if (!this.privacyChecked) {
      return;
    }
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    PrivacyStore.agree(context);
    this.consent = true;
    this.initAfterConsent();
  }

  private exitApp(): void {
    PrivacyStore.exitApp(getContext(this) as common.UIAbilityContext);
  }

  private async showPrivacyPolicy(): Promise<void> {
    const ok: boolean = await PrivacyStore.openPolicy(getContext(this) as common.UIAbilityContext);
    this.privacyHint = ok ? '' : '无法打开系统浏览器，请稍后重试';
  }

  // ---------------------------------------------------------------- 字体导出与日志

  private async exportLogs(): Promise<void> {
    const cacheDir: string | undefined = AppStorage.get<string>('cacheDir');
    if (cacheDir === undefined) {
      return;
    }
    const msg: string | null = await ExportTask.exportLogs(cacheDir, this.getUIContext().getHostContext());
    if (msg !== null) {
      this.exportHint = msg;
      if (msg.startsWith('日志已导出：')) {
        this.maybePromptRate();
      }
    }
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

  private pinyinLabel(): string {
    const ch: string = this.currentChar();
    if (ch.length === 0) {
      return '';
    }
    const py: string = pinyinOf(ch);
    return py.length === 0 ? '' : py;
  }

  private sceneLabel(): string {
    const ch: string = this.currentChar();
    if (ch.length === 0) {
      return '';
    }
    return pinyinOf(ch);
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
    if (this.screen === 'writer') {
      this.flushSave();
    }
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
    this.stopArtPreview(false);
    this.screen = 'home';
    this.updateGridSize();
    this.canvasReady = false;
    this.currentStroke = null;
    this.activeId = -1;
    this.refreshCounts();
  }

  private setTraceMode(trace: boolean): void {
    this.traceMode = trace;
    AppStorage.setOrCreate<boolean>('traceMode', trace);
  }

  private updatePenPercent(value: number): void {
    this.penPercent = Math.round(value);
    AppStorage.setOrCreate<number>('penPercent', this.penPercent);
  }

  private updateGridSize(): void {
    const byWidth: number = this.viewWidth - 80;
    const free: boolean = this.screen === 'free';
    const bottomReserve: number = (free || this.screen === 'writer') ? this.safeBottomVp() : 0;
    const byHeight: number = (this.viewHeight - bottomReserve - (free ? 330 : 350)) / (free ? this.artRatio : 1);
    let size: number = Math.min(byWidth, byHeight);
    size = Math.min(size, 560);
    this.gridSize = Math.max(free ? 32 : 180, Math.round(size));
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
    if (this.screen === 'free' && this.artPreview !== null) {
      this.stopArtPreview(true);
    }
    this.activeId = touch.id;
    if (this.eraserOn) {
      this.eraseAt(touch.x, touch.y);
      return;
    }
    const stroke: GlyphStroke = new GlyphStroke(this.penPercent / 100);
    stroke.penType = event.sourceTool === SourceTool.Pen ? 'stylus' : 'touch';
    this.currentStroke = stroke;
    const press: number = StrokeMath.pressureOf(touch, event);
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
        let pressure: number = StrokeMath.pressureOf(hp.touchObject, event);
        if (hp.force > 0) {
          pressure = StrokeMath.normalizePressure(hp.force);
        }
        this.appendPoint(stroke, hp.touchObject.x / this.gridSize,
          hp.touchObject.y / this.gridSize, pressure, event.tiltX, event.tiltY,
          event.rollAngle ?? 0, hp.timestamp);
      }
    } catch (err) {
      // 历史点不可用时忽略
    }
    this.appendPoint(stroke, touch.x / this.gridSize, touch.y / this.gridSize,
      StrokeMath.pressureOf(touch, event), event.tiltX, event.tiltY,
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
    if (this.screen === 'free') {
      this.painter.drawArtInk([stroke], pts.length - 1, this.gridSize);
      return;
    }
    const n: number = pts.length;
    if (n === 1) {
      return;
    }
    if (n === 2) {
      const mx: number = (pts[0].x + pts[1].x) / 2;
      const my: number = (pts[0].y + pts[1].y) / 2;
      const w01: number = (this.painter.strokeWidth(stroke, pts[0].pressure)
        + this.painter.strokeWidth(stroke, pts[1].pressure)) / 2;
      this.painter.drawLine(pts[0].x, pts[0].y, mx, my, w01, this.gridSize);
      this.lastMidX = mx;
      this.lastMidY = my;
      return;
    }
    const prev: GlyphPoint = pts[n - 2];
    const cur: GlyphPoint = pts[n - 1];
    const mx: number = (prev.x + cur.x) / 2;
    const my: number = (prev.y + cur.y) / 2;
    this.painter.drawQuad(this.lastMidX, this.lastMidY, prev.x, prev.y, mx, my,
      this.painter.strokeWidth(stroke, prev.pressure), this.gridSize);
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
    if (this.screen === 'free') {
      this.invalidateRecognition();
    } else if (n === 1) {
      this.painter.drawDot(pts[0].x, pts[0].y,
        this.painter.strokeWidth(stroke, pts[0].pressure) / 2, this.gridSize);
    } else if (n >= 2) {
      const last: GlyphPoint = pts[n - 1];
      this.painter.drawLine(this.lastMidX, this.lastMidY, last.x, last.y,
        this.painter.strokeWidth(stroke, last.pressure), this.gridSize);
    }
    if (n === 0) {
      return;
    }
    this.undoStack.push(this.strokes);
    this.redoStack = [];
    this.strokes = this.strokes.concat([stroke]);
    if (this.screen === 'free') {
      this.redraw();
    }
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
      if (!hit && StrokeMath.hitStroke(this.strokes[i], x, y, radius)) {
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
    this.invalidateRecognition();
    this.syncInkState();
    this.redraw();
    this.scheduleSave();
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
    this.invalidateRecognition();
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
    this.invalidateRecognition();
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
    this.invalidateRecognition();
    this.syncInkState();
    this.redraw();
    this.scheduleSave();
  }

  // ---------------------------------------------------------------- 绘制

  private redraw(): void {
    const size: number = this.gridSize;
    if (size <= 0) {
      return;
    }
    if (this.screen === 'free') {
      if (this.artPreview !== null) {
        if (this.canvasReady) {
          this.painter.drawArtPreview(this.artPreview, size, this.artRatio,
            this.artPreviewing ? Date.now() - this.artPreviewStart : Infinity);
        }
      } else {
        this.ctx.clearRect(0, 0, this.ctx.width, this.ctx.height);
        this.painter.drawArtInk(this.artDraft.source.refinedStrokes ?? this.strokes, 0, size);
      }
      return;
    }
    this.painter.redrawGlyph(this.strokes, size);
  }

  // ---------------------------------------------------------------- 自由手绘

  private openArt(): void {
    const filesDir: string | undefined = AppStorage.get<string>('filesDir');
    let draft: ArtDraft = new ArtDraft();
    this.exportHint = '';
    this.artPack = null;
    this.artImportCount = 0;
    this.artImportIndex = 0;
    if (filesDir !== undefined) {
      const path: string = filesDir + '/handdrawn-draft.json';
      try {
        if (fs.accessSync(path)) {
          draft = readDraft(readArtFile(path));
        }
      } catch (err) {
        this.exportHint = '原草稿读取失败，已保留原文件';
        Log.e('art', 'draft read failed ' + JSON.stringify(err));
        return;
      }
    }
    this.loadArtDraft(draft);
    this.canvasReady = false;
    this.screen = 'free';
    this.updateGridSize();
  }

  private loadArtDraft(draft: ArtDraft): void {
    this.stopArtPreview(false);
    this.artDraft = draft;
    this.artName = draft.name;
    this.artId = draft.id;
    this.artKind = Math.max(0, ['icon', 'decoration', 'animation', 'component'].indexOf(draft.kind));
    this.artRatio = draft.source.canvasRatio;
    this.artRatioText = this.artRatio.toString();
    this.artAnimated = draft.animated;
    this.strokes = draft.source.strokes;
    this.undoStack = [];
    this.redoStack = [];
    this.currentStroke = null;
    this.activeId = -1;
    this.eraserOn = false;
    this.artRecognition = draft.source.refinedStrokes === undefined ? null : recognize(this.strokes);
    this.artSelectedFit = draft.source.refinedStrokes !== undefined;
    this.artFitLabel = this.artSelectedFit ? '已保留原笔迹并启用规整轮廓' : '';
    this.syncInkState();
  }

  private updateArtDraft(): void {
    this.artDraft.name = this.artName;
    this.artDraft.id = this.artId;
    this.artDraft.kind = ['icon', 'decoration', 'animation', 'component'][this.artKind];
    this.artDraft.animated = this.artAnimated;
    this.artDraft.source.canvasRatio = this.artRatio;
    this.artDraft.source.strokes = this.strokes;
  }

  private saveArt(): void {
    const filesDir: string | undefined = AppStorage.get<string>('filesDir');
    if (filesDir === undefined) {
      return;
    }
    this.updateArtDraft();
    const path: string = filesDir + '/handdrawn-draft.json';
    try {
      writeArtFile(path + '.tmp', encodeArtFile(JSON.stringify(this.artDraft)), true);
      fs.renameSync(path + '.tmp', path);
    } catch (err) {
      this.exportHint = '草稿保存失败，请导出备份';
      Log.e('art', 'draft write failed ' + JSON.stringify(err));
    }
  }

  private setArtRatio(ratio: number): void {
    if (!Number.isFinite(ratio) || ratio < 0.1 || ratio > 8) {
      this.exportHint = '请输入 0.1 到 8 之间的画布高宽比';
      return;
    }
    let bottom: number = 0;
    for (const stroke of this.strokes) {
      for (const point of stroke.points) {
        bottom = Math.max(bottom, point.y + stroke.width / 2);
      }
    }
    if (bottom > ratio) {
      this.exportHint = '缩短画布会遮住笔迹，请先清空或选择更高的画布';
      return;
    }
    this.artRatio = ratio;
    this.exportHint = '';
    this.updateGridSize();
    this.stopArtPreview(true);
    this.scheduleSave();
  }

  private invalidateRecognition(): void {
    if (this.screen === 'free') {
      this.stopArtPreview(false);
      this.artRecognition = null;
      this.artFitLabel = '';
      this.exportHint = '';
      this.artSelectedFit = false;
      this.artDraft.source.refinedStrokes = undefined;
    }
  }

  private recognizeArt(): void {
    this.exportHint = '';
    this.artRecognition = recognize(this.strokes);
    this.artFitLabel = this.artRecognition === null ? '保持当前笔迹，未识别到基础图形' :
      this.artRecognition.kind + ' · 置信度 ' + Math.round(this.artRecognition.confidence * 100).toString() + '%';
  }

  private toggleArtFit(): void {
    const candidate: Recognition | null = this.artRecognition;
    if (this.artSelectedFit) {
      this.artSelectedFit = false;
      this.artDraft.source.refinedStrokes = undefined;
    } else if (candidate !== null) {
      this.artSelectedFit = true;
      this.artDraft.source.refinedStrokes = candidate.strokes;
    }
    this.stopArtPreview(true);
    this.scheduleSave();
  }

  private async importArt(): Promise<void> {
    const host: Context | undefined = this.getUIContext().getHostContext();
    if (host === undefined) {
      return;
    }
    this.busy = true;
    try {
      const uris: string[] = await new picker.DocumentViewPicker(host).select({ maxSelectNumber: 1 });
      if (uris.length === 0) {
        return;
      }
      const pack: ArtPack = parsePack(readArtFile(uris[0]));
      if (this.hasInk) {
        this.updateArtDraft();
        const filesDir: string | undefined = AppStorage.get<string>('filesDir');
        if (filesDir !== undefined) {
          writeArtFile(filesDir + '/handdrawn-before-import.json', encodeArtFile(JSON.stringify(this.artDraft)), true);
        }
      }
      this.artPack = pack;
      this.artImportCount = pack.resources.length;
      this.chooseArtResource(0);
    } catch (err) {
      this.exportHint = '导入失败，当前手绘未改动';
      Log.e('art', 'import failed ' + JSON.stringify(err));
    } finally {
      this.busy = false;
    }
  }

  private chooseArtResource(index: number): void {
    const pack: ArtPack | null = this.artPack;
    if (pack === null) {
      return;
    }
    if (!this.busy && this.hasInk) {
      this.updateArtDraft();
      const item: ArtResource = pack.resources[this.artImportIndex];
      item.id = this.artDraft.id;
      item.kind = this.artDraft.kind;
      item.animated = this.artDraft.animated;
      item.source = this.artDraft.source;
    }
    this.loadArtDraft(editResource(pack, index));
    this.artImportIndex = index;
    this.exportHint = '已打开 ' + this.artId;
    this.updateGridSize();
    this.redraw();
    this.scheduleSave();
  }

  private async exportArt(): Promise<void> {
    const host: Context | undefined = this.getUIContext().getHostContext();
    if (host === undefined) {
      return;
    }
    this.busy = true;
    try {
      this.updateArtDraft();
      const pack: ArtPack = packDraft(this.artDraft);
      const bytes: Uint8Array = encodeArtFile(JSON.stringify(pack) + '\n');
      this.flushSave();
      const name: string = this.artId + '.sjart';
      const uris: string[] = await new picker.DocumentViewPicker(host).save({ newFileNames: [name] });
      if (uris.length) {
        writeArtFile(uris[0], bytes, false);
        this.exportHint = '已导出原始笔迹（私有）';
        this.maybePromptRate();
      }
    } catch (err) {
      this.exportHint = (err as Error).message ?? '导出失败';
      Log.e('art', 'export failed ' + JSON.stringify(err));
    } finally {
      this.busy = false;
    }
  }

  private previewArt(): void {
    this.updateArtDraft();
    this.stopArtPreview(false);
    try {
      const resource: ArtResource = compileDraft(this.artDraft);
      this.artPreview = resource;
      const duration: number = artDuration(resource);
      if (duration === 0) {
        this.drawArtPreviewFrame(Infinity);
        return;
      }
      this.artPreviewStart = Date.now();
      this.artPreviewing = true;
      this.drawArtPreviewFrame(0);
      this.artPreviewTimer = setInterval(() => {
        const elapsed: number = Date.now() - this.artPreviewStart;
        this.drawArtPreviewFrame(elapsed);
        if (elapsed >= duration) {
          clearInterval(this.artPreviewTimer);
          this.artPreviewTimer = -1;
          this.artPreviewing = false;
        }
      }, 16);
    } catch (err) {
      this.exportHint = (err as Error).message ?? '预览失败';
    }
  }

  private stopArtPreview(redraw: boolean): void {
    if (this.artPreviewTimer !== -1) {
      clearInterval(this.artPreviewTimer);
      this.artPreviewTimer = -1;
    }
    this.artPreview = null;
    this.artPreviewing = false;
    if (redraw && this.canvasReady) {
      this.redraw();
    }
  }

  private drawArtPreviewFrame(elapsed: number): void {
    const resource: ArtResource | null = this.artPreview;
    if (resource === null || !this.canvasReady) {
      return;
    }
    this.painter.drawArtPreview(resource, this.gridSize, this.artRatio, elapsed);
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
    if (this.screen === 'free') {
      this.saveArt();
      return;
    }
    if (this.screen !== 'writer') {
      return;
    }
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

  private openFontExport(): void {
    const store: GlyphStore | null = this.store;
    if (store === null) {
      return;
    }
    this.fontCount = store.writtenCount();
    this.exportHint = '';
    this.screen = 'font';
  }

  private async exportFont(): Promise<void> {
    const store: GlyphStore | null = this.store;
    if (store === null) {
      return;
    }
    this.busy = true;
    this.exportHint = '正在生成字体…';
    try {
      const hint: string = await ExportTask.exportFont(store, this.fontFamily, this.fontAuthor,
        this.fontLicense, this.fontWeight, this.fontDynamic, this.getUIContext().getHostContext());
      this.exportHint = hint;
      if (hint.startsWith('已导出 ')) {
        this.maybePromptRate();
      }
    } finally {
      this.busy = false;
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
      const hint: string = await ExportTask.exportAll(store, this.getUIContext().getHostContext());
      this.exportHint = hint;
      if (hint.startsWith('已导出原始笔迹 ')) {
        this.maybePromptRate();
      }
    } finally {
      this.busy = false;
    }
  }
}
