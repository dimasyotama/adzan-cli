//go:build !windows

package audio

import (
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"testing"
	"time"
)

// Concurrent Plays (scheduled adhan + `adzan test`) must not orphan a process
// that Stop can no longer reach.
func TestConcurrentPlayLeavesNoOrphan(t *testing.T) {
	pids := filepath.Join(t.TempDir(), "pids")
	orig := commandFor
	commandFor = func(string) ([]string, error) {
		return []string{"sh", "-c", "echo $$ >> " + pids + "; exec sleep 30"}, nil
	}
	t.Cleanup(func() { commandFor = orig })

	p := New()
	sound := tempSound(t)
	var wg sync.WaitGroup
	for i := 0; i < 8; i++ {
		wg.Add(1)
		go func() { defer wg.Done(); _ = p.Play(sound) }()
	}
	wg.Wait()
	time.Sleep(300 * time.Millisecond) // let every shell write its pid
	p.Stop()
	time.Sleep(300 * time.Millisecond) // let reapers collect the killed

	data, err := os.ReadFile(pids)
	if err != nil {
		t.Fatal(err)
	}
	for _, f := range strings.Fields(string(data)) {
		pid, _ := strconv.Atoi(f)
		if syscall.Kill(pid, 0) == nil {
			t.Errorf("pid %d still playing after Stop", pid)
			_ = syscall.Kill(pid, syscall.SIGKILL)
		}
	}
}
