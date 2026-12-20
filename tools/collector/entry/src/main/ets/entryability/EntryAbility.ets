/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { ThemeStore } from '../common/ThemeStore';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // 页面通过 AppStorage 拿到沙箱目录，用来读写字形与导出包
    AppStorage.setOrCreate<string>('filesDir', this.context.filesDir);
    AppStorage.setOrCreate<string>('cacheDir', this.context.cacheDir);
    // 主题默认跟随系统，用户可在首页切换为浅色或深色
    const themeMode: ConfigurationConstant.ColorMode = ThemeStore.getMode(this.context);
    try {
      this.context.getApplicationContext().setColorMode(themeMode);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
    // 画布用代码取色，需要跟随主题变化重绘
    AppStorage.setOrCreate<number>('colorMode', this.effectiveColorMode());
    // 全屏布局后内容需要自己避让系统栏与挖孔，由窗口回调持续更新
    AppStorage.setOrCreate<number>('avoidTop', 0);
    AppStorage.setOrCreate<number>('avoidBottom', 0);
    AppStorage.setOrCreate<number>('avoidLeft', 0);
    AppStorage.setOrCreate<number>('avoidRight', 0);
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
  }

  private effectiveColorMode(): ConfigurationConstant.ColorMode {
    const mode: ConfigurationConstant.ColorMode = ThemeStore.getMode(this.context);
    if (mode !== ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET) {
      return mode;
    }
    const configMode: ConfigurationConstant.ColorMode | undefined = this.context.config.colorMode;
    if (configMode === undefined) {
      return ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    }
    return configMode;
  }

  private syncSystemBars(colorMode: ConfigurationConstant.ColorMode): void {
    if (this.mainWindow === null) {
      return;
    }
    const dark: boolean = colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    const contentColor: string = dark ? '#FFFFFFFF' : '#FF141B26';
    const props: window.SystemBarProperties = {
      statusBarColor: '#00000000',
      navigationBarColor: '#00000000',
      statusBarContentColor: contentColor,
      navigationBarContentColor: contentColor
    };
    this.mainWindow.setWindowSystemBarProperties(props).catch((err: Error) => {
      hilog.warn(DOMAIN, 'testTag', 'Failed to set system bar properties: %{public}s', JSON.stringify(err));
    });
  }

  private updateAvoidAreas(win: window.Window): void {
    try {
      const system: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const indicator: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const cutout: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      const top: number = Math.max(system.topRect.height, cutout.topRect.height);
      const bottom: number = Math.max(indicator.bottomRect.height, cutout.bottomRect.height);
      AppStorage.setOrCreate<number>('avoidTop', top);
      AppStorage.setOrCreate<number>('avoidBottom', bottom);
      AppStorage.setOrCreate<number>('avoidLeft', cutout.leftRect.width);
      AppStorage.setOrCreate<number>('avoidRight', cutout.rightRect.width);
    } catch (err) {
      hilog.warn(DOMAIN, 'testTag', 'Failed to read avoid areas: %{public}s', JSON.stringify(err));
    }
  }

  private initImmersiveWindow(windowStage: window.WindowStage): void {
    try {
      const win: window.Window = windowStage.getMainWindowSync();
      this.mainWindow = win;
      this.syncSystemBars(this.effectiveColorMode());
      win.setWindowLayoutFullScreen(true).then(() => {
        this.updateAvoidAreas(win);
      }).catch((err: Error) => {
        hilog.warn(DOMAIN, 'testTag', 'Failed to set full screen layout: %{public}s', JSON.stringify(err));
      });
      this.updateAvoidAreas(win);
      win.on('avoidAreaChange', (options: window.AvoidAreaOptions) => {
        this.updateAvoidAreas(win);
      });
    } catch (err) {
      hilog.warn(DOMAIN, 'testTag', 'Failed to initialize immersive window: %{public}s', JSON.stringify(err));
    }
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    // 跟随系统或手动切换主题都会走到这里，画布与系统栏需要按实际模式更新
    const mode: ConfigurationConstant.ColorMode = newConfig.colorMode === undefined
      ? this.effectiveColorMode()
      : newConfig.colorMode;
    AppStorage.setOrCreate<number>('colorMode', mode);
    this.syncSystemBars(mode);
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');
    this.initImmersiveWindow(windowStage);

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
    });
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    if (this.mainWindow !== null) {
      try {
        this.mainWindow.off('avoidAreaChange');
      } catch (err) {
        hilog.warn(DOMAIN, 'testTag', 'Failed to remove avoid area listener: %{public}s', JSON.stringify(err));
      }
      this.mainWindow = null;
    }
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    // Ability has back to background
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}
