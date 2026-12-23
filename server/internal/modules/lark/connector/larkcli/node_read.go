package larkcli

import (
	"context"
	"crypto/rand"
	"errors"
	"slices"
	"strings"
	"sync"
	"time"

	"github.com/nwverse/persona/server/internal/cliwire"
	"github.com/nwverse/persona/server/internal/connectorwire"
	adapter "github.com/nwverse/persona/server/internal/modules/lark/larkcli"
	"github.com/nwverse/persona/server/internal/rpc"
)

// NodeReader only uses typed user reads. The running Node owns the CLI page
// tokens and expires them locally; callers never supply a CLI token or an argv.
type NodeReader struct {
	Bin     string // set by the hosting process, never by a request
	mu      sync.Mutex
	cursors map[string]nodePageCursor
}

type nodePageOwner struct {
	profile, app, user, chat string
}

type nodePageCursor struct {
	owner nodePageOwner
	token string
	until time.Time
}

func (n *NodeReader) Call(ctx context.Context, method string, req cliwire.NodeReadRequest) (any, error) {
	runner := adapter.New(cliwire.Config{Bin: n.Bin, Profile: req.Profile, Timeout: 8 * time.Second})
	state, auth := nodeReadStatus(ctx, runner, req.Profile)
	if method == cliwire.NodeReadStatus {
		return state, nil
	}
	if state.State != "ok" {
		return nil, &rpc.Error{Code: state.State, Message: strings.Join(state.Missing, ", ")}
	}
	owner := nodePageOwner{profile: req.Profile, app: auth.AppID, user: auth.OpenID, chat: req.ChatID}
	before, err := n.pageToken(owner, req.Before)
	if err != nil {
		return nil, err
	}
	switch method {
	case cliwire.NodeReadGroups:
		source, err := runner.ListGroupChats(ctx, before, cliwire.NodeGroupLimit)
		if err != nil {
			return nil, nodeReadError(err)
		}
		page := cliwire.NodeReadGroupPage{Groups: []cliwire.NodeReadGroupRow{}}
		for _, chat := range source.Chats {
			if nodeGroup(chat) && cliwire.ValidNodeReadChat(chat.ChatID) {
				page.Groups = append(page.Groups, cliwire.NodeReadGroupRow{ID: chat.ChatID, Name: chat.Name})
			}
		}
		if source.HasMore {
			page.Before = n.keepToken(owner, before, source.PageToken)
		}
		return page, nil
	case cliwire.NodeReadGroup, cliwire.NodeReadThread:
		chat, err := runner.GetChat(ctx, req.ChatID)
		if err != nil {
			return nil, nodeReadError(err)
		}
		if !nodeGroup(chat) {
			return nil, threadVisibilityDeniedError()
		}
		if method == cliwire.NodeReadGroup {
			return cliwire.NodeReadGroupRow{ID: req.ChatID, Name: chat.Name}, nil
		}
		source, err := runner.ListGroupMessages(ctx, req.ChatID, before, req.Limit)
		if err != nil {
			return nil, nodeReadError(err)
		}
		page, err := threadFromMessages(req.ChatID, req.ChatID, "", source, auth.OpenID, replyVisibilityPolicy{}, true)
		if err != nil {
			return nil, err
		}
		page.Chat = connectorwire.ThreadChat{ID: req.ChatID, Kind: "group", Name: chat.Name}
		page.Before = n.keepToken(owner, before, page.Before)
		return page, nil
	default:
		return nil, &rpc.Error{Code: "invalid_request", Message: "unsupported Feishu Node read method"}
	}
}

func nodeGroup(c adapter.Chat) bool {
	direct, known, consistent := replyDirectChatType(c.ChatType, c.ChatMode, c.IsGroup)
	return known && consistent && !direct && c.P2PTargetType == "" && c.P2PTargetID == ""
}

func nodeReadStatus(ctx context.Context, r *adapter.Runner, profile string) (cliwire.NodeReadState, adapter.AuthStatus) {
	state := cliwire.NodeReadState{State: "ok", Profiles: []string{}}
	var auth adapter.AuthStatus
	version, err := r.Version(ctx)
	if err == nil {
		state.Version = version
		err = r.CheckVersion(ctx)
	}
	if err == nil {
		var profiles []adapter.Profile
		profiles, err = r.Profiles(ctx)
		for _, p := range profiles {
			if cliwire.ValidNodeReadProfile(p.Name) && !slices.Contains(state.Profiles, p.Name) {
				state.Profiles = append(state.Profiles, p.Name)
			}
		}
		slices.Sort(state.Profiles)
	}
	switch {
	case err != nil:
		state.State = nodeReadError(err).Code
	case profile == "" && len(state.Profiles) == 0:
		state.State = string(cliwire.KindNotLoggedIn)
	case profile == "":
		state.State = "select_profile"
	case !slices.Contains(state.Profiles, profile):
		state.State = "no_profile"
	default:
		auth, err = r.AuthStatus(ctx)
		switch {
		case err != nil:
			state.State = nodeReadError(err).Code
		case auth.Expired:
			state.State = string(cliwire.KindExpired)
		case !auth.LoggedIn:
			state.State = string(cliwire.KindNotLoggedIn)
		default:
			state.Missing = cliwire.NodeReadMissingScopes(auth)
			if len(state.Missing) > 0 {
				state.State = string(cliwire.KindMissingPermission)
			}
		}
	}
	return state, auth
}

func nodeReadError(err error) *rpc.Error {
	kind := cliwire.KindOf(err)
	var e *cliwire.Error
	response := &rpc.Error{Code: string(kind), Message: (&cliwire.Error{Kind: kind}).Error()}
	if kind == cliwire.KindMissingPermission && errors.As(err, &e) {
		// Send only scope names we use. CLI diagnostics may contain arbitrary text.
		missing := cliwire.NodeReadMissingScopes(cliwire.AuthStatus{MissingScopes: e.MissingScopes})
		response.Message = (&cliwire.Error{Kind: kind, MissingScopes: missing}).Error()
	}
	return response
}

func (n *NodeReader) pageToken(owner nodePageOwner, before string) (string, error) {
	if before == "" {
		return "", nil
	}
	n.mu.Lock()
	defer n.mu.Unlock()
	c, ok := n.cursors[before]
	if !ok || c.owner != owner || !time.Now().Before(c.until) {
		return "", nodeReadError(&cliwire.Error{Kind: cliwire.KindStalePageToken})
	}
	return c.token, nil
}

func (n *NodeReader) keepToken(owner nodePageOwner, previous, token string) string {
	if token == "" || token == previous || strings.HasPrefix(token, "-") || len(token) > 4096 || strings.ContainsAny(token, "\x00\r\n") {
		return ""
	}
	n.mu.Lock()
	defer n.mu.Unlock()
	now := time.Now()
	if n.cursors == nil {
		n.cursors = make(map[string]nodePageCursor)
	}
	for key, c := range n.cursors {
		if !now.Before(c.until) {
			delete(n.cursors, key)
		}
	}
	if len(n.cursors) >= 512 {
		var oldest string
		for key, c := range n.cursors {
			if oldest == "" || c.until.Before(n.cursors[oldest].until) {
				oldest = key
			}
		}
		delete(n.cursors, oldest)
	}
	id := rand.Text()
	n.cursors[id] = nodePageCursor{owner: owner, token: token, until: now.Add(15 * time.Minute)}
	return id
}
