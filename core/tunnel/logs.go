package tunnel

import (
	"strings"
	"sync"
	"sync/atomic"
	"time"
)

const logLines = 500

// logBuffer keeps the most recent log lines in memory.
type logBuffer struct {
	mu      sync.Mutex
	lines   []string
	verbose atomic.Bool
}

func (b *logBuffer) add(line string) {
	b.mu.Lock()
	defer b.mu.Unlock()
	if len(b.lines) >= logLines {
		b.lines = append(b.lines[:0], b.lines[logLines/5:]...)
	}
	b.lines = append(b.lines, time.Now().Format("15:04:05 ")+line)
}

func (b *logBuffer) text() string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return strings.Join(b.lines, "\n")
}
