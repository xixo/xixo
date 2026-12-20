package dial

import (
	"context"
	"errors"
	"net"
	"net/netip"
	"testing"
)

func TestOnlyPublicAddressesArePublic(t *testing.T) {
	for address, public := range map[string]bool{
		"93.184.216.34": true, "2606:2800:220:1::1": true,
		"127.0.0.1": false, "10.1.2.3": false, "192.168.1.5": false, "172.20.0.1": false, "169.254.169.254": false,
		"100.100.1.1": false, "0.0.0.0": false, "::1": false, "::": false, "fd00::1": false, "fe80::1": false,
		"::ffff:127.0.0.1": false, "::ffff:93.184.216.34": true, "64:ff9b::7f00:1": false, "fe80::1%en0": false,
	} {
		if Public(netip.MustParseAddr(address)) != public {
			t.Errorf("Public(%s) is not %v", address, public)
		}
	}
}

func TestAPublicDialerRefusesTheAddressItWouldConnectTo(t *testing.T) {
	listener, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()

	_, port, _ := net.SplitHostPort(listener.Addr().String())

	for _, host := range []string{"127.0.0.1", "localhost"} {
		if _, err := PublicOnly().DialContext(context.Background(), "tcp", net.JoinHostPort(host, port)); !errors.Is(err, ErrPrivate) {
			t.Errorf("dialing %s answered %v", host, err)
		}
	}
}
