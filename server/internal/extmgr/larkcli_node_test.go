package extmgr

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"
	"time"

	"github.com/nwverse/persona/server/internal/assistantwire"
	"github.com/nwverse/persona/server/internal/cliport"
	"github.com/nwverse/persona/server/internal/cliwire"
	"github.com/nwverse/persona/server/internal/connector"
	"github.com/nwverse/persona/server/internal/connectorwire"
	"github.com/nwverse/persona/server/internal/rpc"
)

type larkTestSettings struct {
	selected json.RawMessage
}

func (s *larkTestSettings) Setting(_ context.Context, key string, out any) (bool, error) {
	if key != larkNodeSetting || s.selected == nil {
		return false, nil
	}
	return true, json.Unmarshal(s.selected, out)
}
func (s *larkTestSettings) PutSetting(_ context.Context, key string, v any) (err error) {
	if key == larkNodeSetting {
		s.selected, err = json.Marshal(v)
	}
	return err
}

type larkTestPeer struct {
	nodeCaller
	call func(string, cliwire.NodeReadRequest, any) error
}

func (p larkTestPeer) Done() <-chan struct{} { return nil }

func (p larkTestPeer) Call(_ context.Context, method string, params, out any) error {
	return p.call(method, params.(cliwire.NodeReadRequest), out)
}

type larkTestLocalReader func(string, cliwire.NodeReadRequest) (any, error)

func (f larkTestLocalReader) Call(_ context.Context, method string, req cliwire.NodeReadRequest) (any, error) {
	return f(method, req)
}

func TestLarkNodeConnectorRoutes(t *testing.T) {
	if !cliport.InBuild() {
		cliport.Provide("lark", cliport.Provider{})
	}
	m := &Machine{cfg: MachineConfig{ID: "test-machine", Name: "Test"}, online: true}
	offline := &Machine{cfg: MachineConfig{ID: "offline"}}
	old := &Machine{cfg: MachineConfig{ID: "old"}, online: true, peer: larkTestPeer{call: func(method string, _ cliwire.NodeReadRequest, _ any) error {
		return &rpc.Error{Message: "unknown method " + method}
	}}}
	var calls []string
	m.peer = larkTestPeer{call: func(method string, req cliwire.NodeReadRequest, out any) error {
		calls = append(calls, method)
		switch method {
		case cliwire.NodeReadStatus:
			state := "select_profile"
			if req.Profile == "work" {
				state = "ok"
			}
			*out.(*cliwire.NodeReadState) = cliwire.NodeReadState{State: state, Profiles: []string{"work", "second"}, Version: "1.0.100"}
		case cliwire.NodeReadGroups:
			if req.Profile != "work" {
				t.Fatalf("groups targeted profile %q", req.Profile)
			}
			*out.(*cliwire.NodeReadGroupPage) = cliwire.NodeReadGroupPage{Groups: []cliwire.NodeReadGroupRow{
				{ID: "oc_alpha", Name: "Synthetic group"}, {ID: "oc_excluded", Name: "Excluded"},
			}}
		case cliwire.NodeReadThread:
			if req.ChatID != "oc_alpha" || req.Profile != "work" || req.Limit != 30 {
				t.Fatalf("unexpected read request: %+v", req)
			}
			*out.(*connectorwire.ThreadPage) = connectorwire.ThreadPage{
				Chat: connectorwire.ThreadChat{ID: req.ChatID, Kind: "group", Reply: "should_not_escape"},
				Messages: []connectorwire.ThreadMessage{{
					ID: "om_synthetic", Text: "Synthetic text", At: time.Date(2030, 1, 1, 12, 0, 0, 0, time.UTC),
					Sender: connectorwire.ThreadPerson{ID: "ou_synthetic", Name: "Synthetic Sender"},
				}},
			}
		default:
			t.Fatalf("unexpected Node method %q", method)
		}
		return nil
	}}
	h := &Manager{
		cfg:   &Config{Inbox: InboxConfig{Visibility: &assistantwire.InboxVisibilityConfig{Chats: []string{"oc_excluded"}}}},
		store: &larkTestSettings{}, connectors: connector.NewRegistry(nil),
		machines: []*Machine{m, offline, old}, byID: map[string]*Machine{m.cfg.ID: m, offline.cfg.ID: offline, old.cfg.ID: old},
	}
	// The Manager has no lark.cli configuration and no legacy connector.
	localInstalled := false
	localStatusCalls := 0
	h.larkLocalReadOnce.Do(func() {
		h.larkLocalReader = larkTestLocalReader(func(method string, req cliwire.NodeReadRequest) (any, error) {
			switch method {
			case cliwire.NodeReadStatus:
				localStatusCalls++
				if !localInstalled {
					return cliwire.NodeReadState{State: "not_installed"}, nil
				}
				state := "select_profile"
				if req.Profile == "local-user" {
					state = "ok"
				} else if req.Profile != "" {
					state = "no_profile"
				}
				return cliwire.NodeReadState{State: state, Profiles: []string{"local-user"}}, nil
			case cliwire.NodeReadGroups:
				if req.Profile != "local-user" {
					t.Fatalf("local groups used profile %q", req.Profile)
				}
				return cliwire.NodeReadGroupPage{Groups: []cliwire.NodeReadGroupRow{{ID: "oc_local", Name: "Local group"}}}, nil
			case cliwire.NodeReadThread:
				if req.Profile != "local-user" || req.ChatID != "oc_local" {
					t.Fatalf("unexpected local thread request: %+v", req)
				}
				return connectorwire.ThreadPage{Chat: connectorwire.ThreadChat{ID: req.ChatID, Kind: "group"},
					Messages: []connectorwire.ThreadMessage{{ID: "om_local", Text: "Local synthetic text"}}}, nil
			default:
				t.Fatalf("unexpected local read method %q", method)
				return nil, nil
			}
		})
	})
	mux := http.NewServeMux()
	h.connectorRoutes(mux)
	const machinePath = "/api/v1/connectors/larkcli/machine"
	const groupsPath = "/api/v1/connectors/larkcli/groups"
	request := func(method, path, body string, status int) string {
		t.Helper()
		r := httptest.NewRequest(method, path, strings.NewReader(body))
		rr := httptest.NewRecorder()
		mux.ServeHTTP(rr, r)
		if rr.Code != status {
			t.Fatalf("%s %s got %d, expected %d (%s)", method, path, rr.Code, status, rr.Body.String())
		}
		return rr.Body.String()
	}
	expect := func(body, s string) {
		t.Helper()
		if !strings.Contains(body, s) {
			t.Fatalf("expected %s in %s", s, body)
		}
	}
	const selectionPath = machinePath + "?selection_only=1"
	expect(request("GET", selectionPath, "", 200), `"selection":{"machine":"","profile":""}`)
	if localStatusCalls != 0 {
		t.Fatal("Inbox selection lookup ran a local CLI probe")
	}
	expect(request("GET", machinePath, "", 200), `"state":"not_installed"`)
	expect(request("GET", groupsPath, "", 404), `"code":"no_machine"`)
	expect(request("GET", machinePath+"?machine=old", "", 200), `"state":"node_unsupported"`)
	expect(request("GET", machinePath+"?machine=offline", "", 200), `"state":"node_offline"`)
	expect(request("GET", machinePath+"?machine=missing", "", 200), `"state":"no_machine"`)
	request("PUT", machinePath, `{"machine":"test-machine","profile":"--bot"}`, 400)
	request("PUT", machinePath, `{"machine":"test-machine","profile":"work","argv":["send"]}`, 400)
	request("PUT", machinePath, `{"machine":"test-machine","profile":"work"}`, 200)
	beforeSelection := len(calls)
	expect(request("GET", selectionPath, "", 200), `"selection":{"machine":"test-machine","profile":"work"}`)
	if len(calls) != beforeSelection {
		t.Fatal("Inbox selection lookup ran a remote CLI probe")
	}
	expect(request("GET", machinePath, "", 200), `"selection":{"machine":"test-machine","profile":"work"}`)
	var groups struct {
		Groups []struct {
			Thread string `json:"thread"`
		} `json:"groups"`
	}
	if err := json.Unmarshal([]byte(request("GET", groupsPath, "", 200)), &groups); err != nil || len(groups.Groups) != 1 {
		t.Fatalf("excluded group or invalid result: %+v, %v", groups, err)
	}
	thread := groups.Groups[0].Thread
	const threadPath = "/api/v1/connectors/larkcli/thread?thread="
	page := request("GET", threadPath+url.QueryEscape(thread), "", 200)
	expect(page, `"text":"Synthetic text"`)
	expect(page, `"at":"2030-01-01T12:00:00Z"`)
	expect(page, `"sender":{"id":"ou_synthetic","name":"Synthetic Sender"}`)
	if strings.Contains(page, "should_not_escape") {
		t.Fatal("read-only thread exposed a reply action")
	}
	request("GET", threadPath+url.QueryEscape(thread)+"&limit=51", "", 400)
	request("GET", threadPath+url.QueryEscape(strings.Replace(thread, "oc_alpha", "oc_excluded", 1)), "", 403)
	request("PUT", machinePath, `{"machine":"test-machine","profile":"second"}`, 200)
	request("GET", threadPath+url.QueryEscape(thread), "", 403)
	request("PUT", machinePath, `{"machine":"","profile":""}`, 200)
	expect(request("GET", machinePath, "", 200), `"state":"not_installed"`)
	localInstalled = true
	expect(request("GET", machinePath, "", 200), `"state":"select_profile"`)
	expect(request("GET", groupsPath, "", 404), `"code":"no_machine"`)
	request("PUT", machinePath, `{"machine":"","profile":"unknown"}`, 409)
	expect(request("PUT", machinePath, `{"machine":"","profile":"local-user"}`, 200), `"state":"ok"`)
	expect(request("GET", machinePath, "", 200), `"selection":{"machine":"","profile":"local-user"}`)
	request("GET", threadPath+url.QueryEscape(thread), "", 403)
	expect(request("GET", groupsPath, "", 200), `"name":"Local group"`)
	localThread := larkNodeThreadPrefix(cliwire.NodeReadSelection{Profile: "local-user"}) + "oc_local"
	expect(request("GET", threadPath+url.QueryEscape(localThread), "", 200), "Local synthetic text")
	request("PUT", machinePath, `{"machine":"","profile":""}`, 200)
	request("GET", groupsPath, "", 404)
	if h.cfg.Lark.CLI != nil || h.connectors.Get(cliwire.ConnectorID) != nil {
		t.Fatal("on-demand browsing activated the legacy connector")
	}
	r := httptest.NewRequest("GET", groupsPath, nil)
	rr := httptest.NewRecorder()
	mux.ServeHTTP(rr, r.WithContext(withPrincipal(r.Context(), principal{Role: roleFull, Extension: "synthetic-extension"})))
	if rr.Code != 403 || len(calls) != 5 {
		t.Fatalf("unexpected extension access or extra Node calls: %d, %v", rr.Code, calls)
	}
}
