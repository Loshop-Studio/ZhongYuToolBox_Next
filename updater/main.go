//go:build windows

// 中育Toolbox Windows 更新器（替代 update.ps1）
//
// 由客户端在下载完更新包后启动：
//
//	zhongyu_updater.exe -pid <主进程 PID> -zip <更新包> -dir <安装目录> \
//	                    -exe zhongyu_toolbox.exe [-version <新版本>] [-elevated]
//
// 流程：等主进程退出 → 解压覆盖 → 按 manifest.json 删除多余文件
//
//	→ 同步「应用和功能」里的版本号 → 重启主程序。
//
// 目标目录写不进去（装在 Program Files）时，自动用 runas 重新启动自己。
// 日志写到 %TEMP%\tb-update\update.log，上一轮留成 update.log.prev。
package main

import (
	"archive/zip"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"time"

	"golang.org/x/sys/windows"
)

var (
	flagPID      = flag.Int("pid", 0, "主进程 PID")
	flagZip      = flag.String("zip", "", "更新包路径")
	flagDir      = flag.String("dir", "", "安装目录")
	flagExe      = flag.String("exe", "zhongyu_toolbox.exe", "主程序文件名")
	flagVersion  = flag.String("version", "", "新版本号，用于同步卸载信息")
	flagElevated = flag.Bool("elevated", false, "已经以管理员身份运行")
)

var logFile *os.File

func main() {
	flag.Parse()
	initLog()
	defer func() {
		if logFile != nil {
			_ = logFile.Close()
		}
	}()

	logf("开始：pid=%d zip=%s dir=%s exe=%s version=%s elevated=%v",
		*flagPID, *flagZip, *flagDir, *flagExe, *flagVersion, *flagElevated)

	if err := run(); err != nil {
		logf("更新失败：%v", err)
		if isPermissionError(err) && !*flagElevated {
			logf("权限不足，尝试以管理员身份重新执行")
			if relErr := relaunchElevated(); relErr != nil {
				logf("提权失败或被用户取消：%v", relErr)
			}
		}
		os.Exit(1)
	}
}

func run() error {
	if *flagDir == "" || *flagExe == "" {
		return errors.New("缺少 -dir / -exe")
	}
	if _, err := os.Stat(*flagZip); err != nil {
		return fmt.Errorf("更新包不存在: %w", err)
	}

	waitForExit(*flagPID)
	time.Sleep(800 * time.Millisecond)

	// 先探测目录可写性，避免解压到一半失败
	if err := probeWritable(*flagDir); err != nil {
		return fmt.Errorf("安装目录不可写: %w", err)
	}

	logf("解压开始：%s -> %s", *flagZip, *flagDir)
	removed, err := extract(*flagZip, *flagDir)
	if err != nil {
		return fmt.Errorf("解压失败: %w", err)
	}
	logf("解压完成（删除清单 %d 项）", len(removed))

	for _, rel := range removed {
		target := filepath.Join(*flagDir, filepath.FromSlash(rel))
		if err := os.RemoveAll(target); err == nil {
			logf("已删除：%s", rel)
		}
	}

	updateUninstallEntry(*flagDir, *flagVersion)

	exePath := filepath.Join(*flagDir, *flagExe)
	if _, err := os.Stat(exePath); err == nil {
		logf("重启主程序：%s", exePath)
		if err := startDetached(exePath, *flagDir); err != nil {
			return fmt.Errorf("重启失败: %w", err)
		}
	} else {
		logf("主程序不存在，跳过重启：%s", exePath)
	}
	return nil
}

// extract 解压 zip，返回 manifest.json 里的删除清单。
// manifest.json 本身不会被写进安装目录。
func extract(zipPath, destDir string) ([]string, error) {
	r, err := zip.OpenReader(zipPath)
	if err != nil {
		return nil, err
	}
	defer r.Close()

	var removed []string
	destClean := filepath.Clean(destDir) + string(os.PathSeparator)

	for _, f := range r.File {
		name := filepath.FromSlash(f.Name)
		if strings.EqualFold(filepath.Base(name), "manifest.json") {
			if data, err := readEntry(f); err == nil {
				var m struct {
					Removed []string `json:"removed"`
				}
				if json.Unmarshal(data, &m) == nil {
					removed = m.Removed
				}
			}
			continue
		}
		target := filepath.Join(destDir, name)
		if !strings.HasPrefix(filepath.Clean(target), destClean) {
			return nil, fmt.Errorf("非法的压缩包路径: %s", f.Name)
		}
		if f.FileInfo().IsDir() {
			if err := os.MkdirAll(target, 0o755); err != nil {
				return nil, err
			}
			continue
		}
		if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
			return nil, err
		}
		if err := writeEntry(f, target); err != nil {
			return nil, err
		}
	}
	return removed, nil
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

	// 先删旧文件：某些情况下（只读、被占用）能给出更明确的错误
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

func probeWritable(dir string) error {
	probe := filepath.Join(dir, ".tb_write_probe")
	f, err := os.OpenFile(probe, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o644)
	if err != nil {
		return err
	}
	f.Close()
	return os.Remove(probe)
}

// waitForExit 等主进程退出，最多 3 分钟
func waitForExit(pid int) {
	if pid <= 0 {
		return
	}
	h, err := windows.OpenProcess(windows.SYNCHRONIZE, false, uint32(pid))
	if err != nil {
		// 进程已经退出
		return
	}
	defer windows.CloseHandle(h)
	event, err := windows.WaitForSingleObject(h, 180*1000)
	if err != nil || event == uint32(windows.WAIT_TIMEOUT) {
		logf("等待主进程退出超时，继续执行")
	}
}

func startDetached(exePath, workDir string) error {
	cmd := execCommand(exePath)
	cmd.Dir = workDir
	return cmd.Start()
}

func isPermissionError(err error) bool {
	if err == nil {
		return false
	}
	if errors.Is(err, os.ErrPermission) {
		return true
	}
	if errors.Is(err, windows.ERROR_ACCESS_DENIED) {
		return true
	}
	msg := strings.ToLower(err.Error())
	return strings.Contains(msg, "access is denied") ||
		strings.Contains(msg, "拒绝") ||
		strings.Contains(msg, "being used by another process")
}

func logf(format string, args ...any) {
	if logFile == nil {
		return
	}
	line := fmt.Sprintf("[%s] %s\n",
		time.Now().Format("2006-01-02 15:04:05"), fmt.Sprintf(format, args...))
	_, _ = logFile.WriteString(line)
}

func initLog() {
	dir := filepath.Join(os.TempDir(), "tb-update")
	_ = os.MkdirAll(dir, 0o755)
	path := filepath.Join(dir, "update.log")
	// 上一轮的日志留成 update.log.prev
	if _, err := os.Stat(path); err == nil {
		_ = os.Rename(path, path+".prev")
	}
	f, err := os.OpenFile(path, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o644)
	if err == nil {
		logFile = f
	}
}

