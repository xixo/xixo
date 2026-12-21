package phone

import (
	"bytes"
	"encoding/binary"
	"strings"
	"unicode/utf8"
)

var (
	typedString = []byte("NSString")
	typedStart  = byte('+')
)

func Typed(raw []byte) string {
	at := bytes.Index(raw, typedString)
	if at < 0 {
		return ""
	}

	rest := raw[at+len(typedString):]

	start := bytes.IndexByte(rest[:min(len(rest), 8)], typedStart)
	if start < 0 || start+1 >= len(rest) {
		return ""
	}

	rest = rest[start+1:]
	length, rest := typedLength(rest)

	if length <= 0 || length > len(rest) || !utf8.Valid(rest[:length]) {
		return ""
	}

	return strings.TrimSpace(strings.ReplaceAll(string(rest[:length]), "\uFFFC", ""))
}

func typedLength(rest []byte) (int, []byte) {
	switch {
	case len(rest) == 0:
		return 0, rest
	case rest[0] == 0x81 && len(rest) >= 3:
		return int(binary.LittleEndian.Uint16(rest[1:3])), rest[3:]
	case rest[0] == 0x82 && len(rest) >= 5:
		return int(binary.LittleEndian.Uint32(rest[1:5])), rest[5:]
	case rest[0] < 0x80:
		return int(rest[0]), rest[1:]
	default:
		return 0, rest
	}
}
