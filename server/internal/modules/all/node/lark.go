//go:build !persona_without_lark && !persona_core_only

package node

import (
	"github.com/nwverse/persona/server/internal/cliport"
	larkconnector "github.com/nwverse/persona/server/internal/modules/lark/connector/larkcli"
	"github.com/nwverse/persona/server/internal/modules/lark/larkgate"
	"github.com/nwverse/persona/server/internal/node/larkgateport"
)

// The Feishu / Lark module on the node: command gate rules and the group reader.
func init() {
	larkgateport.Provide("lark", larkgate.New())
	cliport.ProvideNodeReader("lark", func(bin string) cliport.NodeReader {
		return &larkconnector.NodeReader{Bin: bin}
	})
}
