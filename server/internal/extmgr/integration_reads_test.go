package extmgr

import (
	"context"
	"testing"

	"github.com/nwverse/persona/server/internal/assistant/integrationcatalog"
	"github.com/nwverse/persona/server/internal/assistantwire"
	"github.com/nwverse/persona/server/internal/channel"
	"github.com/nwverse/persona/server/internal/i18n"
)

func TestFeishuIntegrationCatalog(t *testing.T) {
	ctx, cancel := context.WithCancel(i18n.With(t.Context(), i18n.ZhHans))
	cancel() // Read the host registrations without starting the test manager.
	registrations := new(Manager).IntegrationServiceRegistrations(ctx)
	for _, registration := range registrations {
		if registration.ID != "feishu-bot" {
			continue
		}
		service := registration.IntegrationServiceRead
		service.Availability = assistantwire.IntegrationAvailability{State: assistantwire.IntegrationStateAvailable}
		input := integrationcatalog.NewInput(
			integrationcatalog.Read[assistantwire.IntegrationExtensionRead](nil, nil),
			integrationcatalog.Read([]channel.View{{ID: channel.Feishu, Source: channel.SourceBuiltin}}, nil),
			integrationcatalog.Read([]assistantwire.IntegrationConnectorRead{{ID: "larkcli", Builtin: true, Module: "lark", StoresData: true}}, nil),
			integrationcatalog.Read[assistantwire.IntegrationSubscriptionRead](nil, nil),
			[]assistantwire.IntegrationServiceRead{service},
		)
		catalog := integrationcatalog.NewCapabilities("test-manager", input, nil, nil, i18n.ZhHans)
		items := catalog.Catalog().Items
		if len(items) != 1 || items[0].Ref.ID != "feishu-bot" || items[0].Name != "飞书" {
			t.Fatalf("expected one Feishu aggregate, got %+v", items)
		}
		target := integrationcatalog.Resource(assistantwire.IntegrationKindConnector, "larkcli")
		if root, ok := catalog.Root(target); !ok || root.ID() != "feishu-bot" {
			t.Fatalf("expected the local connector under the Feishu aggregate, got %v", root)
		}
		return
	}
	t.Fatal("Feishu service registration missing")
}
