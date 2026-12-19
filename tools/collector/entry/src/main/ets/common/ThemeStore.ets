/*
 * 素笺手作 · 界面主题模式
 * 跟随系统 / 浅色 / 深色三种模式持久化到本机偏好。
 */

import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const THEME_PREF_NAME: string = 'sujian_ui';
const THEME_KEY_MODE: string = 'themeMode';

export class ThemeStore {
  static getMode(context: common.UIAbilityContext): ConfigurationConstant.ColorMode {
    try {
      const pref = preferences.getPreferencesSync(context, { name: THEME_PREF_NAME });
      const value: number = pref.getSync(THEME_KEY_MODE,
        ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET) as number;
      if (value === ConfigurationConstant.ColorMode.COLOR_MODE_DARK) {
        return ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      }
      if (value === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
        return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
      }
      return ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    } catch (err) {
      return ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    }
  }

  static setMode(context: common.UIAbilityContext, mode: ConfigurationConstant.ColorMode): void {
    try {
      const pref = preferences.getPreferencesSync(context, { name: THEME_PREF_NAME });
      pref.putSync(THEME_KEY_MODE, mode);
      pref.flushSync();
    } catch (err) {
      // 写入失败时仅本次运行生效
    }
  }

  static applyMode(context: common.UIAbilityContext, mode: ConfigurationConstant.ColorMode): void {
    try {
      context.getApplicationContext().setColorMode(mode);
    } catch (err) {
      // 主题 API 不可用时保持当前模式
    }
  }

  static nextMode(mode: ConfigurationConstant.ColorMode): ConfigurationConstant.ColorMode {
    if (mode === ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET) {
      return ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    if (mode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK) {
      return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    }
    return ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  }

  static label(mode: ConfigurationConstant.ColorMode): string {
    if (mode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK) {
      return '深色';
    }
    if (mode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
      return '浅色';
    }
    return '跟随系统';
  }
}
