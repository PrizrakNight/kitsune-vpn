// Package config builds complete Xray client configs from profiles and app settings.
package config

import (
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"strings"

	"github.com/PrizrakNight/kitsune-vpn/core/profile"
)

// Tags of the generated config that the tunnel refers to.
const (
	TunTag      = "tun"
	LocalTag    = "local"
	DirectTag   = "direct"
	BlockTag    = "block"
	AdsTag      = "ads"
	DNSTag      = "dns-out"
	BalancerTag = "active"
	NodePrefix  = "node-"
)

// Object is a JSON object of an Xray config.
type Object = map[string]any

// Routing modes.
const (
	// Smart sends local sites directly and everything else through the VPN.
	Smart = "smart"
	// All sends everything through the VPN.
	All = "all"
)

// Settings are the client settings that end up in the Xray config.
type Settings struct {
	Mode string `json:"mode"`
	// Tun is false in the proxy-only mode.
	Tun      bool `json:"tun"`
	MTU      int  `json:"mtu"`
	IPv6     bool `json:"ipv6"`
	BlockAds bool `json:"blockAds"`
	Sniffing bool `json:"sniffing"`
	FakeDNS  bool `json:"fakeDns"`
	// RemoteDNS is asked through the VPN, DirectDNS answers for sites that bypass it.
	RemoteDNS []string          `json:"remoteDns"`
	DirectDNS string            `json:"directDns"`
	Hosts     map[string]string `json:"hosts"`
	Rules     []Rule            `json:"rules"`
	Fragment  Fragment          `json:"fragment"`
	Local     LocalProxy        `json:"local"`
	LogLevel  string            `json:"logLevel"`
}

// Rule sends matching traffic to "proxy", "direct" or "block".
type Rule struct {
	Name     string   `json:"name"`
	Enabled  bool     `json:"enabled"`
	Outbound string   `json:"outbound"`
	Domains  []string `json:"domains"`
	IPs      []string `json:"ips"`
	Port     string   `json:"port"`
	Network  string   `json:"network"`
	Protocol []string `json:"protocol"`
}

// Fragment splits the TLS handshake into pieces to get past simple filters.
type Fragment struct {
	Enabled  bool   `json:"enabled"`
	Packets  string `json:"packets"`
	Length   string `json:"length"`
	Interval string `json:"interval"`
}

// LocalProxy is an optional SOCKS and HTTP proxy for apps and devices that need one.
type LocalProxy struct {
	Enabled  bool   `json:"enabled"`
	Port     int    `json:"port"`
	LAN      bool   `json:"lan"`
	Username string `json:"username"`
	Password string `json:"password"`
}

// Node is a profile that takes part in a session.
type Node struct {
	ID      string          `json:"id"`
	Profile profile.Profile `json:"profile"`
	// Via lists profiles the connection is relayed through, nearest to the phone first.
	Via []profile.Profile `json:"via"`
}

// Tag returns the outbound tag of the node with the given index.
func Tag(index int) string { return fmt.Sprintf("%s%d", NodePrefix, index) }

var localDomains = []string{
	"domain:ru", "domain:su", "domain:xn--p1ai", "domain:xn--d1acj3b",
	"domain:yandex.net", "domain:vk.com", "domain:userapi.com",
}

// Build returns the Xray config for the given nodes.
func Build(nodes []Node, s Settings) ([]byte, error) {
	if len(nodes) == 0 {
		return nil, errors.New("no profiles")
	}
	if nodes[0].Profile.Protocol == profile.Custom {
		return adapt([]byte(nodes[0].Profile.Config), s)
	}
	outbounds, err := nodeOutbounds(nodes, s)
	if err != nil {
		return nil, err
	}
	direct := Object{"tag": DirectTag, "protocol": "freedom"}
	if !s.IPv6 {
		direct["streamSettings"] = Object{"sockopt": Object{"domainStrategy": "UseIPv4"}}
	}
	outbounds = append(outbounds, direct, blocker(BlockTag), blocker(AdsTag), Object{"tag": DNSTag, "protocol": "dns"})
	if s.Fragment.Enabled {
		outbounds = append(outbounds, fragmentDialer(s.Fragment))
	}
	config := Object{
		"log":       Object{"loglevel": orDefault(s.LogLevel, "warning"), "access": "none"},
		"stats":     Object{},
		"policy":    statsPolicy(),
		"dns":       dns(s),
		"inbounds":  inbounds(s),
		"outbounds": outbounds,
		"routing":   routing(s),
	}
	if s.FakeDNS {
		config["fakedns"] = fakePools(s)
	}
	return json.Marshal(config)
}

func nodeOutbounds(nodes []Node, s Settings) ([]Object, error) {
	var outbounds []Object
	for i, node := range nodes {
		if node.Profile.Protocol == profile.Custom {
			return nil, errors.New("a custom config cannot be combined with other profiles")
		}
		chain := append(slices.Clone(node.Via), node.Profile)
		previous := ""
		if s.Fragment.Enabled {
			previous = "fragment"
		}
		for hop := range chain {
			tag := Tag(i)
			if hop < len(chain)-1 {
				tag = fmt.Sprintf("via-%d-%d", i, hop)
			}
			out, err := chain[hop].Outbound(tag)
			if err != nil {
				return nil, fmt.Errorf("%s: %w", chain[hop].Name, err)
			}
			if previous != "" && !(previous == "fragment" && chain[hop].Protocol == profile.Hysteria2) {
				relayThrough(out, previous)
			}
			previous = tag
			outbounds = append(outbounds, out)
		}
	}
	return outbounds, nil
}

func relayThrough(outbound Object, tag string) {
	stream, _ := outbound["streamSettings"].(Object)
	if stream == nil {
		stream = Object{}
		outbound["streamSettings"] = stream
	}
	stream["sockopt"] = Object{"dialerProxy": tag}
}

// blocker drops traffic. Xray is removing the dedicated "blackhole" protocol.
func blocker(tag string) Object {
	return Object{"tag": tag, "protocol": "freedom", "settings": Object{
		"firewall": []Object{{"action": "block", "network": "tcp,udp"}},
	}}
}

func fragmentDialer(f Fragment) Object {
	return Object{"tag": "fragment", "protocol": "freedom", "streamSettings": Object{
		"finalmask": Object{"tcp": []Object{{"type": "fragment", "settings": Object{
			"packets": orDefault(f.Packets, "tlshello"),
			"length":  orDefault(f.Length, "50-100"),
			"delay":   orDefault(f.Interval, "10-20"),
		}}}},
	}}
}

func statsPolicy() Object {
	return Object{
		"levels": Object{"0": Object{"connIdle": 300, "handshake": 8}},
		"system": Object{
			"statsInboundUplink": true, "statsInboundDownlink": true,
			"statsOutboundUplink": true, "statsOutboundDownlink": true,
		},
	}
}

func inbounds(s Settings) []Object {
	sniffing := Object{"enabled": s.Sniffing || s.FakeDNS, "destOverride": []string{"http", "tls", "quic"}, "routeOnly": false}
	if s.FakeDNS {
		sniffing["destOverride"] = []string{"fakedns", "http", "tls", "quic"}
	}
	var list []Object
	if s.Tun {
		list = append(list, tunInbound(s, sniffing))
	}
	if s.Local.Enabled || !s.Tun {
		listen := "127.0.0.1"
		if s.Local.LAN {
			listen = "0.0.0.0"
		}
		settings := Object{"auth": "noauth", "udp": true}
		if s.Local.Password != "" {
			settings["auth"] = "password"
			settings["users"] = []Object{{"user": s.Local.Username, "pass": s.Local.Password}}
		}
		port := s.Local.Port
		if port == 0 {
			port = 10808
		}
		list = append(list, Object{
			"tag": LocalTag, "listen": listen, "port": port, "protocol": "socks",
			"settings": settings, "sniffing": sniffing,
		})
	}
	return list
}

func tunInbound(s Settings, sniffing Object) Object {
	return Object{
		"tag": TunTag, "protocol": "tun", "settings": Object{"name": "kitsune", "mtu": mtu(s)}, "sniffing": sniffing,
	}
}

func mtu(s Settings) int {
	if s.MTU < 1280 || s.MTU > 9000 {
		return 1500
	}
	return s.MTU
}

func dns(s Settings) Object {
	remote := s.RemoteDNS
	if len(remote) == 0 {
		remote = []string{"https://1.1.1.1/dns-query", "https://8.8.8.8/dns-query"}
	}
	var servers []any
	if s.FakeDNS {
		servers = append(servers, "fakedns")
	}
	if domains := directDomains(s); len(domains) > 0 {
		direct := dnsServer(orDefault(s.DirectDNS, "77.88.8.8"))
		direct["domains"], direct["skipFallback"], direct["tag"] = domains, true, "dns-direct"
		servers = append([]any{direct}, servers...)
	}
	for _, address := range remote {
		server := dnsServer(address)
		server["tag"] = "dns-remote"
		servers = append(servers, server)
	}
	strategy := "UseIPv4"
	if s.IPv6 {
		strategy = "UseIP"
	}
	object := Object{"servers": servers, "queryStrategy": strategy, "serveStale": true, "serveExpiredTTL": 3600}
	if len(s.Hosts) > 0 {
		object["hosts"] = s.Hosts
	}
	return object
}

// dnsServer accepts a URL, an address or an address with a port.
func dnsServer(address string) Object {
	if !strings.Contains(address, "://") {
		if host, port, ok := splitHostPort(address); ok {
			return Object{"address": host, "port": port}
		}
	}
	return Object{"address": address}
}

func directDomains(s Settings) []string {
	var domains []string
	if s.Mode == Smart {
		domains = append(domains, localDomains...)
	}
	for _, rule := range s.Rules {
		if rule.Enabled && rule.Outbound == DirectTag {
			domains = append(domains, rule.Domains...)
		}
	}
	return domains
}

func fakePools(s Settings) []Object {
	pools := []Object{{"ipPool": "198.18.0.0/15", "poolSize": 32768}}
	if s.IPv6 {
		pools = append(pools, Object{"ipPool": "fc00::/18", "poolSize": 32768})
	}
	return pools
}

func routing(s Settings) Object {
	rules := []Object{
		{"inboundTag": []string{TunTag, LocalTag}, "port": "53", "outboundTag": DNSTag},
		{"inboundTag": []string{"dns-direct"}, "outboundTag": DirectTag},
		{"inboundTag": []string{"dns-remote"}, "balancerTag": BalancerTag},
	}
	for _, rule := range s.Rules {
		if object := userRule(rule); object != nil {
			rules = append(rules, object)
		}
	}
	if s.BlockAds {
		rules = append(rules, Object{"domain": []string{"geosite:category-ads-all"}, "outboundTag": AdsTag})
	}
	if !s.IPv6 {
		rules = append(rules, Object{"ip": []string{"::/0"}, "outboundTag": BlockTag})
	}
	rules = append(rules, Object{"ip": []string{"geoip:private"}, "outboundTag": DirectTag})
	if s.Mode == Smart {
		rules = append(rules,
			Object{"domain": localDomains, "outboundTag": DirectTag},
			Object{"ip": []string{"geoip:ru"}, "outboundTag": DirectTag},
		)
	}
	rules = append(rules, Object{"network": "tcp,udp", "balancerTag": BalancerTag})
	strategy := "AsIs"
	if s.Mode == Smart || slices.ContainsFunc(s.Rules, func(r Rule) bool { return r.Enabled && len(r.IPs) > 0 }) {
		strategy = "IPIfNonMatch"
	}
	return Object{
		"domainStrategy": strategy,
		"rules":          rules,
		"balancers":      []Object{{"tag": BalancerTag, "selector": []string{NodePrefix}}},
	}
}

func userRule(rule Rule) Object {
	if !rule.Enabled {
		return nil
	}
	object := Object{}
	if len(rule.Domains) > 0 {
		object["domain"] = rule.Domains
	}
	if len(rule.IPs) > 0 {
		object["ip"] = rule.IPs
	}
	if rule.Port != "" {
		object["port"] = rule.Port
	}
	if rule.Network != "" {
		object["network"] = rule.Network
	}
	if len(rule.Protocol) > 0 {
		object["protocol"] = rule.Protocol
	}
	if len(object) == 0 {
		return nil
	}
	switch rule.Outbound {
	case DirectTag, BlockTag:
		object["outboundTag"] = rule.Outbound
	default:
		object["balancerTag"] = BalancerTag
	}
	return object
}

func orDefault(value, fallback string) string {
	if value == "" {
		return fallback
	}
	return value
}
