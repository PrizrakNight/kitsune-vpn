package config

import (
	"crypto/ecdh"
	"crypto/rand"
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"encoding/base64"
	"encoding/hex"
	"encoding/pem"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

const siteBytes = 4 << 20

func binary(t *testing.T, variable string) string {
	t.Helper()
	path := os.Getenv(variable)
	if path == "" {
		t.Skip(variable + " is not set")
	}
	return path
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

// run starts a program with the config in a file and stops it at the end of the test.
func run(t *testing.T, name, config string, command ...string) {
	t.Helper()
	path := filepath.Join(t.TempDir(), name)
	if err := os.WriteFile(path, []byte(config), 0o600); err != nil {
		t.Fatal(err)
	}
	process := exec.Command(command[0], append(command[1:], path)...)
	if err := process.Start(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		_ = process.Process.Kill()
		_ = process.Wait()
	})
}

// download fetches the site through a client with the given link. It retries, because the programs
// need a moment to start.
func download(t *testing.T, xray, link string, site *httptest.Server, s Settings) error {
	t.Helper()
	port := freePort(t)
	s.Mode, s.Local = All, LocalProxy{Port: port}
	s.Rules = []Rule{{Enabled: true, Outbound: "proxy", IPs: []string{"127.0.0.1"}}}
	run(t, "client.json", string(build(t, []Node{{Profile: parse(t, link)}}, s)), xray, "run", "-c")
	proxy, _ := url.Parse(fmt.Sprintf("socks5://127.0.0.1:%d", port))
	client := &http.Client{Timeout: 5 * time.Second, Transport: &http.Transport{Proxy: http.ProxyURL(proxy)}}
	var err error
	for range 10 {
		time.Sleep(300 * time.Millisecond)
		var response *http.Response
		if response, err = client.Get(site.URL); err != nil {
			continue
		}
		var n int64
		n, err = io.Copy(io.Discard, response.Body)
		response.Body.Close()
		if err == nil && n == siteBytes {
			return nil
		}
	}
	return err
}

func newSite(t *testing.T) *httptest.Server {
	site := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write(make([]byte, siteBytes))
	}))
	t.Cleanup(site.Close)
	return site
}

// TestReality connects to a server configured like the ones Kitsune installs.
func TestReality(t *testing.T) {
	xray := binary(t, "KITSUNE_XRAY")
	target := httptest.NewUnstartedServer(http.NotFoundHandler())
	target.EnableHTTP2 = true
	target.StartTLS()
	defer target.Close()
	key, err := ecdh.X25519().GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	encode := base64.RawURLEncoding.EncodeToString
	port := freePort(t)
	run(t, "server.json", fmt.Sprintf(`{"log":{"loglevel":"none"},"inbounds":[{"listen":"127.0.0.1","port":%d,"protocol":"vless",
		"settings":{"clients":[{"id":"%s"}],"decryption":"none"},"streamSettings":{"network":"xhttp",
		"xhttpSettings":{"path":"/api","mode":"auto"},"security":"reality","realitySettings":{"target":"%s",
		"serverNames":["example.com"],"privateKey":"%s","shortIds":["ab12"]}}}],
		"outbounds":[{"protocol":"freedom","settings":{"firewall":[{"action":"allow"}]}}]}`,
		port, uuid, target.Listener.Addr(), encode(key.Bytes())), xray, "run", "-c")
	link := fmt.Sprintf("vless://%s@127.0.0.1:%d?security=reality&sni=example.com&pbk=%s&sid=ab12&type=xhttp&path=%%2Fapi&mode=auto",
		uuid, port, encode(key.PublicKey().Bytes()))

	site := newSite(t)
	if err := download(t, xray, link, site, Settings{}); err != nil {
		t.Errorf("plain: %v", err)
	}
	if err := download(t, xray, link, site, Settings{Fragment: Fragment{Enabled: true}}); err != nil {
		t.Errorf("fragmented: %v", err)
	}
	if download(t, xray, strings.Replace(link, "ab12", "cd34", 1), site, Settings{}) == nil {
		t.Error("a wrong short ID was accepted")
	}
}

// TestHysteria2 connects to the original server, with a self-signed certificate and obfuscation.
func TestHysteria2(t *testing.T) {
	xray, hysteria := binary(t, "KITSUNE_XRAY"), binary(t, "KITSUNE_HYSTERIA")
	template := httptest.NewUnstartedServer(nil)
	template.StartTLS()
	certificate := template.TLS.Certificates[0]
	template.Close()
	directory := t.TempDir()
	writePEM(t, filepath.Join(directory, "cert.pem"), "CERTIFICATE", certificate.Certificate[0])
	writeKey(t, filepath.Join(directory, "key.pem"), certificate)
	digest := sha256.Sum256(certificate.Certificate[0])
	pin := hex.EncodeToString(digest[:])
	port := freePort(t)
	run(t, "server.yaml", fmt.Sprintf("listen: 127.0.0.1:%d\ntls:\n  cert: %s/cert.pem\n  key: %s/key.pem\n  sniGuard: disable\n"+
		"auth:\n  type: userpass\n  userpass:\n    main: secret\nobfs:\n  type: salamander\n  salamander:\n    password: foxfox\n",
		port, directory, directory), hysteria, "server", "-c")
	link := fmt.Sprintf("hysteria2://main:secret@127.0.0.1:%d/?sni=bing.com&insecure=1&pinSHA256=%s&obfs=salamander&obfs-password=foxfox", port, pin)

	site := newSite(t)
	if err := download(t, xray, link, site, Settings{}); err != nil {
		t.Errorf("right pin: %v", err)
	}
	wrong := strings.Repeat("ab", sha256.Size)
	if download(t, xray, strings.Replace(link, pin, wrong, 1), site, Settings{}) == nil {
		t.Error("a certificate with another digest was accepted")
	}
	if download(t, xray, strings.Replace(link, "main:secret", "main:guess", 1), site, Settings{}) == nil {
		t.Error("a wrong password was accepted")
	}
}

func writePEM(t *testing.T, path, kind string, data []byte) {
	t.Helper()
	if err := os.WriteFile(path, pem.EncodeToMemory(&pem.Block{Type: kind, Bytes: data}), 0o600); err != nil {
		t.Fatal(err)
	}
}

func writeKey(t *testing.T, path string, certificate tls.Certificate) {
	t.Helper()
	data, err := x509.MarshalPKCS8PrivateKey(certificate.PrivateKey)
	if err != nil {
		t.Fatal(err)
	}
	writePEM(t, path, "PRIVATE KEY", data)
}
