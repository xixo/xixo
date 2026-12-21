package main

import (
	"errors"
	"flag"
	"fmt"
	"io"
	"strings"

	"github.com/xixo/xixo/link/internal/state"
	"github.com/xixo/xixo/link/internal/terminal"
)

type about struct {
	name     string
	takes    string
	says     string
	everyday bool
}

var commands = []about{
	{"status", "", "Show this machine's name in xixo, its folders, and whether xixo link is running.", true},
	{"ask", "on|off|dev FOLDER ...|dev off", "Let the person who linked this Mac use its Claude and ChatGPT from the Ask page in xixo, or stop it. It starts off. With dev, an administrator can have them run commands and change files in the folders named, and nowhere else.", true},
	{"keep", "messages|calls on|off", "Keep your Messages or your call history in xixo, where only you see them, or stop and remove the copies. Both start off.", true},
	{"version", "", "Print the version of xixo link.", true},
	{"help", "", "Show this list.", true},
	{"login", "--xixo URL", "Sign in to xixo from this computer, to add machines over ssh and to push to its repositories.", true},
	{"upload", "FILE [--into KEY] [--as PATH]", "Send a file from this computer to xixo. xixo looks at it and puts it where it belongs, or in the place --into names.", true},
	{"add", "HOST [FOLDER[:rw] ...]", "Link up a machine over ssh, from this computer. It installs xixo link there and enrolls it.", true},
	{"remove", "HOST", "Unlink a machine over ssh: uninstall xixo link there and put the machine away in xixo.", true},
	{"git-credential", "get", "Hand git the token for a xixo you signed in to. Git runs this as a credential helper.", false},
	{"setup", "--xixo URL --issuer URL [FOLDER[:rw] ...]", "Save the address of xixo and the folders to share.", false},
	{"unit", "--template PATH [--user NAME]", "Print the systemd service for this machine.", false},
	{"up", "", "Link up this machine. It waits until an administrator approves it in xixo.", false},
	{"describe", "[FOLDER[:rw] ...]", "Print what this machine is, as JSON: its system, processor, GPUs, disks, readers, and folders.", false},
	{"stage", "[--releases DIR]", "Install this build as an update on a Mac, so Full Disk Access stays.", false},
	{"epoch", "", "Print the supervisor epoch of this build. A Mac replaces its supervisor only when a release's epoch is higher.", false},
	{"relaunch", "", "Reload the launch agent on a Mac from outside it. An update that changed the agent runs this.", false},
	{"enroll", "--token - [--name NAME]", "Enroll with a token, for the xixo link beside the server.", false},
	{"run", "[--updates systemd|self]", "Connect to xixo and serve it. The service runs this.", false},
	{"fetch", "", "Download the release xixo names and check its signature. The Linux fetch service runs this.", false},
	{"update", "", "Install the release the fetch service checked, as root, and go back when it does not connect. The Linux update service runs this.", false},
	{"packages", "", "Install the programs that read files, from the release's list, with apt. The Linux packages service runs this.", false},
	{"part", "NAME --releases DIR --state DIR --wanted FILE [--status FILE]", "Run a part, such as models, while xixo wants it. The part's service runs this.", false},
	{"install", "--xixo URL --issuer URL --from PATH [--user NAME] [FOLDER[:rw] ...]", "Install xixo link on this machine: the binary, the configuration, and the services. Linux needs root.", false},
	{"start", "", "Start xixo link's service, or restart it. Linux needs root.", false},
	{"uninstall", "", "Stop xixo link and remove it from this machine. Linux needs root.", false},
	{"join", "", "Enroll with the token and device code xixo-link add sends on standard input.", false},
	{"linked", "", "Print the machine's name and key in xixo as JSON.", false},
	{"readable", "FOLDER", "Check that xixo link may read a folder.", false},
}

func help(out io.Writer) {
	style := terminal.For(out)

	fmt.Fprintln(out, "xixo link connects this machine to xixo, so xixo can search and read the folders it shares.")
	fmt.Fprintln(out)
	fmt.Fprintln(out, style.Bold("Commands:"))
	listed(out, true)
	fmt.Fprintln(out)
	fmt.Fprintln(out, style.Bold("The install command, the services, and git run these:"))
	listed(out, false)
	fmt.Fprintln(out)
	fmt.Fprintln(out, "Run xixo-link COMMAND -h to see what a command takes.")
	fmt.Fprintln(out)
	fmt.Fprintln(out, "To share other folders, run the link-up command again with the folders to share.")
	fmt.Fprintln(out, "End a folder with :rw to let xixo write into it:")

	if config, err := state.LoadConfig(state.DefaultConfig); err == nil {
		fmt.Fprintf(out, "  curl -fsSL %s/link.sh | sh -s -- /srv/media /srv/inbox:rw\n", terminal.Printable(config.Xixo))
	} else {
		fmt.Fprintln(out, "  curl -fsSL https://xixo.example.com/link.sh | sh -s -- /srv/media /srv/inbox:rw")
	}
}

func listed(out io.Writer, everyday bool) {
	for _, held := range commands {
		if held.everyday == everyday {
			fmt.Fprintf(out, "  %-14s %s\n", held.name, held.says)
		}
	}
}

func parsed(set *flag.FlagSet, args []string, out io.Writer) error {
	err := set.Parse(args[1:])
	if err == nil {
		return nil
	}

	if !errors.Is(err, flag.ErrHelp) {
		return fmt.Errorf("%w. Run xixo-link %s -h to see what it takes", err, args[0])
	}

	for _, held := range commands {
		if held.name == args[0] {
			fmt.Fprintln(out, strings.TrimSpace("Usage: xixo-link "+held.name+" "+held.takes))
			fmt.Fprintln(out)
			fmt.Fprintln(out, held.says)
		}
	}

	fmt.Fprintln(out)
	fmt.Fprintln(out, "Flags:")
	set.SetOutput(out)
	set.PrintDefaults()

	return exitStatus(0)
}
