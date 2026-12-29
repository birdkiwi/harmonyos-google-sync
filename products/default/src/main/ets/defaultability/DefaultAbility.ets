import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { initLanguage } from '../util/Language';
import { RETURN_URI } from '../config/GoogleConfig';

const DOMAIN = 0x0001;
const TAG = 'ContactSync';

export default class DefaultAbility extends UIAbility {
  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    initLanguage(this.context);
    this.handleRedirect(want);
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.handleRedirect(want);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'Failed to load the page: %{public}s', JSON.stringify(err));
      }
    });
  }

  /**
   * The browser returns here after Google sign-in; the page picks it up.
   * RETURN_URI only brings the app to the front after a loopback sign-in.
   */
  private handleRedirect(want: Want): void {
    if (want.uri && want.uri.startsWith('com.googleusercontent.apps.') && want.uri !== RETURN_URI) {
      AppStorage.setOrCreate<string>('oauthRedirect', want.uri);
    }
  }
}
