package phone

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"sort"
	"strings"
	"time"

	"github.com/xixo/xixo/link/internal/extract"
)

const (
	MessagesFolder = "Messages"
	CallsFolder    = "Calls"
	kept           = ".md"
	mostPages      = 400
	mostNamed      = 3
	shortCode      = 6
)

type Keeper struct {
	Home string
	Out  string
	Work string
	Run  extract.Runner
	Zone *time.Location
}

func (k Keeper) Messages(ctx context.Context) (int, error) {
	all, err := paged(func(after int64) ([]Message, int64, error) {
		found, err := Messages(ctx, k.Run, filepath.Join(k.Home, MessagesDatabase), k.Work, after)
		if err != nil || len(found) == 0 {
			return nil, after, err
		}

		return found, found[len(found)-1].ID, nil
	})
	if err != nil {
		return 0, err
	}

	return k.settle(MessagesFolder, Conversations(all, k.zone()))
}

func (k Keeper) Calls(ctx context.Context) (int, error) {
	all, err := paged(func(after int64) ([]Call, int64, error) {
		found, err := Calls(ctx, k.Run, filepath.Join(k.Home, CallsDatabase), k.Work, after)
		if err != nil || len(found) == 0 {
			return nil, after, err
		}

		return found, found[len(found)-1].ID, nil
	})
	if err != nil {
		return 0, err
	}

	return k.settle(CallsFolder, CallLogs(all, k.zone()))
}

func (k Keeper) Forget(folder string) error {
	return os.RemoveAll(filepath.Join(k.Out, folder))
}

func (k Keeper) zone() *time.Location {
	if k.Zone != nil {
		return k.Zone
	}

	return time.Local
}

func paged[T any](read func(after int64) ([]T, int64, error)) ([]T, error) {
	all, after := []T{}, int64(0)

	for range mostPages {
		found, last, err := read(after)
		if err != nil {
			return nil, err
		}

		all = append(all, found...)

		if len(found) < MostRead {
			break
		}

		after = last
	}

	return all, nil
}

func (k Keeper) settle(folder string, files map[string]string) (int, error) {
	root := filepath.Join(k.Out, folder)
	changed := 0

	for name, text := range files {
		path := filepath.Join(root, name)

		if held, err := os.ReadFile(path); err == nil && bytes.Equal(held, []byte(text)) {
			continue
		}

		if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
			return changed, err
		}

		waiting := filepath.Join(filepath.Dir(path), "."+filepath.Base(path)+".tmp")
		if err := os.WriteFile(waiting, []byte(text), 0o600); err != nil {
			return changed, err
		}

		if err := os.Rename(waiting, path); err != nil {
			return changed, err
		}

		changed++
	}

	stale := []string{}

	filepath.WalkDir(root, func(path string, entry os.DirEntry, err error) error {
		if err != nil || entry.IsDir() || filepath.Ext(path) != kept {
			return nil
		}

		if name, err := filepath.Rel(root, path); err == nil {
			if _, wanted := files[filepath.ToSlash(name)]; !wanted {
				stale = append(stale, path)
			}
		}

		return nil
	})

	for _, path := range stale {
		if os.Remove(path) == nil {
			changed++
			os.Remove(filepath.Dir(path))
		}
	}

	return changed, nil
}

func Conversations(all []Message, zone *time.Location) map[string]string {
	chats := map[string][]Message{}

	for _, message := range all {
		if message.Unsent || (message.Text == "" && message.Attachments == 0) {
			continue
		}

		chats[message.Chat] = append(chats[message.Chat], message)
	}

	files := map[string]string{}

	for chat, held := range chats {
		with := titled(held)
		if with == "" || coded(with) {
			continue
		}

		slices.SortStableFunc(held, func(a, b Message) int { return a.At.Compare(b.At) })

		folder := named(with) + " " + marked(chat)
		months := map[string][]Message{}

		for _, message := range held {
			month := message.At.In(zone).Format("2006-01")
			months[month] = append(months[month], message)
		}

		for month, within := range months {
			files[folder+"/"+named(with)+" "+month+kept] = conversation(with, within, zone)
		}
	}

	return files
}

func conversation(with string, held []Message, zone *time.Location) string {
	var text strings.Builder

	fmt.Fprintf(&text, "# Messages with %s, %s\n", with, held[0].At.In(zone).Format("January 2006"))

	day := ""

	for _, message := range held {
		at := message.At.In(zone)

		if on := at.Format("Monday, January 2, 2006"); on != day {
			day = on
			fmt.Fprintf(&text, "\n## %s\n\n", day)
		}

		who := message.From
		if message.Mine {
			who = "Me"
		} else if who == "" {
			who = with
		}

		said := strings.ReplaceAll(message.Text, "\n", "\n  ")

		switch {
		case said == "" && message.Attachments == 1:
			said = "(1 attachment)"
		case said == "":
			said = fmt.Sprintf("(%d attachments)", message.Attachments)
		case message.Attachments == 1:
			said += " (1 attachment)"
		case message.Attachments > 1:
			said += fmt.Sprintf(" (%d attachments)", message.Attachments)
		}

		if message.Edited {
			said += " (edited)"
		}

		fmt.Fprintf(&text, "- %s %s: %s\n", at.Format("15:04"), who, said)
	}

	return text.String()
}

func CallLogs(all []Call, zone *time.Location) map[string]string {
	months := map[string][]Call{}

	for _, call := range all {
		if call.At.IsZero() {
			continue
		}

		month := call.At.In(zone).Format("2006-01")
		months[month] = append(months[month], call)
	}

	files := map[string]string{}

	for month, held := range months {
		slices.SortStableFunc(held, func(a, b Call) int { return a.At.Compare(b.At) })

		var text strings.Builder

		fmt.Fprintf(&text, "# Calls, %s\n", held[0].At.In(zone).Format("January 2006"))

		day := ""

		for _, call := range held {
			at := call.At.In(zone)

			if on := at.Format("Monday, January 2, 2006"); on != day {
				day = on
				fmt.Fprintf(&text, "\n## %s\n\n", day)
			}

			fmt.Fprintf(&text, "- %s %s\n", at.Format("15:04"), call.Line())
		}

		files["Calls "+month+kept] = text.String()
	}

	return files
}

func (c Call) Line() string {
	who := c.With
	if c.Name != "" && c.With != "" {
		who = c.Name + " (" + c.With + ")"
	} else if c.Name != "" {
		who = c.Name
	} else if who == "" {
		who = "an unknown number"
	}

	kind := "call"

	switch c.Kind {
	case "facetime video":
		kind = "FaceTime video call"
	case "facetime audio":
		kind = "FaceTime audio call"
	}

	switch {
	case c.Missed():
		return fmt.Sprintf("Missed %s from %s", kind, who)
	case c.Outgoing && !c.Answered:
		return fmt.Sprintf("Unanswered %s to %s", kind, who)
	case c.Outgoing:
		return fmt.Sprintf("%s to %s, %s", upper(kind), who, lasted(c.Seconds))
	default:
		return fmt.Sprintf("%s from %s, %s", upper(kind), who, lasted(c.Seconds))
	}
}

func upper(text string) string {
	return strings.ToUpper(text[:1]) + text[1:]
}

func lasted(seconds float64) string {
	whole := int(seconds + 0.5)

	switch {
	case whole >= 3600:
		return fmt.Sprintf("%d h %d min", whole/3600, whole%3600/60)
	case whole >= 60:
		return fmt.Sprintf("%d min %d s", whole/60, whole%60)
	default:
		return fmt.Sprintf("%d s", whole)
	}
}

func titled(held []Message) string {
	for _, message := range held {
		if message.ChatName != "" {
			return message.ChatName
		}
	}

	senders := []string{}

	for _, message := range held {
		if message.From != "" && !message.Mine && !slices.Contains(senders, message.From) {
			senders = append(senders, message.From)
		}
	}

	sort.Strings(senders)

	switch {
	case len(senders) == 0:
		return held[0].With
	case len(senders) == 1:
		return senders[0]
	case len(senders) > mostNamed:
		return fmt.Sprintf("%s, and %d more", strings.Join(senders[:mostNamed], ", "), len(senders)-mostNamed)
	default:
		return strings.Join(senders, ", ")
	}
}

func coded(with string) bool {
	if len(with) == 0 || len(with) > shortCode {
		return false
	}

	for _, letter := range with {
		if letter < '0' || letter > '9' {
			return false
		}
	}

	return true
}

func named(with string) string {
	var held strings.Builder

	for _, letter := range with {
		switch {
		case letter == '/' || letter == '\\' || letter == ':' || letter < ' ' || letter == 0x7f:
			held.WriteRune('_')
		default:
			held.WriteRune(letter)
		}
	}

	name := strings.Trim(strings.TrimSpace(held.String()), ".")
	if len(name) > 80 {
		name = strings.TrimSpace(string([]rune(name)[:min(len([]rune(name)), 60)]))
	}

	if name == "" {
		return "Conversation"
	}

	return name
}

func marked(chat string) string {
	sum := sha256.Sum256([]byte(chat))

	return hex.EncodeToString(sum[:3])
}
