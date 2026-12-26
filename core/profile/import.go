package profile

import (
	"encoding/json"
	"strings"
)

// Import reads everything Kitsune understands from text: share links one per line, the same in base64
// (the usual subscription body), an Xray config or a list of them, and a WireGuard .conf file.
// Lines that look like links but cannot be read are counted in skipped.
func Import(text string) (profiles []Profile, skipped int) {
	text = strings.TrimSpace(strings.TrimPrefix(text, "\ufeff"))
	switch {
	case text == "":
		return nil, 0
	case strings.HasPrefix(text, "[Interface]") || strings.Contains(text, "\n[Interface]"):
		if p, err := parseWireGuardFile(text); err == nil {
			return []Profile{*p}, 0
		}
		return nil, 1
	case text[0] == '{' || text[0] == '[':
		return importJSON(text)
	case !strings.Contains(text, "://"):
		data, err := decodeBase64(text)
		if err != nil || !strings.Contains(string(data), "://") && !strings.HasPrefix(strings.TrimSpace(string(data)), "{") {
			return nil, 0
		}
		return Import(string(data))
	}
	for line := range strings.Lines(text) {
		line = strings.TrimSpace(line)
		if !strings.Contains(line, "://") {
			continue
		}
		p, err := ParseLink(line)
		if p == nil || err != nil {
			skipped++
			continue
		}
		profiles = append(profiles, *p)
	}
	return profiles, skipped
}

func importJSON(text string) (profiles []Profile, skipped int) {
	var configs []json.RawMessage
	if text[0] == '[' {
		if json.Unmarshal([]byte(text), &configs) != nil {
			return nil, 1
		}
	} else {
		configs = []json.RawMessage{json.RawMessage(text)}
	}
	for _, raw := range configs {
		var config struct {
			Remarks   string            `json:"remarks"`
			Outbounds []json.RawMessage `json:"outbounds"`
		}
		if json.Unmarshal(raw, &config) != nil || len(config.Outbounds) == 0 {
			skipped++
			continue
		}
		name := config.Remarks
		if name == "" {
			name = "Xray"
		}
		profiles = append(profiles, Profile{Protocol: Custom, Name: name, Config: string(raw)})
	}
	return profiles, skipped
}

func parseWireGuardFile(text string) (*Profile, error) {
	p := &Profile{Protocol: WireGuard}
	section, peers := "", 0
	for line := range strings.Lines(text) {
		line, _, _ = strings.Cut(line, "#")
		line = strings.TrimSpace(line)
		if strings.HasPrefix(line, "[") {
			section = strings.ToLower(line)
			if section == "[peer]" {
				peers++
			}
			continue
		}
		key, value, found := strings.Cut(line, "=")
		if !found || peers > 1 {
			continue
		}
		value = strings.TrimSpace(value)
		switch section + strings.ToLower(strings.TrimSpace(key)) {
		case "[interface]privatekey":
			p.PrivateKey = value
		case "[interface]address":
			p.LocalAddress = strings.Join(append(splitList(p.LocalAddress), splitList(value)...), ",")
		case "[interface]mtu":
			p.MTU = leadingInt(value)
		case "[interface]jc", "[interface]jmin", "[interface]s1", "[interface]h1":
			return nil, ErrUnknown
		case "[peer]publickey":
			p.PublicKey = value
		case "[peer]presharedkey":
			p.PreSharedKey = value
		case "[peer]endpoint":
			if i := strings.LastIndex(value, ":"); i > 0 {
				p.Address, p.Port = strings.Trim(value[:i], "[]"), leadingInt(value[i+1:])
			}
		}
	}
	p.Name = p.Address
	return p, p.Validate()
}
