// Package profile describes a single VPN endpoint and converts it to and from share links
// and Xray outbounds.
package profile

import (
	"errors"
	"net"
	"strconv"
)

// Protocols a profile can use.
const (
	VLESS       = "vless"
	VMess       = "vmess"
	Trojan      = "trojan"
	Shadowsocks = "shadowsocks"
	Hysteria2   = "hysteria2"
	WireGuard   = "wireguard"
	Socks       = "socks"
	HTTP        = "http"
	Masque      = "masque"
	// Custom is a complete Xray config written by hand or by a server.
	Custom = "custom"
)

// Profile is a flat description of an endpoint. Empty fields mean "use the default".
type Profile struct {
	Protocol string `json:"protocol"`
	Name     string `json:"name,omitempty"`
	Address  string `json:"address,omitempty"`
	Port     int    `json:"port,omitempty"`

	// Credential is a user ID (VLESS, VMess), a password or an auth string.
	Credential string `json:"credential,omitempty"`
	Username   string `json:"username,omitempty"`
	// Method is the cipher of Shadowsocks and VMess.
	Method     string `json:"method,omitempty"`
	Flow       string `json:"flow,omitempty"`
	Encryption string `json:"encryption,omitempty"`

	Transport   string `json:"transport,omitempty"`
	HeaderType  string `json:"headerType,omitempty"`
	Host        string `json:"host,omitempty"`
	Path        string `json:"path,omitempty"`
	Mode        string `json:"mode,omitempty"`
	Extra       string `json:"extra,omitempty"`
	ServiceName string `json:"serviceName,omitempty"`
	Authority   string `json:"authority,omitempty"`

	Security    string `json:"security,omitempty"`
	ServerName  string `json:"serverName,omitempty"`
	Fingerprint string `json:"fingerprint,omitempty"`
	ALPN        string `json:"alpn,omitempty"`
	PublicKey   string `json:"publicKey,omitempty"`
	ShortID     string `json:"shortId,omitempty"`
	SpiderX     string `json:"spiderX,omitempty"`
	MLDSA65     string `json:"mldsa65,omitempty"`
	ECH         string `json:"ech,omitempty"`
	// CertPin holds comma-separated SHA-256 digests of trusted certificates.
	CertPin string `json:"certPin,omitempty"`
	// CertName lists names the certificate may have instead of ServerName.
	CertName string `json:"certName,omitempty"`
	// Insecure records that a link asked to skip certificate checks. Xray no longer allows that,
	// so such a profile needs a CertPin.
	Insecure bool `json:"insecure,omitempty"`

	ObfsPassword string `json:"obfsPassword,omitempty"`
	// PortRange lists ports Hysteria2 hops over, such as "20000-30000,31000".
	PortRange   string `json:"portRange,omitempty"`
	HopInterval int    `json:"hopInterval,omitempty"`
	UpMbps      int    `json:"upMbps,omitempty"`
	DownMbps    int    `json:"downMbps,omitempty"`

	PrivateKey   string `json:"privateKey,omitempty"`
	PreSharedKey string `json:"preSharedKey,omitempty"`
	LocalAddress string `json:"localAddress,omitempty"`
	Reserved     string `json:"reserved,omitempty"`
	MTU          int    `json:"mtu,omitempty"`

	// Config is the Xray config of a [Custom] profile.
	Config string `json:"config,omitempty"`
}

// ErrUnknown is returned for text that is not a supported link or config.
var ErrUnknown = errors.New("unsupported link")

// Endpoint returns the address with the port.
func (p *Profile) Endpoint() string {
	return net.JoinHostPort(p.Address, strconv.Itoa(p.Port))
}

// Validate reports the first missing or invalid field.
func (p *Profile) Validate() error {
	if p.Protocol == Custom {
		if p.Config == "" {
			return errors.New("config is empty")
		}
		return nil
	}
	if p.Address == "" {
		return errors.New("address is empty")
	}
	if p.Port < 1 || p.Port > 65535 {
		return errors.New("port is out of range")
	}
	switch p.Protocol {
	case VLESS, VMess, Trojan, Shadowsocks, Hysteria2:
		if p.Credential == "" {
			return errors.New("credential is empty")
		}
	case WireGuard:
		if p.PrivateKey == "" || p.PublicKey == "" {
			return errors.New("key is empty")
		}
	case Socks, HTTP, Masque:
	default:
		return ErrUnknown
	}
	if p.Protocol == Shadowsocks && p.Method == "" {
		return errors.New("cipher is empty")
	}
	if p.Insecure && p.CertPin == "" {
		return errors.New("certificate check is disabled, a certificate pin is required")
	}
	return nil
}
