import { moduleFeature } from "../../core/module-flags";
import type { ModuleDescriptor } from "../../core/module-host";
import { t } from "../../i18n";

export const office: ModuleDescriptor = {
  id: "office",
  feature: moduleFeature("office"),
  title: () => t("settings-features.module_office"),
  description: () => t("settings-features.module_office_hint"),
  filePreviews: ["office", "workbook"],
  i18nNamespaces: ["office"],
  locales: () => import("../../i18n/locales/zh-Hans/_meta.json?catalog=module-office&persona-catalog"),
  load: () => import("./OfficePreview").then((m) => ({ FilePreview: m.OfficePreview })),
};
