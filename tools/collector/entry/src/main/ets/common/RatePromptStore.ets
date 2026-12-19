/*
 * 素笺手作 · 好评/星标弹窗的版本抑制状态
 * 勾选「此版本不再弹出」后按当前 versionName 记录，版本升级后重新提示。
 */

import { bundleManager, common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const RATE_PREF_NAME: string = 'sujian_rate_prompt';
const RATE_KEY_SUPPRESSED_VERSION: string = 'suppressedVersion';

export class RatePromptStore {
  static versionName(): string {
    try {
      const info: bundleManager.BundleInfo = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      return info.versionName;
    } catch (err) {
      return '';
    }
  }

  static isSuppressed(context: common.UIAbilityContext): boolean {
    const version: string = RatePromptStore.versionName();
    if (version.length === 0) {
      return false;
    }
    try {
      const pref = preferences.getPreferencesSync(context, { name: RATE_PREF_NAME });
      const suppressed: string = pref.getSync(RATE_KEY_SUPPRESSED_VERSION, '') as string;
      return suppressed === version;
    } catch (err) {
      return false;
    }
  }

  static setSuppressed(context: common.UIAbilityContext, muted: boolean): void {
    try {
      const pref = preferences.getPreferencesSync(context, { name: RATE_PREF_NAME });
      const version: string = RatePromptStore.versionName();
      pref.putSync(RATE_KEY_SUPPRESSED_VERSION, muted ? version : '');
      pref.flushSync();
    } catch (err) {
      // 记录失败时下次导出仍会提示
    }
  }
}
