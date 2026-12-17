//go:build linux

package service

import "errors"

// The desktop widget is macOS-only.
var errWidgetUnsupported = errors.New("the desktop widget is only available on macOS")

func InstallWidget() (string, error) { return "", errWidgetUnsupported }

func UninstallWidget() (string, error) { return "", errWidgetUnsupported }

func DisableWidget() error { return nil }
