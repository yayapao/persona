package cliwire

import (
	"slices"
	"testing"
)

func TestNodeReadRequest(t *testing.T) {
	for _, tc := range []struct {
		method, raw string
		ok          bool
	}{
		{NodeReadStatus, `{}`, true},
		{NodeReadStatus, `{"profile":"work"}`, true},
		{NodeReadGroups, `{"profile":"work"}`, true},
		{NodeReadGroup, `{"profile":"work","chat_id":"oc_group"}`, true},
		{NodeReadThread, `{"profile":"work","chat_id":"oc_group","limit":50,"before":"ABCDEFGHIJKLMNOPQRSTUVWXYZ"}`, true},
		{NodeReadThread, `{"profile":"work","chat_id":"oc_group","limit":0}`, false},
		{NodeReadThread, `{"profile":"work","chat_id":"oc_group","limit":51}`, false},
		{NodeReadThread, `{"profile":"work","chat_id":"oc_group","limit":1,"thread":"omt_other"}`, false},
		{NodeReadThread, `{"profile":"work","chat_id":"oc_group","limit":1,"before":"--as=bot"}`, false},
		{NodeReadThread, `{"profile":"work","chat_id":"oc_group","limit":1,"before":null}`, false},
		{NodeReadGroups, `{"profile":"--as=bot"}`, false},
		{NodeReadGroup, `{"profile":"work","chat_id":"ou_dm"}`, false},
		{NodeReadGroup, `{"profile":"work","chat_id":"oc_group:thread:omt_other"}`, false},
		{NodeReadStatus, `{"Profile":"work"}`, false},
		{NodeReadStatus, `{"profile":"work","profile":"other"}`, false},
		{NodeReadStatus, `{"profile":"work"} {}`, false},
		{NodeReadStatus, `{"profile":"work","argv":["send"]}`, false},
		{NodeReadStatus, `{"profile":"work","bin":"/tmp/other"}`, false},
		{NodeReadStatus, `{"profile":"work","as":"bot"}`, false},
		{NodeReadStatus, `null`, false},
		{"larkcli.read.exec", `{"profile":"work"}`, false},
		{"larkcli.read.send", `{"profile":"work"}`, false},
	} {
		if _, err := DecodeNodeReadRequest(tc.method, []byte(tc.raw)); (err == nil) != tc.ok {
			t.Errorf("%s %s: %v", tc.method, tc.raw, err)
		}
	}
}

func TestNodeReadScopes(t *testing.T) {
	auth := AuthStatus{
		GrantedScopes: []string{"im:chat:read", "im:message:readonly", "im:message.group_msg:get_as_user"},
		MissingScopes: []string{"search:message", "im:message.p2p_msg:get_as_user", "im:message.reactions:read", "docs:document.content:read"},
	}
	if missing := NodeReadMissingScopes(auth); len(missing) != 0 {
		t.Fatalf("unexpected required scopes: %v", missing)
	}
	auth.GrantedScopes = auth.GrantedScopes[:2]
	if missing := NodeReadMissingScopes(auth); !slices.Equal(missing, []string{"im:message.group_msg:get_as_user"}) {
		t.Fatalf("missing scopes: %v", missing)
	}
}
