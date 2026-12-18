/*
 * 素笺手作 · 平板字形采集
 * 按字帖逐字书写，字迹以归一化笔迹保存；可在本机直接生成 TrueType 字体，
 * 也可导出 zip 作为私有笔迹备份。
 */

import { fileIo as fs } from '@kit.CoreFileKit';
import { picker } from '@kit.CoreFileKit';
import { common, Want } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { GlyphStore } from '../common/GlyphStore';
import { Log } from '../common/Logger';
import { pinyinOf } from '../common/Pinyin';
import { buildCharGroups, CharGroup } from '../common/Charset';
import { GlyphPoint, GlyphRecord, GlyphStroke } from '../model/GlyphModel';
import { buildTtf, FontBuildOptions } from '../model/FontExport';
import { ArtDraft, ArtPack, ArtResource, artDuration, artFrame, compileDraft, editResource,
  packDraft, parsePack, readDraft } from '../model/HanddrawnPack';
import { Recognition, recognize } from '../model/ArtRecognition';
import { encodeArtFile, readArtFile, writeArtFile } from '../common/ArtFile';

const INK: string = '#2F2A24';
const PAPER: string = '#F4F1EA';
const GRID_LINE: string = '#E9E3D7';
const GRID_BASE: string = '#DED6C6';
const PRIVACY_POLICY_URL: string = 'https://github.com/Xiwei753/sujian_handmade/blob/main/PRIVACY.md';
const PRIVACY_POLICY_VERSION: string = '2026-12-18';
const PRIVACY_PREF_NAME: string = 'sujian_privacy';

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
  private privacyPref: preferences.Preferences | null = null;

  aboutToAppear(): void {
    this.checkPrivacyConsent();
  }

  private checkPrivacyConsent(): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      this.privacyPref = preferences.getPreferencesSync(context, { name: PRIVACY_PREF_NAME });
      const agreed: string = this.privacyPref.getSync('agreedVersion', '') as string;
      this.consent = agreed === PRIVACY_POLICY_VERSION;
    } catch (err) {
      this.consent = false;
    }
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

  build() {
    Column() {
      if (!this.consent) {
        this.PrivacyConsent()
      } else if (this.screen === 'home') {
        this.Home()
      } else if (this.screen === 'logs') {
        this.Logs()
      } else if (this.screen === 'free') {
        this.FreeCanvas()
      } else if (this.screen === 'font') {
        this.FontExportScreen()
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
    try {
      if (this.privacyPref === null) {
        const context = getContext(this) as common.UIAbilityContext;
        this.privacyPref = preferences.getPreferencesSync(context, { name: PRIVACY_PREF_NAME });
      }
      this.privacyPref.putSync('agreedVersion', PRIVACY_POLICY_VERSION);
      this.privacyPref.flushSync();
    } catch (err) {
      // 本次会话按已同意处理；保存失败时下次启动会再次询问
    }
    this.consent = true;
    this.initAfterConsent();
  }

  private exitApp(): void {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      context.terminateSelf().catch(() => {
        // 退出失败则停在隐私政策页
      });
    } catch (err) {
      // 忽略退出失败
    }
  }

  private async showPrivacyPolicy(): Promise<void> {
    const context = getContext(this) as common.UIAbilityContext;
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: PRIVACY_POLICY_URL
    };
    try {
      await context.startAbility(want);
      this.privacyHint = '';
    } catch (err) {
      this.privacyHint = '无法打开系统浏览器，请稍后重试';
    }
  }

  @Builder
  PrivacyConsent() {
    Column() {
      Text('隐私政策')
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(INK)
        .margin({ top: 28 })
      Text('素笺手记是一款完全离线的手写字形采集工具。使用前请阅读并同意《隐私政策》。')
        .fontSize(15)
        .fontColor('#4B4540')
        .lineHeight(24)
        .margin({ top: 12 })
      Scroll() {
        Column({ space: 12 }) {
          Text('● 本应用不联网，不收集、不上传任何个人信息，也不申请网络、存储等系统权限。')
            .fontSize(14)
            .fontColor('#4B4540')
            .lineHeight(22)
            .width('100%')
          Text('● 你的字形笔迹、字体和备份只保存在本机；只有你主动导出时，才会通过系统文件保存界面写到自选位置。')
            .fontSize(14)
            .fontColor('#4B4540')
            .lineHeight(22)
            .width('100%')
          Text('● 本应用不接入广告、统计或第三方数据服务，不会与任何第三方共享你的数据。')
            .fontSize(14)
            .fontColor('#4B4540')
            .lineHeight(22)
            .width('100%')
          Text('● 你可以随时清除应用数据或卸载应用，删除本机保存的全部数据。')
            .fontSize(14)
            .fontColor('#4B4540')
            .lineHeight(22)
            .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 16 })
      }
      .width('100%')
      .layoutWeight(1)
      .backgroundColor('#FFFFFF')
      .borderRadius(12)
      .margin({ top: 16 })
      .align(Alignment.Top)

      Text('查看《隐私政策》全文')
        .fontSize(14)
        .fontColor('#315F4C')
        .decoration({ type: TextDecorationType.Underline })
        .margin({ top: 12 })
        .onClick(() => {
          this.showPrivacyPolicy();
        })
      if (this.privacyHint.length > 0) {
        Text(this.privacyHint)
          .fontSize(12)
          .fontColor('#B24A3A')
          .margin({ top: 6 })
      }
      Row() {
        Checkbox({ name: 'privacyAgree', group: 'privacy' })
          .select(this.privacyChecked)
          .selectedColor(INK)
          .width(20)
          .height(20)
          .onChange((value: boolean) => {
            this.privacyChecked = value;
          })
        Text('我已阅读并同意《隐私政策》')
          .fontSize(14)
          .fontColor('#4B4540')
          .margin({ left: 6 })
          .onClick(() => {
            this.privacyChecked = !this.privacyChecked;
          })
      }
      .width('100%')
      .justifyContent(FlexAlign.Start)
      .margin({ top: 16 })

      Button('同意并继续')
        .fontSize(16)
        .fontColor('#FFFFFF')
        .backgroundColor(this.privacyChecked ? INK : '#B8B2A8')
        .enabled(this.privacyChecked)
        .width('100%')
        .height(46)
        .margin({ top: 14 })
        .onClick(() => {
          this.agreePrivacy();
        })
      Button('不同意并退出')
        .fontSize(14)
        .fontColor('#4B4540')
        .backgroundColor('#FFFFFF')
        .width('100%')
        .height(44)
        .border({ width: 1, color: '#E2DCD1' })
        .margin({ top: 10, bottom: 20 })
        .onClick(() => {
          this.exitApp();
        })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24 })
    .backgroundColor(PAPER)
  }

  // ---------------------------------------------------------------- 首页

  @Builder
  Home() {
    Column() {
      Column() {
        Row() {
          Text('素笺手记')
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

        Text('照着字格写。写完点「导出字体（.ttf）」可在本机直接生成字体；「原始备份」导出私有笔迹 zip。')
          .fontSize(13)
          .fontColor('#9A9388')
          .margin({ top: 10 })
          .width('100%')
      }
      .width('100%')
      .padding({ left: 22, right: 22, top: 22, bottom: 14 })

      Scroll() {
        Column() {
          Text('自由手绘 · 采集草稿（私有）')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(INK)
            .width('100%')
            .padding(16)
            .backgroundColor('#FFFFFF')
            .borderRadius(12)
            .margin({ bottom: 10 })
            .onClick(() => {
              this.openArt();
            })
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

        Text('导出字体（.ttf）')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .padding({ left: 18, right: 18, top: 11, bottom: 11 })
          .borderRadius(22)
          .backgroundColor(this.busy ? '#8C877F' : INK)
          .margin({ right: 10 })
          .onClick(() => {
            if (!this.busy) {
              this.openFontExport();
            }
          })

        Text(this.busy ? '正在打包…' : '原始备份')
          .fontSize(13)
          .fontColor('#4B4540')
          .padding({ left: 14, right: 14, top: 9, bottom: 9 })
          .borderRadius(18)
          .border({ width: 1, color: '#E2DCD1' })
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

  // ---------------------------------------------------------------- 字体导出

  @Builder
  FontExportScreen() {
    Column() {
      Row({ space: 6 }) {
        ModePill({ label: '返回', usable: !this.busy, onTap: () => { this.screen = 'home'; } })
        Text('导出手写字体')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(INK)
        Blank()
        Text('已有 ' + this.fontCount.toString() + ' 个字')
          .fontSize(12)
          .fontColor('#8A8378')
      }
      .width('100%')
      .height(54)
      .padding({ left: 8, right: 16 })

      Scroll() {
        Column() {
          Text('本机直接生成 TrueType 字体（.ttf），不需要电脑、Python 或其它外部程序。')
            .fontSize(13)
            .fontColor('#8A8378')
            .width('100%')
            .margin({ bottom: 16 })

          Text('字体名称')
            .fontSize(12)
            .fontColor('#6F6960')
            .width('100%')
          TextInput({ text: this.fontFamily, placeholder: '我的手写体' })
            .maxLength(48)
            .width('100%')
            .margin({ top: 6, bottom: 14 })
            .onChange((value: string) => {
              this.fontFamily = value;
            })

          Text('作者（可选，写入版权信息）')
            .fontSize(12)
            .fontColor('#6F6960')
            .width('100%')
          TextInput({ text: this.fontAuthor, placeholder: '你的名字' })
            .maxLength(64)
            .width('100%')
            .margin({ top: 6, bottom: 14 })
            .onChange((value: string) => {
              this.fontAuthor = value;
            })

          Text('授权说明（可选，例如 SIL OFL 1.1）')
            .fontSize(12)
            .fontColor('#6F6960')
            .width('100%')
          TextInput({ text: this.fontLicense, placeholder: '不填则不写入授权声明' })
            .maxLength(512)
            .width('100%')
            .margin({ top: 6, bottom: 14 })
            .onChange((value: string) => {
              this.fontLicense = value;
            })

          Row() {
            Text('笔画粗细')
              .fontSize(12)
              .fontColor('#6F6960')
            Slider({ value: this.fontWeight, min: 100, max: 200, step: 10 })
              .layoutWeight(1)
              .margin({ left: 10, right: 10 })
              .onChange((value: number) => {
                this.fontWeight = Math.round(value);
              })
            Text((this.fontWeight / 100).toFixed(1) + '×')
              .fontSize(12)
              .fontColor('#8A8378')
              .width(44)
          }
          .width('100%')
          .height(46)

          Row() {
            Text('动态笔迹（写入 SJHW，可按笔顺播放）')
              .fontSize(12)
              .fontColor('#6F6960')
            Blank()
            ModePill({
              label: this.fontDynamic ? '开启' : '关闭',
              active: this.fontDynamic,
              usable: !this.busy,
              onTap: () => {
                this.fontDynamic = !this.fontDynamic;
              }
            })
          }
          .width('100%')
          .height(44)

          Text('字体名称、作者和授权说明由你填写；修改他人字体前请先确认原字体许可。')
            .fontSize(12)
            .fontColor('#A8A29A')
            .width('100%')
            .margin({ top: 8, bottom: 18 })

          Text(this.busy ? '正在生成字体…' : '导出 .ttf')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .padding({ left: 32, right: 32, top: 13, bottom: 13 })
            .borderRadius(24)
            .backgroundColor(this.busy ? '#8C877F' : INK)
            .onClick(() => {
              if (!this.busy) {
                this.exportFont();
              }
            })

          Text(this.exportHint)
            .fontSize(12)
            .fontColor('#6F6960')
            .margin({ top: 12 })
            .maxLines(3)
        }
        .width('100%')
        .padding({ left: 22, right: 22, bottom: 24 })
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.Top)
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
          Text(this.pinyinLabel())
            .fontSize(18)
            .fontColor('#8A8378')
            .margin({ top: 4, bottom: 12 })
        } else {
          Text(this.sceneLabel())
            .fontSize(15)
            .fontColor('#8A8378')
            .margin({ bottom: 8 })
        }
        Stack() {
          if (this.traceMode) {
            Text(this.currentChar())
              .fontSize(vp2px(this.gridSize).toString() + 'px')
              .fontColor('#F0EBE0')
              .offset({ y: -0.049 * this.gridSize })
              .hitTestBehavior(HitTestMode.None)
          }
          Canvas(this.ctx)
            .width(this.gridSize)
            .height(this.gridSize)
            .onReady(() => {
              this.canvasReady = true;
              Log.i('canvas', 'ctxW=' + this.ctx.width.toString() + ' ctxH=' + this.ctx.height.toString()
                + ' vp2px=' + vp2px(this.gridSize).toString() + ' grid=' + this.gridSize.toString());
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

        }
        .width(this.gridSize)
        .height(this.gridSize)
        .backgroundColor('#FFFFFF')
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

  private updateGridSize(): void {
    const byWidth: number = this.viewWidth - 80;
    const free: boolean = this.screen === 'free';
    const byHeight: number = (this.viewHeight - (free ? 330 : 350)) / (free ? this.artRatio : 1);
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
    if (this.screen === 'free') {
      this.drawArtInk([stroke], pts.length - 1);
      return;
    }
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
    if (this.screen === 'free') {
      this.invalidateRecognition();
    } else if (n === 1) {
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
    this.invalidateRecognition();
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
    const ctx: CanvasRenderingContext2D = this.ctx;
    const size: number = this.gridSize;
    if (size <= 0) {
      return;
    }
    ctx.clearRect(0, 0, ctx.width, ctx.height);
    if (this.screen === 'free') {
      if (this.artPreview !== null) {
        this.drawArtPreview(this.artPreviewing ? Date.now() - this.artPreviewStart : Infinity);
      } else {
        this.drawArtInk(this.artDraft.source.refinedStrokes ?? this.strokes, 0);
      }
      return;
    }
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

    // 基线 0.88、x 高度线 0.38、大写高线 0.18（格子 = 1 em）
    ctx.beginPath();
    ctx.strokeStyle = GRID_BASE;
    ctx.setLineDash([6, 6]);
    ctx.moveTo(0, size * 0.88);
    ctx.lineTo(size, size * 0.88);
    ctx.moveTo(0, size * 0.38);
    ctx.lineTo(size, size * 0.38);
    ctx.moveTo(0, size * 0.18);
    ctx.lineTo(size, size * 0.18);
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

  // ---------------------------------------------------------------- 自由手绘

  @Builder
  FreeCanvas() {
    Column() {
      Row({ space: 6 }) {
        ModePill({ label: '返回', usable: !this.busy, onTap: () => this.leaveWriter() })
        Text('自由手绘').fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK)
        Blank()
        ModePill({ label: '导入', usable: !this.busy, onTap: () => { this.importArt(); } })
        ModePill({ label: '导出原始笔迹（私有备份）', active: true, usable: !this.busy && this.hasInk,
          onTap: () => { this.exportArt(); } })
      }
      .width('100%')
      .height(54)
      .padding({ left: 8, right: 8 })

      Row({ space: 8 }) {
        TextInput({ text: this.artName, placeholder: '资源包名称' })
          .maxLength(128)
          .layoutWeight(1)
          .onChange((value: string) => {
            this.artName = value;
            this.scheduleSave();
          })
        TextInput({ text: this.artId, placeholder: 'icon.search' })
          .maxLength(128)
          .layoutWeight(1)
          .onChange((value: string) => {
            this.artId = value;
            this.scheduleSave();
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12 })

      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
        Select([{ value: '图标' }, { value: '装饰' }, { value: '动画' }, { value: '组件' }])
          .selected(this.artKind)
          .value(['图标', '装饰', '动画', '组件'][this.artKind])
          .onSelect((index: number) => {
            this.artKind = index;
            this.scheduleSave();
          })
        Text('高 / 宽').fontSize(12).fontColor('#6F6960').margin({ left: 6 })
        TextInput({ text: this.artRatioText, placeholder: '0.7' })
          .width(64)
          .maxLength(6)
          .onChange((value: string) => { this.artRatioText = value; })
          .onSubmit(() => { this.setArtRatio(Number(this.artRatioText)); })
        ModePill({ label: this.artAnimated ? '动态' : '静态', active: this.artAnimated, usable: !this.busy,
          onTap: () => {
            this.artAnimated = !this.artAnimated;
            this.stopArtPreview(true);
            this.scheduleSave();
          } })
        if (this.artImportCount > 1) {
          ModePill({ label: '导入项 ' + (this.artImportIndex + 1).toString() + '/' + this.artImportCount.toString(),
            usable: !this.busy,
            onTap: () => this.chooseArtResource((this.artImportIndex + 1) % this.artImportCount) })
        }
      }
      .width('100%')
      .margin({ top: 6 })

      this.PenRow()

      Column() {
        Canvas(this.ctx)
          .width(this.gridSize)
          .height(this.gridSize * this.artRatio)
          .backgroundColor('#FFFFFF')
          .borderRadius(8)
          .clip(true)
          .onReady(() => {
            this.canvasReady = true;
            this.redraw();
          })
          .onAreaChange((_old: Area, _new: Area) => {
            if (this.canvasReady) {
              this.redraw();
            }
          })
          .onTouch((event: TouchEvent) => {
            if (!this.busy) {
              this.handleTouch(event);
            }
          })
      }
      .layoutWeight(1)
      .width('100%')
      .justifyContent(FlexAlign.Center)

      Text(this.exportHint.length ? this.exportHint : this.artFitLabel)
        .fontSize(12)
        .fontColor('#6F6960')
        .maxLines(2)
        .width('100%')
        .padding({ left: 12, right: 12 })
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
        ModePill({ label: '橡皮', active: this.eraserOn, usable: !this.busy,
          onTap: () => { this.eraserOn = !this.eraserOn; } })
        ModePill({ label: '撤销', usable: !this.busy && this.canUndo, onTap: () => this.undo() })
        ModePill({ label: '重做', usable: !this.busy && this.canRedo, onTap: () => this.redo() })
        ModePill({ label: '清空', usable: !this.busy && this.hasInk, onTap: () => this.clearGlyph() })
        ModePill({ label: '识别', usable: !this.busy && this.hasInk, onTap: () => this.recognizeArt() })
        if (this.artFitLabel.length && (this.artRecognition !== null || this.artSelectedFit)) {
          ModePill({ label: this.artSelectedFit ? '保留原样' : '应用候选', active: this.artSelectedFit,
            usable: !this.busy, onTap: () => this.toggleArtFit() })
        }
        ModePill({ label: this.artPreviewing ? '停止预览' : '预览', usable: !this.busy && this.hasInk,
          onTap: () => {
            if (this.artPreviewing) {
              this.stopArtPreview(true);
            } else {
              this.previewArt();
            }
          } })
      }
      .width('100%')
      .padding({ bottom: 12, top: 6 })
    }
    .width('100%')
    .height('100%')
  }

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
        this.drawArtPreview(Infinity);
        return;
      }
      this.artPreviewStart = Date.now();
      this.artPreviewing = true;
      this.drawArtPreview(0);
      this.artPreviewTimer = setInterval(() => {
        const elapsed: number = Date.now() - this.artPreviewStart;
        this.drawArtPreview(elapsed);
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

  /** All nonzero filled subpaths share one winding so overlap has no extra opacity. */
  private appendArtOutline(x: number, y: number, r: number, priorX: number, priorY: number, priorR: number): void {
    this.ctx.moveTo(x + r, y);
    this.ctx.arc(x, y, r, 0, 2 * Math.PI, false);
    this.ctx.closePath();
    const n: number = Math.hypot(x - priorX, y - priorY);
    if (n <= 0 || priorR <= 0) {
      return;
    }
    const dx: number = (priorY - y) / n;
    const dy: number = (x - priorX) / n;
    this.ctx.moveTo(priorX - priorR * dx, priorY - priorR * dy);
    this.ctx.lineTo(x - r * dx, y - r * dy);
    this.ctx.lineTo(x + r * dx, y + r * dy);
    this.ctx.lineTo(priorX + priorR * dx, priorY + priorR * dy);
    this.ctx.closePath();
  }

  private drawArtInk(strokes: GlyphStroke[], from: number): void {
    this.ctx.beginPath();
    this.ctx.fillStyle = INK;
    for (const stroke of strokes) {
      for (let i: number = from; i < stroke.points.length; i++) {
        const p: GlyphPoint = stroke.points[i];
        const prev: GlyphPoint = i > 0 ? stroke.points[i - 1] : p;
        this.appendArtOutline(p.x * this.gridSize, p.y * this.gridSize, this.wAt(stroke, p.pressure) / 2,
          prev.x * this.gridSize, prev.y * this.gridSize, i > 0 ? this.wAt(stroke, prev.pressure) / 2 : 0);
      }
    }
    this.ctx.fill();
  }

  private drawArtPreview(elapsed: number): void {
    const resource: ArtResource | null = this.artPreview;
    if (resource === null || !this.canvasReady) {
      return;
    }
    const scale: number = 0.84 * Math.min(this.gridSize / resource.canvas.width,
      this.gridSize * this.artRatio / resource.canvas.height);
    const dx: number = (this.gridSize - resource.canvas.width * scale) / 2;
    const dy: number = (this.gridSize * this.artRatio - resource.canvas.height * scale) / 2;
    this.ctx.clearRect(0, 0, this.ctx.width, this.ctx.height);
    this.ctx.beginPath();
    const c: number[] | undefined = resource.color.rgba;
    this.ctx.fillStyle = resource.color.role === 'fixed' && c !== undefined ?
      'rgba(' + c[0] + ',' + c[1] + ',' + c[2] + ',' + c[3] / 255 + ')' :
      (resource.color.role === 'accent' ? '#5A67AA' : INK);
    for (const stroke of resource.strokes) {
      const points: number[][] = artFrame(stroke, elapsed);
      for (let i: number = 0; i < points.length; i++) {
        const p: number[] = points[i];
        const prev: number[] = i > 0 ? points[i - 1] : p;
        this.appendArtOutline(dx + p[0] * scale, dy + p[1] * scale, p[3] * scale,
          dx + prev[0] * scale, dy + prev[1] * scale, i > 0 ? prev[3] * scale : 0);
      }
    }
    this.ctx.fill();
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
      const records: GlyphRecord[] = store.loadAll();
      if (records.length === 0) {
        this.exportHint = '还没有写过字';
        return;
      }
      const options: FontBuildOptions = new FontBuildOptions();
      const family: string = this.fontFamily.trim();
      options.familyName = family.length > 0 ? family : '我的手写体';
      options.author = this.fontAuthor.trim();
      options.copyright = options.author.length > 0 ? 'Copyright ' + options.author : '';
      options.licenseText = this.fontLicense.trim();
      options.weight = this.fontWeight / 100;
      options.dynamic = this.fontDynamic;
      const bytes: Uint8Array = buildTtf(records, options);
      const ttfPath: string = store.writeTtf(bytes);
      const name: string = 'sujian-hand-' + Date.now().toString() + '.ttf';
      const host: Context | undefined = this.getUIContext().getHostContext();
      if (host === undefined) {
        this.exportHint = '已生成：' + ttfPath;
        return;
      }
      const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(host);
      const uris: string[] = await docPicker.save({ newFileNames: [name] });
      if (uris.length === 0) {
        this.exportHint = '已取消（字体仍在应用缓存内）';
        Log.i('font', 'cancelled');
        return;
      }
      this.copyToUri(ttfPath, uris[0]);
      this.exportHint = '已导出 ' + name + '（' + records.length.toString() + ' 字，本机生成）';
      Log.i('font', 'ok ' + name + ' glyphs=' + records.length.toString());
    } catch (err) {
      this.exportHint = (err as Error).message ?? '导出失败，请重试';
      Log.e('font', 'failed ' + JSON.stringify(err));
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
      this.exportHint = '已导出原始笔迹 ' + name + '（' + written.toString() + ' 字，私有）';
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
