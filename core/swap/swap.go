// Package swap decides when a session should move to another VPN.
//
// The package holds no timers and does no networking: the caller probes the nodes that [Monitor.Due]
// returns, passes the results to [Monitor.Report] and acts on [Monitor.Decide].
package swap

import "time"

// Tunable limits of the policy.
const (
	activeInterval  = 15 * time.Second
	idleInterval    = time.Minute
	standbyInterval = time.Minute
	retryInterval   = 2 * time.Second
	maxBackoff      = 30 * time.Second

	failuresForOutage = 3

	slowFactor  = 1.5
	slowMargin  = 150 * time.Millisecond
	slowFor     = 2 * time.Minute
	quietRate   = 50 * 1024
	quietFor    = 10 * time.Second
	stableFor   = 10 * time.Minute
	minimumStay = 5 * time.Minute

	quarantine  = 5 * time.Minute
	burstWindow = 10 * time.Minute
	burstLimit  = 3
	holdFor     = 30 * time.Minute

	smoothing = 0.3
)

// Action tells the caller what to do with the session.
type Action int

const (
	// Stay keeps the current node.
	Stay Action = iota
	// Move sends new connections through the target and lets open ones finish.
	Move
	// Replace drops every open connection and continues on the target.
	Replace
)

// Reason explains a decision to the user.
type Reason string

const (
	ReasonOutage    Reason = "outage"
	ReasonSlow      Reason = "slow"
	ReasonReturn    Reason = "return"
	ReasonReconnect Reason = "reconnect"
)

// Decision is the outcome of [Monitor.Decide].
type Decision struct {
	Action Action
	Target int
	Reason Reason
}

type node struct {
	latency      time.Duration
	failures     int
	lastProbe    time.Time
	lastSuccess  time.Time
	healthySince time.Time
	bannedUntil  time.Time
	probing      bool
}

// Monitor tracks the health of the nodes of one session. Node 0 is the primary one.
type Monitor struct {
	enabled     bool
	nodes       []node
	active      int
	since       time.Time
	slowSince   time.Time
	busyAt      time.Time
	trafficAt   time.Time
	outageSince time.Time
	reconnected int
	moves       []time.Time
	holdUntil   time.Time
	online      bool
}

// New returns a monitor for count nodes. With enabled unset the session never leaves node 0.
func New(count int, enabled bool, now time.Time) *Monitor {
	return &Monitor{enabled: enabled && count > 1, nodes: make([]node, count), since: now, trafficAt: now, online: true}
}

// Active returns the node in use.
func (m *Monitor) Active() int { return m.active }

// Latency returns the smoothed latency of a node, or zero if it is unknown or does not respond.
func (m *Monitor) Latency(index int) time.Duration {
	if m.nodes[index].failures > 0 {
		return 0
	}
	return m.nodes[index].latency
}

// Healthy reports whether the active node answered its last probe.
func (m *Monitor) Healthy() bool { return m.nodes[m.active].failures < failuresForOutage }

// Checked reports whether the active node has answered at least once since it was selected.
func (m *Monitor) Checked() bool { return m.nodes[m.active].lastSuccess.After(m.since) }

// Select makes a node active on request of the user.
func (m *Monitor) Select(index int, now time.Time) {
	m.activate(index, now)
	m.holdUntil = time.Time{}
	m.moves = nil
}

// NetworkChanged forgets failures seen on the previous network and schedules a check of every node.
func (m *Monitor) NetworkChanged(online bool, now time.Time) {
	m.online, m.since = online, now
	m.outageSince, m.slowSince, m.reconnected = time.Time{}, time.Time{}, 0
	for i := range m.nodes {
		m.nodes[i].failures, m.nodes[i].lastProbe, m.nodes[i].bannedUntil = 0, time.Time{}, time.Time{}
	}
}

// Refresh schedules a check of the active node, for example after the phone has slept.
func (m *Monitor) Refresh() { m.nodes[m.active].lastProbe = time.Time{} }

// Traffic records the current download rate in bytes per second.
func (m *Monitor) Traffic(rate int64, now time.Time) {
	if rate > 0 {
		m.trafficAt = now
	}
	if rate >= quietRate {
		m.busyAt = now
	}
}

// Due marks the nodes that should be probed now as being probed and returns them.
func (m *Monitor) Due(now time.Time) []int {
	if !m.online {
		return nil
	}
	var due []int
	for i := range m.nodes {
		if i != m.active && !m.enabled {
			continue
		}
		n := &m.nodes[i]
		if n.probing || !n.lastProbe.IsZero() && now.Sub(n.lastProbe) < m.interval(i, now) {
			continue
		}
		n.probing, n.lastProbe = true, now
		due = append(due, i)
	}
	return due
}

func (m *Monitor) interval(index int, now time.Time) time.Duration {
	n := &m.nodes[index]
	trouble := m.nodes[m.active].failures > 0
	if index == m.active || trouble {
		if n.failures > 0 {
			backoff := retryInterval << min(max(n.failures-failuresForOutage, 0), 4)
			return min(backoff, maxBackoff)
		}
		if trouble && n.lastSuccess.Before(m.outageSince) {
			return 0
		}
	}
	if index != m.active {
		return standbyInterval
	}
	if now.Sub(m.trafficAt) > idleInterval {
		return idleInterval
	}
	return activeInterval
}

// Report records the result of a probe started at the given time. A zero latency means a failure.
func (m *Monitor) Report(index int, latency time.Duration, started, now time.Time) {
	n := &m.nodes[index]
	n.probing = false
	if !m.online {
		return
	}
	if latency <= 0 {
		if index == m.active && n.failures == 0 {
			m.outageSince = started
		}
		n.failures++
		n.healthySince = time.Time{}
		return
	}
	if n.failures > 0 || n.latency == 0 {
		n.latency = latency
	} else {
		n.latency = time.Duration(smoothing*float64(latency) + (1-smoothing)*float64(n.latency))
	}
	if n.failures > 0 || n.healthySince.IsZero() {
		n.healthySince = now
	}
	n.failures, n.lastSuccess = 0, now
	if index == m.active {
		m.outageSince, m.reconnected = time.Time{}, 0
	}
}

// Skip withdraws a probe whose result is meaningless and lets it run again at once.
func (m *Monitor) Skip(index int) {
	m.nodes[index].probing, m.nodes[index].lastProbe = false, time.Time{}
}

// Decide returns what the session should do now and, unless it is [Stay], assumes the caller does it.
func (m *Monitor) Decide(now time.Time) Decision {
	if !m.online {
		return Decision{}
	}
	if m.nodes[m.active].failures >= failuresForOutage {
		return m.leaveBroken(now)
	}
	if !m.enabled || m.nodes[m.active].failures > 0 || now.Before(m.holdUntil) {
		return Decision{}
	}
	best, slow := m.betterThanActive(now)
	if now.Sub(m.busyAt) < quietFor {
		return Decision{}
	}
	if slow {
		return m.move(best, Move, ReasonSlow, now)
	}
	if m.primaryRecovered(now) {
		return m.move(0, Move, ReasonReturn, now)
	}
	return Decision{}
}

// leaveBroken picks a node that has answered since the outage began. While none has, it reopens the
// current connection from time to time, because a stale one may be the only problem.
func (m *Monitor) leaveBroken(now time.Time) Decision {
	if m.enabled {
		if best := m.fastest(func(n *node) bool {
			return n.failures == 0 && n.lastSuccess.After(m.outageSince) && !now.Before(n.bannedUntil)
		}); best >= 0 {
			m.nodes[m.active].bannedUntil = now.Add(quarantine)
			return m.move(best, Replace, ReasonOutage, now)
		}
	}
	if steps := m.nodes[m.active].failures / failuresForOutage; steps > m.reconnected {
		m.reconnected = steps
		return Decision{Action: Replace, Target: m.active, Reason: ReasonReconnect}
	}
	return Decision{}
}

// betterThanActive finds a much faster node once the active one has been slow for long enough.
func (m *Monitor) betterThanActive(now time.Time) (int, bool) {
	best := m.fastest(func(n *node) bool { return n.failures == 0 && !now.Before(n.bannedUntil) })
	current := m.nodes[m.active].latency
	if best < 0 || current == 0 || float64(current) < slowFactor*float64(m.nodes[best].latency) ||
		current-m.nodes[best].latency < slowMargin {
		m.slowSince = time.Time{}
		return 0, false
	}
	if m.slowSince.IsZero() {
		m.slowSince = now
	}
	return best, now.Sub(m.slowSince) >= slowFor && now.Sub(m.since) >= minimumStay
}

// primaryRecovered reports whether the primary node has been well for long enough to go back to it.
func (m *Monitor) primaryRecovered(now time.Time) bool {
	if m.active == 0 || now.Sub(m.since) < minimumStay {
		return false
	}
	primary, current := &m.nodes[0], &m.nodes[m.active]
	if primary.failures > 0 || primary.healthySince.IsZero() || now.Sub(primary.healthySince) < stableFor {
		return false
	}
	return primary.latency-current.latency < slowMargin
}

func (m *Monitor) fastest(allowed func(*node) bool) int {
	best := -1
	for i := range m.nodes {
		n := &m.nodes[i]
		if i == m.active || n.latency == 0 || !allowed(n) {
			continue
		}
		if best < 0 || n.latency < m.nodes[best].latency {
			best = i
		}
	}
	return best
}

func (m *Monitor) move(target int, action Action, reason Reason, now time.Time) Decision {
	recent := m.moves[:0]
	for _, at := range m.moves {
		if now.Sub(at) < burstWindow {
			recent = append(recent, at)
		}
	}
	m.moves = append(recent, now)
	if len(m.moves) >= burstLimit {
		m.holdUntil = now.Add(holdFor)
	}
	m.activate(target, now)
	return Decision{Action: action, Target: target, Reason: reason}
}

func (m *Monitor) activate(index int, now time.Time) {
	m.active, m.since = index, now
	m.slowSince, m.outageSince, m.reconnected = time.Time{}, time.Time{}, 0
}
