import { preferences } from '@kit.ArkData';
import { common, Want } from '@kit.AbilityKit';

/** Languages the app is translated into. 'default' follows the system language. */
export const LANGUAGES: string[] = ['default', 'en', 'ru', 'zh-Hans-CN', 'es'];

/** Each language's name in that language, so people can find their own. */
export const LANGUAGE_NAMES: string[] = ['', 'English', 'Русский', '简体中文', 'Español'];

const FILE: string = 'app';
const KEY: string = 'language';

function store(context: common.Context): preferences.Preferences {
  return preferences.getPreferencesSync(context, { name: FILE });
}

/** The chosen language, one of LANGUAGES. Kept apart from the sync database so it is ready at startup. */
export function savedLanguage(context: common.Context): string {
  try {
    return store(context).getSync(KEY, 'default') as string;
  } catch (e) {
    return 'default';
  }
}

/** Called when the app starts, before any page is loaded. */
export function initLanguage(context: common.UIAbilityContext): void {
  const language: string = savedLanguage(context);
  if (language !== 'default') {
    context.getApplicationContext().setLanguage(language);
  }
}

/** Saves the choice and restarts the app, so every text is loaded in the new language. */
export function applyLanguage(context: common.UIAbilityContext, language: string): void {
  const p: preferences.Preferences = store(context);
  p.putSync(KEY, language);
  p.flushSync();
  const want: Want = { bundleName: context.abilityInfo.bundleName, abilityName: context.abilityInfo.name };
  context.restartApp(want);
}
