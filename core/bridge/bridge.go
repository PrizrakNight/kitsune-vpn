// Package bridge is the interface of the core for the Android app. Complex values travel as JSON,
// because gomobile supports only a few types.
package bridge

import (
	"encoding/json"
	"fmt"
	"os"
	"runtime/debug"

	"github.com/xtls/xray-core/common/platform"
	"github.com/xtls/xray-core/core"

	"github.com/PrizrakNight/kitsune-vpn/core/config"
	"github.com/PrizrakNight/kitsune-vpn/core/profile"
	"github.com/PrizrakNight/kitsune-vpn/core/tunnel"
)

// memoryLimit makes the garbage collector work harder before Android considers the process too big.
const memoryLimit = 192 << 20

// Listener receives changes of a session. Calls arrive on arbitrary threads.
type Listener interface {
	OnChange()
}

// Tunnel is a running VPN session.
type Tunnel struct{ inner *tunnel.Tunnel }

// Setup tells the core where the geoip.dat and geosite.dat files are. It must be called first.
func Setup(assets string) error {
	debug.SetMemoryLimit(memoryLimit)
	return os.Setenv(platform.AssetLocation, assets)
}

// Open starts a session described by JSON. The caller keeps the ownership of the TUN descriptor.
func Open(session string, tun int, listener Listener) (*Tunnel, error) {
	var parsed tunnel.Session
	if err := json.Unmarshal([]byte(session), &parsed); err != nil {
		return nil, fmt.Errorf("malformed session: %w", err)
	}
	inner, err := tunnel.Start(parsed, tun, listener.OnChange)
	if err != nil {
		return nil, err
	}
	return &Tunnel{inner}, nil
}

// Status returns the state of the session as JSON.
func (t *Tunnel) Status() string { return encode(t.inner.Status()) }

// Logs returns recent log lines.
func (t *Tunnel) Logs() string { return t.inner.Logs() }

// SetNetwork reports a change of the network of the phone.
func (t *Tunnel) SetNetwork(online bool) { t.inner.SetNetwork(online) }

// SetInteractive tells whether somebody may be looking at the speed.
func (t *Tunnel) SetInteractive(on bool) { t.inner.SetInteractive(on) }

// Select moves the session to another node.
func (t *Tunnel) Select(id string) error { return t.inner.Select(id) }

// Close ends the session.
func (t *Tunnel) Close() { t.inner.Close() }

type request struct {
	Text     string           `json:"text"`
	Profile  *profile.Profile `json:"profile"`
	Nodes    []config.Node    `json:"nodes"`
	TCP      bool             `json:"tcp"`
	URLs     []string         `json:"urls"`
	Session  *tunnel.Session  `json:"session"`
	Settings config.Settings  `json:"settings"`
}

// Invoke runs one of the operations that need no session. Arguments and results are JSON.
//
//   - import: {text} → {profiles, skipped}
//   - link: {profile} → {link}
//   - check: {session} → {}
//   - config: {nodes, settings} → {config}
//   - measure: {nodes, tcp, urls} → {latency}
//   - version: {} → {xray}
func Invoke(method, arguments string) (string, error) {
	var r request
	if err := json.Unmarshal([]byte(arguments), &r); err != nil {
		return "", fmt.Errorf("malformed arguments: %w", err)
	}
	switch method {
	case "import":
		profiles, skipped := profile.Import(r.Text)
		if profiles == nil {
			profiles = []profile.Profile{}
		}
		return encode(map[string]any{"profiles": profiles, "skipped": skipped}), nil
	case "link":
		if r.Profile == nil {
			return "", fmt.Errorf("no profile")
		}
		link, err := r.Profile.Link()
		return encode(map[string]string{"link": link}), err
	case "check":
		if r.Session == nil {
			return "", fmt.Errorf("no session")
		}
		return "{}", tunnel.Check(*r.Session)
	case "config":
		raw, err := config.Build(r.Nodes, r.Settings)
		return encode(map[string]string{"config": string(raw)}), err
	case "measure":
		return encode(map[string]any{"latency": tunnel.Measure(r.Nodes, r.TCP, r.URLs)}), nil
	case "version":
		return encode(map[string]string{"xray": core.Version()}), nil
	}
	return "", fmt.Errorf("unknown method %q", method)
}

func encode(value any) string {
	data, err := json.Marshal(value)
	if err != nil {
		return "{}"
	}
	return string(data)
}
