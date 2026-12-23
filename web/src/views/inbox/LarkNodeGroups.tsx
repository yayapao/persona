import { useCallback, useEffect, useState } from "react";
import { ApiError, errorText } from "../../lib/api";
import { hasLarkNodeSelection, larkNodeGroups, loadThread, mergeOlder, reachMessage, type LarkNodeGroupPage, type ThreadPage } from "../../lib/connectors";
import { larkNodeStateLabel } from "../../lib/lark-node-labels";
import { ownedAssistant } from "../../lib/scoped-assistant-api";
import { useScopedAssistant } from "../../lib/useScopedAssistant";
import { t } from "../../i18n";
import { Button, Dialog, Loading } from "../../ui/atoms";
import { ChatThread } from "./ConnectorThread";

function problem(e: unknown) {
  return e instanceof ApiError && larkNodeStateLabel(e.code ?? "") || errorText(e);
}

export function LarkNodeGroupsButton({ manager, disabled }: { manager: string; disabled?: boolean }) {
  const [open, setOpen] = useState(false);
  return <>
    <Button tone="secondary" size="sm" disabled={disabled} onClick={() => setOpen(true)}>
      {t(disabled === undefined ? "settings-integrations.lark_node_groups" : "settings-integrations.lark_node_list_groups")}
    </Button>
    <Dialog open={open} onClose={() => setOpen(false)} width={660} title={t("settings-integrations.lark_node_groups")}>
      {open && <GroupPicker manager={manager} />}
    </Dialog>
  </>;
}

export function InboxLarkNodeGroups({ manager }: { manager: string }) {
  const { client, routing } = useScopedAssistant(ownedAssistant(manager), "connector", "larkcli");
  const [configured, setConfigured] = useState(false);

  useEffect(() => {
    const request = new AbortController();
    setConfigured(false);
    void hasLarkNodeSelection(client, request.signal).then(
      (selected) => { if (!request.signal.aborted) setConfigured(selected); },
      () => { if (!request.signal.aborted) setConfigured(false); },
    );
    return () => request.abort();
  }, [client, routing]);

  return configured ? <LarkNodeGroupsButton manager={manager} /> : null;
}

export function GroupPicker({ manager }: { manager: string }) {
  const [groups, setGroups] = useState<LarkNodeGroupPage>();
  const [picked, setPicked] = useState<LarkNodeGroupPage["groups"][number]>();
  const [busy, setBusy] = useState(true);
  const [error, setError] = useState("");

  const list = useCallback(async (before?: string, signal?: AbortSignal) => {
    setBusy(true);
    setError("");
    try {
      const next = await larkNodeGroups(manager, before, signal);
      if (!signal?.aborted) setGroups((prev) => ({ ...next, groups: before ? [...(prev?.groups ?? []), ...next.groups] : next.groups }));
    } catch (e) {
      if (!signal?.aborted) setError(problem(e));
    } finally {
      if (!signal?.aborted) setBusy(false);
    }
  }, [manager]);

  useEffect(() => {
    const request = new AbortController();
    void list(undefined, request.signal);
    return () => request.abort();
  }, [list]);

  if (picked) return <GroupConversation key={picked.thread} manager={manager} group={picked} onBack={() => setPicked(undefined)} />;

  return <GroupPickerResults groups={groups} busy={busy} error={error} onPick={setPicked}
    onLoad={(before) => void list(before)} />;
}

export function GroupPickerResults({ groups, busy, error, onPick, onLoad }: {
  groups?: LarkNodeGroupPage;
  busy: boolean;
  error: string;
  onPick: (group: LarkNodeGroupPage["groups"][number]) => void;
  onLoad: (before?: string) => void;
}) {
  return <div className="space-y-2" aria-busy={busy}>
    {error && <p role="alert" className="text-label text-red">{error}</p>}
    {groups && groups.groups.length > 0 && <ul className="divide-y divide-line">
      {[...new Map(groups.groups.map((group) => [group.thread, group])).values()].map((group) =>
        <li key={group.thread}>
          <button type="button" className="w-full rounded-lg px-2.5 py-2 text-left text-label hover:bg-hover" onClick={() => onPick(group)}>
            {group.name || group.thread.split(":").at(-1)}
          </button>
        </li>)}
    </ul>}
    {!busy && !error && groups && !groups.groups.length && !groups.before &&
      <p role="status" className="text-label text-ink-3">{t("settings-integrations.lark_node_empty_groups")}</p>}
    {busy && <Loading label={t("settings-integrations.lark_node_loading_groups")} />}
    {(error || groups?.before) && <Button tone="secondary" size="sm" disabled={busy} onClick={() => onLoad(error ? undefined : groups?.before)}>
      {t(!error && groups?.before ? "settings-integrations.lark_node_more_groups" : "settings-integrations.lark_node_list_groups")}
    </Button>}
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
  const fetchPage = useCallback((before?: string, signal?: AbortSignal) =>
    loadThread("larkcli", group.thread, before, manager, signal), [group.thread, manager]);

  const load = useCallback(async (before?: string, signal?: AbortSignal) => {
    setBusy(true);
    setError("");
    try {
      const next = await fetchPage(before, signal);
      if (!signal?.aborted) setPage((prev) => prev && before ? mergeOlder(prev, next) : next);
    } catch (e) {
      if (!signal?.aborted) setError(problem(e));
    } finally {
      if (!signal?.aborted) setBusy(false);
    }
  }, [fetchPage]);

  useEffect(() => {
    const request = new AbortController();
    void load(undefined, request.signal);
    return () => request.abort();
  }, [load]);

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
    {page && <ChatThread id="larkcli" page={page} older={busy} readOnly feishuGroupRead onOlder={() => void load(page.before)} onReach={reach} />}
  </div>;
}
