package profile

import (
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net/url"
	"strconv"
	"strings"
)

// ParseLink reads one share link.
func ParseLink(link string) (*Profile, error) {
	link = strings.TrimSpace(link)
	scheme, rest, found := strings.Cut(link, "://")
	if !found {
		return nil, ErrUnknown
	}
	var p *Profile
	var err error
	switch strings.ToLower(scheme) {
	case "vless":
		p, err = parseStandard(link, VLESS)
	case "trojan":
		p, err = parseStandard(link, Trojan)
	case "vmess":
		if strings.Contains(rest, "@") {
			p, err = parseStandard(link, VMess)
		} else {
			p, err = parseVMess(rest)
		}
	case "ss":
		p, err = parseShadowsocks(rest)
	case "hysteria2", "hy2":
		p, err = parseHysteria2(rest)
	case "wireguard", "wg":
		p, err = parseWireGuard(link)
	case "socks", "socks5":
		p, err = parseProxy(link, Socks)
	case "http", "https":
		p, err = parseProxy(link, HTTP)
	case "masque":
		p, err = parseProxy(link, Masque)
	default:
		return nil, ErrUnknown
	}
	if err != nil {
		return nil, err
	}
	if p.Name == "" {
		p.Name = p.Address
	}
	if p.Insecure && p.CertPin == "" {
		return p, nil
	}
	return p, p.Validate()
}

// parseURL parses a link and returns its host, port, query and name.
func parseURL(link string) (*url.URL, *Profile, error) {
	u, err := url.Parse(link)
	if err != nil {
		return nil, nil, fmt.Errorf("malformed link: %w", withoutURL(err))
	}
	port := 0
	if u.Port() != "" {
		if port, err = strconv.Atoi(u.Port()); err != nil {
			return nil, nil, fmt.Errorf("invalid port")
		}
	}
	return u, &Profile{Address: u.Hostname(), Port: port, Name: u.Fragment}, nil
}

// withoutURL drops the link from a parse error, because links contain credentials.
func withoutURL(err error) error {
	if e, ok := err.(*url.Error); ok {
		return e.Err
	}
	return err
}

func parseStandard(link, protocol string) (*Profile, error) {
	u, p, err := parseURL(link)
	if err != nil {
		return nil, err
	}
	p.Protocol = protocol
	if u.User != nil {
		p.Credential = u.User.Username()
		if password, ok := u.User.Password(); ok && protocol == Trojan {
			p.Credential += ":" + password
		}
	}
	q := u.Query()
	readStream(p, q)
	p.Flow = q.Get("flow")
	p.Encryption = q.Get("encryption")
	switch protocol {
	case VMess:
		p.Method, p.Encryption = p.Encryption, ""
	case Trojan:
		if p.Security == "" {
			p.Security = "tls"
		}
		if p.Port == 0 {
			p.Port = 443
		}
	}
	return p, nil
}

func readStream(p *Profile, q url.Values) {
	first := func(keys ...string) string {
		for _, key := range keys {
			if v := q.Get(key); v != "" {
				return v
			}
		}
		return ""
	}
	p.Transport = normalTransport(q.Get("type"))
	p.HeaderType = q.Get("headerType")
	p.Host = q.Get("host")
	p.Path = q.Get("path")
	p.Mode = q.Get("mode")
	p.Extra = q.Get("extra")
	p.ServiceName = q.Get("serviceName")
	p.Authority = q.Get("authority")
	if p.Transport == "kcp" && p.Path == "" {
		p.Path = q.Get("seed")
	}
	p.Security = q.Get("security")
	if p.Security == "none" {
		p.Security = ""
	}
	p.ServerName = first("sni", "peer")
	p.Fingerprint = q.Get("fp")
	p.ALPN = q.Get("alpn")
	p.PublicKey = q.Get("pbk")
	p.ShortID = q.Get("sid")
	p.SpiderX = q.Get("spx")
	p.MLDSA65 = q.Get("pqv")
	p.ECH = q.Get("ech")
	p.CertPin = normalPin(first("pcs", "pinSHA256"))
	p.CertName = q.Get("vcn")
	p.Insecure = isTrue(first("allowInsecure", "insecure"))
}

func normalTransport(name string) string {
	switch strings.ToLower(name) {
	case "", "tcp", "raw":
		return ""
	case "splithttp":
		return "xhttp"
	case "mkcp":
		return "kcp"
	case "websocket":
		return "ws"
	default:
		return strings.ToLower(name)
	}
}

func normalPin(pin string) string {
	return strings.ToLower(strings.ReplaceAll(pin, ":", ""))
}

func isTrue(v string) bool {
	switch strings.ToLower(v) {
	case "1", "true", "yes":
		return true
	}
	return false
}

// vmessLink is the base64 JSON body of a vmess:// link. Numbers may be written as strings.
type vmessLink struct {
	Name     string `json:"ps"`
	Address  string `json:"add"`
	Port     any    `json:"port"`
	ID       string `json:"id"`
	Method   string `json:"scy"`
	Network  string `json:"net"`
	Type     string `json:"type"`
	Host     string `json:"host"`
	Path     string `json:"path"`
	TLS      string `json:"tls"`
	SNI      string `json:"sni"`
	ALPN     string `json:"alpn"`
	FP       string `json:"fp"`
	Insecure any    `json:"insecure,omitempty"`
	Pin      string `json:"pcs,omitempty"`
	Version  string `json:"v"`
	AlterID  any    `json:"aid"`
}

func parseVMess(body string) (*Profile, error) {
	body, _, _ = strings.Cut(body, "#")
	data, err := decodeBase64(body)
	if err != nil {
		return nil, fmt.Errorf("malformed vmess link")
	}
	var v vmessLink
	if err := json.Unmarshal(data, &v); err != nil {
		return nil, fmt.Errorf("malformed vmess link")
	}
	if aid := fmt.Sprint(v.AlterID); v.AlterID != nil && aid != "0" && aid != "" {
		return nil, fmt.Errorf("vmess with alterId is no longer supported by Xray")
	}
	port, _ := strconv.Atoi(fmt.Sprint(v.Port))
	p := &Profile{
		Protocol: VMess, Name: v.Name, Address: v.Address, Port: port, Credential: v.ID, Method: v.Method,
		Transport: normalTransport(v.Network), Host: v.Host, Path: v.Path,
		ServerName: v.SNI, ALPN: v.ALPN, Fingerprint: v.FP, CertPin: normalPin(v.Pin),
		Insecure: v.Insecure != nil && isTrue(fmt.Sprint(v.Insecure)),
	}
	switch p.Transport {
	case "grpc":
		p.ServiceName, p.Path = v.Path, ""
		p.Authority, p.Host = v.Host, ""
		p.Mode = v.Type
	case "xhttp":
		p.Mode = v.Type
	default:
		p.HeaderType = v.Type
	}
	if v.TLS == "tls" || v.TLS == "reality" {
		p.Security = v.TLS
	}
	return p, nil
}

func parseShadowsocks(rest string) (*Profile, error) {
	body, fragment, _ := strings.Cut(rest, "#")
	body, query, _ := strings.Cut(body, "?")
	body = strings.TrimSuffix(body, "/")
	if !strings.Contains(body, "@") {
		data, err := decodeBase64(body)
		if err != nil {
			return nil, fmt.Errorf("malformed shadowsocks link")
		}
		body = string(data)
	}
	at := strings.LastIndex(body, "@")
	if at < 0 {
		return nil, fmt.Errorf("malformed shadowsocks link")
	}
	user, err := url.PathUnescape(body[:at])
	if err != nil {
		return nil, fmt.Errorf("malformed shadowsocks link")
	}
	if !strings.Contains(user, ":") {
		data, err := decodeBase64(user)
		if err != nil {
			return nil, fmt.Errorf("malformed shadowsocks link")
		}
		user = string(data)
	}
	method, password, _ := strings.Cut(user, ":")
	_, p, err := parseURL("ss://" + body[at+1:])
	if err != nil {
		return nil, err
	}
	values, _ := url.ParseQuery(query)
	if values.Get("plugin") != "" {
		return nil, fmt.Errorf("shadowsocks plugins are not supported")
	}
	readStream(p, values)
	p.Protocol, p.Method, p.Credential = Shadowsocks, method, password
	if p.Name, err = url.PathUnescape(fragment); err != nil {
		p.Name = fragment
	}
	return p, nil
}

func parseHysteria2(rest string) (*Profile, error) {
	// A port list such as 443,20000-30000 is valid in these links but not in a URL.
	authority, tail := rest, ""
	if i := strings.IndexAny(rest, "/?#"); i >= 0 {
		authority, tail = rest[:i], rest[i:]
	}
	ports := ""
	if i := strings.LastIndex(authority, ":"); i > strings.LastIndexAny(authority, "]@") &&
		strings.ContainsAny(authority[i:], ",-") {
		ports = authority[i+1:]
		first, _, _ := strings.Cut(ports, ",")
		first, _, _ = strings.Cut(first, "-")
		authority = authority[:i+1] + first
	}
	u, p, err := parseURL("hysteria2://" + authority + tail)
	if err != nil {
		return nil, err
	}
	p.Protocol = Hysteria2
	if u.User != nil {
		p.Credential = u.User.Username()
		if password, ok := u.User.Password(); ok {
			p.Credential += ":" + password
		}
	}
	if p.Port == 0 {
		p.Port = 443
	}
	q := u.Query()
	readStream(p, q)
	p.Security, p.Transport = "tls", ""
	switch q.Get("obfs") {
	case "", "none":
	case "salamander":
		p.ObfsPassword = q.Get("obfs-password")
	default:
		return nil, fmt.Errorf("unsupported hysteria2 obfuscation")
	}
	if p.PortRange = q.Get("mport"); p.PortRange == "" {
		p.PortRange = ports
	}
	p.HopInterval, _ = strconv.Atoi(strings.TrimSuffix(q.Get("mportHopInt"), "s"))
	p.UpMbps = leadingInt(q.Get("upmbps"))
	p.DownMbps = leadingInt(q.Get("downmbps"))
	return p, nil
}

func leadingInt(s string) int {
	end := 0
	for end < len(s) && s[end] >= '0' && s[end] <= '9' {
		end++
	}
	n, _ := strconv.Atoi(s[:end])
	return n
}

func parseWireGuard(link string) (*Profile, error) {
	u, p, err := parseURL(link)
	if err != nil {
		return nil, err
	}
	p.Protocol = WireGuard
	if u.User != nil {
		p.PrivateKey = u.User.Username()
	}
	q := u.Query()
	key := func(names ...string) string {
		for _, name := range names {
			if v := q.Get(name); v != "" {
				return strings.ReplaceAll(v, " ", "+")
			}
		}
		return ""
	}
	p.PublicKey = key("publickey", "publicKey")
	p.PreSharedKey = key("presharedkey", "preSharedKey")
	p.LocalAddress = q.Get("address")
	p.Reserved = q.Get("reserved")
	p.MTU, _ = strconv.Atoi(q.Get("mtu"))
	return p, nil
}

func parseProxy(link, protocol string) (*Profile, error) {
	u, p, err := parseURL(link)
	if err != nil {
		return nil, err
	}
	if protocol == HTTP && (u.User == nil && u.Fragment == "" || p.Port == 0) {
		return nil, ErrUnknown
	}
	p.Protocol = protocol
	readStream(p, u.Query())
	if u.Scheme == "https" || protocol == Masque {
		p.Security = "tls"
	}
	if protocol == Masque {
		p.Transport = "masque"
		if p.Port == 0 {
			p.Port = 443
		}
	}
	if u.User != nil {
		p.Username = u.User.Username()
		password, ok := u.User.Password()
		if !ok {
			if data, err := decodeBase64(p.Username); err == nil && strings.Contains(string(data), ":") {
				p.Username, password, _ = strings.Cut(string(data), ":")
			}
		}
		p.Credential = password
	}
	return p, nil
}

// decodeBase64 accepts the standard and URL alphabets with or without padding.
func decodeBase64(s string) ([]byte, error) {
	s = strings.NewReplacer("-", "+", "_", "/", "\n", "", "\r", "", " ", "").Replace(strings.TrimSpace(s))
	return base64.RawStdEncoding.DecodeString(strings.TrimRight(s, "="))
}
