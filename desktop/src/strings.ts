import { join } from "node:path";
import { readFile } from "node:fs/promises";

export const DESKTOP_LOCALE = "zh-Hans";
export type DesktopStrings = Readonly<Record<string, string>>;

export async function loadStrings(directory: string): Promise<DesktopStrings> {
  return JSON.parse(await readFile(join(directory, `${DESKTOP_LOCALE}.json`), "utf8")) as DesktopStrings;
}
