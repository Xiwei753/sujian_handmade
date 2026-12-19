/*
 * 素笺手作 · 外部链接
 * 应用市场写评论页与 GitHub 开源仓库页面入口。
 */

import { common, Want } from '@kit.AbilityKit';

const BUNDLE_NAME: string = 'com.xiwei.sujianhandmade';
const REPOSITORY_URL: string = 'https://github.com/Xiwei753/sujian_handmade';
const REPOSITORY_LABEL: string = 'github.com/Xiwei753/sujian_handmade';
const REVIEW_DEEPLINK: string = 'store://appgallery.huawei.com/app/detail?id=' + BUNDLE_NAME +
  '&action=write-review';
const REVIEW_WEB_URL: string = 'https://appgallery.huawei.com/app/detail?id=' + BUNDLE_NAME +
  '&action=write-review';

export class AppLinks {
  static repositoryUrl(): string {
    return REPOSITORY_URL;
  }

  static repositoryLabel(): string {
    return REPOSITORY_LABEL;
  }

  static async openRepository(context: common.UIAbilityContext): Promise<boolean> {
    return AppLinks.openUrl(context, REPOSITORY_URL);
  }

  static async openReview(context: common.UIAbilityContext): Promise<boolean> {
    try {
      const want: Want = {
        action: 'ohos.want.action.appdetail',
        uri: REVIEW_DEEPLINK
      };
      await context.startAbility(want);
      return true;
    } catch (err) {
      return AppLinks.openUrl(context, REVIEW_WEB_URL);
    }
  }

  private static async openUrl(context: common.UIAbilityContext, url: string): Promise<boolean> {
    try {
      const want: Want = {
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri: url
      };
      await context.startAbility(want);
      return true;
    } catch (err) {
      try {
        await context.openLink(url, { appLinkingOnly: false });
        return true;
      } catch (err2) {
        return false;
      }
    }
  }
}
