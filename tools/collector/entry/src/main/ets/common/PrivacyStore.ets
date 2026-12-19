/*
 * 素笺手作 · 隐私政策同意状态
 * 首次启动同意门禁、本机偏好保存与政策链接打开。
 */

import { common, Want } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PRIVACY_POLICY_URL: string = 'https://github.com/Xiwei753/sujian_handmade/blob/main/PRIVACY.md';
const PRIVACY_POLICY_VERSION: string = '2026-12-18';
const PRIVACY_PREF_NAME: string = 'sujian_privacy';

export class PrivacyStore {
  static isAgreed(context: common.UIAbilityContext): boolean {
    try {
      const pref = preferences.getPreferencesSync(context, { name: PRIVACY_PREF_NAME });
      const agreed: string = pref.getSync('agreedVersion', '') as string;
      return agreed === PRIVACY_POLICY_VERSION;
    } catch (err) {
      return false;
    }
  }

  static agree(context: common.UIAbilityContext): void {
    try {
      const pref = preferences.getPreferencesSync(context, { name: PRIVACY_PREF_NAME });
      pref.putSync('agreedVersion', PRIVACY_POLICY_VERSION);
      pref.flushSync();
    } catch (err) {
      // 本次会话按已同意处理；保存失败时下次启动会再次询问
    }
  }

  static async openPolicy(context: common.UIAbilityContext): Promise<boolean> {
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: PRIVACY_POLICY_URL
    };
    try {
      await context.startAbility(want);
      return true;
    } catch (err) {
      return false;
    }
  }

  static exitApp(context: common.UIAbilityContext): void {
    try {
      context.terminateSelf().catch(() => {
        // 退出失败则停在隐私政策页
      });
    } catch (err) {
      // 忽略退出失败
    }
  }
}
