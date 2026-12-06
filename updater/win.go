//go:build windows

package main

import (
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
	"unsafe"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/registry"
)

// 需要写注册表，单独放一个文件，方便按平台切
var uninstallRoots = []struct {
	root registry.Key
	path string
}{
	{registry.LOCAL_MACHINE, `SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall`},
	{registry.LOCAL_MACHINE, `SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall`},
	{registry.CURRENT_USER, `SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall`},
}

func execCommand(path string) *exec.Cmd { return exec.Command(path) }

var procShellExecute = windows.NewLazySystemDLL("shell32.dll").NewProc("ShellExecuteW")

// relaunchElevated 用 runas 重新启动自己（系统会弹 UAC）
func relaunchElevated() error {
	exe, err := os.Executable()
	if err != nil {
		return err
	}
	args := quoteArgs([]string{
		"-pid", itoa(*flagPID),
		"-zip", *flagZip,
		"-dir", *flagDir,
		"-exe", *flagExe,
		"-version", *flagVersion,
		"-elevated",
	})
	verb, _ := syscall.UTF16PtrFromString("runas")
	file, _ := syscall.UTF16PtrFromString(exe)
	params, _ := syscall.UTF16PtrFromString(args)
	cwd, _ := syscall.UTF16PtrFromString(*flagDir)
	const swShownormal = 1
	ret, _, _ := procShellExecute.Call(
		0,
		uintptr(unsafe.Pointer(verb)),
		uintptr(unsafe.Pointer(file)),
		uintptr(unsafe.Pointer(params)),
		uintptr(unsafe.Pointer(cwd)),
		uintptr(swShownormal),
	)
	// ShellExecute 返回值 > 32 才算成功
	if ret <= 32 {
		return windows.Errno(ret)
	}
	return nil
}

func quoteArgs(args []string) string {
	quoted := make([]string, 0, len(args))
	for _, a := range args {
		if a == "" {
			quoted = append(quoted, `""`)
			continue
		}
		if strings.ContainsAny(a, " \t\"") {
			quoted = append(quoted, `"`+strings.ReplaceAll(a, `"`, `\"`)+`"`)
			continue
		}
		quoted = append(quoted, a)
	}
	return strings.Join(quoted, " ")
}

func itoa(v int) string {
	if v == 0 {
		return "0"
	}
	neg := v < 0
	if neg {
		v = -v
	}
	var buf [12]byte
	i := len(buf)
	for v > 0 {
		i--
		buf[i] = byte('0' + v%10)
		v /= 10
	}
	if neg {
		i--
		buf[i] = '-'
	}
	return string(buf[i:])
}

// updateUninstallEntry 把「应用和功能」里的版本号同步成新版本。
// 增量更新只覆盖文件，不会跑安装器，所以注册表要自己改。
func updateUninstallEntry(dir, version string) {
	version = strings.TrimSpace(version)
	if version == "" || dir == "" {
		return
	}
	dirClean := strings.TrimRight(filepath.Clean(dir), `\`)

	for _, r := range uninstallRoots {
		rootKey, err := registry.OpenKey(r.root, r.path, registry.ENUMERATE_SUB_KEYS|registry.READ)
		if err != nil {
			continue
		}
		names, err := rootKey.ReadSubKeyNames(-1)
		rootKey.Close()
		if err != nil {
			continue
		}
		for _, name := range names {
			sub, err := registry.OpenKey(r.root, r.path+`\`+name,
				registry.QUERY_VALUE|registry.SET_VALUE)
			if err != nil {
				continue
			}
			loc, _, locErr := sub.GetStringValue("InstallLocation")
			if locErr == nil && strings.EqualFold(
				strings.TrimRight(filepath.Clean(loc), `\`), dirClean) {
				if err := sub.SetStringValue("DisplayVersion", version); err != nil {
					logf("写 DisplayVersion 失败：%v", err)
				} else {
					logf("已同步卸载信息版本：%s -> %s", name, version)
				}
				if display, _, err := sub.GetStringValue("DisplayName"); err == nil {
					if i := strings.Index(display, "版本"); i > 0 {
						newName := strings.TrimSpace(display[:i]) + " 版本 " + version
						_ = sub.SetStringValue("DisplayName", newName)
					}
				}
			}
			sub.Close()
		}
	}
}
