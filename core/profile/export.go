package profile

import (
	"encoding/base64"
	"encoding/json"
	"net"
	"net/url"
	"strconv"
	"strings"
)

// Link returns the share link of p, or [ErrUnknown] for profiles that have none.
func (p *Profile) Link() (string, error) {
	switch p.Protocol {
	case VLESS, Trojan:
		q := p.streamQuery()
		if p.Protocol == VLESS {
			q.Set("encryption", orDefault(p.Encryption, "none"))
		}
		set(q, "flow", p.Flow)
		return p.url(p.Protocol, url.User(p.Credential), q), nil
	case VMess:
		return p.vmessLink()
	case Shadowsocks:
		user := base64.RawURLEncoding.EncodeToString([]byte(p.Method + ":" + p.Credential))
		return p.url("ss", url.User(user), p.streamQuery()), nil
	case Hysteria2:
		q := url.Values{}
		set(q, "sni", p.ServerName)
		set(q, "alpn", p.ALPN)
		set(q, "pinSHA256", p.CertPin)
		if p.Insecure {
			q.Set("insecure", "1")
		}
		if p.ObfsPassword != "" {
			q.Set("obfs", "salamander")
			q.Set("obfs-password", p.ObfsPassword)
		}
		set(q, "mport", p.PortRange)
		setInt(q, "mportHopInt", p.HopInterval)
		setInt(q, "upmbps", p.UpMbps)
		setInt(q, "downmbps", p.DownMbps)
		user := url.User(p.Credential)
		if name, password, ok := strings.Cut(p.Credential, ":"); ok {
			user = url.UserPassword(name, password)
		}
		return p.url("hysteria2", user, q), nil
	case WireGuard:
		q := url.Values{}
		set(q, "publickey", p.PublicKey)
		set(q, "presharedkey", p.PreSharedKey)
		set(q, "address", p.LocalAddress)
		set(q, "reserved", p.Reserved)
		setInt(q, "mtu", p.MTU)
		return p.url("wireguard", url.User(p.PrivateKey), q), nil
	case Socks, HTTP, Masque:
		scheme := p.Protocol
		q := p.streamQuery()
		if p.Protocol == HTTP && p.Security == "tls" {
			scheme = "https"
		}
		if p.Protocol != Socks {
			q.Del("security")
			q.Del("type")
		}
		var user *url.Userinfo
		if p.Username != "" || p.Credential != "" {
			user = url.UserPassword(p.Username, p.Credential)
		}
		return p.url(scheme, user, q), nil
	}
	return "", ErrUnknown
}

func (p *Profile) url(scheme string, user *url.Userinfo, q url.Values) string {
	u := url.URL{Scheme: scheme, User: user, Host: p.Endpoint(), RawQuery: q.Encode(), Fragment: p.Name}
	return u.String()
}

func (p *Profile) streamQuery() url.Values {
	q := url.Values{}
	transport := orDefault(p.Transport, "tcp")
	if transport != "tcp" || p.Security != "" || p.Protocol == VLESS {
		q.Set("type", transport)
	}
	set(q, "headerType", p.HeaderType)
	set(q, "host", p.Host)
	set(q, "path", p.Path)
	set(q, "mode", p.Mode)
	set(q, "extra", p.Extra)
	set(q, "serviceName", p.ServiceName)
	set(q, "authority", p.Authority)
	set(q, "security", p.Security)
	set(q, "sni", p.ServerName)
	set(q, "fp", p.Fingerprint)
	set(q, "alpn", p.ALPN)
	set(q, "pbk", p.PublicKey)
	set(q, "sid", p.ShortID)
	set(q, "spx", p.SpiderX)
	set(q, "pqv", p.MLDSA65)
	set(q, "ech", p.ECH)
	set(q, "pcs", p.CertPin)
	set(q, "vcn", p.CertName)
	if p.Insecure {
		q.Set("allowInsecure", "1")
	}
	return q
}

func (p *Profile) vmessLink() (string, error) {
	v := vmessLink{
		Version: "2", Name: p.Name, Address: p.Address, Port: strconv.Itoa(p.Port), ID: p.Credential, AlterID: "0",
		Method: orDefault(p.Method, "auto"), Network: orDefault(p.Transport, "tcp"), Type: p.HeaderType,
		Host: p.Host, Path: p.Path, TLS: p.Security, SNI: p.ServerName, ALPN: p.ALPN, FP: p.Fingerprint, Pin: p.CertPin,
	}
	if p.Insecure {
		v.Insecure = "1"
	}
	switch p.Transport {
	case "grpc":
		v.Path, v.Host, v.Type = p.ServiceName, p.Authority, p.Mode
	case "xhttp":
		v.Type = p.Mode
	}
	data, err := json.Marshal(v)
	if err != nil {
		return "", err
	}
	return "vmess://" + base64.StdEncoding.EncodeToString(data), nil
}

func set(q url.Values, key, value string) {
	if value != "" {
		q.Set(key, value)
	}
}

func setInt(q url.Values, key string, value int) {
	if value != 0 {
		q.Set(key, strconv.Itoa(value))
	}
}

func orDefault(value, fallback string) string {
	if value == "" {
		return fallback
	}
	return value
}

// isIP reports whether host is an IP address rather than a domain.
func isIP(host string) bool { return net.ParseIP(host) != nil }
