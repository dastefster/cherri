//go:build !(darwin && cgo)

package main

import (
	"os"
	"strings"
)

// deviceTimeZone reads the zone name from the environment or from where /etc/localtime points.
func deviceTimeZone() string {
	if zone := os.Getenv("TZ"); zone != "" {
		return zone
	}

	var link, err = os.Readlink("/etc/localtime")
	if err != nil {
		return ""
	}
	var _, zone, _ = strings.Cut(link, "zoneinfo/")

	return zone
}
