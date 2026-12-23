//go:build !windows

package larkcli

import (
	_ "embed"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/nwverse/persona/server/internal/cliwire"
	"github.com/nwverse/persona/server/internal/connectorwire"
	"github.com/nwverse/persona/server/internal/rpc"
)

// The fake only accepts the exact commands used by the two read paths.
//
//go:embed testdata/lark-cli-node.sh
var fakeNodeCLI []byte

func makeFakeNodeCLI(t *testing.T) string {
	t.Helper()
	dir := t.TempDir()
	bin := filepath.Join(dir, "lark-cli")
	if err := os.WriteFile(bin, fakeNodeCLI, 0700); err != nil {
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
	if status.State != "ok" || status.Version != "1.0.101" || len(status.Profiles) != 2 {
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
		page.Messages[0].Sender.ID != "ou_example_peer" || page.Messages[0].Sender.Name != "" ||
		!page.Messages[0].At.Equal(time.UnixMilli(1893499140000)) ||
		!page.Messages[1].Mine || page.Messages[1].Sender.Name != "Synthetic Sender" ||
		page.Messages[1].Text != "Example title\nFirst line linked label\nSecond line" ||
		page.Messages[1].Format != "" || !page.Messages[1].At.Equal(time.UnixMilli(1893499200123)) {
		t.Fatalf("unexpected first page: %+v", page)
	}
	req.Before = page.Before
	older := call(cliwire.NodeReadThread, req).(connectorwire.ThreadPage)
	if older.Before != "" || len(older.Messages) != 1 || older.Messages[0].Text != "Older" ||
		older.Messages[0].Sender.Name != "Example Peer" || !older.Messages[0].At.Equal(time.UnixMilli(1893499080000)) {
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

func TestNodeGroupCardAndSystemMessages(t *testing.T) {
	makeFakeNodeCLI(t)
	var reader NodeReader
	out, err := reader.Call(t.Context(), cliwire.NodeReadThread, cliwire.NodeReadRequest{
		Profile: "work", ChatID: "oc_alpha", Limit: 4,
	})
	if err != nil {
		t.Fatal(err)
	}
	page := out.(connectorwire.ThreadPage)
	want := []struct{ id, text, sender string }{
		{"om_attachment", "", "ou_example_peer"},
		{"om_group_event", "The group name changed from [group name unavailable] to [group name unavailable].", ""},
		{"om_event", "Example inviter invited Example member.", ""},
		{"om_card", "Example card", "ou_example_peer"},
	}
	if page.Chat.Reply != "" || len(page.Messages) != len(want) {
		t.Fatalf("unexpected page: %+v", page)
	}
	for i, message := range page.Messages {
		if expected := want[i]; message.ID != expected.id || message.Text != expected.text ||
			message.Sender.ID != expected.sender || message.Sender.Name != "" || message.Format != "" || len(message.Media) != 0 {
			t.Fatalf("unexpected message %d: %+v", i, message)
		}
	}
	if !page.Messages[3].At.Equal(time.UnixMilli(1893499200123)) {
		t.Fatal("card timestamp did not survive the Node projection")
	}
	raw, err := json.Marshal(page)
	if err != nil || strings.Contains(string(raw), "synthetic-private-field") {
		t.Fatal("CLI-only data crossed the Node boundary")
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
	if err != nil || page.Before != "legacy_cursor" || page.Chat.Kind != "group" || len(page.Messages) != 2 {
		t.Fatalf("unexpected shortcut page: %+v %v", page, err)
	}
	for i, want := range []struct {
		id, text, format, senderID, name string
		minute                           int
	}{
		{"om_shortcut_text", "Example text", "", "ou_example_unnamed", "", 0},
		{"om_shortcut_post", "Example title\nFirst paragraph\nSecond paragraph", "markdown", "ou_example_named", "Example Peer", 1},
	} {
		got := page.Messages[i]
		at := time.Date(2030, time.January, 1, 12, want.minute, 0, 0, cliLocation())
		if got.ID != want.id || got.Text != want.text || got.Format != want.format || !got.At.Equal(at) ||
			got.Sender.ID != want.senderID || got.Sender.Name != want.name {
			t.Fatalf("unexpected shortcut message %d: %+v", i, got)
		}
	}
}
