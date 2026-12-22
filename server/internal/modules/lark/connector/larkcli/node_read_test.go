//go:build !windows

package larkcli

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/nwverse/persona/server/internal/cliwire"
	"github.com/nwverse/persona/server/internal/connectorwire"
	"github.com/nwverse/persona/server/internal/rpc"
)

// The fake only accepts the exact commands used by the two read paths.
const fakeNodeCLI = `#!/bin/sh
case "$*" in
  "--version"|"--profile work --version"|"--profile second --version"|"--profile absent --version")
    printf 'lark-cli version %s\n' "${FAKE_VERSION:-1.0.100}" ;;
  "profile list")
    printf '%s\n' '[{"name":"work","appId":"synthetic-app","token":"synthetic-private-field"},{"name":"second"}]' ;;
  "--profile work auth status --json"|"--profile second auth status --json")
    printf '{"identities":{"user":{"status":"%s","openId":"ou_synthetic","scope":"%s"}}}\n' "${FAKE_LOGIN:-ready}" "${FAKE_SCOPE:-im:chat:read im:message:readonly im:message.group_msg:get_as_user}" ;;
  "--profile work im +chat-list --types group --sort active_time --page-size 50 --as user --format json")
    printf '%s\n' '{"data":{"chats":[{"chat_id":"oc_alpha","chat_mode":"group","name":"Alpha","description":"synthetic-private-field"},{"chat_id":"oc_dm","chat_mode":"p2p"},{"chat_id":"oc_unknown"}]}}' ;;
  "--profile work im +chat-list --types p2p,group --sort active_time --page-size 30 --as user --format json")
    printf '%s\n' '{"data":{"chats":[{"chat_id":"oc_dm","chat_mode":"p2p","name":"Legacy"}]}}' ;;
  "--profile work im chats get --chat-id oc_dm --as user --format json")
    printf '%s\n' '{"data":{"chat_mode":"p2p"}}' ;;
  "--profile work im chats get --chat-id oc_alpha --as user --format json")
    printf '%s\n' '{"data":{"chat_mode":"group","name":"Alpha"}}' ;;
  "--profile work im +chat-messages-list --chat-id oc_alpha --order desc --page-size 2 --no-reactions --as user --format json")
    printf '%s\n' '{"data":{"messages":[{"message_id":"om_legacy","content":"Legacy body"}],"has_more":true,"page_token":"legacy_cursor"}}' ;;
  '--profile work api GET /open-apis/im/v1/messages --params {"container_id":"oc_alpha","container_id_type":"chat","page_size":2,"sort_type":"ByCreateTimeDesc","with_sender_name":"true"} --as user --format json')
    case "$FAKE_MESSAGE" in
      wrong_chat)
        printf '%s\n' '{"data":{"items":[{"chat_id":"oc_other","message_id":"om_wrong","body":{"content":"cross-chat body"}}]}}' ;;
      forbidden)
        printf '%s\n' '{"ok":false,"error":{"type":"permission","missing_scopes":["im:message.group_msg:get_as_user","synthetic-private-field"]}}' >&2
        exit 1 ;;
      *)
        printf '%s\n' '{"data":{"items":[{"chat_id":"oc_alpha","message_id":"om_2","msg_type":"text","sender":{"id":"ou_synthetic"},"body":{"content":"{\"text\":\"Newer\"}"}},{"chat_id":"oc_alpha","message_id":"om_1","msg_type":"image","body":{"content":"synthetic-private-field"}}],"has_more":true,"page_token":"synthetic-provider-cursor"}}' ;;
    esac ;;
  '--profile work api GET /open-apis/im/v1/messages --params {"container_id":"oc_alpha","container_id_type":"chat","page_size":2,"page_token":"synthetic-provider-cursor","sort_type":"ByCreateTimeDesc","with_sender_name":"true"} --as user --format json')
    printf '%s\n' '{"data":{"items":[{"chat_id":"oc_alpha","message_id":"om_0","msg_type":"text","body":{"content":"{\"text\":\"Older\"}"}}]}}' ;;
  *) exit 27 ;;
esac
`

func makeFakeNodeCLI(t *testing.T) string {
	t.Helper()
	dir := t.TempDir()
	bin := filepath.Join(dir, "lark-cli")
	if err := os.WriteFile(bin, []byte(fakeNodeCLI), 0700); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", dir)
	t.Setenv("SHELL", "/bin/false")
	return bin
}

func errorCode(err error) string {
	var e *rpc.Error
	if errors.As(err, &e) {
		return e.Code
	}
	return ""
}

func TestNodeGroupReads(t *testing.T) {
	makeFakeNodeCLI(t)
	n := &NodeReader{}
	call := func(method string, req cliwire.NodeReadRequest) any {
		t.Helper()
		out, err := n.Call(t.Context(), method, req)
		if err != nil {
			t.Fatal(err)
		}
		raw, _ := json.Marshal(out)
		if strings.Contains(string(raw), "synthetic-private-field") || strings.Contains(string(raw), "synthetic-provider-cursor") {
			t.Fatal("CLI-only data crossed the Node boundary")
		}
		return out
	}
	req := cliwire.NodeReadRequest{Profile: "work"}
	status := call(cliwire.NodeReadStatus, req).(cliwire.NodeReadState)
	if status.State != "ok" || status.Version != "1.0.100" || len(status.Profiles) != 2 {
		t.Fatalf("unexpected status: %+v", status)
	}
	groups := call(cliwire.NodeReadGroups, req).(cliwire.NodeReadGroupPage)
	if len(groups.Groups) != 1 || groups.Groups[0].ID != "oc_alpha" {
		t.Fatalf("unexpected group list: %+v", groups)
	}
	req.ChatID = "oc_alpha"
	if got := call(cliwire.NodeReadGroup, req).(cliwire.NodeReadGroupRow); got.Name != "Alpha" {
		t.Fatalf("unexpected group: %+v", got)
	}
	req.Limit = 2
	page := call(cliwire.NodeReadThread, req).(connectorwire.ThreadPage)
	if page.Before == "" || page.Chat.Kind != "group" || page.Chat.Reply != "" || len(page.Messages) != 2 ||
		page.Messages[0].ID != "om_1" || page.Messages[0].Text != "" || len(page.Messages[0].Media) != 0 ||
		!page.Messages[1].Mine || page.Messages[1].Text != "Newer" {
		t.Fatalf("unexpected first page: %+v", page)
	}
	req.Before = page.Before
	older := call(cliwire.NodeReadThread, req).(connectorwire.ThreadPage)
	if older.Before != "" || len(older.Messages) != 1 || older.Messages[0].Text != "Older" {
		t.Fatalf("unexpected older page: %+v", older)
	}
	for _, other := range []cliwire.NodeReadRequest{
		{Profile: "work", ChatID: "oc_other", Limit: 2, Before: page.Before},
		{Profile: "second", ChatID: "oc_alpha", Limit: 2, Before: page.Before},
	} {
		if _, err := n.Call(t.Context(), cliwire.NodeReadThread, other); errorCode(err) != "stale_page_token" {
			t.Fatalf("cursor reused across a chat or profile: %v", err)
		}
	}
	req.ChatID, req.Before = "oc_dm", ""
	if _, err := n.Call(t.Context(), cliwire.NodeReadThread, req); errorCode(err) != "no_permission" {
		t.Fatalf("direct chat must be rejected before reading messages: %v", err)
	}
	req.ChatID = "oc_alpha"
	t.Setenv("FAKE_MESSAGE", "wrong_chat")
	if out, err := n.Call(t.Context(), cliwire.NodeReadThread, req); out != nil || err == nil {
		t.Fatal("message page with another chat was returned")
	}
	t.Setenv("FAKE_MESSAGE", "forbidden")
	if _, err := n.Call(t.Context(), cliwire.NodeReadThread, req); errorCode(err) != "missing_permission" ||
		strings.Contains(err.Error(), "synthetic-private-field") {
		t.Fatalf("unexpected permission error: %v", err)
	}
}

func TestNodeGroupStatusFailures(t *testing.T) {
	makeFakeNodeCLI(t)
	for _, tc := range []struct {
		name, profile, env, value, state string
	}{
		{"no selection", "", "", "", "select_profile"},
		{"missing profile", "absent", "", "", "no_profile"},
		{"unsigned", "work", "FAKE_LOGIN", "not_logged_in", "not_logged_in"},
		{"expired", "work", "FAKE_LOGIN", "expired", "expired"},
		{"scope", "work", "FAKE_SCOPE", "im:chat:read", "missing_permission"},
		{"old CLI", "work", "FAKE_VERSION", "1.0.40", "unsupported_version"},
		{"missing CLI", "work", "PATH", "", "not_installed"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if tc.env != "" {
				t.Setenv(tc.env, tc.value)
			}
			var n NodeReader
			got, err := n.Call(t.Context(), cliwire.NodeReadStatus, cliwire.NodeReadRequest{Profile: tc.profile})
			if err != nil || got.(cliwire.NodeReadState).State != tc.state {
				t.Fatalf("wanted %s, got %+v, %v", tc.state, got, err)
			}
		})
	}
}

func TestNodeReadDoesNotChangeLocalConnector(t *testing.T) {
	bin := makeFakeNodeCLI(t)
	c := New(cliwire.Config{Bin: bin, Profile: "work"})
	chats, err := c.Call(t.Context(), "larkcli_chats", []byte(`{"limit":30}`))
	if err != nil || !strings.Contains(chats, "oc_dm") {
		t.Fatalf("legacy p2p listing changed: %v", err)
	}
	page, err := c.Thread(t.Context(), "larkcli:chat:oc_alpha", "", 2)
	if err != nil || page.Before != "legacy_cursor" || page.Chat.Kind != "group" ||
		len(page.Messages) != 1 || page.Messages[0].Text != "Legacy body" {
		t.Fatalf("legacy thread projection changed: %+v %v", page, err)
	}
}
