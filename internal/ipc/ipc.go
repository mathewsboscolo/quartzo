package ipc

import (
	"bufio"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"os"
	"time"

	"github.com/mathewsboscolo/quartzo/internal/config"
)

const DefaultSocket = "/var/run/quartzo.sock"

func SocketPath() string {
	if p := os.Getenv("QUARTZO_SOCKET"); p != "" {
		return p
	}
	return DefaultSocket
}

type Request struct {
	Cmd      string           `json:"cmd"`
	Minutes  int              `json:"minutes,omitempty"`
	Mode     string           `json:"mode,omitempty"`
	Hard     bool             `json:"hard,omitempty"`
	Name     string           `json:"name,omitempty"`
	Kind     string           `json:"kind,omitempty"`
	Value    string           `json:"value,omitempty"`
	Schedule *config.Schedule `json:"schedule,omitempty"`
	Until    time.Time        `json:"until,omitzero"`
	Remote   bool             `json:"remote,omitempty"`
}

var WaitDelay = 15 * time.Second

const ConfirmWindow = 60 * time.Second

type Status struct {
	Version    string    `json:"version"`
	Active     bool      `json:"active"`
	Mode       string    `json:"mode,omitempty"`
	Hard       bool      `json:"hard"`
	Name       string    `json:"name,omitempty"`
	ScheduleID string    `json:"schedule_id,omitempty"`
	StartedAt  time.Time `json:"started_at,omitzero"`
	EndsAt     time.Time `json:"ends_at,omitzero"`
	BreakUntil time.Time `json:"break_until,omitzero"`
	Blocks     int       `json:"blocks"`

	Pending        string    `json:"pending,omitempty"`
	PendingReadyAt time.Time `json:"pending_ready_at,omitzero"`
	PendingUntil   time.Time `json:"pending_until,omitzero"`

	Sites     []string          `json:"sites"`
	Apps      []string          `json:"apps"`
	Schedules []config.Schedule `json:"schedules"`

	LastBlocked   string    `json:"last_blocked,omitempty"`
	LastBlockedAt time.Time `json:"last_blocked_at,omitzero"`
	BlockSeq      uint64    `json:"block_seq,omitempty"`

	History []Entry `json:"history,omitempty"`
}

type Entry struct {
	Name       string    `json:"name,omitempty"`
	Mode       string    `json:"mode"`
	ScheduleID string    `json:"schedule_id,omitempty"`
	StartedAt  time.Time `json:"started_at"`
	EndedAt    time.Time `json:"ended_at"`
	PlannedEnd time.Time `json:"planned_end"`
	BreakSecs  int       `json:"break_secs,omitempty"`
	Completed  bool      `json:"completed"`
	Blocks     int       `json:"blocks,omitempty"`
}

func (e Entry) Focus() time.Duration {
	return max(e.EndedAt.Sub(e.StartedAt)-time.Duration(e.BreakSecs)*time.Second, 0)
}

func (s Status) Remaining() time.Duration {
	if !s.Active {
		return 0
	}
	return max(time.Until(s.EndsAt), 0)
}

func (s Status) OnBreak() bool { return s.Active && time.Now().Before(s.BreakUntil) }

type Response struct {
	OK     bool    `json:"ok"`
	Error  string  `json:"error,omitempty"`
	Status *Status `json:"status,omitempty"`
}

var ErrDaemonDown = errors.New("the Quartzo service is not running (install it with: sudo quartzo install)")

func Call(req Request) (*Status, error) {
	conn, err := net.DialTimeout("unix", SocketPath(), 2*time.Second)
	if err != nil {
		return nil, ErrDaemonDown
	}
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(5 * time.Second))
	if err := json.NewEncoder(conn).Encode(req); err != nil {
		return nil, err
	}
	line, err := bufio.NewReader(conn).ReadBytes('\n')
	if err != nil {
		return nil, fmt.Errorf("daemon response: %w", err)
	}
	var resp Response
	if err := json.Unmarshal(line, &resp); err != nil {
		return nil, err
	}
	if !resp.OK {
		return resp.Status, errors.New(resp.Error)
	}
	return resp.Status, nil
}
