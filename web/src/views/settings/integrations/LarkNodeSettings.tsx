import { useEffect, useState } from "react";
import { t } from "../../../i18n";
import { ApiError, errorText } from "../../../lib/api";
import { larkNodeStatus, setLarkNode, type LarkNodeSelection, type LarkNodeView } from "../../../lib/connectors";
import { larkNodeStateLabel } from "../../../lib/lark-node-labels";
import type { ScopedAssistantClient } from "../../../lib/scoped-assistant-api";
import { Button } from "../../../ui/atoms";
import { LarkNodeGroupsButton } from "../../inbox/LarkNodeGroups";
import { Group, Row, SettingsHint } from "../SettingsParts";

const local: LarkNodeSelection = { machine: "", profile: "" };

export function LarkNodeSettings({ client }: { client: ScopedAssistantClient }) {
  const [view, setView] = useState<LarkNodeView>();
  const [draft, setDraft] = useState<LarkNodeSelection>();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const selection = draft ?? view?.selection ?? local;
  const machine = selection.machine;
  const profile = selection.profile;

  useEffect(() => {
    let live = true;
    larkNodeStatus(client).then(
      (v) => { if (live) setView(v); },
      (e) => { if (live && !(e instanceof ApiError && e.status === 404)) setError(errorText(e)); },
    );
    return () => { live = false; };
  }, [client]);

  const update = async (next: LarkNodeSelection, save = false) => {
    setDraft(next);
    setBusy(true);
    setError("");
    try {
      const result = await (save ? setLarkNode(client, next) : larkNodeStatus(client, next));
      setView(result);
      if (save) setDraft(undefined);
    } catch (e) {
      setView((v) => v && { ...v, profiles: [], state: "", version: undefined, missing: undefined });
      setError(e instanceof ApiError && larkNodeStateLabel(e.code ?? "") || errorText(e));
    } finally {
      setBusy(false);
    }
  };

  if (!view && !error) return null;
  const state = larkNodeStateLabel(view?.state ?? "") ?? (view?.state && view.state !== "local" ? t("settings-integrations.lark_node_unavailable") : "");
  const changed = machine !== view?.selection.machine || profile !== view?.selection.profile;
  const selectClass = "max-w-full rounded-lg border border-line bg-surface px-2.5 py-1.5 text-label text-ink";

  return <Group title={t("settings-integrations.lark_node_title")} footer={t("settings-integrations.lark_node_footer")}>
    <Row label={t("settings-integrations.lark_node_machine")}>
      <select className={selectClass} aria-label={t("settings-integrations.lark_node_machine")} value={machine} disabled={busy || !view}
        onChange={(e) => void update({ machine: e.target.value, profile: "" })}>
        <option value="">{t("settings-integrations.lark_node_local")}</option>
        {machine && !view?.machines.some((m) => m.id === machine) && <option value={machine}>{machine}</option>}
        {view?.machines.map((m) => <option key={m.id} value={m.id}>{m.name || m.id}{!m.online ? ` · ${t("settings-integrations.lark_node_node_offline")}` : ""}</option>)}
      </select>
    </Row>
    <Row label={t("settings-integrations.lark_node_profile")}>
      <select className={selectClass} aria-label={t("settings-integrations.lark_node_profile")} value={profile} disabled={busy || !view?.profiles?.length}
        onChange={(e) => void update({ machine, profile: e.target.value })}>
        <option value="">{t("settings-integrations.lark_node_select_profile")}</option>
        {profile && !view?.profiles?.includes(profile) && <option value={profile}>{profile}</option>}
        {view?.profiles?.map((name) => <option key={name} value={name}>{name}</option>)}
      </select>
    </Row>
    {!busy && (state || error) && <SettingsHint alert={Boolean(error || (view?.state !== "ok" && view?.state !== "select_profile"))}>
      {error || [state, view?.version && `lark-cli ${view.version}`, view?.missing?.join(", ")].filter(Boolean).join(" · ")}
    </SettingsHint>}
    <Row label={t("settings-integrations.lark_node_selection")}>
      <div className="flex gap-2">
        <Button tone="secondary" size="sm" disabled={busy} onClick={() => void update(selection)}>{t("settings-integrations.lark_node_check")}</Button>
        <Button tone="secondary" size="sm" disabled={busy || !changed || (profile ? !view?.profiles?.includes(profile) : Boolean(machine))}
          onClick={() => void update(selection, true)}>{t("settings-integrations.lark_node_save")}</Button>
      </div>
    </Row>
    <Row label={t("settings-integrations.lark_node_groups")}>
      <LarkNodeGroupsButton manager={client.managerId} disabled={busy || changed || !profile || view?.state !== "ok"} />
    </Row>
  </Group>;
}
