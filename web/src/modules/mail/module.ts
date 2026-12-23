import { moduleFeature } from "../../core/module-flags";
import type { ModuleDescriptor } from "../../core/module-host";
import { t } from "../../i18n";

export const mail: ModuleDescriptor = {
  id: "mail",
  feature: moduleFeature("mail"),
  title: () => t("settings-features.module_mail"),
  description: () => t("settings-features.module_mail_hint"),
  mailbox: true,
  i18nNamespaces: ["mail"],
  locales: () => import("../../i18n/locales/zh-Hans/_meta.json?catalog=module-mail&persona-catalog"),
  load: () => import("./mail-code").then((m) => m.code),
};
