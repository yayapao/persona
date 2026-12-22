import { useState } from "react";
import { ApiError, errorText } from "../../lib/api";
import { larkNodeGroups, loadThread, mergeOlder, reachMessage, type LarkNodeGroupPage, type ThreadPage } from "../../lib/connectors";
import { larkNodeStateLabel } from "../../lib/lark-node-labels";
import { t } from "../../i18n";
import { Button, Dialog, Loading } from "../../ui/atoms";
import { ChatThread } from "./ConnectorThread";

function problem(e: unknown) {
  return e instanceof ApiError && larkNodeStateLabel(e.code ?? "") || errorText(e);
}

export function LarkNodeGroupsButton({ manager }: { manager: string }) {
  const [open, setOpen] = useState(false);
  return <>
    <Button tone="secondary" size="sm" onClick={() => setOpen(true)}>{t("settings-integrations.lark_node_groups")}</Button>
    <Dialog open={open} onClose={() => setOpen(false)} width={660} title={t("settings-integrations.lark_node_groups")}>
      {open && <GroupPicker manager={manager} />}
    </Dialog>
  </>;
}

function GroupPicker({ manager }: { manager: string }) {
  const [groups, setGroups] = useState<LarkNodeGroupPage>();
  const [picked, setPicked] = useState<LarkNodeGroupPage["groups"][number]>();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");

  const list = async (before?: string) => {
    setBusy(true);
    setError("");
    try {
      const next = await larkNodeGroups(manager, before);
      setGroups((prev) => ({ ...next, groups: before ? [...(prev?.groups ?? []), ...next.groups] : next.groups }));
    } catch (e) {
      setError(problem(e));
    } finally {
      setBusy(false);
    }
  };

  if (picked) return <GroupConversation key={picked.thread} manager={manager} group={picked} onBack={() => setPicked(undefined)} />;

  return <div className="space-y-2">
    {error && <p role="alert" className="text-label text-red">{error}</p>}
    {groups && <ul className="divide-y divide-line">
      {[...new Map(groups.groups.map((group) => [group.thread, group])).values()].map((group) =>
        <li key={group.thread}>
          <button type="button" className="w-full rounded-lg px-2.5 py-2 text-left text-label hover:bg-hover" onClick={() => setPicked(group)}>
            {group.name || group.thread.split(":").at(-1)}
          </button>
        </li>)}
    </ul>}
    {groups && !groups.groups.length && !groups.before && <p className="text-label text-ink-3">{t("settings-integrations.lark_node_empty_groups")}</p>}
    {busy && <Loading />}
    <Button tone="secondary" size="sm" disabled={busy} onClick={() => void list(groups?.before)}>
      {t(groups?.before ? "settings-integrations.lark_node_more_groups" : "settings-integrations.lark_node_list_groups")}
    </Button>
  </div>;
}

function GroupConversation({ manager, group, onBack }: {
  manager: string;
  group: LarkNodeGroupPage["groups"][number];
  onBack: () => void;
}) {
  const [page, setPage] = useState<ThreadPage>();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const fetchPage = (before?: string) => loadThread("larkcli", group.thread, before, manager);

  const load = async (before?: string) => {
    setBusy(true);
    setError("");
    try {
      const next = await fetchPage(before);
      setPage((prev) => prev && before ? mergeOlder(prev, next) : next);
    } catch (e) {
      setError(problem(e));
    } finally {
      setBusy(false);
    }
  };

  const reach = async (id: string) => {
    if (!page || busy) return;
    setBusy(true);
    setError("");
    try {
      const result = await reachMessage(page, id, fetchPage);
      setPage(result.page);
      return result.found;
    } catch (e) {
      setError(problem(e));
    } finally {
      setBusy(false);
    }
  };

  return <div className="flex h-[min(58vh,38rem)] flex-col gap-2">
    <div className="flex shrink-0 items-center gap-2">
      <Button tone="secondary" size="sm" onClick={onBack}>{t("settings-integrations.lark_node_groups")}</Button>
      <h3 className="truncate text-label font-medium">{page?.chat.name || group.name}</h3>
      <Button tone="secondary" size="sm" disabled={busy} onClick={() => void load()}>{t("settings-integrations.lark_node_read_messages")}</Button>
    </div>
    {error && <p role="alert" className="text-label text-red">{error}</p>}
    {!page && busy && <Loading />}
    {page && <ChatThread id="larkcli" page={page} older={busy} readOnly onOlder={() => void load(page.before)} onReach={reach} />}
  </div>;
}
