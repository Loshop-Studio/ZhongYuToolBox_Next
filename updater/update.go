package main

import (
	"archive/zip"
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/registry"
)

// 更新器自己申请提权：以 runas 重新启动自己，并带上 -elevated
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
	verb, _ := windows.UTF16PtrFromString("runas")
	file, _ := windows.UTF16PtrFromString(exe)
	params, _ := windows.UTF16PtrFromString(args)
	cwd, _ := windows.UTF16PtrFromString(*flagDir)
	ret, _, _ := procShellExecute.Call(
		0,
		uintptr(unsafe.Pointer(verb)),
		uintptr(unsafe.Pointer(file)),
		uintptr(unsafe.Pointer(params)),
		uintptr(unsafe.Pointer(cwd)),
		1, // SW_SHOWNORMAL
	)
	if ret <= 32 {
		return fmt.Errorf("提权失败（错误码 %d）", ret)
	}
	return nil
}

var procShellExecute = windows.NewLazySystemDLL("shell32.dll").NewProc("ShellExecuteW")

// quoteArgs 按 Windows 命令行规则拼参数。
// 路径以反斜杠结尾时（Program Files\），反斜杠必须成对写，否则会转义掉收尾引号，
// 后面的参数会被吞进这个值里（表现为 -dir 收到一整串 "-exe ... -version ..."）。
func quoteArgs(args []string) string {
	out := make([]string, 0, len(args))
	for _, a := range args {
		out = append(out, quoteArg(a))
	}
	return strings.Join(out, " ")
}

func quoteArg(s string) string {
	if s == "" {
		return `""`
	}
	if !strings.ContainsAny(s, " \t") {
		return s
	}
	var b strings.Builder
	b.WriteByte('"')
	backslashes := 0
	for _, r := range s {
		switch r {
		case '\\':
			backslashes++
		case '"':
			b.WriteString(strings.Repeat(`\`, backslashes*2+1))
			b.WriteRune(r)
			backslashes = 0
		default:
			b.WriteString(strings.Repeat(`\`, backslashes))
			backslashes = 0
			b.WriteRune(r)
		}
	}
	// 收尾引号前的反斜杠要翻倍
	b.WriteString(strings.Repeat(`\`, backslashes*2))
	b.WriteByte('"')
	return b.String()
}

func itoa(v int) string { return fmt.Sprintf("%d", v) }

// waitForExit 等主进程退出（最多 3 分钟）
func waitForExit(pid int) {
	if pid <= 0 {
		return
	}
	h, err := windows.OpenProcess(windows.SYNCHRONIZE, false, uint32(pid))
	if err != nil {
		return // 已经退出
	}
	defer windows.CloseHandle(h)
	windows.WaitForSingleObject(h, 180*1000)
}

func probeWritable(dir string) error {
	probe := filepath.Join(dir, ".tb_write_probe")
	f, err := os.OpenFile(probe, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o644)
	if err != nil {
		return err
	}
	f.Close()
	return os.Remove(probe)
}

// apply 解压覆盖 + 删除清单，返回删除的条目数
func apply(zipPath string, payload []byte, destDir string) (int, error) {
	var r *zip.Reader
	var closer io.Closer
	if payload != nil {
		zr, err := zip.NewReader(bytes.NewReader(payload), int64(len(payload)))
		if err != nil {
			return 0, fmt.Errorf("读取内嵌更新包失败: %w", err)
		}
		r = zr
	} else {
		zr, err := zip.OpenReader(zipPath)
		if err != nil {
			return 0, fmt.Errorf("打开更新包失败: %w", err)
		}
		r = &zr.Reader
		closer = zr
	}
	if closer != nil {
		defer closer.Close()
	}

	var removed []string
	destClean := filepath.Clean(destDir) + string(os.PathSeparator)
	count := 0

	for _, f := range r.File {
		name := filepath.FromSlash(f.Name)
		if strings.EqualFold(filepath.Base(name), "manifest.json") {
			if data, err := readEntry(f); err == nil {
				var m struct {
					From    string   `json:"from"`
					To      string   `json:"to"`
					Removed []string `json:"removed"`
				}
				if json.Unmarshal(data, &m) == nil {
					removed = m.Removed
					// 手动双击（没带 -version）时用包里记录的目标版本
					if m.To != "" {
						manifestVersion = m.To
					}
				}
			}
			continue
		}
		target := filepath.Join(destDir, name)
		if !strings.HasPrefix(filepath.Clean(target), destClean) {
			return count, fmt.Errorf("非法的压缩包路径: %s", f.Name)
		}
		if f.FileInfo().IsDir() {
			if err := os.MkdirAll(target, 0o755); err != nil {
				return count, err
			}
			continue
		}
		if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
			return count, err
		}
		if err := writeEntry(f, target); err != nil {
			return count, err
		}
		count++
	}

	for _, rel := range removed {
		if strings.TrimSpace(rel) == "" {
			continue
		}
		target := filepath.Join(destDir, filepath.FromSlash(rel))
		_ = os.RemoveAll(target)
	}
	return count, nil
}

func readEntry(f *zip.File) ([]byte, error) {
	rc, err := f.Open()
	if err != nil {
		return nil, err
	}
	defer rc.Close()
	return io.ReadAll(io.LimitReader(rc, 1<<20))
}

func writeEntry(f *zip.File, target string) error {
	rc, err := f.Open()
	if err != nil {
		return err
	}
	defer rc.Close()

	_ = os.Remove(target)
	out, err := os.OpenFile(target, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o644)
	if err != nil {
		return err
	}
	if _, err := io.Copy(out, rc); err != nil {
		out.Close()
		return err
	}
	return out.Close()
}

func startApp(exePath, workDir string) error {
	cmd := exec.Command(exePath)
	cmd.Dir = workDir
	return cmd.Start()
}

func isPermissionError(err error) bool {
	if err == nil {
		return false
	}
	if errors.Is(err, os.ErrPermission) || errors.Is(err, windows.ERROR_ACCESS_DENIED) {
		return true
	}
	msg := strings.ToLower(err.Error())
	return strings.Contains(msg, "access is denied") ||
		strings.Contains(msg, "拒绝") ||
		strings.Contains(msg, "being used by another process")
}

// updateUninstallEntry 同步「应用和功能」里的版本号
func updateUninstallEntry(dir, version string) {
	version = strings.TrimSpace(version)
	if version == "" || dir == "" {
		return
	}
	dirClean := strings.TrimRight(filepath.Clean(dir), `\`)
	roots := []struct {
		root registry.Key
		path string
	}{
		{registry.LOCAL_MACHINE, `SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall`},
		{registry.LOCAL_MACHINE, `SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall`},
		{registry.CURRENT_USER, `SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall`},
	}
	for _, r := range roots {
		parent, err := registry.OpenKey(r.root, r.path, registry.ENUMERATE_SUB_KEYS|registry.READ)
		if err != nil {
			continue
		}
		names, err := parent.ReadSubKeyNames(-1)
		parent.Close()
		if err != nil {
			continue
		}
		for _, name := range names {
			sub, err := registry.OpenKey(r.root, r.path+`\`+name, registry.QUERY_VALUE|registry.SET_VALUE)
			if err != nil {
				continue
			}
			loc, _, locErr := sub.GetStringValue("InstallLocation")
			if locErr == nil && strings.EqualFold(strings.TrimRight(filepath.Clean(loc), `\`), dirClean) {
				_ = sub.SetStringValue("DisplayVersion", version)
				if display, _, err := sub.GetStringValue("DisplayName"); err == nil {
					if i := strings.Index(display, "版本"); i > 0 {
						_ = sub.SetStringValue("DisplayName", strings.TrimSpace(display[:i])+" 版本 "+version)
					}
				}
			}
			sub.Close()
		}
	}
}

// findUpdateZip 在自身目录里找最新的 *update*.zip（双击运行时用）
func findUpdateZip() string {
	exe, err := os.Executable()
	if err != nil {
		return ""
	}
	entries, err := os.ReadDir(filepath.Dir(exe))
	if err != nil {
		return ""
	}
	var best string
	var bestTime time.Time
	for _, e := range entries {
		if e.IsDir() {
			continue
		}
		name := strings.ToLower(e.Name())
		if !strings.Contains(name, "update") || !strings.HasSuffix(name, ".zip") {
			continue
		}
		info, err := e.Info()
		if err != nil {
			continue
		}
		if info.ModTime().After(bestTime) {
			best = filepath.Join(filepath.Dir(exe), e.Name())
			bestTime = info.ModTime()
		}
	}
	return best
}

// installDirFromRegistry 从「应用和功能」里找中育Toolbox 的安装目录
func installDirFromRegistry() string {
	roots := []struct {
		root registry.Key
		path string
	}{
		{registry.LOCAL_MACHINE, `SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall`},
		{registry.LOCAL_MACHINE, `SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall`},
		{registry.CURRENT_USER, `SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall`},
	}
	for _, r := range roots {
		parent, err := registry.OpenKey(r.root, r.path, registry.ENUMERATE_SUB_KEYS|registry.READ)
		if err != nil {
			continue
		}
		names, err := parent.ReadSubKeyNames(-1)
		parent.Close()
		if err != nil {
			continue
		}
		for _, name := range names {
			sub, err := registry.OpenKey(r.root, r.path+`\`+name, registry.QUERY_VALUE)
			if err != nil {
				continue
			}
			display, _, _ := sub.GetStringValue("DisplayName")
			loc, _, locErr := sub.GetStringValue("InstallLocation")
			sub.Close()
			if locErr != nil || loc == "" {
				continue
			}
			if !strings.Contains(strings.ToLower(display), "toolbox") {
				continue
			}
			if _, err := os.Stat(filepath.Join(loc, flagExeName)); err == nil {
				return loc
			}
		}
	}
	return ""
}

const flagExeName = "zhongyu_toolbox.exe"

// 自解压格式：[stub exe][zip 数据][16 字节 footer]
// footer: 0..8 = "TBUPDZIP"，8..12 = zip 长度（little-endian）
const payloadMagic = "TBUPDZIP"
const payloadFooter = 16

// embeddedPayload 读自身末尾的内嵌更新包，没有则返回 nil
func embeddedPayload() []byte {
	exe, err := os.Executable()
	if err != nil {
		return nil
	}
	f, err := os.Open(exe)
	if err != nil {
		return nil
	}
	defer f.Close()
	st, err := f.Stat()
	if err != nil || st.Size() <= payloadFooter {
		return nil
	}
	footer := make([]byte, payloadFooter)
	if _, err := f.ReadAt(footer, st.Size()-payloadFooter); err != nil {
		return nil
	}
	if string(footer[:8]) != payloadMagic {
		return nil
	}
	size := int64(uint32(footer[8]) | uint32(footer[9])<<8 | uint32(footer[10])<<16 | uint32(footer[11])<<24)
	if size <= 0 || size > st.Size()-payloadFooter {
		return nil
	}
	data := make([]byte, size)
	if _, err := f.ReadAt(data, st.Size()-payloadFooter-size); err != nil {
		return nil
	}
	return data
}
// manifestVersion 更新包 manifest.json 里的目标版本
var manifestVersion string

