// The task-workspace module's static descriptor (#19908, P4-6/P4-8): registers the lazy multi-bucket
// board (`tasks.page`), detail context (`tasks.detail`), and assistant-scoped Settings tab (`task-workspace`).
// Its code and trilingual strings (`task-workspace.json`) load only when enabled and opened;
// zero chunks or module strings are fetched on startup or while disabled.
import { t } from "../../i18n";
import { moduleFeature } from "../../core/module-flags";
import type { ModuleDescriptor } from "../../core/module-host";

export const taskWorkspace: ModuleDescriptor = {
  id: "task-workspace",
  feature: moduleFeature("task-workspace"),
  title: () => t("sidebar.module_task_workspace"),
  description: () => t("sidebar.module_task_workspace_hint"),
  tasksSlots: ["tasks.page", "tasks.detail"],
  settingsTabs: [
    {
      key: "task-workspace",
      group: "assistant",
      icon: "workflow",
      label: () => t("sidebar.module_task_workspace"),
      hint: () => t("sidebar.module_task_workspace_hint"),
    },
  ],
  i18nNamespaces: ["task-workspace"],
  locales: () => import("../../i18n/locales/zh-Hans/_meta.json?catalog=module-task-workspace&persona-catalog"),
  load: () => import("./code").then((m) => m.code),
};
