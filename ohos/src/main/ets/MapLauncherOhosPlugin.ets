import { bundleManager, common, wantConstant } from '@kit.AbilityKit';
import {
  AbilityAware,
  AbilityPluginBinding,
  FlutterPlugin,
  FlutterPluginBinding,
  MethodCall,
  MethodCallHandler,
  MethodChannel,
  MethodResult
} from '@ohos/flutter_ohos';

export default class MapLauncherOhosPlugin implements FlutterPlugin, AbilityAware, MethodCallHandler {
  private channel: MethodChannel | null = null;
  private context: common.UIAbilityContext | null = null;

  getUniqueClassName(): string {
    return 'MapLauncherOhosPlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.channel = new MethodChannel(binding.getBinaryMessenger(), 'map_launcher');
    this.channel.setMethodCallHandler(this);
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.channel?.setMethodCallHandler(null);
    this.channel = null;
    this.context = null;
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    this.context = binding.getAbility().context;
  }

  onDetachedFromAbility(): void {
    this.context = null;
  }

  async onMethodCall(call: MethodCall, result: MethodResult): Promise<void> {
    switch (call.method) {
      case 'getInstalledMaps':
        this.getInstalledMaps(call, result);
        return;
      case 'launch':
        await this.launch(call, result);
        return;
      default:
        result.notImplemented();
    }
  }

  private getInstalledMaps(call: MethodCall, result: MethodResult): void {
    if (!(call.args instanceof Map)) {
      result.error('INVALID_ARGUMENTS', 'Expected map identifiers and probe links.', null);
      return;
    }

    const installed: string[] = [];
    const probes = call.args as Map<string, string>;
    probes.forEach((probe: string, id: string) => {
      if (typeof id !== 'string' || typeof probe !== 'string') return;
      try {
        if (bundleManager.canOpenLink(probe)) installed.push(id);
      } catch (_) {
        // A missing query scheme should not hide other installed maps.
      }
    });
    result.success(new Map<string, Object>([['installed', installed]]));
  }

  private async launch(call: MethodCall, result: MethodResult): Promise<void> {
    if (!(call.args instanceof Map)) {
      result.error('INVALID_ARGUMENTS', 'Expected a map URL.', null);
      return;
    }
    const url = call.argument('url') as string | null;
    if (typeof url !== 'string' || url.length === 0) {
      result.error('INVALID_ARGUMENTS', 'Missing map URL.', null);
      return;
    }
    const context = this.context;
    if (context === null) {
      result.error('LAUNCH_FAILED', 'No active ability to open a map.', null);
      return;
    }
    try {
      if (url.startsWith('baidumap://')) {
        // The scheme can match other apps. Limit the location handoff to Baidu Maps.
        await context.startAbility({
          bundleName: 'com.baidu.hmmap',
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          flags: wantConstant.Flags.FLAG_START_WITHOUT_TIPS,
          uri: url
        });
      } else {
        await context.openLink(url, {
          appLinkingOnly: url.startsWith('https://'),
          hideFailureTipDialog: true
        });
      }
    } catch (_) {
      result.error('LAUNCH_FAILED', 'Could not open the selected map.', null);
      return;
    }
    result.success(null);
  }
}
