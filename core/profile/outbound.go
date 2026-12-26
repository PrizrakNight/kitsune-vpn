package profile

import (
	"encoding/json"
	"fmt"
	"strconv"
	"strings"
)

// Object is a JSON object of an Xray config.
type Object = map[string]any

// Outbound builds the Xray outbound of p with the given tag.
func (p *Profile) Outbound(tag string) (Object, error) {
	if err := p.Validate(); err != nil {
		return nil, err
	}
	if p.Protocol == Custom {
		return nil, ErrUnknown
	}
	out := Object{"tag": tag, "protocol": p.Protocol}
	settings := Object{"address": p.Address, "port": p.Port}
	switch p.Protocol {
	case VLESS:
		settings["id"] = p.Credential
		settings["encryption"] = orDefault(p.Encryption, "none")
		put(settings, "flow", p.Flow)
	case VMess:
		settings["id"] = p.Credential
		settings["security"] = orDefault(p.Method, "auto")
	case Trojan:
		settings["password"] = p.Credential
	case Shadowsocks:
		settings["method"], settings["password"] = p.Method, p.Credential
	case Socks, HTTP:
		put(settings, "user", p.Username)
		put(settings, "pass", p.Credential)
	case Hysteria2:
		out["protocol"] = "hysteria"
		settings["version"] = 2
	case WireGuard:
		wireguard, err := p.wireguard()
		if err != nil {
			return nil, err
		}
		out["settings"] = wireguard
		return out, nil
	}
	out["settings"] = settings
	stream, err := p.stream()
	if err != nil {
		return nil, err
	}
	out["streamSettings"] = stream
	return out, nil
}

func (p *Profile) wireguard() (Object, error) {
	peer := Object{"publicKey": p.PublicKey, "endpoint": p.Endpoint(), "keepAlive": 25}
	put(peer, "preSharedKey", p.PreSharedKey)
	settings := Object{"secretKey": p.PrivateKey, "peers": []Object{peer}, "noKernelTun": true}
	if addresses := splitList(p.LocalAddress); len(addresses) > 0 {
		settings["address"] = addresses
	}
	if p.MTU > 0 {
		settings["mtu"] = p.MTU
	}
	if parts := splitList(p.Reserved); len(parts) > 0 {
		reserved := make([]int, len(parts))
		for i, part := range parts {
			n, err := strconv.Atoi(part)
			if err != nil || n < 0 || n > 255 {
				return nil, fmt.Errorf("invalid reserved bytes")
			}
			reserved[i] = n
		}
		settings["reserved"] = reserved
	}
	return settings, nil
}

func (p *Profile) stream() (Object, error) {
	stream := Object{}
	if p.Protocol == Hysteria2 {
		p.hysteriaStream(stream)
	} else if err := p.transportStream(stream); err != nil {
		return nil, err
	}
	switch p.Security {
	case "":
	case "tls":
		stream["security"] = "tls"
		stream["tlsSettings"] = p.tls()
	case "reality":
		stream["security"] = "reality"
		reality := Object{
			"serverName": p.ServerName, "fingerprint": orDefault(p.Fingerprint, "chrome"),
			"publicKey": p.PublicKey, "shortId": p.ShortID, "spiderX": orDefault(p.SpiderX, "/"),
		}
		put(reality, "mldsa65Verify", p.MLDSA65)
		stream["realitySettings"] = reality
	default:
		return nil, fmt.Errorf("unsupported security %q", p.Security)
	}
	return stream, nil
}

func (p *Profile) tls() Object {
	tls := Object{}
	name := p.ServerName
	if name == "" {
		name = p.Host
	}
	if name == "" && !isIP(p.Address) {
		name = p.Address
	}
	put(tls, "serverName", name)
	alpn := splitList(p.ALPN)
	if p.Protocol == Hysteria2 {
		alpn = []string{"h3"}
	} else {
		tls["fingerprint"] = orDefault(p.Fingerprint, "chrome")
	}
	if len(alpn) > 0 {
		tls["alpn"] = alpn
	}
	put(tls, "pinnedPeerCertSha256", p.CertPin)
	put(tls, "verifyPeerCertByName", p.CertName)
	put(tls, "echConfigList", p.ECH)
	return tls
}

func (p *Profile) hysteriaStream(stream Object) {
	stream["network"] = "hysteria"
	stream["hysteriaSettings"] = Object{"version": 2, "auth": p.Credential}
	var masks []Object
	if p.PortRange != "" {
		interval := p.HopInterval
		if interval < 5 {
			interval = 30
		}
		masks = append(masks, Object{"type": "udphop", "settings": Object{
			"mode": "intervalRemote", "interval": interval, "remotePorts": p.PortRange,
		}})
	}
	if p.ObfsPassword != "" {
		masks = append(masks, Object{"type": "salamander", "settings": Object{"password": p.ObfsPassword}})
	}
	mask := Object{}
	if len(masks) > 0 {
		mask["udp"] = masks
	}
	if p.UpMbps > 0 || p.DownMbps > 0 {
		quic := Object{"congestion": "brutal"}
		if p.UpMbps > 0 {
			quic["brutalUp"] = strconv.Itoa(p.UpMbps) + " mbps"
		}
		if p.DownMbps > 0 {
			quic["brutalDown"] = strconv.Itoa(p.DownMbps) + " mbps"
		}
		mask["quicParams"] = quic
	}
	if len(mask) > 0 {
		stream["finalmask"] = mask
	}
}

func (p *Profile) transportStream(stream Object) error {
	settings := Object{}
	switch p.Transport {
	case "":
		stream["network"] = "raw"
		if p.HeaderType == "http" {
			request := Object{"path": splitOr(p.Path, "/")}
			if hosts := splitList(p.Host); len(hosts) > 0 {
				request["headers"] = Object{"Host": hosts}
			}
			stream["rawSettings"] = Object{"header": Object{"type": "http", "request": request}}
		}
	case "xhttp":
		put(settings, "host", p.Host)
		settings["path"] = orDefault(p.Path, "/")
		settings["mode"] = orDefault(p.Mode, "auto")
		if p.Extra != "" {
			if !json.Valid([]byte(p.Extra)) {
				return fmt.Errorf("invalid xhttp extra settings")
			}
			settings["extra"] = json.RawMessage(p.Extra)
		}
		stream["network"], stream["xhttpSettings"] = "xhttp", settings
	case "ws":
		put(settings, "host", p.Host)
		settings["path"] = orDefault(p.Path, "/")
		stream["network"], stream["wsSettings"] = "ws", settings
	case "httpupgrade":
		put(settings, "host", p.Host)
		settings["path"] = orDefault(p.Path, "/")
		stream["network"], stream["httpupgradeSettings"] = "httpupgrade", settings
	case "grpc":
		put(settings, "serviceName", p.ServiceName)
		put(settings, "authority", p.Authority)
		settings["multiMode"] = p.Mode == "multi"
		stream["network"], stream["grpcSettings"] = "grpc", settings
	case "kcp":
		stream["network"], stream["kcpSettings"] = "kcp", settings
		masks := []Object{{"type": "mkcp-legacy", "settings": Object{"value": p.Path}}}
		if p.HeaderType != "" && p.HeaderType != "none" {
			header := Object{"header": p.HeaderType, "value": p.Host}
			masks = append([]Object{{"type": "mkcp-legacy", "settings": header}}, masks...)
		}
		stream["finalmask"] = Object{"udp": masks}
	case "masque":
		put(settings, "host", p.Host)
		put(settings, "path", p.Path)
		put(settings, "user", p.Username)
		put(settings, "pass", p.Credential)
		stream["network"], stream["masqueSettings"] = "masque", settings
	default:
		return fmt.Errorf("unsupported transport %q", p.Transport)
	}
	return nil
}

func put(object Object, key, value string) {
	if value != "" {
		object[key] = value
	}
}

func splitList(s string) []string {
	var list []string
	for part := range strings.SplitSeq(s, ",") {
		if part = strings.TrimSpace(part); part != "" {
			list = append(list, part)
		}
	}
	return list
}

func splitOr(s, fallback string) []string {
	if list := splitList(s); len(list) > 0 {
		return list
	}
	return []string{fallback}
}
