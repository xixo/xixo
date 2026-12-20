package asking

import (
	"fmt"
	"path/filepath"
	"strings"
)

const sandboxExec = "/usr/bin/sandbox-exec"

var helpers = []string{"/usr/bin/security", "/usr/bin/open"}

func (t Tool) profile(program, home, work string) string {
	var held strings.Builder

	fmt.Fprintf(&held, "(version 1)\n(allow default)\n")
	fmt.Fprintf(&held, "(deny process-exec*)\n(allow process-exec*%s)\n", literals(append([]string{program}, helpers...)))
	fmt.Fprintf(&held, "(deny appleevent-send)\n")
	fmt.Fprintf(&held, "(deny file-write*)\n")
	fmt.Fprintf(&held, "(allow file-write* (subpath \"/dev\") (subpath \"/private/var/folders\"))\n")
	fmt.Fprintf(&held, "(deny file-read-data (subpath \"/Users\") (subpath \"/Volumes\") (subpath \"/private/var/root\") (subpath \"/private/tmp\"))\n")
	fmt.Fprintf(&held, "(deny network-outbound (remote unix-socket))\n(allow network-outbound (literal \"/private/var/run/mDNSResponder\"))\n")

	kept := []string{}
	for _, name := range t.Keeps {
		kept = append(kept, filepath.Join(home, name))
	}

	fmt.Fprintf(&held, "(allow file-read-data (literal \"/Users\") (literal %s)%s)\n", quoted(home), prefixes(append(kept, work, program)))
	fmt.Fprintf(&held, "(allow file-write*%s)\n", prefixes(append(kept, work)))

	fixed := []string{}
	for _, name := range t.Fixed {
		fixed = append(fixed, filepath.Join(home, name))
	}

	fmt.Fprintf(&held, "(deny file-write*%s)\n", prefixes(fixed))

	return held.String()
}

func literals(paths []string) string {
	return each("literal", paths)
}

func prefixes(paths []string) string {
	return each("prefix", paths)
}

func each(kind string, paths []string) string {
	var held strings.Builder
	for _, path := range paths {
		fmt.Fprintf(&held, " (%s %s)", kind, quoted(path))
	}

	return held.String()
}

func quoted(raw string) string {
	return `"` + strings.NewReplacer(`\`, `\\`, `"`, `\"`).Replace(raw) + `"`
}
