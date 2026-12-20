/*
 * 素笺手作 · 沉浸光感
 * API 26 起提供系统沉浸式材质；低版本设备自动退回普通布局。
 */

import { deviceInfo } from '@kit.BasicServicesKit';
import { uiMaterial } from '@kit.ArkUI';

export class ImmersiveUi {
  static supported(): boolean {
    if (deviceInfo.apiAvailable('26.0.0')) {
      try {
        return uiMaterial.isImmersiveMaterialSupported();
      } catch (err) {
        return false;
      }
    }
    return false;
  }

  static tabBarMaterial(): uiMaterial.ImmersiveMaterial {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.THIN,
      interactive: true,
      lightEffect: { color: '#66FFFFFF' }
    });
  }

  static dialogMaterial(): uiMaterial.ImmersiveMaterial {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THICK,
      applyShadow: true
    });
  }
}
