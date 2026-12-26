// Package tunnel runs a VPN session: it owns the Xray instance, watches the health of the nodes and
// moves the session to another node when the current one fails.
package tunnel

import (
	"context"
	"errors"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/xtls/xray-core/common/platform"

	"github.com/PrizrakNight/kitsune-vpn/core/config"
	"github.com/PrizrakNight/kitsune-vpn/core/profile"
	"github.com/PrizrakNight/kitsune-vpn/core/swap"
)

// Session is everything needed to connect.
type Session struct {
	Nodes    []config.Node   `json:"nodes"`
	Settings config.Settings `json:"settings"`
	// Swap allows moving to another node when the current one fails or gets slow.
	Swap      bool     `json:"swap"`
	ProbeURLs []string `json:"probeUrls"`
	// AddressURL returns the public address in the format of Cloudflare's /cdn-cgi/trace.
	AddressURL string `json:"addressUrl"`
}

// Phases of a session.
const (
	Connecting   = "connecting"
	Connected    = "connected"
	Reconnecting = "reconnecting"
	Offline      = "offline"
)

// Status is a snapshot of a session.
type Status struct {
	Phase string `json:"phase"`
	// Active is the ID of the node in use; Reserve is set while it is not the primary one.
	Active  string `json:"active"`
	Reserve bool   `json:"reserve"`
	// Since is the Unix time in milliseconds of the first successful connection, or zero.
	Since     int64            `json:"since"`
	Down      int64            `json:"down"`
	Up        int64            `json:"up"`
	DownTotal int64            `json:"downTotal"`
	UpTotal   int64            `json:"upTotal"`
	Ads       int64            `json:"ads"`
	Address   string           `json:"address"`
	Country   string           `json:"country"`
	Latency   map[string]int64 `json:"latency"`
	Events    []Event          `json:"events"`
}

// Event is a notable moment of the session.
type Event struct {
	Time int64  `json:"time"`
	Kind string `json:"kind"`
	Node string `json:"node"`
}

const (
	tick          = time.Second
	idleTick      = 5 * time.Second
	settleDelay   = 500 * time.Millisecond
	eventsKept    = 20
	addressChecks = 3
)

var (
	defaultProbes     = []string{"https://www.gstatic.com/generate_204", "https://cp.cloudflare.com/generate_204"}
	defaultAddressURL = "https://cloudflare.com/cdn-cgi/trace"
)

// Tunnel is a running session.
type Tunnel struct {
	session Session
	raw     []byte
	notify  func()
	logs    logBuffer
	ctx     context.Context
	cancel  context.CancelFunc
	wake    chan struct{}
	done    chan struct{}

	mu          sync.Mutex
	core        *instance
	monitor     *swap.Monitor
	status      Status
	online      bool
	interactive bool
	restartAt   time.Time
	probed      []string

	baseUp, baseDown, baseAds int64
	lastUp, lastDown          int64
	lastSample                time.Time
}

// Start connects a session. The TUN descriptor stays owned by the caller, who may close it after
// [Tunnel.Close]; it is ignored in the proxy-only mode. Notify is called from another goroutine
// whenever the phase or the active node changes.
func Start(session Session, tun int, notify func()) (*Tunnel, error) {
	raw, err := config.Build(session.Nodes, session.Settings)
	if err != nil {
		return nil, err
	}
	if len(session.ProbeURLs) == 0 {
		session.ProbeURLs = defaultProbes
	}
	if session.AddressURL == "" {
		session.AddressURL = defaultAddressURL
	}
	if session.Settings.Tun {
		if err := os.Setenv(platform.TunFdKey, strconv.Itoa(tun)); err != nil {
			return nil, err
		}
	}
	now := time.Now()
	t := &Tunnel{
		session: session, raw: raw, notify: notify, online: true, interactive: true, lastSample: now,
		wake: make(chan struct{}, 1), done: make(chan struct{}),
		monitor: swap.New(len(session.Nodes), session.Swap, now),
	}
	t.status = Status{Phase: Connecting, Active: session.Nodes[0].ID}
	t.logs.verbose.Store(session.Settings.LogLevel == "info" || session.Settings.LogLevel == "debug")
	if t.core, err = startInstance(raw, 0, &t.logs); err != nil {
		return nil, err
	}
	t.ctx, t.cancel = context.WithCancel(context.Background())
	go t.run()
	return t, nil
}

// Close ends the session.
func (t *Tunnel) Close() {
	t.cancel()
	<-t.done
	t.mu.Lock()
	defer t.mu.Unlock()
	if t.core != nil {
		t.core.close()
		t.core = nil
	}
}

// Status returns the current state.
func (t *Tunnel) Status() Status {
	t.mu.Lock()
	defer t.mu.Unlock()
	status := t.status
	status.Events = append([]Event{}, t.status.Events...)
	status.Latency = map[string]int64{}
	for i, node := range t.session.Nodes {
		if latency := t.monitor.Latency(i); latency > 0 {
			status.Latency[node.ID] = latency.Milliseconds()
		}
	}
	return status
}

// Logs returns recent log lines.
func (t *Tunnel) Logs() string { return t.logs.text() }

// SetInteractive tells whether somebody may be looking at the speed.
func (t *Tunnel) SetInteractive(on bool) {
	t.mu.Lock()
	if on && !t.interactive {
		t.monitor.Refresh()
	}
	t.interactive = on
	t.mu.Unlock()
	t.poke()
}

// SetNetwork reports that the phone lost its network or got another one. Connections of the previous
// network are dead, so Xray is restarted, after a short delay that absorbs bursts of changes.
func (t *Tunnel) SetNetwork(online bool) {
	t.mu.Lock()
	t.online = online
	t.monitor.NetworkChanged(online, time.Now())
	t.restartAt = time.Time{}
	if online {
		t.restartAt = time.Now().Add(settleDelay)
	}
	t.refreshPhase()
	t.mu.Unlock()
	t.poke()
}

// Select moves the session to the node with the given ID.
func (t *Tunnel) Select(id string) error {
	t.mu.Lock()
	defer t.mu.Unlock()
	for i, node := range t.session.Nodes {
		if node.ID == id {
			t.monitor.Select(i, time.Now())
			t.activate(i)
			t.record("selected")
			return t.restart()
		}
	}
	return errors.New("unknown node")
}

func (t *Tunnel) poke() {
	select {
	case t.wake <- struct{}{}:
	default:
	}
}

func (t *Tunnel) run() {
	defer close(t.done)
	for {
		wait := t.step(time.Now())
		select {
		case <-t.ctx.Done():
			return
		case <-t.wake:
		case <-time.After(wait):
		}
	}
}

// step samples the traffic, starts due probes and applies decisions. It returns the time to the next step.
func (t *Tunnel) step(now time.Time) time.Duration {
	t.mu.Lock()
	defer t.mu.Unlock()
	if t.core == nil || !t.restartAt.IsZero() && !now.Before(t.restartAt) {
		t.restartAt = time.Time{}
		if err := t.restart(); err != nil {
			t.logs.add("restart failed: " + err.Error())
			return idleTick
		}
	}
	t.sample(now)
	if t.restartAt.IsZero() {
		for _, index := range t.monitor.Due(now) {
			go t.check(t.core, index)
		}
		t.apply(t.monitor.Decide(now))
	}
	t.refreshPhase()
	if !t.restartAt.IsZero() {
		return max(time.Until(t.restartAt), 0)
	}
	if t.interactive || !t.monitor.Healthy() || !t.monitor.Checked() {
		return tick
	}
	return idleTick
}

func (t *Tunnel) sample(now time.Time) {
	up, down := t.core.traffic()
	elapsed := now.Sub(t.lastSample).Seconds()
	if elapsed < 0.5 {
		return
	}
	t.status.Up = int64(float64(max(up-t.lastUp, 0)) / elapsed)
	t.status.Down = int64(float64(max(down-t.lastDown, 0)) / elapsed)
	t.lastUp, t.lastDown, t.lastSample = up, down, now
	t.status.UpTotal, t.status.DownTotal = t.baseUp+up, t.baseDown+down
	t.status.Ads = t.baseAds + t.core.ads.Load()
	t.monitor.Traffic(t.status.Down, now)
}

func (t *Tunnel) check(core *instance, index int) {
	started := time.Now()
	latency := core.probe(t.ctx, t.probeTag(index), t.session.ProbeURLs)
	t.mu.Lock()
	defer t.mu.Unlock()
	if core != t.core {
		// The probe was cut by a restart, so its failure means nothing.
		t.monitor.Skip(index)
		return
	}
	t.monitor.Report(index, latency, started, time.Now())
	t.refreshPhase()
	t.poke()
}

func (t *Tunnel) probeTag(index int) string {
	if t.session.Nodes[index].Profile.Protocol == profile.Custom {
		return ""
	}
	return config.Tag(index)
}

func (t *Tunnel) apply(decision swap.Decision) {
	if decision.Action == swap.Stay {
		return
	}
	t.activate(decision.Target)
	t.record(string(decision.Reason))
	if decision.Action == swap.Move {
		t.core.use(decision.Target)
		return
	}
	if err := t.restart(); err != nil {
		t.logs.add("restart failed: " + err.Error())
	}
}

func (t *Tunnel) activate(index int) {
	t.status.Active, t.status.Reserve = t.session.Nodes[index].ID, index != 0
	t.status.Address, t.status.Country = "", ""
}

func (t *Tunnel) record(kind string) {
	events := append(t.status.Events, Event{Time: time.Now().UnixMilli(), Kind: kind, Node: t.status.Active})
	t.status.Events = events[max(len(events)-eventsKept, 0):]
	go t.notify()
}

// restart replaces the Xray instance. The TUN interface stays up meanwhile, so nothing leaks past it.
func (t *Tunnel) restart() error {
	if t.core != nil {
		t.sample(time.Now())
		up, down := t.core.traffic()
		t.baseUp, t.baseDown, t.baseAds = t.baseUp+up, t.baseDown+down, t.baseAds+t.core.ads.Load()
		t.core.close()
		t.core = nil
	}
	t.lastUp, t.lastDown = 0, 0
	core, err := startInstance(t.raw, t.monitor.Active(), &t.logs)
	if err != nil {
		return err
	}
	t.core = core
	return nil
}

func (t *Tunnel) refreshPhase() {
	phase := Connecting
	switch {
	case !t.online:
		phase = Offline
	case !t.monitor.Healthy():
		phase = Reconnecting
	case t.monitor.Checked():
		phase = Connected
	case t.status.Since != 0:
		phase = Reconnecting
	}
	if phase == t.status.Phase {
		return
	}
	t.status.Phase = phase
	if phase == Connected {
		if t.status.Since == 0 {
			t.status.Since = time.Now().UnixMilli()
		}
		if t.status.Address == "" {
			go t.findAddress(t.core, t.monitor.Active())
		}
	}
	t.record(phase)
}

// findAddress learns the address and the country that sites see.
func (t *Tunnel) findAddress(core *instance, index int) {
	client := core.client(t.probeTag(index))
	defer client.CloseIdleConnections()
	for range addressChecks {
		ctx, cancel := context.WithTimeout(t.ctx, probeTimeout)
		body, err := fetch(ctx, client, t.session.AddressURL)
		cancel()
		if err != nil {
			continue
		}
		t.mu.Lock()
		if core == t.core && index == t.monitor.Active() {
			t.status.Address, t.status.Country = parseTrace(string(body))
		}
		t.mu.Unlock()
		return
	}
}

func parseTrace(body string) (address, country string) {
	for line := range strings.Lines(body) {
		key, value, _ := strings.Cut(strings.TrimSpace(line), "=")
		switch key {
		case "ip":
			address = value
		case "loc":
			country = value
		}
	}
	return address, country
}
