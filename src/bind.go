// ===================================
// Cherri Bind Package
// v0.0.4 BUILD 2026-12-25 02:56
// The only package gomobile binds, so Swift sees Compile, Decompile, CompilerVersion and ActionCatalog and none of the compiler's internals.
// dev by @dastefster 🍒🔨
// ===================================

package cherri

/*
#cgo LDFLAGS: -framework CoreFoundation
#include <CoreFoundation/CoreFoundation.h>

// Writes the phone's current time zone name, like America/New_York.
static void cherriTimeZoneName(char *buffer, long size) {
	buffer[0] = 0;
	CFTimeZoneResetSystem();
	CFTimeZoneRef zone = CFTimeZoneCopySystem();
	if (zone == NULL) {
		return;
	}
	CFStringGetCString(CFTimeZoneGetName(zone), buffer, size, kCFStringEncodingUTF8);
	CFRelease(zone);
}
*/
import "C"

import "cherrilib"

// ===================================
// TIME ZONE
// ===================================

// Read on every call rather than once, so travelling with the app open still gives the right dates.
func useDeviceTimeZone() {
	var buffer [128]C.char
	C.cherriTimeZoneName(&buffer[0], C.long(len(buffer)))
	cherrilib.SetTimeZone(C.GoString(&buffer[0]))
}

// ===================================
// EXPORTS
// ===================================

// gobind tries to wrap every exported name in the package it is given, and the compiler exports internal constants
// it can't convert, so the compiler stays behind this thin layer.
func Compile(source string, name string) ([]byte, error) {
	useDeviceTimeZone()
	return cherrilib.Compile(source, name)
}

func CompilerVersion() string {
	return cherrilib.CompilerVersion()
}

// ActionCatalog returns every standard action with its parameters as a JSON string for the action picker.
func ActionCatalog() (string, error) {
	return cherrilib.ActionCatalog()
}

// Decompile turns an unsigned Shortcut plist back into Cherri source for the import feature.
func Decompile(shortcut []byte, name string) (string, error) {
	useDeviceTimeZone()
	return cherrilib.Decompile(shortcut, name)
}
