package extmgr

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/nwverse/persona/server/internal/apierr"
	"github.com/nwverse/persona/server/internal/cliport"
	"github.com/nwverse/persona/server/internal/cliwire"
	"github.com/nwverse/persona/server/internal/connector"
	"github.com/nwverse/persona/server/internal/connectorwire"
	"github.com/nwverse/persona/server/internal/rpc"
)

const larkNodeSetting = "larkcli_node_read"

type larkNodeMachine struct {
	ID     string `json:"id"`
	Name   string `json:"name"`
	Online bool   `json:"online"`
}

type larkNodeView struct {
	Selection cliwire.NodeReadSelection `json:"selection"`
	Machines  []larkNodeMachine         `json:"machines"`
	cliwire.NodeReadState
}

func (h *Manager) larkNodeSelection(ctx context.Context) (cliwire.NodeReadSelection, error) {
	var selected cliwire.NodeReadSelection
	if h.store == nil {
		return selected, nil
	}
	_, err := h.store.Setting(ctx, larkNodeSetting, &selected)
	return selected, err
}

func larkNodeAllowed(w http.ResponseWriter, r *http.Request) bool {
	p := principalOf(r.Context())
	if p.Role != roleFull || p.Paired || p.Extension != "" {
		writeErr(w, http.StatusForbidden, errors.New("Feishu Node reads require a signed-in Persona app"))
		return false
	}
	w.Header().Set("Cache-Control", "no-store")
	return true
}

func larkNodeCall(ctx context.Context, m *Machine, method string, params cliwire.NodeReadRequest, out any) error {
	if m == nil {
		return &rpc.Error{Code: "no_machine"}
	}
	if !m.isOnline() {
		return &rpc.Error{Code: "node_offline"}
	}
	raw, _ := json.Marshal(params)
	if _, err := cliwire.DecodeNodeReadRequest(method, raw); err != nil {
		return &rpc.Error{Code: "invalid_request"}
	}
	ctx, cancel := context.WithTimeout(ctx, 25*time.Second)
	defer cancel()
	err := m.call(ctx, method, params, out)
	var re *rpc.Error
	switch {
	case err == nil:
		return nil
	case errors.Is(err, errOffline), errors.Is(err, rpc.ErrClosed), errors.Is(err, rpc.ErrDropped), errors.Is(err, apierr.ErrReconnecting):
		return &rpc.Error{Code: "node_offline"}
	case errors.As(err, &re):
		if strings.HasPrefix(re.Message, "unknown method") {
			return &rpc.Error{Code: "node_unsupported"}
		}
		return re
	case errors.Is(err, context.DeadlineExceeded):
		return &rpc.Error{Code: "timeout"}
	default:
		return &rpc.Error{Code: "other"}
	}
}

func (h *Manager) larkNodeView(ctx context.Context, selection, probe cliwire.NodeReadSelection) larkNodeView {
	v := larkNodeView{Selection: selection, Machines: []larkNodeMachine{}}
	for _, m := range h.machinesNow() {
		v.Machines = append(v.Machines, larkNodeMachine{ID: m.cfg.ID, Name: m.name(), Online: m.isOnline()})
	}
	if probe.Machine == "" {
		v.State = "local"
		return v
	}
	if err := larkNodeCall(ctx, h.machineByID(probe.Machine), cliwire.NodeReadStatus, cliwire.NodeReadRequest{Profile: probe.Profile}, &v.NodeReadState); err != nil {
		v.State = larkNodeErrorCode(err)
	}
	return v
}

func larkNodeErrorCode(err error) string {
	var re *rpc.Error
	if errors.As(err, &re) && re.Code != "" {
		return re.Code
	}
	return "other"
}

func writeLarkNodeError(w http.ResponseWriter, err error) {
	code := larkNodeErrorCode(err)
	status := http.StatusConflict
	switch code {
	case "invalid_request", "stale_page_token":
		status = http.StatusBadRequest
	case "missing_permission", "no_permission":
		status = http.StatusForbidden
	case "rate_limited":
		status = http.StatusTooManyRequests
	case "no_machine":
		status = http.StatusNotFound
	case "node_offline", "timeout":
		status = http.StatusServiceUnavailable
	case "other":
		status = http.StatusBadGateway
	}
	// The code is the UI contract. Raw subprocess/transport diagnostics stay local.
	writeErrCode(w, status, code, errors.New(strings.ReplaceAll(code, "_", " ")))
}

func (h *Manager) larkNodeRoutes(api *http.ServeMux) {
	const path = "/api/v1/connectors/larkcli/machine"
	api.HandleFunc("GET "+path, func(w http.ResponseWriter, r *http.Request) {
		if !h.larkNodeRouteAvailable(w, r) {
			return
		}
		ctx := r.Context()
		selection, err := h.larkNodeSelection(ctx)
		if err != nil {
			writeLarkNodeError(w, err)
			return
		}
		probe := selection
		if q := r.URL.Query(); q.Has("machine") {
			probe = cliwire.NodeReadSelection{Machine: q.Get("machine"), Profile: q.Get("profile")}
		}
		writeJSON(w, h.larkNodeView(ctx, selection, probe))
	})
	api.HandleFunc("PUT "+path, func(w http.ResponseWriter, r *http.Request) {
		if !h.larkNodeRouteAvailable(w, r) {
			return
		}
		ctx := r.Context()
		var selection cliwire.NodeReadSelection
		raw, err := io.ReadAll(http.MaxBytesReader(w, r.Body, 4096))
		if err != nil || cliwire.DecodeNodeReadObject(raw, map[string]any{"machine": &selection.Machine, "profile": &selection.Profile}) != nil ||
			(selection.Machine == "") != (selection.Profile == "") ||
			selection.Profile != "" && !cliwire.ValidNodeReadProfile(selection.Profile) {
			writeLarkNodeError(w, &rpc.Error{Code: "invalid_request"})
			return
		}
		view := h.larkNodeView(ctx, selection, selection)
		if selection.Machine != "" && !slices.Contains(view.Profiles, selection.Profile) {
			writeLarkNodeError(w, &rpc.Error{Code: view.State})
			return
		}
		if h.store == nil || h.store.PutSetting(ctx, larkNodeSetting, selection) != nil {
			writeLarkNodeError(w, errors.New("Feishu Node setting is unavailable"))
			return
		}
		writeJSON(w, view)
	})
	api.HandleFunc("GET /api/v1/connectors/larkcli/groups", func(w http.ResponseWriter, r *http.Request) {
		if !h.larkNodeRouteAvailable(w, r) {
			return
		}
		ctx := r.Context()
		selection, err := h.larkNodeSelection(ctx)
		if err != nil {
			writeLarkNodeError(w, err)
			return
		}
		params := cliwire.NodeReadRequest{Profile: selection.Profile, Before: r.URL.Query().Get("before")}
		var page cliwire.NodeReadGroupPage
		if err := larkNodeCall(ctx, h.machineByID(selection.Machine), cliwire.NodeReadGroups, params, &page); err != nil {
			writeLarkNodeError(w, err)
			return
		}
		if latest, err := h.larkNodeSelection(ctx); err != nil || latest != selection {
			writeLarkNodeError(w, &rpc.Error{Code: "no_permission"})
			return
		}
		type group struct {
			Name   string `json:"name"`
			Thread string `json:"thread"`
		}
		groups := []group{}
		for _, chat := range page.Groups {
			if cliwire.ValidNodeReadChat(chat.ID) && h.larkNodeChatAllowed(chat.ID) {
				groups = append(groups, group{chat.Name, larkNodeThreadPrefix(selection) + chat.ID})
			}
		}
		writeJSON(w, map[string]any{"groups": groups, "before": page.Before})
	})
}

func (h *Manager) larkNodeRouteAvailable(w http.ResponseWriter, r *http.Request) bool {
	if !larkNodeAllowed(w, r) {
		return false
	}
	if !cliport.Available(h.modules()) {
		writeErr(w, http.StatusNotFound, errors.New("Feishu reader is unavailable"))
		return false
	}
	return true
}

func larkNodeThreadPrefix(selection cliwire.NodeReadSelection) string {
	return cliwire.NodeThreadPrefix + base64.RawURLEncoding.EncodeToString([]byte(selection.Machine+"\x00"+selection.Profile)) + ":"
}

func (h *Manager) larkNodeChatAllowed(chat string) bool {
	if h.larkCLIRecovery.preferencesUnread.Load() {
		return false
	}
	if cfg := h.cfg.Inbox.Visibility; cfg.AppliesTo(cliwire.ConnectorID) && slices.Contains(cfg.Chats, chat) {
		return false
	}
	if options, ok := connector.As[connector.Options](h.connectors.Get(cliwire.ConnectorID)); ok {
		var parsed struct {
			Excluded []string `json:"inbox_exclude_chats"`
		}
		if err := json.Unmarshal(options.Options(), &parsed); err != nil || slices.Contains(parsed.Excluded, chat) {
			return false
		}
	}
	return true
}

func (h *Manager) larkNodeThread(w http.ResponseWriter, r *http.Request, thread string) {
	if !h.larkNodeRouteAvailable(w, r) {
		return
	}
	ctx := r.Context()
	selection, err := h.larkNodeSelection(ctx)
	if err != nil {
		writeLarkNodeError(w, err)
		return
	}
	if selection.Machine == "" {
		writeLarkNodeError(w, &rpc.Error{Code: "no_machine"})
		return
	}
	chat, ok := strings.CutPrefix(thread, larkNodeThreadPrefix(selection))
	if !ok || !cliwire.ValidNodeReadChat(chat) || !h.larkNodeChatAllowed(chat) {
		writeLarkNodeError(w, &rpc.Error{Code: "no_permission"})
		return
	}
	limit, err := strconv.Atoi(r.URL.Query().Get("limit"))
	if r.URL.Query().Get("limit") == "" {
		limit, err = threadDefault, nil
	}
	if err != nil {
		writeLarkNodeError(w, &rpc.Error{Code: "invalid_request"})
		return
	}
	req := cliwire.NodeReadRequest{Profile: selection.Profile, ChatID: chat, Before: r.URL.Query().Get("before"), Limit: limit}
	var page connectorwire.ThreadPage
	if err := larkNodeCall(ctx, h.machineByID(selection.Machine), cliwire.NodeReadThread, req, &page); err != nil {
		writeLarkNodeError(w, err)
		return
	}
	if latest, err := h.larkNodeSelection(ctx); err != nil || latest != selection || !h.larkNodeChatAllowed(chat) ||
		page.Chat.ID != chat || page.Chat.Kind != "group" {
		writeLarkNodeError(w, &rpc.Error{Code: "no_permission"})
		return
	}
	page.Chat.ID = thread
	page.Chat.Reply = ""
	writeJSON(w, threadPageForApps(cliwire.ConnectorID, page))
}
