package node

import (
	"encoding/json"
	"errors"
	"testing"

	"github.com/nwverse/persona/server/internal/cliwire"
	"github.com/nwverse/persona/server/internal/devicewire"
	"github.com/nwverse/persona/server/internal/rpc"
)

func TestLarkNodeReadDispatch(t *testing.T) {
	n := &Node{}
	for _, method := range []string{cliwire.NodeReadStatus, cliwire.NodeReadGroups, cliwire.NodeReadGroup, cliwire.NodeReadThread} {
		if !devicewire.IsReadCallMethod(method) {
			t.Fatalf("%s does not accept read cancellation", method)
		}
		var e *rpc.Error
		_, err := n.handleMethod(t.Context(), method, json.RawMessage(`{"profile":"work","argv":["send"]}`))
		if !errors.As(err, &e) || e.Code != "invalid_request" {
			t.Fatalf("%s accepted arbitrary argv: %v", method, err)
		}
	}
	for _, method := range []string{"larkcli.read.exec", "larkcli.read.send", "larkcli.read.mark_read"} {
		if devicewire.IsReadCallMethod(method) {
			t.Fatalf("%s was exposed", method)
		}
		if _, err := n.handleMethod(t.Context(), method, json.RawMessage(`{}`)); err == nil {
			t.Fatalf("%s was dispatched", method)
		}
	}
}
