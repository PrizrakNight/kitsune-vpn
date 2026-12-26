// Command fetch downloads a URL and prints the status, the size and the start of the body.
// The end-to-end test runs it on the emulator, because Android has no such tool.
package main

import (
	"context"
	"flag"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"time"
)

func main() {
	address := flag.String("to", "", "connect to this address whatever the URL says")
	server := flag.String("dns", "172.19.0.2:53", "DNS server to ask")
	timeout := flag.Duration("timeout", 4*time.Second, "time limit")
	flag.Parse()

	dialer := net.Dialer{Resolver: &net.Resolver{PreferGo: true, Dial: func(ctx context.Context, network, _ string) (net.Conn, error) {
		return new(net.Dialer).DialContext(ctx, network, *server)
	}}}
	transport := &http.Transport{DialContext: func(ctx context.Context, network, target string) (net.Conn, error) {
		if *address != "" {
			target = *address
		}
		return dialer.DialContext(ctx, network, target)
	}}
	client := http.Client{Timeout: *timeout, Transport: transport}
	response, err := client.Get(flag.Arg(0))
	if err != nil {
		fmt.Println("error:", err)
		os.Exit(1)
	}
	defer response.Body.Close()
	start, _ := io.ReadAll(io.LimitReader(response.Body, 64))
	rest, err := io.Copy(io.Discard, response.Body)
	if err != nil {
		fmt.Println("error:", err)
		os.Exit(1)
	}
	fmt.Printf("%d %d %s\n", response.StatusCode, int64(len(start))+rest, start)
}
