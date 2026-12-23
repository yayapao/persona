// Package i18n is the hub's text for people in the user's language (docs/protocol/i18n.md): pushes, task notifications,
// injected messages, status and error text. Logs, CLI output and prompts for models are not translated here.
//
// Catalogs are locales/<lang>/<namespace>.json, flat "name": "text", embedded in the binary; a key is
// "<namespace>.<name>". Placeholders are {name}; a numeric "count" picks <key>_one / <key>_other when those exist.
// A missing Simplified Chinese entry returns the key itself.
//
//persona:layer library
package i18n

import (
	"context"
	"embed"
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"net/http"
	"path"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"unicode"
	"unicode/utf8"
)

// Lang is an interface language: a directory under locales (docs/protocol/i18n.md "Adding a language").
type Lang string

const (
	ZhHans Lang = "zh-Hans"
	// The legacy codes remain valid on the wire and in saved configuration.
	En Lang = "en"
	Ja Lang = "ja"
)

const Default = ZhHans
const Fallback = Default

//go:embed all:locales/zh-Hans
var files embed.FS

var Langs = []Lang{Default}

func (l Lang) Name() string { return "简体中文" }

// Resolve selects Simplified Chinese for any nonempty language tag.
func Resolve(tag string) Lang {
	if strings.TrimSpace(tag) == "" {
		return ""
	}
	return Default
}

// Match recognizes the current and legacy language tags.
func Match(tag string) Lang {
	primary, _, _ := strings.Cut(strings.ReplaceAll(strings.TrimSpace(tag), "_", "-"), "-")
	switch strings.ToLower(primary) {
	case "zh", "en", "ja":
		return Default
	default:
		return ""
	}
}

// Valid accepts locale values persisted or sent by older clients.
func Valid(l Lang) bool {
	return l == Default || l == En || l == Ja
}

// FromAcceptLanguage resolves an Accept-Language header: its first entry (an app sends just "en"; a browser its whole
// list, most preferred first). "" when there is none or it is "*".
func FromAcceptLanguage(h string) Lang {
	first, _, _ := strings.Cut(h, ",")
	first, _, _ = strings.Cut(first, ";")
	first = strings.TrimSpace(first)
	if first == "" || first == "*" {
		return ""
	}
	return Resolve(first)
}

// FromRequest is the request's Accept-Language, resolved ("" when absent).
func FromRequest(r *http.Request) Lang {
	return FromAcceptLanguage(r.Header.Get("Accept-Language"))
}

type ctxKey struct{}

// With carries a language in a context (the request's, set by the hub's HTTP middleware).
func With(ctx context.Context, l Lang) context.Context {
	if l == "" {
		return ctx
	}
	return context.WithValue(ctx, ctxKey{}, Default)
}

// From is the context's language, "" when none was set.
func From(ctx context.Context) Lang {
	l, _ := ctx.Value(ctxKey{}).(Lang)
	return l
}

// Or keeps an empty fallback for callers that use it to represent an absent locale.
func (l Lang) Or(fallback Lang) Lang {
	if Valid(l) || fallback != "" {
		return Default
	}
	return ""
}

// Read the catalog on first use so short-lived processes avoid parsing it.
var catalogParsed atomic.Bool
var catalog = sync.OnceValue(func() map[string]string {
	cat := loadLang(Default)
	catalogParsed.Store(true)
	return cat
})

// Reverse matching can build its index without retaining a second copy.
func readCatalog(_ Lang) map[string]string {
	if catalogParsed.Load() {
		return catalog()
	}
	return loadLang(Default)
}

// retired is l's _retired.json: earlier wordings of catalog strings, by key, that deployment records and older
// computers still carry. Only the reverse templates read it, so such text still translates; nothing shows it.
func retired(l Lang) map[string][]string {
	if l != Default {
		return nil
	}
	raw, err := files.ReadFile(path.Join("locales", string(l), "_retired.json"))
	if errors.Is(err, fs.ErrNotExist) {
		return nil
	}
	if err != nil {
		panic(err)
	}
	var m map[string][]string
	if err := json.Unmarshal(raw, &m); err != nil {
		panic(fmt.Sprintf("i18n: %s/_retired.json: %v", l, err))
	}
	return m
}

// Retired is l's earlier wordings by key (_retired.json), for a reader outside this package that must still recognise
// text an older version stored or sent: persona-link's saved status and errors (internal/link, #29207).
func Retired(l Lang) map[string][]string { return retired(l) }

func loadLang(l Lang) map[string]string {
	out := map[string]string{}
	entries, err := fs.ReadDir(files, "locales/"+string(l))
	if err != nil {
		panic(fmt.Sprintf("i18n: %s: %v", l, err))
	}
	for _, e := range entries {
		if !strings.HasSuffix(e.Name(), ".json") || strings.HasPrefix(e.Name(), "_") || strings.HasPrefix(e.Name(), ".") {
			continue
		}
		raw, err := files.ReadFile(path.Join("locales", string(l), e.Name()))
		if err != nil {
			panic(err)
		}
		var m map[string]string
		if err := json.Unmarshal(raw, &m); err != nil {
			panic(fmt.Sprintf("i18n: %s/%s: %v", l, e.Name(), err))
		}
		ns := strings.TrimSuffix(e.Name(), ".json")
		for k, v := range m {
			out[ns+"."+k] = v
		}
	}
	return out
}

// Args are a text's placeholder values.
type Args map[string]any

// Verbatim is a source value whose punctuation must survive insertion, such as a quoted name or message.
type Verbatim string

func lookup(key string, args Args) (string, bool) {
	cat := catalog()
	if _, ok := count(args); ok {
		if s, ok := cat[key+"_other"]; ok {
			return s, true
		}
	}
	s, ok := cat[key]
	return s, ok
}

func count(args Args) (int64, bool) {
	switch v := args["count"].(type) {
	case int:
		return int64(v), true
	case int64:
		return v, true
	case int32:
		return int64(v), true
	case float64:
		return int64(v), v == float64(int64(v))
	}
	return 0, false
}

// T returns the Simplified Chinese text with placeholders filled from args.
func T(_ Lang, key string, args ...Args) string {
	var a Args
	if len(args) > 0 {
		a = args[0]
	}
	s, ok := lookup(key, a)
	if !ok {
		return key
	}
	if a == nil {
		return s
	}
	return fill(s, a)
}

// fill replaces each {name} in s (name an ASCII word, [0-9A-Za-z_]+) with a[name]; an unknown name or a brace
// that does not close such a word stays as written. It is the byte-scan form of a `\{(\w+)\}` regexp replace,
// which T runs on every call with args. A value that ends a sentence, filled in right before the text's own
// punctuation ("（{reason}），", "{error}。"), loses its full stop, so the text never reads "。），" or "。。" (#6822);
// the web's interpolate does the same (web/src/i18n/index.ts).
func fill(s string, a Args) string {
	i := strings.IndexByte(s, '{')
	if i < 0 {
		return s
	}
	var b strings.Builder
	done := 0 // s[:done] is already in b
	for i >= 0 {
		j := i + 1
		for j < len(s) && isWordByte(s[j]) {
			j++
		}
		if j > i+1 && j < len(s) && s[j] == '}' {
			if v, ok := a[s[i+1:j]]; ok {
				val := argText(v)
				if _, source := v.(Verbatim); !source && markAfter(s[j+1:]) {
					val = withoutFullStop(val)
				}
				if done == 0 {
					b.Grow(len(s) + len(val)) // one allocation for the common one-placeholder text
				}
				b.WriteString(s[done:i])
				b.WriteString(val)
				done = j + 1
			}
			j++
		}
		// Word bytes are never '{', so the next placeholder starts at or after j.
		k := strings.IndexByte(s[j:], '{')
		if k < 0 {
			break
		}
		i = j + k
	}
	if done == 0 {
		return s
	}
	b.WriteString(s[done:])
	return b.String()
}

// markAfter: rest (the text after a placeholder) starts with punctuation that makes a value's own full stop a second one.
func markAfter(rest string) bool {
	r, _ := utf8.DecodeRuneInString(rest)
	return strings.ContainsRune("）)，,。．.：:；;、", r)
}

// withoutFullStop is v without the full stop it ends with (and space after it); an ellipsis ("...", "。。") keeps its
// dots, and a value that ends otherwise is v.
func withoutFullStop(v string) string {
	t := strings.TrimRightFunc(v, unicode.IsSpace)
	last, n := utf8.DecodeLastRuneInString(t)
	if n == 0 || !isFullStop(last) {
		return v
	}
	if prev, _ := utf8.DecodeLastRuneInString(t[:len(t)-n]); isFullStop(prev) {
		return v
	}
	return t[:len(t)-n]
}

func isFullStop(r rune) bool { return r == '。' || r == '．' || r == '.' }

func isWordByte(c byte) bool {
	return c >= '0' && c <= '9' || c >= 'A' && c <= 'Z' || c >= 'a' && c <= 'z' || c == '_'
}

func argText(v any) string {
	switch v := v.(type) {
	case string:
		return v
	case Verbatim:
		return string(v)
	case int:
		return strconv.Itoa(v)
	case int64:
		return strconv.FormatInt(v, 10)
	}
	return fmt.Sprint(v)
}

// Has: key is in the catalogs (any plural form counts).
func Has(key string) bool {
	cat := catalog()
	_, a := cat[key]
	_, b := cat[key+"_other"]
	return a || b
}

// Message is an error whose text is a catalog entry: written to a client (apierr) it reads in that client's
// language; anywhere else (logs, older paths) Error() is the default language's text, what it said before i18n.
type Message struct {
	Key  string
	Args Args
}

// Err is an error with key's text.
func Err(key string, args ...Args) error {
	m := &Message{Key: key}
	if len(args) > 0 {
		m.Args = args[0]
	}
	return m
}

// ErrEnglish is the legacy error constructor.
func ErrEnglish(key string, args ...Args) error { return Err(key, args...) }

func (m *Message) Error() string { return T(Default, m.Key, m.Args) }

// Text is the message in l.
func (m *Message) Text(l Lang) string {
	args := Args{}
	for key, value := range m.Args {
		if err, ok := value.(error); ok {
			args[key] = Localize(err, l)
		} else {
			args[key] = value
		}
	}
	return T(l, m.Key, args)
}

// Localize is err's text in l: a Message (not wrapped in more text) reads in l, any other error as it is.
func Localize(err error, l Lang) string {
	// Direct typed errors may localize their own structured fields. Do not discard an arbitrary wrapper's text.
	if text, ok := err.(interface{ Text(Lang) string }); ok && l != "" {
		return text.Text(l)
	}
	var m *Message
	if l != "" && errors.As(err, &m) && err.Error() == m.Error() {
		return m.Text(l)
	}
	if l != "" {
		return InboxText(l, err.Error())
	}
	return err.Error()
}

// Carrier is a ResponseWriter that knows its request's language (the hub's request logger sets it).
type Carrier interface{ Lang() Lang }

// OfWriter is the language of the request w answers: the first writer in its Unwrap chain that carries one.
func OfWriter(w http.ResponseWriter) Lang {
	for range 16 {
		if c, ok := w.(Carrier); ok {
			return c.Lang()
		}
		u, ok := w.(interface{ Unwrap() http.ResponseWriter })
		if !ok {
			return ""
		}
		w = u.Unwrap()
	}
	return ""
}
