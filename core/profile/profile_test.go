package profile

import (
	"encoding/base64"
	"testing"
)

const uuid = "11111111-1111-4111-8111-111111111111"

// Pin is the SHA-256 digest used in the links below.
const pin = "d2a9f1a3c1b2d2a9f1a3c1b2d2a9f1a3c1b2d2a9f1a3c1b2d2a9f1a3c1b2aabb"

var links = map[string]Profile{
	"vless://" + uuid + "@203.0.113.5:443?encryption=none&security=reality&sni=www.microsoft.com&fp=chrome&pbk=key&sid=ab12&type=xhttp&path=%2Fapi&mode=auto#Kitsune%20%7C%20Phone": {
		Protocol: VLESS, Name: "Kitsune | Phone", Address: "203.0.113.5", Port: 443, Credential: uuid, Encryption: "none",
		Security: "reality", ServerName: "www.microsoft.com", Fingerprint: "chrome", PublicKey: "key", ShortID: "ab12",
		Transport: "xhttp", Path: "/api", Mode: "auto",
	},
	"vless://" + uuid + "@[2001:db8::1]:443?encryption=none&security=tls&type=tcp&flow=xtls-rprx-vision&sni=a.example#v6": {
		Protocol: VLESS, Name: "v6", Address: "2001:db8::1", Port: 443, Credential: uuid, Encryption: "none",
		Security: "tls", ServerName: "a.example", Flow: "xtls-rprx-vision",
	},
	"trojan://pass%3Aword@a.example:443?security=tls&type=ws&host=cdn.example&path=%2Fws#Trojan": {
		Protocol: Trojan, Name: "Trojan", Address: "a.example", Port: 443, Credential: "pass:word",
		Security: "tls", Transport: "ws", Host: "cdn.example", Path: "/ws",
	},
	"ss://YWVzLTI1Ni1nY206c2VjcmV0@203.0.113.5:8388#Shadow": {
		Protocol: Shadowsocks, Name: "Shadow", Address: "203.0.113.5", Port: 8388, Method: "aes-256-gcm", Credential: "secret",
	},
	"hysteria2://main:pw@203.0.113.5:8443/?sni=bing.com&insecure=1&pinSHA256=" + pin + "&obfs=salamander&obfs-password=fox#Backup": {
		Protocol: Hysteria2, Name: "Backup", Address: "203.0.113.5", Port: 8443, Credential: "main:pw", Security: "tls",
		ServerName: "bing.com", Insecure: true, CertPin: pin, ObfsPassword: "fox",
	},
	"hy2://pw@a.example:443,20000-30000?sni=a.example#Hop": {
		Protocol: Hysteria2, Name: "Hop", Address: "a.example", Port: 443, Credential: "pw", Security: "tls",
		ServerName: "a.example", PortRange: "443,20000-30000",
	},
	"wireguard://cHJpdmF0ZQ%3D%3D@203.0.113.5:51820?publickey=cHVi%2Bw%3D%3D&address=10.0.0.2%2F32&reserved=1%2C2%2C3&mtu=1280#WG": {
		Protocol: WireGuard, Name: "WG", Address: "203.0.113.5", Port: 51820, PrivateKey: "cHJpdmF0ZQ==",
		PublicKey: "cHVi+w==", LocalAddress: "10.0.0.2/32", Reserved: "1,2,3", MTU: 1280,
	},
	"socks://dXNlcjpwYXNz@203.0.113.5:1080#Socks": {
		Protocol: Socks, Name: "Socks", Address: "203.0.113.5", Port: 1080, Username: "user", Credential: "pass",
	},
	"https://user:pass@proxy.example:8443#Proxy": {
		Protocol: HTTP, Name: "Proxy", Address: "proxy.example", Port: 8443, Username: "user", Credential: "pass", Security: "tls",
	},
	"masque://user:pass@m.example:443?path=%2Fm#Masque": {
		Protocol: Masque, Name: "Masque", Address: "m.example", Port: 443, Username: "user", Credential: "pass",
		Security: "tls", Transport: "masque", Path: "/m",
	},
}

func TestLinksSurviveARoundTrip(t *testing.T) {
	for link, want := range links {
		got, err := ParseLink(link)
		if err != nil {
			t.Errorf("%s: %v", link, err)
			continue
		}
		if *got != want {
			t.Errorf("%s:\n got %+v\nwant %+v", link, *got, want)
		}
		exported, err := got.Link()
		if err != nil {
			t.Errorf("%s: %v", link, err)
			continue
		}
		again, err := ParseLink(exported)
		if err != nil || *again != want {
			t.Errorf("exported %s:\n got %+v %v\nwant %+v", exported, again, err, want)
		}
	}
}

func TestVMess(t *testing.T) {
	body := `{"v":"2","ps":"VM","add":"a.example","port":"443","id":"` + uuid + `","aid":0,"net":"grpc","type":"multi","path":"svc","tls":"tls","sni":"a.example"}`
	p, err := ParseLink("vmess://" + base64.StdEncoding.EncodeToString([]byte(body)))
	if err != nil {
		t.Fatal(err)
	}
	if p.ServiceName != "svc" || p.Mode != "multi" || p.Port != 443 || p.Security != "tls" {
		t.Fatalf("%+v", p)
	}
	link, _ := p.Link()
	again, err := ParseLink(link)
	if err != nil {
		t.Fatal(err)
	}
	p.Method = "auto"
	if *again != *p {
		t.Fatalf("\n got %+v\nwant %+v", again, p)
	}
}

func TestRejectsWhatCannotWork(t *testing.T) {
	for _, link := range []string{
		"", "hello", "ftp://a.example", "vless://@a.example:443", "vless://" + uuid + "@a.example",
		"https://a.example/subscription", "ss://broken", "vmess://broken",
		"vmess://" + base64.StdEncoding.EncodeToString([]byte(`{"add":"a","port":1,"id":"x","aid":64}`)),
	} {
		if p, err := ParseLink(link); err == nil {
			t.Errorf("%q was accepted as %+v", link, p)
		}
	}
	p, err := ParseLink("hy2://pw@a.example:443?insecure=1")
	if err != nil {
		t.Fatal(err)
	}
	if p.Validate() == nil {
		t.Error("a profile without certificate checks needs a pin")
	}
}

func TestImportsMixedText(t *testing.T) {
	text := "# comment\nss://YWVzLTI1Ni1nY206c2VjcmV0@203.0.113.5:8388#A\r\nvless://broken\nhy2://pw@a.example:443#B\n"
	for _, body := range []string{text, base64.StdEncoding.EncodeToString([]byte(text))} {
		profiles, skipped := Import(body)
		if len(profiles) != 2 || skipped != 1 {
			t.Fatalf("got %d profiles, skipped %d", len(profiles), skipped)
		}
	}
	profiles, _ := Import(`[{"remarks":"Full","outbounds":[{"protocol":"freedom"}]},{"outbounds":[]}]`)
	if len(profiles) != 1 || profiles[0].Name != "Full" || profiles[0].Protocol != Custom {
		t.Fatalf("%+v", profiles)
	}
}

func TestImportsWireGuardFile(t *testing.T) {
	profiles, _ := Import("[Interface]\nPrivateKey = aaa=\nAddress = 10.0.0.2/32, fd00::2/128\n\n[Peer]\nPublicKey = bbb=\nEndpoint = 203.0.113.5:51820\nAllowedIPs = 0.0.0.0/0\n")
	if len(profiles) != 1 || profiles[0].Endpoint() != "203.0.113.5:51820" || profiles[0].LocalAddress != "10.0.0.2/32,fd00::2/128" {
		t.Fatalf("%+v", profiles)
	}
}
