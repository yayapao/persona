import share from "../src/i18n/locales/zh-Hans/public-share.json";
import disclosure from "../src/i18n/locales/zh-Hans/ui-disclosure.json";

export const PUBLIC_LANGUAGE = "zh-Hans";

type PluralBase<K extends string> = K extends `${infer Base}_other` ? Base : K;
export type PublicShareKey = `public-share.${PluralBase<keyof typeof share>}` | `ui-disclosure.${keyof typeof disclosure}`;
export type Translator = (key: PublicShareKey, vars?: Record<string, string | number>) => string;

export const t: Translator = (key, vars) => {
  const catalog: Record<string, string> = key.startsWith("ui-disclosure.") ? disclosure : share;
  const rawKey = key.slice(key.indexOf(".") + 1);
  const counted = typeof vars?.count === "number" ? catalog[`${rawKey}_other`] : undefined;
  const text = counted ?? catalog[rawKey] ?? rawKey;
  return vars ? text.replace(/\{(\w+)\}/g, (match, name: string) => (Object.hasOwn(vars, name) ? String(vars[name]) : match)) : text;
};
