package schedule

import (
	"slices"
	"strings"
	"time"

	"github.com/nwverse/persona/server/internal/prompts"
	"github.com/nwverse/persona/server/internal/textfmt"
)

// TodoOwner returns a resident linked task's origin, supervisor and explicit scope without a store read.
type TodoOwner func(id string) (origin, supervisor, direction string)

type missedSnapshotCandidate struct {
	at         time.Time
	row        prompts.SnapshotMiss
	runOrigin  string
	taskSource string
	todoID     string
}

// FillSnapshotMissesForContext recomputes missed runs at context render time so ownership filtering happens before
// the total and six-row cap. Main keeps the complete view; another conversation only sees runs it owns. A background
// or unknown-space reader gets none through this path.
func (c *Component) FillSnapshotMissesForContext(now time.Time, viewer string, full, enabled bool, owner TodoOwner, out *prompts.Snapshot) {
	if out == nil {
		return
	}
	if !enabled {
		out.Missed, out.MissedTotal = nil, 0
		return
	}
	// Do not retain the shared snapshot's unfiltered rows if the warm schedule cannot be read.
	if !full {
		out.Missed, out.MissedTotal = nil, 0
	}
	sc := &c.sched
	if !sc.Mu.TryLock() {
		return
	}
	if !sc.Loaded {
		sc.Mu.Unlock()
		return
	}
	out.Missed, out.MissedTotal = nil, 0
	loc := now.Location()
	since := time.Date(now.Year(), now.Month(), now.Day()-1, 18, 0, 0, 0, loc)
	misses := sc.MissedRuns(since)
	candidates := make([]missedSnapshotCandidate, 0, len(misses))
	for _, r := range misses {
		task := Task{}
		if at := sc.IndexLocked(r.RefID); at >= 0 {
			task = sc.Tasks[at]
		}
		candidates = append(candidates, missedSnapshotCandidate{
			at:         r.At,
			row:        prompts.SnapshotMiss{At: r.At.In(loc), Label: textfmt.Clip(r.Title, 30), Why: textfmt.Clip(textfmt.OneLine(r.Error), 60), Skipped: r.Status == RunSkipped},
			runOrigin:  r.OriginSessionID,
			taskSource: task.SessionID,
			todoID:     missedRunTodoID(task, r),
		})
	}
	sc.Mu.Unlock()

	slices.SortStableFunc(candidates, func(a, b missedSnapshotCandidate) int { return b.at.Compare(a.at) })
	for _, candidate := range candidates {
		if !full && !missVisibleToViewer(candidate, viewer, owner) {
			continue
		}
		out.MissedTotal++
		if len(out.Missed) < 6 {
			out.Missed = append(out.Missed, candidate.row)
		}
	}
}

func missedRunTodoID(task Task, run ScheduleRun) string {
	todoID := strings.TrimSpace(run.TodoID)
	if todoID == "" && run.TodoProgress != nil {
		todoID = strings.TrimSpace(run.TodoProgress.TodoID)
	}
	if todoID == "" {
		todoID = strings.TrimSpace(task.TodoID)
	}
	return todoID
}

func missVisibleToViewer(candidate missedSnapshotCandidate, viewer string, owner TodoOwner) bool {
	if viewer == "" {
		return false
	}
	if candidate.runOrigin == viewer || candidate.taskSource == viewer {
		return true
	}
	if candidate.todoID == "" || owner == nil {
		return false
	}
	origin, supervisor, direction := owner(candidate.todoID)
	if machine, session, ok := strings.Cut(supervisor, "/"); ok && machine != "" && session != "" {
		supervisor = session
	}
	return origin == viewer || supervisor == viewer || direction == viewer
}
