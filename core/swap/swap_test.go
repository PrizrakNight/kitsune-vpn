package swap

import (
	"testing"
	"time"
)

const down = time.Duration(0)

// world runs a monitor against simulated nodes, one second at a time.
type world struct {
	t       *testing.T
	monitor *Monitor
	now     time.Time
	latency []time.Duration
	rate    int64
	log     []Decision
	probes  int
}

func newWorld(t *testing.T, enabled bool, latency ...time.Duration) *world {
	now := time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC)
	return &world{t: t, monitor: New(len(latency), enabled, now), now: now, latency: latency}
}

func (w *world) run(d time.Duration) {
	type result struct {
		index   int
		latency time.Duration
		started time.Time
	}
	pending := map[int64][]result{}
	for end := w.now.Add(d); w.now.Before(end); w.now = w.now.Add(time.Second) {
		w.monitor.Traffic(w.rate, w.now)
		for _, r := range pending[w.now.Unix()] {
			w.monitor.Report(r.index, r.latency, r.started, w.now)
		}
		for _, i := range w.monitor.Due(w.now) {
			w.probes++
			wait := time.Second
			if w.latency[i] == down {
				wait = 5 * time.Second
			}
			at := w.now.Add(wait).Unix()
			pending[at] = append(pending[at], result{i, w.latency[i], w.now})
		}
		if decision := w.monitor.Decide(w.now); decision.Action != Stay {
			w.log = append(w.log, decision)
		}
	}
	for _, results := range pending {
		for _, r := range results {
			w.monitor.nodes[r.index].probing = false
		}
	}
}

func (w *world) expect(want ...Decision) {
	w.t.Helper()
	if len(w.log) != len(want) {
		w.t.Fatalf("decisions = %v, want %v", w.log, want)
	}
	for i := range want {
		if w.log[i] != want[i] {
			w.t.Fatalf("decisions = %v, want %v", w.log, want)
		}
	}
	w.log = nil
}

const ms = time.Millisecond

func TestStaysOnHealthyNode(t *testing.T) {
	w := newWorld(t, true, 50*ms, 40*ms, 60*ms)
	w.run(2 * time.Hour)
	w.expect()
}

func TestLeavesBrokenNodeForTheFastestOne(t *testing.T) {
	w := newWorld(t, true, 50*ms, 90*ms, 70*ms)
	w.run(5 * time.Minute)
	w.latency[0] = down
	w.run(40 * time.Second)
	w.expect(Decision{Replace, 2, ReasonOutage})
}

func TestReturnsToThePrimaryOnlyAfterItIsStable(t *testing.T) {
	w := newWorld(t, true, 50*ms, 60*ms)
	w.run(time.Minute)
	w.latency[0] = down
	w.run(time.Minute)
	w.expect(Decision{Replace, 1, ReasonOutage})
	w.latency[0] = 50 * ms
	w.run(9 * time.Minute)
	w.expect()
	w.run(4 * time.Minute)
	w.expect(Decision{Move, 0, ReasonReturn})
}

func TestDoesNotMoveWhileEverythingIsDown(t *testing.T) {
	w := newWorld(t, true, 50*ms, 60*ms)
	w.run(time.Minute)
	w.latency[0], w.latency[1] = down, down
	w.run(3 * time.Minute)
	for _, decision := range w.log {
		if decision.Target != 0 || decision.Reason != ReasonReconnect {
			t.Fatalf("unexpected decision %v", decision)
		}
	}
	if len(w.log) == 0 || len(w.log) > 8 {
		t.Fatalf("reconnected %d times", len(w.log))
	}
	w.log = nil
	w.latency[1] = 60 * ms
	w.run(time.Minute)
	w.expect(Decision{Replace, 1, ReasonOutage})
}

func TestReconnectsWithoutSwap(t *testing.T) {
	w := newWorld(t, false, 50*ms, 60*ms)
	w.run(time.Minute)
	w.latency[0] = down
	w.run(30 * time.Second)
	w.expect(Decision{Replace, 0, ReasonReconnect})
	w.latency[0] = 50 * ms
	w.run(time.Hour)
	w.expect()
}

func TestLeavesSlowNodeWhenQuiet(t *testing.T) {
	w := newWorld(t, true, 50*ms, 60*ms)
	w.run(10 * time.Minute)
	w.latency[0] = 900 * ms
	w.rate = 10 << 20
	w.run(10 * time.Minute)
	w.expect()
	w.rate = 1024
	w.run(time.Minute)
	w.expect(Decision{Move, 1, ReasonSlow})
}

func TestIgnoresSmallDifferences(t *testing.T) {
	w := newWorld(t, true, 180*ms, 60*ms)
	w.run(time.Hour)
	w.expect()
}

func TestDoesNotFlapBetweenUnstableNodes(t *testing.T) {
	w := newWorld(t, true, 50*ms, 60*ms)
	for range 60 {
		w.latency[0], w.latency[1] = 50*ms, 1000*ms
		w.run(time.Minute)
		w.latency[0], w.latency[1] = 1000*ms, 60*ms
		w.run(time.Minute)
	}
	if len(w.log) > 6 {
		t.Fatalf("moved %d times in two hours: %v", len(w.log), w.log)
	}
}

func TestSingleLostProbeIsNotAnOutage(t *testing.T) {
	w := newWorld(t, true, 50*ms, 60*ms)
	w.run(time.Minute)
	w.latency[0] = down
	w.run(6 * time.Second)
	w.latency[0] = 50 * ms
	w.run(10 * time.Minute)
	w.expect()
}

func TestNoNetworkIsNotAServerFailure(t *testing.T) {
	w := newWorld(t, true, 50*ms, 60*ms)
	w.run(time.Minute)
	w.monitor.NetworkChanged(false, w.now)
	w.latency[0], w.latency[1] = down, down
	before := w.probes
	w.run(10 * time.Minute)
	if w.probes != before {
		t.Fatal("probed without a network")
	}
	w.monitor.NetworkChanged(true, w.now)
	w.latency[0], w.latency[1] = 50*ms, 60*ms
	w.run(10 * time.Minute)
	w.expect()
}

func TestProbesLessWhenIdle(t *testing.T) {
	busy, idle := newWorld(t, true, 50*ms, 60*ms), newWorld(t, true, 50*ms, 60*ms)
	busy.rate = 1024
	busy.run(time.Hour)
	idle.run(time.Hour)
	if idle.probes > 130 || busy.probes < 250 {
		t.Fatalf("idle %d probes, busy %d", idle.probes, busy.probes)
	}
}

func TestUserChoiceIsKept(t *testing.T) {
	w := newWorld(t, true, 50*ms, 60*ms)
	w.run(time.Minute)
	w.monitor.Select(1, w.now)
	w.run(4 * time.Minute)
	w.expect()
	if w.monitor.Active() != 1 {
		t.Fatal("left the selected node")
	}
}
