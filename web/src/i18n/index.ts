// The Simplified Chinese client catalog is split into startup, early and rest tiers.
// The admin page and feature modules load their own namespaces.
export type Lang = string;
export const SOURCE_LANG: Lang = "zh-Hans";

type Catalog = Record<string, string>;

let catalog: Catalog = {};
/** Counts initI18n calls: the language and catalogs are the last call's, not those of whichever load finishes last. */
let initCalls = 0;
/** Bumped whenever entries merge, so components already mounted can redraw instead of keeping a key read early. */
let catalogVersion = 0;
const catalogListeners = new Set<() => void>();
let catalogNotifyQueued = false;

export function subscribeCatalogs(listener: () => void): () => void {
  catalogListeners.add(listener);
  return () => catalogListeners.delete(listener);
}

export function catalogSnapshot(): number {
  return catalogVersion;
}

function notifyCatalogs() {
  if (catalogNotifyQueued) return;
  catalogNotifyQueued = true;
  queueMicrotask(() => {
    catalogNotifyQueued = false;
    for (const listener of catalogListeners) listener();
  });
}

export interface CatalogModule {
  default: Catalog;
}

export type CatalogLoader = () => Promise<CatalogModule>;

const loadStartupCatalog = () => import("./locales/zh-Hans/_meta.json?catalog=client-startup&persona-catalog");
const loadEarlyCatalog = () => import("./locales/zh-Hans/_meta.json?catalog=client-early&persona-catalog");
const loadRestCatalog = () => import("./locales/zh-Hans/_meta.json?catalog=client-rest&persona-catalog");

type DeferredCatalogs = {
  call: number;
  gate?: Promise<void>;
  early?: Promise<void>;
  earlyIn?: boolean;
  rest?: Promise<void>;
};
let pending: DeferredCatalogs | undefined;

/** Load the complete client catalog and any page-specific namespaces. */
export function initI18n(...extra: CatalogLoader[]): Promise<Lang> {
  return load([loadStartupCatalog, loadEarlyCatalog, loadRestCatalog, ...extra]);
}

/** Load startup strings before rendering and defer the later catalog tiers. */
export function startI18n(deferRest?: () => Promise<void> | undefined): Promise<Lang> {
  return load([loadStartupCatalog], { deferRest });
}

async function load(parts: CatalogLoader[], start?: { deferRest?: () => Promise<void> | undefined }): Promise<Lang> {
  const call = ++initCalls;
  const modules = await Promise.all(parts.map((loadPart) => loadPart()));
  if (call !== initCalls) return SOURCE_LANG;
  catalog = {};
  for (const module of modules) merge(module);
  pending = start && { call, gate: start.deferRest?.() };
  if (typeof document !== "undefined") document.documentElement.lang = SOURCE_LANG;
  if (pending) void i18nRest()?.catch(() => {});
  return SOURCE_LANG;
}

function merge(module: CatalogModule) {
  Object.assign(catalog, module.default);
  catalogVersion++;
  notifyCatalogs();
}

function loadEarly(parts: DeferredCatalogs): Promise<void> | undefined {
  if (parts.earlyIn) return undefined;
  return (parts.early ??= loadEarlyCatalog().then((module) => {
    if (parts.call !== initCalls) return;
    merge(module);
    parts.earlyIn = true;
  }).catch((error: unknown) => {
    parts.early = undefined;
    throw error;
  }));
}

/** On the main conversation only, the checked-in early entries can run while the rest is still out. */
export function i18nEarly(): Promise<void> | undefined {
  return pending?.gate ? loadEarly(pending) : i18nRest();
}

/** Resolves when the whole client catalog is in, or returns undefined if it already is. */
export function i18nRest(): Promise<void> | undefined {
  const parts = pending;
  if (!parts || parts.rest) return parts?.rest;
  return (parts.rest = Promise.all([
    loadEarly(parts),
    parts.gate ? parts.gate.then(() => parts.call === initCalls ? loadRestCatalog() : undefined) : loadRestCatalog(),
  ]).then(([, module]) => {
    if (parts.call !== initCalls || !module) return;
    merge(module);
    pending = undefined;
  }).catch((error: unknown) => {
    parts.rest = undefined;
    throw error;
  }));
}

/** Load a feature module's strings before rendering it. */
export async function addCatalogs(load: CatalogLoader): Promise<void> {
  const call = initCalls;
  const module = await load();
  if (call === initCalls) merge(module);
}

// The names holdLazyImports calls: the chunks it rewrites cannot import this module.
Object.assign(globalThis, { __personaI18nEarly: i18nEarly, __personaI18nRest: i18nRest });

export function currentLanguage(): Lang {
  return SOURCE_LANG;
}

export function formatLocale(): string {
  return SOURCE_LANG;
}

export type Vars = Record<string, string | number>;

const pluralRules = new Intl.PluralRules(SOURCE_LANG);

function lookup(key: string, vars?: Vars): string | undefined {
  if (vars && typeof vars.count === "number") {
    const text = catalog[`${key}_${pluralRules.select(vars.count)}`] ?? catalog[`${key}_other`];
    if (text !== undefined) return text;
  }
  return catalog[key];
}

/** Fills `{name}` placeholders; a missing value leaves the placeholder visible so the gap is obvious. A value that ends a
 *  sentence, filled in right before the text's own punctuation ("（{reason}），", "{error}。"), loses its full stop, so
 *  the text never reads "。），" or "。。" (#6822). The hub's fill does the same (server/internal/i18n/i18n.go). */
export function interpolate(text: string, vars?: Vars): string {
  if (!vars) return text;
  return text.replace(/\{(\w+)\}/g, (m, name: string, at: number) => {
    if (!(name in vars)) return m;
    const value = String(vars[name]);
    return MARK_AFTER.has(text.charAt(at + m.length)) ? withoutFullStop(value) : value;
  });
}

/** Punctuation that, right after a placeholder, makes the value's own full stop a second one. */
const MARK_AFTER = new Set(["）", ")", "，", ",", "。", "．", ".", "：", ":", "；", ";", "、"]);
const FULL_STOPS = "。．.";

/** value without the full stop it ends with (and space after it); an ellipsis ("...", "。。") keeps its dots. */
function withoutFullStop(value: string): string {
  const v = value.trimEnd();
  const last = v.charAt(v.length - 1);
  if (!last || !FULL_STOPS.includes(last) || (v.length > 1 && FULL_STOPS.includes(v.charAt(v.length - 2)))) return value;
  return v.slice(0, -1);
}

/**
 * The text of `key` (`<namespace>.<name>`) in the page's language. A numeric `count` picks `<key>_one` / `<key>_other`
 * by the language's plural rules when those exist. An unknown key comes back as itself (the catalog test catches it).
 */
export function t(key: string, vars?: Vars): string {
  const text = lookup(key, vars);
  return text === undefined ? missing(key) : interpolate(text, vars);
}

/** An unknown key's text: the key. Under test, a key asked for before the rest is in throws instead: in the build,
 *  its module would have run ahead of the wait for it (startI18n), or the startup part would lack it. */
function missing(key: string): string {
  if (import.meta.env.MODE === "test" && pending) {
    throw new Error(`"${key}" was read before the rest of the catalog was in: check src/i18n/startup-namespaces.json and early-namespaces.json`);
  }
  return key;
}

/** Whether the page's catalog has `key` (plural forms count). For text that is optional per language. */
export function hasKey(key: string): boolean {
  const has = key in catalog || `${key}_other` in catalog;
  if (!has) missing(key);
  return has;
}

// Formatting: always Intl with formatLocale(), never hand-built month / day strings.

// Building an Intl formatter costs tens of microseconds and list rows format on every push, so each (kind, locale,
// options) builds one and keeps it. The options are a few literals per call site; the cap only guards against a caller
// passing ever-new values.
const formatters = new Map<string, unknown>();
const MAX_FORMATTERS = 256;

function formatter<T>(kind: string, opts: object | undefined, make: (locale: string) => T, zone = ""): T {
  const loc = formatLocale();
  const key = `${kind}\u0000${loc}\u0000${zone}\u0000${JSON.stringify(opts ?? {})}`;
  let f = formatters.get(key) as T | undefined;
  if (!f) {
    if (formatters.size >= MAX_FORMATTERS) formatters.clear();
    f = make(loc);
    formatters.set(key, f);
  }
  return f;
}

export function formatNumber(n: number, opts?: Intl.NumberFormatOptions): string {
  return formatter("number", opts, (loc) => new Intl.NumberFormat(loc, opts)).format(n);
}

export function formatDate(d: Date | number | string, opts: Intl.DateTimeFormatOptions = { dateStyle: "medium" }): string {
  const date = d instanceof Date ? d : new Date(d);
  if (Number.isNaN(date.getTime())) return "";
  return formatter("date", opts, (loc) => new Intl.DateTimeFormat(loc, opts), opts.timeZone ? "" : systemZone(date)).format(date);
}

// A DateTimeFormat built without timeZone fixes the system zone at construction, so a tab left open across a zone
// change (travel, a device setting) would keep printing the old wall clock. The zone name itself is only reachable by
// building a formatter, so the key uses the offsets that decide the output instead: this year's January and July
// offsets tell zones (and their DST) apart, and the date's own offset covers the instant being formatted.
function systemZone(date: Date): string {
  const year = new Date().getFullYear();
  return `${new Date(year, 0, 1).getTimezoneOffset()},${new Date(year, 6, 1).getTimezoneOffset()},${date.getTimezoneOffset()}`;
}

export function formatRelative(value: number, unit: Intl.RelativeTimeFormatUnit, opts: Intl.RelativeTimeFormatOptions = { numeric: "auto" }): string {
  return formatter("relative", opts, (loc) => new Intl.RelativeTimeFormat(loc, opts)).format(value, unit);
}

/** A list joined the way the language does it: Chinese with an ideographic comma and "and", "A, B, and C", Japanese with ideographic commas only. */
export function formatList(items: string[], opts: Intl.ListFormatOptions = { type: "conjunction" }): string {
  return formatter("list", opts, (loc) => new Intl.ListFormat(loc, opts)).format(items);
}
