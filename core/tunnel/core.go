package tunnel

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"strings"
	"sync/atomic"
	"time"

	"github.com/xtls/xray-core/common/log"
	xnet "github.com/xtls/xray-core/common/net"
	"github.com/xtls/xray-core/core"
	xruntime "github.com/xtls/xray-core/core/runtime"
	"github.com/xtls/xray-core/transport/internet/tagged"

	"github.com/PrizrakNight/kitsune-vpn/core/config"
)

// instance is one running copy of Xray.
type instance struct {
	xray *core.Instance
	ads  atomic.Int64
	logs *logBuffer
}

// startInstance starts Xray with new connections going through the given node.
func startInstance(raw []byte, node int, logs *logBuffer) (*instance, error) {
	parsed, err := core.LoadConfig("json", bytes.NewReader(raw))
	if err != nil {
		return nil, lastCause(err)
	}
	xray, err := core.New(parsed)
	if err != nil {
		return nil, lastCause(err)
	}
	i := &instance{xray: xray, logs: logs}
	log.RegisterHandler(i)
	i.use(node)
	if err := xray.Start(); err != nil {
		_ = xray.Close()
		return nil, lastCause(err)
	}
	return i, nil
}

// lastCause keeps the end of a long Xray error chain, which names the actual problem.
func lastCause(err error) error {
	parts := strings.Split(err.Error(), " > ")
	if len(parts) > 2 {
		parts = parts[len(parts)-2:]
	}
	return errors.New(strings.Join(parts, ": "))
}

// use sends new connections through the given node.
func (i *instance) use(node int) {
	if i.xray.Router != nil {
		_ = i.xray.Router.SetOverrideTarget(config.BalancerTag, config.Tag(node))
	}
}

func (i *instance) close() { _ = i.xray.Close() }

// Handle counts blocked ads and keeps warnings. Visited addresses are never stored.
func (i *instance) Handle(message log.Message) {
	switch message := message.(type) {
	case *log.AccessMessage:
		if strings.HasSuffix(message.Detour, "> "+config.AdsTag) {
			i.ads.Add(1)
		}
	case *log.GeneralMessage:
		if message.Severity <= i.Severity() {
			i.logs.add(message.String())
		}
	}
}

// Severity implements log.SeverityLogger.
func (i *instance) Severity() log.Severity {
	if i.logs.verbose.Load() {
		return log.Severity_Info
	}
	return log.Severity_Warning
}

// traffic returns the bytes sent and received through the VPN since the start.
func (i *instance) traffic() (up, down int64) {
	if i.xray.Stats == nil {
		return 0, 0
	}
	total := func(prefix, direction string) (sum int64, found bool) {
		for _, tag := range i.tags(prefix) {
			if counter := i.xray.Stats.GetCounter(tag + ">>>traffic>>>" + direction); counter != nil {
				sum, found = sum+counter.Value(), true
			}
		}
		return sum, found
	}
	up, found := total("outbound", "uplink")
	if !found {
		up, _ = total("inbound", "uplink")
		down, _ = total("inbound", "downlink")
		return up, down
	}
	down, _ = total("outbound", "downlink")
	return up, down
}

func (i *instance) tags(kind string) []string {
	if kind == "inbound" {
		return []string{"inbound>>>" + config.TunTag, "inbound>>>" + config.LocalTag}
	}
	var tags []string
	for n := 0; ; n++ {
		tag := config.Tag(n)
		if i.xray.Outbound.GetHandler(tag) == nil {
			return tags
		}
		tags = append(tags, "outbound>>>"+tag)
	}
}

// client returns an HTTP client that connects through the outbound with the given tag,
// or through the regular routing if the tag is empty.
func (i *instance) client(tag string) *http.Client {
	transport := &http.Transport{
		DialContext: func(ctx context.Context, network, address string) (net.Conn, error) {
			destination, err := xnet.ParseDestination("tcp:" + address)
			if err != nil {
				return nil, err
			}
			return tagged.DialTaggedOutbound(xruntime.ContextWithInstance(i.xray.Ctx, i.xray), i.xray.Dispatcher, destination, tag)
		},
		TLSHandshakeTimeout: probeTimeout,
		MaxIdleConns:        1,
	}
	return &http.Client{Transport: transport}
}

const (
	probeTimeout = 6 * time.Second
	// probeStagger is how long the first address may stay silent before the second one is asked too.
	probeStagger = 2 * time.Second
)

// probe measures a round trip through a node. Several addresses are asked, because one of them being
// unavailable says nothing about the node. It returns zero if none answers.
func (i *instance) probe(ctx context.Context, tag string, urls []string) time.Duration {
	ctx, cancel := context.WithTimeout(ctx, probeTimeout)
	defer cancel()
	results := make(chan time.Duration, len(urls))
	for n, url := range urls {
		go func() {
			select {
			case <-time.After(time.Duration(n) * probeStagger):
				results <- i.roundTrip(ctx, tag, url)
			case <-ctx.Done():
				results <- 0
			}
		}()
	}
	for range urls {
		if latency := <-results; latency > 0 {
			return latency
		}
	}
	return 0
}

// roundTrip opens a connection and times the second request on it, which excludes the handshakes.
func (i *instance) roundTrip(ctx context.Context, tag, url string) time.Duration {
	client := i.client(tag)
	defer client.CloseIdleConnections()
	var latency time.Duration
	for range 2 {
		started := time.Now()
		if _, err := fetch(ctx, client, url); err != nil {
			return 0
		}
		latency = max(time.Since(started), time.Millisecond)
	}
	return latency
}

func fetch(ctx context.Context, client *http.Client, url string) ([]byte, error) {
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return nil, err
	}
	response, err := client.Do(request)
	if err != nil {
		return nil, err
	}
	defer response.Body.Close()
	if response.StatusCode >= http.StatusBadRequest {
		return nil, fmt.Errorf("status %d", response.StatusCode)
	}
	return io.ReadAll(io.LimitReader(response.Body, 64<<10))
}
