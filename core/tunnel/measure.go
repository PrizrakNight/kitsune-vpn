package tunnel

import (
	"context"
	"encoding/json"
	"net"
	"sync"
	"time"

	"github.com/PrizrakNight/kitsune-vpn/core/config"
	"github.com/PrizrakNight/kitsune-vpn/core/profile"
)

const measureParallel = 8

// Measure returns the latency of each node in milliseconds by its ID; nodes that do not respond get -1.
// With tcp set only a connection to the server is timed, otherwise a request goes through it.
func Measure(nodes []config.Node, tcp bool, urls []string) map[string]int64 {
	if len(urls) == 0 {
		urls = defaultProbes
	}
	var (
		mu      sync.Mutex
		wg      sync.WaitGroup
		slots   = make(chan struct{}, measureParallel)
		results = make(map[string]int64, len(nodes))
	)
	for _, node := range nodes {
		wg.Add(1)
		slots <- struct{}{}
		go func() {
			defer func() { <-slots; wg.Done() }()
			latency := time.Duration(0)
			if tcp {
				latency = measureTCP(node.Profile)
			} else {
				latency = measureRequest(node, urls)
			}
			mu.Lock()
			defer mu.Unlock()
			results[node.ID] = -1
			if latency > 0 {
				results[node.ID] = max(latency.Milliseconds(), 1)
			}
		}()
	}
	wg.Wait()
	return results
}

func measureTCP(p profile.Profile) time.Duration {
	started := time.Now()
	conn, err := net.DialTimeout("tcp", p.Endpoint(), probeTimeout)
	if err != nil {
		return 0
	}
	defer conn.Close()
	return time.Since(started)
}

func measureRequest(node config.Node, urls []string) time.Duration {
	raw, err := probeConfig(node)
	if err != nil {
		return 0
	}
	core, err := startInstance(raw, 0, &logBuffer{})
	if err != nil {
		return 0
	}
	defer core.close()
	tag := config.Tag(0)
	if node.Profile.Protocol == profile.Custom {
		tag = ""
	}
	return core.probe(context.Background(), tag, urls)
}

// probeConfig builds a config without listeners, so that it can run next to an active session.
func probeConfig(node config.Node) ([]byte, error) {
	raw, err := config.Build([]config.Node{node}, config.Settings{Mode: config.All, Tun: true})
	if err != nil {
		return nil, err
	}
	var object config.Object
	if err := json.Unmarshal(raw, &object); err != nil {
		return nil, err
	}
	delete(object, "inbounds")
	if node.Profile.Protocol != profile.Custom {
		delete(object, "routing")
		delete(object, "dns")
	}
	return json.Marshal(object)
}

// Check reports why Xray would refuse to run a session.
func Check(session Session) error {
	raw, err := config.Build(session.Nodes, session.Settings)
	if err != nil {
		return err
	}
	var object config.Object
	if err := json.Unmarshal(raw, &object); err != nil {
		return err
	}
	delete(object, "inbounds")
	if raw, err = json.Marshal(object); err != nil {
		return err
	}
	core, err := startInstance(raw, 0, &logBuffer{})
	if err != nil {
		return err
	}
	core.close()
	return nil
}
