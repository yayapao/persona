import { t } from "../i18n";

export function larkNodeStateLabel(state: string): string | undefined {
  switch (state) {
    case "ok": case "no_machine": case "no_profile": case "select_profile": case "node_offline":
    case "node_unsupported": case "not_installed": case "unsupported_version": case "not_logged_in":
    case "expired": case "missing_permission": case "no_permission": case "stale_page_token":
      return t(`settings-integrations.lark_node_${state}`);
    default:
      return undefined;
  }
}
