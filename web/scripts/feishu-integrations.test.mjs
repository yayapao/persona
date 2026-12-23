import assert from "node:assert/strict";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { createServer } from "vite";

const web = fileURLToPath(new URL("../", import.meta.url));
const vite = await createServer({
  root: web,
  server: { middlewareMode: true, ws: false, watch: null },
});
after(() => vite.close());

const { initI18n } = await vite.ssrLoadModule("/src/i18n/index.ts");
await initI18n("zh-Hans");

const { buildIntegrationCatalog } = await vite.ssrLoadModule("/src/views/settings/integrations/catalog.ts");
const { capabilityCatalogItem } = await vite.ssrLoadModule("/src/views/settings/integrations/projectedCatalog.ts");
const { GroupPicker, GroupPickerResults } = await vite.ssrLoadModule("/src/views/inbox/LarkNodeGroups.tsx");

test("capability catalog uses Feishu as the localized name of the service card", () => {
  const row = capabilityCatalogItem({
    ref: { kind: "service", id: "feishu-bot", manager: "test-manager" },
    name: "Synthetic service",
    origin: "builtin_service",
    availability: { state: "available" },
    categories: ["channels", "data"],
    module_lifecycle: { module_id: "lark" },
  });
  assert.equal(row.name, "飞书");
  assert.deepEqual(row.view, { kind: "builtin", id: "feishu-bot" });
});

test("legacy catalog keeps one Feishu card with the local connector in its detail", () => {
  const catalog = buildIntegrationCatalog({
    extensions: [],
    channels: [{ id: "feishu", name: "Synthetic bot", source: "builtin" }],
    connectors: [{ id: "larkcli", name: "Synthetic local connector", status: "connected" }],
    hasMail: false, hasLark: false, hasFeishuBot: true,
  });
  assert.equal(catalog.length, 1);
  assert.equal(catalog[0].name, "飞书");
  assert.equal(catalog[0].target.id, "feishu-bot");
  assert.equal(catalog[0].target.connectorId, "larkcli");
});

const loading = "正在加载飞书群聊…";
const empty = "没有可显示的群聊。";
const failure = "Synthetic group read failure";
const renderResult = (props) => renderToStaticMarkup(createElement(GroupPickerResults, {
  busy: false, error: "", onPick() {}, onLoad() {}, ...props,
}));

test("group picker has an accessible loading state on its first render", () => {
  const html = renderToStaticMarkup(createElement(GroupPicker, { manager: "test-manager" }));
  assert.match(html, /aria-busy="true"/);
  assert.match(html, /role="status"/);
  assert.ok(html.includes(loading));
  assert.ok(!html.includes(empty));
  assert.doesNotMatch(html, /role="alert"/);
});

test("group picker distinguishes a successful list, an empty response, and a failed read", () => {
  const success = renderResult({ groups: { groups: [{ name: "Synthetic group", thread: "test-group" }] } });
  assert.match(success, /<button[^>]*>Synthetic group<\/button>/);
  assert.doesNotMatch(success, /role="alert"|aria-busy="true"/);
  assert.ok(!success.includes(loading) && !success.includes(empty));

  const emptyResult = renderResult({ groups: { groups: [] } });
  assert.match(emptyResult, /role="status"/);
  assert.ok(emptyResult.includes(empty) && !emptyResult.includes(loading));
  assert.doesNotMatch(emptyResult, /<ul|role="alert"/);

  const failed = renderResult({ groups: { groups: [] }, error: failure });
  assert.match(failed, /role="alert"/);
  assert.ok(failed.includes(failure) && !failed.includes(empty) && !failed.includes(loading));
  assert.match(failed, /<button[^>]*>加载群聊<\/button>/);
});
