import { resourceManager } from '@kit.LocalizationKit';

let manager: resourceManager.ResourceManager | undefined = undefined;

/** Called once at startup, before any text is looked up outside the UI. */
export function initStrings(m: resourceManager.ResourceManager): void {
  manager = m;
}

/**
 * Text from resources/<language>/element/string.json in the device language.
 * Placeholders: %s for text, %d for numbers. Falls back to the name, so code
 * that runs without resources (unit tests) still works.
 */
export function tr(name: string, ...args: (string | number)[]): string {
  if (!manager) {
    return name;
  }
  try {
    return manager.getStringByNameSync(name, ...args);
  } catch (e) {
    return name;
  }
}
