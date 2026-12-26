package config

import (
	"encoding/json"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"

	"github.com/PrizrakNight/kitsune-vpn/core/profile"
)

const (
	uuid = "11111111-1111-4111-8111-111111111111"
	key  = "mJwLCPaKN1mCBcDW0AhkY5a0cHnRyHyxIuAGdnGRRRA"
	pin  = "d2a9f1a3c1b2d2a9f1a3c1b2d2a9f1a3c1b2d2a9f1a3c1b2d2a9f1a3c1b2aabb"
	wg   = "wireguard://GAl2z55U2UzNU5FG%2BLW3kowK%2BBA%2FWGMi1dWYwx20pWk%3D@203.0.113.5:51820?publickey=GAl2z55U2UzNU5FG%2BLW3kowK%2BBA%2FWGMi1dWYwx20pWk%3D&address=10.0.0.2%2F32&reserved=1%2C2%2C3&mtu=1280#WG"
)

var links = map[string]string{
	"reality":     "vless://" + uuid + "@203.0.113.5:443?security=reality&sni=www.microsoft.com&pbk=" + key + "&sid=ab12&type=xhttp&path=%2Fapi&mode=auto",
	"vision":      "vless://" + uuid + "@203.0.113.5:443?security=reality&sni=www.microsoft.com&pbk=" + key + "&sid=ab12&flow=xtls-rprx-vision",
	"xhttp extra": "vless://" + uuid + "@a.example:443?security=tls&type=xhttp&extra=%7B%22xPaddingBytes%22%3A%22100-1000%22%7D",
	"grpc":        "vless://" + uuid + "@a.example:443?security=tls&type=grpc&serviceName=svc&mode=multi&pcs=" + pin,
	"httpupgrade": "vless://" + uuid + "@a.example:443?security=tls&type=httpupgrade&path=%2Fup&host=cdn.example",
	"trojan ws":   "trojan://secret@a.example:443?type=ws&path=%2Fws&host=cdn.example&alpn=http%2F1.1",
	"vmess raw":   "vmess://" + uuid + "@a.example:443?encryption=auto&headerType=http&host=a.example",
	"vmess kcp":   "vmess://" + uuid + "@a.example:443?encryption=auto&type=kcp&headerType=srtp&seed=fox",
	"shadowsocks": "ss://YWVzLTI1Ni1nY206c2VjcmV0@203.0.113.5:8388",
	"hysteria2":   "hy2://main:pw@203.0.113.5:8443?sni=bing.com&insecure=1&pinSHA256=" + pin + "&obfs=salamander&obfs-password=fox",
	"hopping":     "hy2://pw@a.example:443,20000-30000?upmbps=50&downmbps=200",
	"wireguard":   wg,
	"socks":       "socks://dXNlcjpwYXNz@203.0.113.5:1080",
	"https proxy": "https://user:pass@proxy.example:8443",
	"masque":      "masque://user:pass@m.example:443?path=%2Fm",
}

func parse(t *testing.T, link string) profile.Profile {
	t.Helper()
	p, err := profile.ParseLink(link)
	if err != nil {
		t.Fatalf("%s: %v", link, err)
	}
	return *p
}

// verify asks the Xray binary named by KITSUNE_XRAY whether it accepts the config.
func verify(t *testing.T, config []byte) {
	t.Helper()
	xray := os.Getenv("KITSUNE_XRAY")
	if xray == "" {
		t.Skip("KITSUNE_XRAY is not set")
	}
	path := filepath.Join(t.TempDir(), "config.json")
	if err := os.WriteFile(path, config, 0o600); err != nil {
		t.Fatal(err)
	}
	output, err := exec.Command(xray, "run", "-test", "-c", path).CombinedOutput()
	if err != nil || strings.Contains(string(output), "will be removed soon") {
		t.Fatalf("%s\n%s", output, config)
	}
}

func build(t *testing.T, nodes []Node, s Settings) []byte {
	t.Helper()
	config, err := Build(nodes, s)
	if err != nil {
		t.Fatal(err)
	}
	return config
}

func TestEveryProtocol(t *testing.T) {
	for name, link := range links {
		t.Run(name, func(t *testing.T) {
			verify(t, build(t, []Node{{Profile: parse(t, link)}}, Settings{Mode: Smart, Tun: true, Sniffing: true}))
		})
	}
}

func TestSettings(t *testing.T) {
	node := Node{Profile: parse(t, links["reality"])}
	for name, s := range map[string]Settings{
		"smart":      {Mode: Smart, Tun: true, BlockAds: true, Sniffing: true},
		"all":        {Mode: All, Tun: true, IPv6: true, MTU: 1400},
		"fake dns":   {Mode: Smart, Tun: true, FakeDNS: true, IPv6: true, DirectDNS: "1.1.1.1:53"},
		"fragment":   {Mode: All, Tun: true, Fragment: Fragment{Enabled: true}},
		"proxy only": {Mode: All, Local: LocalProxy{Port: 1080, LAN: true, Username: "fox", Password: "pw"}},
		"rules": {Mode: All, Tun: true, Hosts: map[string]string{"router.lan": "192.168.1.1"}, Rules: []Rule{
			{Enabled: true, Outbound: "direct", Domains: []string{"domain:example.org"}},
			{Enabled: true, Outbound: "block", Port: "25", Network: "tcp"},
			{Enabled: true, Outbound: "proxy", IPs: []string{"geoip:ru"}},
			{Enabled: true, Outbound: "block", Protocol: []string{"bittorrent"}},
			{Enabled: true, Outbound: "block"},
			{Enabled: false, Outbound: "block", Domains: []string{"broken:x"}},
		}},
	} {
		t.Run(name, func(t *testing.T) { verify(t, build(t, []Node{node}, s)) })
	}
}

func TestSeveralNodesAndChains(t *testing.T) {
	var nodes []Node
	for _, link := range links {
		nodes = append(nodes, Node{Profile: parse(t, link)})
	}
	nodes[0].Via = []profile.Profile{parse(t, links["trojan ws"]), parse(t, links["socks"])}
	config := build(t, nodes, Settings{Mode: Smart, Tun: true, BlockAds: true})
	if count := strings.Count(string(config), `"tag":"`+NodePrefix); count != len(links) {
		t.Fatalf("%d nodes, want %d", count, len(links))
	}
	verify(t, config)
}

func TestNestedConfigIsRewritten(t *testing.T) {
	custom := `{"remarks":"old","inbounds":[{"tag":"socks","port":10808,"protocol":"socks"}],
		"outbounds":[{"tag":"proxy","protocol":"vless","mux":{"enabled":false},"settings":{"vnext":[{"address":"203.0.113.5","port":443,
			"users":[{"id":"` + uuid + `","encryption":"none"}]}]},"streamSettings":{"network":"xhttp","xhttpSettings":{"path":"/"},
			"security":"reality","realitySettings":{"serverName":"a.example","fingerprint":"chrome","publicKey":"` + key + `","shortId":"ab12"}}},
			{"tag":"direct","protocol":"freedom"}],
		"routing":{"rules":[{"type":"field","inboundTag":["socks"],"port":"53","outboundTag":"direct"}]}}`
	config := build(t, []Node{{Profile: profile.Profile{Protocol: profile.Custom, Config: custom}}}, Settings{Tun: true})
	var parsed struct {
		Routing struct {
			Rules []struct {
				InboundTag []string `json:"inboundTag"`
			} `json:"rules"`
		} `json:"routing"`
	}
	if err := json.Unmarshal(config, &parsed); err != nil {
		t.Fatal(err)
	}
	if tags := parsed.Routing.Rules[0].InboundTag; len(tags) != 2 || tags[0] != TunTag {
		t.Fatalf("inbound tags %v", tags)
	}
	if strings.Contains(string(config), "vnext") {
		t.Fatal("the nested format is still there")
	}
	verify(t, config)
}

func TestRejects(t *testing.T) {
	custom := Node{Profile: profile.Profile{Protocol: profile.Custom, Config: "{}"}}
	good := Node{Profile: parse(t, links["reality"])}
	for name, nodes := range map[string][]Node{
		"no nodes": nil, "empty custom": {custom}, "mixed": {good, custom},
		"no pin": {{Profile: profile.Profile{Protocol: profile.Trojan, Address: "a", Port: 1, Credential: "x", Insecure: true}}},
	} {
		if _, err := Build(nodes, Settings{}); err == nil {
			t.Errorf("%s was accepted", name)
		}
	}
}
