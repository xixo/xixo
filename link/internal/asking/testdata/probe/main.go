package main

import (
	"bufio"
	"fmt"
	"net"
	"os"
	"os/exec"
	"strings"
)

func main() {
	fmt.Println("ready", strings.Join(os.Args[1:], " "))

	lines := bufio.NewScanner(os.Stdin)
	for lines.Scan() {
		verb, rest, _ := strings.Cut(lines.Text(), " ")

		var err error

		switch verb {
		case "run":
			err = exec.Command(rest).Run()
		case "read":
			_, err = os.ReadFile(rest)
		case "write":
			err = os.WriteFile(rest, []byte("x"), 0o600)
		case "dial":
			_, err = net.Dial("unix", rest)
		case "find":
			_, err = net.LookupHost(rest)
		case "flood":
			for range 4000 {
				fmt.Println(strings.Repeat("y", 1000))
			}
		case "env":
			fmt.Println("env", strings.Join(os.Environ(), ","))
		case "quit":
			return
		}

		fmt.Printf("did %s %s: %v.\n", verb, rest, err)
	}
}
