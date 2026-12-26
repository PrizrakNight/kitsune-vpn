package config

import (
	"encoding/json"
	"errors"
	"net"
	"strconv"
)

// adapt turns a hand-written Xray config into one that runs inside the app: the listeners are replaced
// with the TUN interface, traffic statistics are switched on and removed syntax is rewritten.
func adapt(raw []byte, s Settings) ([]byte, error) {
	var config Object
	if err := json.Unmarshal(raw, &config); err != nil {
		return nil, errors.New("the config is not valid JSON")
	}
	outbounds, _ := config["outbounds"].([]any)
	if len(outbounds) == 0 {
		return nil, errors.New("the config has no outbounds")
	}
	for _, entry := range outbounds {
		if outbound, ok := entry.(Object); ok {
			flatten(outbound)
		}
	}
	renameInbounds(config)
	config["inbounds"] = inbounds(s)
	config["stats"] = Object{}
	policy, _ := config["policy"].(Object)
	if policy == nil {
		policy = Object{}
	}
	policy["system"] = statsPolicy()["system"]
	config["policy"] = policy
	config["log"] = Object{"loglevel": orDefault(s.LogLevel, "warning"), "access": "none"}
	return json.Marshal(config)
}

// renameInbounds points rules that match the replaced listeners to the new ones.
func renameInbounds(config Object) {
	replaced := map[string]bool{}
	list, _ := config["inbounds"].([]any)
	for _, entry := range list {
		if inbound, ok := entry.(Object); ok {
			if tag, _ := inbound["tag"].(string); tag != "" {
				replaced[tag] = true
			}
		}
	}
	routing, _ := config["routing"].(Object)
	rules, _ := routing["rules"].([]any)
	for _, entry := range rules {
		rule, ok := entry.(Object)
		if !ok {
			continue
		}
		var tags []string
		switch value := rule["inboundTag"].(type) {
		case string:
			tags = []string{value}
		case []any:
			for _, tag := range value {
				if tag, ok := tag.(string); ok {
					tags = append(tags, tag)
				}
			}
		default:
			continue
		}
		kept := []string{}
		renamed := false
		for _, tag := range tags {
			if replaced[tag] {
				renamed = true
			} else {
				kept = append(kept, tag)
			}
		}
		if renamed {
			kept = append(kept, TunTag, LocalTag)
		}
		rule["inboundTag"] = kept
	}
}

// flatten rewrites the nested "vnext" and "servers" lists that Xray no longer reads.
func flatten(outbound Object) {
	settings, _ := outbound["settings"].(Object)
	if settings == nil {
		return
	}
	for _, key := range []string{"vnext", "servers"} {
		list, _ := settings[key].([]any)
		if len(list) == 0 {
			continue
		}
		server, _ := list[0].(Object)
		if server == nil {
			continue
		}
		delete(settings, key)
		for name, value := range server {
			if name != "users" {
				settings[name] = value
			}
		}
		users, _ := server["users"].([]any)
		if len(users) > 0 {
			if user, ok := users[0].(Object); ok {
				for name, value := range user {
					settings[name] = value
				}
			}
		}
	}
	delete(settings, "alterId")
	delete(outbound, "mux")
	if proxy, ok := outbound["proxySettings"].(Object); ok {
		if tag, ok := proxy["tag"].(string); ok && tag != "" {
			relayThrough(outbound, tag)
		}
		delete(outbound, "proxySettings")
	}
}

func splitHostPort(address string) (string, int, bool) {
	host, port, err := net.SplitHostPort(address)
	if err != nil {
		return "", 0, false
	}
	number, err := strconv.Atoi(port)
	return host, number, err == nil
}
