package cliwire

import (
	"bytes"
	"encoding/json"
	"errors"
	"io"
	"regexp"

	"github.com/nwverse/persona/server/internal/connectorwire"
)

const (
	NodeReadStatus = "larkcli.read.status"
	NodeReadGroups = "larkcli.read.groups"
	NodeReadGroup  = "larkcli.read.group"
	NodeReadThread = "larkcli.read.thread"

	NodeThreadPrefix = "larkcli:node:"
	NodeGroupLimit   = 50
)

// A blank machine uses the Manager host. A blank machine and profile leave group browsing unselected.
type NodeReadSelection struct {
	Machine string `json:"machine"`
	Profile string `json:"profile"`
}

type NodeReadRequest struct {
	Profile string `json:"profile"`
	ChatID  string `json:"chat_id,omitempty"`
	Before  string `json:"before,omitempty"`
	Limit   int    `json:"limit,omitempty"`
}

type NodeReadState struct {
	State    string   `json:"state"`
	Version  string   `json:"version,omitempty"`
	Profiles []string `json:"profiles"`
	Missing  []string `json:"missing,omitempty"`
}

type NodeReadGroupRow struct {
	ID   string `json:"id"`
	Name string `json:"name"`
}

type NodeReadGroupPage struct {
	Groups []NodeReadGroupRow `json:"groups"`
	Before string             `json:"before,omitempty"`
}

var (
	nodeProfileName = regexp.MustCompile(`^[A-Za-z0-9_][A-Za-z0-9_.-]{0,79}$`)
	nodeChatID      = regexp.MustCompile(`^oc_[A-Za-z0-9_]{1,197}$`)
	nodeCursor      = regexp.MustCompile(`^[A-Z2-7]{26}$`)
)

// DecodeNodeReadObject accepts one bounded object with exact keys. In particular,
// duplicates, nulls, case variants and unknown fields cannot change arguments.
func DecodeNodeReadObject(raw []byte, fields map[string]any) error {
	invalid := errors.New("invalid Feishu Node request")
	if len(raw) > 4096 {
		return invalid
	}
	d := json.NewDecoder(bytes.NewReader(raw))
	if t, err := d.Token(); err != nil || t != json.Delim('{') {
		return invalid
	}
	seen := make(map[string]bool, len(fields))
	for d.More() {
		k, err := d.Token()
		key, ok := k.(string)
		dst := fields[key]
		if err != nil || !ok || dst == nil || seen[key] {
			return invalid
		}
		seen[key] = true
		var v json.RawMessage
		if d.Decode(&v) != nil || bytes.Equal(v, []byte("null")) || json.Unmarshal(v, dst) != nil {
			return invalid
		}
	}
	if _, err := d.Token(); err != nil {
		return invalid
	}
	if _, err := d.Token(); err != io.EOF {
		return invalid
	}
	return nil
}

func DecodeNodeReadRequest(method string, raw []byte) (NodeReadRequest, error) {
	var r NodeReadRequest
	fields := map[string]any{"profile": &r.Profile}
	switch method {
	case NodeReadStatus:
	case NodeReadGroup:
		fields["chat_id"] = &r.ChatID
	case NodeReadGroups:
		fields["before"] = &r.Before
	case NodeReadThread:
		fields["chat_id"], fields["before"], fields["limit"] = &r.ChatID, &r.Before, &r.Limit
	default:
		return r, errors.New("unsupported Feishu Node read method")
	}
	if err := DecodeNodeReadObject(raw, fields); err != nil {
		return r, err
	}
	if (method != NodeReadStatus || r.Profile != "") && !ValidNodeReadProfile(r.Profile) ||
		(method == NodeReadGroup || method == NodeReadThread) && !ValidNodeReadChat(r.ChatID) ||
		r.Before != "" && !nodeCursor.MatchString(r.Before) ||
		method == NodeReadThread && (r.Limit < 1 || r.Limit > connectorwire.ThreadMost) {
		return r, errors.New("invalid Feishu Node read arguments")
	}
	return r, nil
}

func ValidNodeReadProfile(s string) bool { return nodeProfileName.MatchString(s) }
func ValidNodeReadChat(s string) bool    { return nodeChatID.MatchString(s) }

// The group path does not fetch reactions. The user's other grants do not
// participate in group-only readiness.
var nodeReadScopes = []string{"im:chat:read", "im:message:readonly", "im:message.group_msg:get_as_user"}

func NodeReadMissingScopes(auth AuthStatus) []string {
	var missing []string
	for _, scope := range nodeReadScopes {
		if hasScope(auth.MissingScopes, scope) ||
			len(auth.GrantedScopes) > 0 && !hasScope(auth.GrantedScopes, scope) {
			missing = append(missing, scope)
		}
	}
	return missing
}

func hasScope(scopes []string, wanted string) bool {
	for _, scope := range scopes {
		if scope == wanted {
			return true
		}
	}
	return false
}
