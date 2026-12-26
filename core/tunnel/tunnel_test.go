package tunnel

import (
	"context"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"testing"
	"time"

	"github.com/xtls/xray-core/core"

	"github.com/PrizrakNight/kitsune-vpn/core/config"
	"github.com/PrizrakNight/kitsune-vpn/core/profile"
)

const (
	userID  = "11111111-1111-4111-8111-111111111111"
	payload = 1 << 20
)

func TestMain(m *testing.M) {
	assets := os.Getenv("KITSUNE_ASSETS")
	if assets == "" {
		fmt.Println("KITSUNE_ASSETS does not point to the geoip.dat and geosite.dat files, skipping")
		return
	}
	if err := os.Setenv("xray.location.asset", assets); err != nil {
		panic(err)
	}
	os.Exit(m.Run())
}

func freePort(t *testing.T) int {
	t.Helper()
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	return listener.Addr().(*net.TCPAddr).Port
}

type server struct {
	t    *testing.T
	port int
	xray *core.Instance
}

func newServer(t *testing.T) *server {
	s := &server{t: t, port: freePort(t)}
	s.start()
	t.Cleanup(s.stop)
	return s
}

func (s *server) start() {
	s.t.Helper()
	raw := fmt.Sprintf(`{"log":{"loglevel":"none"},"inbounds":[{"listen":"127.0.0.1","port":%d,"protocol":"vless",
		"settings":{"clients":[{"id":"%s"}],"decryption":"none"}}],
		"outbounds":[{"protocol":"freedom","settings":{"finalRules":[{"action":"allow"}]}}]}`, s.port, userID)
	xray, err := core.StartInstance("json", []byte(raw))
	if err != nil {
		s.t.Fatal(err)
	}
	s.xray = xray
}

func (s *server) stop() {
	if s.xray != nil {
		_ = s.xray.Close()
		s.xray = nil
	}
}

func (s *server) node(id string) config.Node {
	return config.Node{ID: id, Profile: profile.Profile{
		Protocol: profile.VLESS, Name: id, Address: "127.0.0.1", Port: s.port, Credential: userID,
	}}
}

type world struct {
	t      *testing.T
	tunnel *Tunnel
	site   *httptest.Server
	client *http.Client
}

func connect(t *testing.T, swap bool, nodes ...config.Node) *world {
	t.Helper()
	site := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/probe":
			w.WriteHeader(http.StatusNoContent)
		case "/trace":
			_, _ = io.WriteString(w, "fl=1\nip=203.0.113.24\nloc=NL\n")
		default:
			_, _ = w.Write(make([]byte, payload))
		}
	}))
	t.Cleanup(site.Close)
	port := freePort(t)
	tunnel, err := Start(Session{
		Nodes: nodes, Swap: swap, ProbeURLs: []string{site.URL + "/probe"}, AddressURL: site.URL + "/trace",
		Settings: config.Settings{
			Mode: config.All, Local: config.LocalProxy{Port: port},
			Rules: []config.Rule{{Enabled: true, Outbound: "proxy", IPs: []string{"127.0.0.1"}}},
		},
	}, -1, func() {})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(tunnel.Close)
	proxy, _ := url.Parse(fmt.Sprintf("socks5://127.0.0.1:%d", port))
	return &world{t: t, tunnel: tunnel, site: site, client: &http.Client{
		Timeout: 5 * time.Second, Transport: &http.Transport{Proxy: http.ProxyURL(proxy), DisableKeepAlives: true},
	}}
}

func (w *world) wait(what string, limit time.Duration, ready func(Status) bool) {
	w.t.Helper()
	for end := time.Now().Add(limit); time.Now().Before(end); time.Sleep(50 * time.Millisecond) {
		if ready(w.tunnel.Status()) {
			return
		}
	}
	w.t.Fatalf("%s did not happen: %+v\n%s", what, w.tunnel.Status(), w.tunnel.Logs())
}

func (w *world) download() error {
	response, err := w.client.Get(w.site.URL)
	if err != nil {
		return err
	}
	defer response.Body.Close()
	if n, err := io.Copy(io.Discard, response.Body); err != nil || n != payload {
		return fmt.Errorf("got %d bytes, %v", n, err)
	}
	return nil
}

func (w *world) mustDownload() {
	w.t.Helper()
	if err := w.download(); err != nil {
		w.t.Fatalf("%v\n%s", err, w.tunnel.Logs())
	}
}

func isConnected(s Status) bool { return s.Phase == Connected }

func TestConnectsAndCountsTraffic(t *testing.T) {
	w := connect(t, false, newServer(t).node("one"))
	w.wait("connection", 10*time.Second, isConnected)
	w.mustDownload()
	w.wait("statistics", 5*time.Second, func(s Status) bool {
		return s.DownTotal >= payload && s.Address == "203.0.113.24" && s.Country == "NL" && s.Latency["one"] > 0
	})
	w.wait("silence", 5*time.Second, func(s Status) bool { return s.Down == 0 })
}

func TestMovesToTheReserveWhenTheServerDies(t *testing.T) {
	first, second := newServer(t), newServer(t)
	w := connect(t, true, first.node("one"), second.node("two"))
	w.wait("connection", 10*time.Second, isConnected)
	w.mustDownload()
	first.stop()
	started := time.Now()
	w.tunnel.SetInteractive(true)
	w.wait("failover", 40*time.Second, func(s Status) bool {
		return s.Active == "two" && s.Reserve && s.Phase == Connected
	})
	t.Logf("failover took %s", time.Since(started))
	w.mustDownload()
	if total := w.tunnel.Status().DownTotal; total < payload {
		t.Fatalf("traffic before the failover is lost: %d", total)
	}
}

func TestRecoversWhenTheOnlyServerComesBack(t *testing.T) {
	only := newServer(t)
	w := connect(t, false, only.node("one"))
	w.wait("connection", 10*time.Second, isConnected)
	only.stop()
	w.wait("outage", 40*time.Second, func(s Status) bool { return s.Phase == Reconnecting })
	only.start()
	w.wait("recovery", 40*time.Second, isConnected)
	w.mustDownload()
}

func TestSurvivesNetworkChanges(t *testing.T) {
	w := connect(t, false, newServer(t).node("one"))
	w.wait("connection", 10*time.Second, isConnected)
	for range 10 {
		w.tunnel.SetNetwork(false)
		w.tunnel.SetNetwork(true)
	}
	w.tunnel.SetNetwork(false)
	w.wait("offline", time.Second, func(s Status) bool { return s.Phase == Offline })
	w.tunnel.SetNetwork(true)
	w.wait("connection after a network change", 10*time.Second, isConnected)
	w.mustDownload()
}

func TestSelectsANode(t *testing.T) {
	w := connect(t, true, newServer(t).node("one"), newServer(t).node("two"))
	w.wait("connection", 10*time.Second, isConnected)
	if err := w.tunnel.Select("two"); err != nil {
		t.Fatal(err)
	}
	w.wait("selected node", 10*time.Second, func(s Status) bool { return s.Active == "two" && s.Phase == Connected })
	if w.tunnel.Select("three") == nil {
		t.Fatal("an unknown node was selected")
	}
	w.mustDownload()
}

func TestMeasures(t *testing.T) {
	site := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusNoContent) }))
	defer site.Close()
	dead := newServer(t)
	dead.stop()
	nodes := []config.Node{newServer(t).node("alive"), dead.node("dead")}
	for _, tcp := range []bool{true, false} {
		if got := Measure(nodes, tcp, []string{site.URL}); got["alive"] <= 0 || got["dead"] != -1 {
			t.Fatalf("tcp=%v: %v", tcp, got)
		}
	}
}

func TestCheckExplainsWhatIsWrong(t *testing.T) {
	node := config.Node{ID: "x", Profile: profile.Profile{Protocol: profile.VLESS, Address: "203.0.113.5", Port: 1, Credential: userID}}
	if err := Check(Session{Nodes: []config.Node{node}}); err == nil {
		t.Fatal("an unprotected connection to a public address was accepted")
	}
}

func TestSoak(t *testing.T) {
	if testing.Short() {
		t.Skip("takes a minute")
	}
	first, second := newServer(t), newServer(t)
	w := connect(t, true, first.node("one"), second.node("two"))
	w.wait("connection", 10*time.Second, isConnected)
	ctx, cancel := context.WithTimeout(context.Background(), time.Minute)
	defer cancel()
	failed, done := 0, 0
	for ctx.Err() == nil {
		if done%40 == 20 {
			w.tunnel.SetNetwork(true)
		}
		if w.download() != nil {
			failed++
		}
		done++
		time.Sleep(20 * time.Millisecond)
	}
	if failed > done/20 {
		t.Fatalf("%d of %d downloads failed", failed, done)
	}
	t.Logf("%d of %d downloads failed", failed, done)
}
