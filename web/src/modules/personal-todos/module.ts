import { t } from "../../i18n";
import { moduleFeature } from "../../core/module-flags";
import type { ModuleDescriptor } from "../../core/module-host";

export const personalTodos: ModuleDescriptor = {
  id: "personal-todos",
  feature: moduleFeature("personal-todos"),
  title: () => t("sidebar.nav_personal_todos"),
  description: () => t("sidebar.nav_personal_todos_hint"),
  routes: [{ base: "personal-todos", managerScoped: true, title: () => t("sidebar.nav_personal_todos") }],
  navItems: [{ key: "personal-todos", path: "/personal-todos", icon: "checklist", label: () => t("sidebar.nav_personal_todos"), color: "teal", after: "todos" }],
  i18nNamespaces: ["personal-todos"],
  locales: () => import("../../i18n/locales/zh-Hans/_meta.json?catalog=module-personal-todos&persona-catalog"),
  load: () => import("./PersonalTodosPage").then((m) => ({ Page: m.PersonalTodosPage })),
};
