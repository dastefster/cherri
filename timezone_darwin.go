//go:build darwin && cgo

package main

/*
#cgo LDFLAGS: -framework CoreFoundation
#include <CoreFoundation/CoreFoundation.h>
*/
import "C"

// deviceTimeZone asks the system for its zone name, because Go reports UTC as the local zone on iOS.
func deviceTimeZone() string {
	C.CFTimeZoneResetSystem()
	var zone = C.CFTimeZoneCopySystem()
	defer C.CFRelease(C.CFTypeRef(zone))

	var buffer [128]C.char
	if C.CFStringGetCString(C.CFTimeZoneGetName(zone), &buffer[0], C.CFIndex(len(buffer)), C.CFStringEncoding(C.kCFStringEncodingUTF8)) == 0 {
		return ""
	}

	return C.GoString(&buffer[0])
}
