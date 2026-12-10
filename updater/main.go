// 中育Toolbox Windows 更新器（纯 Go，不依赖 Inno Setup / PowerShell）
//
// 由客户端在下载完增量包（zip）后启动：
//
//	zhongyu_updater.exe -pid <主进程 PID> -zip <更新包 zip> -dir <安装目录> \
//	                    -exe zhongyu_toolbox.exe [-version <新版本>] [-elevated]
//
// 流程：显示「正在更新中」大图 → 等主进程退出 → 解压覆盖 + 按 manifest 删除
//       → 同步卸载信息版本 → 重启主程序。
// 目录写不进去（装在 Program Files）时，自己用 runas 重新启动自己。
package main

import (
	"bytes"
	_ "embed"
	"flag"
	"fmt"
	"image/png"
	"os"
	"os/exec"
	"strings"
	"path/filepath"
	"syscall"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
)

//go:embed icon.png
var iconPNG []byte

var (
	flagPID      = flag.Int("pid", 0, "主进程 PID")
	flagZip      = flag.String("zip", "", "更新包 zip 路径")
	flagDir      = flag.String("dir", "", "安装目录")
	flagExe      = flag.String("exe", "zhongyu_toolbox.exe", "主程序文件名")
	flagVersion  = flag.String("version", "", "新版本号，用于同步卸载信息")
	flagElevated = flag.Bool("elevated", false, "已经以管理员身份运行")
)

const (
	windowWidth  = 560
	windowHeight = 340
	bgR, bgG, bgB = 0xF7, 0xF6, 0xFB
)

var (
	user32   = windows.NewLazySystemDLL("user32.dll")
	gdi32    = windows.NewLazySystemDLL("gdi32.dll")
	kernel32 = windows.NewLazySystemDLL("kernel32.dll")

	pRegisterClassExW  = user32.NewProc("RegisterClassExW")
	pCreateWindowExW   = user32.NewProc("CreateWindowExW")
	pDefWindowProcW    = user32.NewProc("DefWindowProcW")
	pShowWindow        = user32.NewProc("ShowWindow")
	pUpdateWindow      = user32.NewProc("UpdateWindow")
	pGetMessageW       = user32.NewProc("GetMessageW")
	pTranslateMessage  = user32.NewProc("TranslateMessage")
	pDispatchMessageW  = user32.NewProc("DispatchMessageW")
	pBeginPaint        = user32.NewProc("BeginPaint")
	pEndPaint          = user32.NewProc("EndPaint")
	pGetClientRect     = user32.NewProc("GetClientRect")
	pPostQuitMessage   = user32.NewProc("PostQuitMessage")
	pPostMessageW      = user32.NewProc("PostMessageW")
	pFillRect          = user32.NewProc("FillRect")
	pDrawTextW         = user32.NewProc("DrawTextW")
	pSetWindowRgn      = user32.NewProc("SetWindowRgn")
	pGetSystemMetric   = user32.NewProc("GetSystemMetrics")
	pSetProcessDpiCtx  = user32.NewProc("SetProcessDpiAwarenessContext")
	pInvalidateRect    = user32.NewProc("InvalidateRect")

	pCreateSolidBrush = gdi32.NewProc("CreateSolidBrush")
	pSetTextColor     = gdi32.NewProc("SetTextColor")
	pSetBkMode        = gdi32.NewProc("SetBkMode")
	pCreateFontW      = gdi32.NewProc("CreateFontW")
	pSelectObject     = gdi32.NewProc("SelectObject")
	pDeleteObject     = gdi32.NewProc("DeleteObject")
	pStretchDIBits    = gdi32.NewProc("StretchDIBits")
	pCreateRoundRect  = gdi32.NewProc("CreateRoundRectRgn")

	pGetModuleHandleW = kernel32.NewProc("GetModuleHandleW")
)

type wndClassExW struct {
	cbSize        uint32
	style         uint32
	lpfnWndProc   uintptr
	cbClsExtra    int32
	cbWndExtra    int32
	hInstance     windows.Handle
	hIcon         windows.Handle
	hCursor       windows.Handle
	hbrBackground windows.Handle
	lpszMenuName  *uint16
	lpszClassName *uint16
	hIconSm       windows.Handle
}

type msg struct {
	hwnd    windows.Handle
	message uint32
	wParam  uintptr
	lParam  uintptr
	time    uint32
	pt      struct{ x, y int32 }
}

type rect struct{ left, top, right, bottom int32 }

type paintStruct struct {
	hdc         windows.Handle
	fErase      int32
	rcPaint     rect
	fRestore    int32
	fIncUpdate  int32
	rgbReserved [32]byte
}

type bitmapInfoHeader struct {
	biSize          uint32
	biWidth         int32
	biHeight        int32
	biPlanes        uint16
	biBitCount      uint16
	biCompression   uint32
	biSizeImage     uint32
	biXPelsPerMeter int32
	biYPelsPerMeter int32
	biClrUsed       uint32
	biClrImportant  uint32
}

var (
	payload  []byte
	iconSize = 128
	iconBits []byte
	hwndMain windows.Handle
	status   = "正在准备更新…"
	hint    = "请稍候，更新完成后会自动启动"
)

func main() {
	flag.Parse()
	loadIcon()

	// 优先用内嵌在自身末尾的更新包（单文件分发）；其次找同目录的 zip
	if payload = embeddedPayload(); payload != nil {
		debugf("使用内嵌更新包：%d 字节", len(payload))
	} else if *flagZip == "" {
		*flagZip = findUpdateZip()
	}
	if *flagDir == "" {
		*flagDir = installDirFromRegistry()
	}
	if *flagDir != "" {
		// 去掉结尾的 \ 或 /，避免拼命令行时把引号转义掉
		*flagDir = filepath.Clean(*flagDir)
	}

	if payload == nil && *flagZip == "" || *flagDir == "" {
		status = "缺少更新信息"
		hint = "请从 App 内点击「下载更新」"
		showHelpAndExit()
		return
	}

	go work()
	runWindow()
}

// showHelpAndExit 只显示提示窗口，5 秒后自己关掉（双击误开时不会一闪而过）
func showHelpAndExit() {
	go func() {
		sleepMS(5000)
		closeWindow()
	}()
	runWindow()
}

func runWindow() {
	pSetProcessDpiCtx.Call(^uintptr(3))

	className, _ := windows.UTF16PtrFromString("TbUpdaterWnd")
	title, _ := windows.UTF16PtrFromString("中育Toolbox 正在更新中")
	hInst, _, _ := pGetModuleHandleW.Call(0)

	wc := wndClassExW{
		style:         0x0003,
		lpfnWndProc:   syscall.NewCallback(wndProc),
		hInstance:     windows.Handle(hInst),
		lpszClassName: className,
	}
	wc.cbSize = uint32(unsafe.Sizeof(wc))
	pRegisterClassExW.Call(uintptr(unsafe.Pointer(&wc)))

	sw, _, _ := pGetSystemMetric.Call(0)
	sh, _, _ := pGetSystemMetric.Call(1)
	x := (int(sw) - windowWidth) / 2
	y := (int(sh) - windowHeight) / 2

	hwnd, _, _ := pCreateWindowExW.Call(
		0,
		uintptr(unsafe.Pointer(className)),
		uintptr(unsafe.Pointer(title)),
		0x80000000, // WS_POPUP
		uintptr(x), uintptr(y), windowWidth, windowHeight,
		0, 0, hInst, 0,
	)
	if hwnd == 0 {
		fmt.Fprintln(os.Stderr, "创建窗口失败")
		os.Exit(1)
	}
	hwndMain = windows.Handle(hwnd)

	if rgn, _, _ := pCreateRoundRect.Call(0, 0, windowWidth, windowHeight, 18, 18); rgn != 0 {
		pSetWindowRgn.Call(hwnd, rgn, 1)
	}
	pShowWindow.Call(hwnd, 5)
	pUpdateWindow.Call(hwnd)

	var m msg
	for {
		ret, _, _ := pGetMessageW.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
		if int32(ret) <= 0 {
			break
		}
		pTranslateMessage.Call(uintptr(unsafe.Pointer(&m)))
		pDispatchMessageW.Call(uintptr(unsafe.Pointer(&m)))
	}
}

func setStatus(text, sub string) {
	status = text
	if sub != "" {
		hint = sub
	}
	if hwndMain != 0 {
		pInvalidateRect.Call(uintptr(hwndMain), 0, 1)
	}
}

func closeWindow() {
	if hwndMain != 0 {
		pPostMessageW.Call(uintptr(hwndMain), 0x0010, 0, 0) // WM_CLOSE
	}
}

// work 真正的更新流程
func work() {
	if *flagPID > 0 {
		debugf("等待主进程退出：pid=%d", *flagPID)
		waitForExit(*flagPID)
	} else {
		// 手动双击：没有 pid，自己把正在运行的 App 关掉，否则文件被占用
		stopRunningApp()
	}
	sleepMS(600)
	debugf("探测目录可写：%s", *flagDir)

	if err := probeWritable(*flagDir); err != nil {
		if *flagElevated || !isPermissionError(err) {
			debugf("目录不可写（已提权=%v）：%v", *flagElevated, err)
			fail("安装目录不可写：" + err.Error())
			return
		}
		setStatus("需要管理员权限…", "正在请求授权，请在弹出的窗口里点「是」")
		if err := relaunchElevated(); err != nil {
			fail(err.Error())
			return
		}
		// 交给提权后的自己，本进程退出
		sleepMS(300)
		os.Exit(0)
	}

	setStatus("正在更新中…", "请稍候，更新完成后会自动启动")
	debugf("开始解压：zip=%s payload=%d", *flagZip, len(payload))

	count, err := apply(*flagZip, payload, *flagDir)
	if err != nil {
		debugf("解压失败：%v", err)
		if isPermissionError(err) && !*flagElevated {
			setStatus("需要管理员权限…", "正在请求授权，请在弹出的窗口里点「是」")
			if e := relaunchElevated(); e != nil {
				fail(e.Error())
				return
			}
			os.Exit(0)
		}
		fail("更新失败：" + err.Error())
		return
	}

	// 优先用命令行给的版本，没有就用更新包 manifest 里记录的 to
	syncVersion := *flagVersion
	if syncVersion == "" {
		syncVersion = manifestVersion
	}
	debugf("同步卸载信息版本：%q（flag=%q manifest=%q）", syncVersion, *flagVersion, manifestVersion)
	updateUninstallEntry(*flagDir, syncVersion)

	exePath := filepath.Join(*flagDir, *flagExe)
	if _, err := os.Stat(exePath); err == nil {
		setStatus("更新完成，正在启动…", fmt.Sprintf("已更新 %d 个文件", count))
		sleepMS(400)
		if err := startApp(exePath, *flagDir); err != nil {
			fail("启动失败：" + err.Error())
			return
		}
		sleepMS(400)
		closeWindow()
		return
	}

	setStatus("更新完成", "主程序不存在，请到官网重新安装")
	sleepMS(2500)
	closeWindow()
}

func fail(text string) {
	debugf("失败：%s", text)
	setStatus("更新没有完成", text)
	sleepMS(6000)
	closeWindow()
}

func wndProc(hwnd windows.Handle, message uint32, wParam, lParam uintptr) uintptr {
	switch message {
	case 0x000F: // WM_PAINT
		paint(hwnd)
		return 0
	case 0x0014: // WM_ERASEBKGND
		return 1
	case 0x0010: // WM_CLOSE
		pDefWindowProcW.Call(uintptr(hwnd), uintptr(message), wParam, lParam)
		pPostQuitMessage.Call(0)
		return 0
	}
	ret, _, _ := pDefWindowProcW.Call(uintptr(hwnd), uintptr(message), wParam, lParam)
	return ret
}

func paint(hwnd windows.Handle) {
	var ps paintStruct
	hdc, _, _ := pBeginPaint.Call(uintptr(hwnd), uintptr(unsafe.Pointer(&ps)))
	defer pEndPaint.Call(uintptr(hwnd), uintptr(unsafe.Pointer(&ps)))
	if hdc == 0 {
		return
	}
	var rc rect
	pGetClientRect.Call(uintptr(hwnd), uintptr(unsafe.Pointer(&rc)))

	brush, _, _ := pCreateSolidBrush.Call(bgR<<16 | bgG<<8 | bgB)
	pFillRect.Call(hdc, uintptr(unsafe.Pointer(&rc)), brush)
	pDeleteObject.Call(brush)
	pSetBkMode.Call(hdc, 1)

	if iconBits != nil {
		x := (windowWidth - iconSize) / 2
		bmi := bitmapInfoHeader{
			biSize:      uint32(unsafe.Sizeof(bitmapInfoHeader{})),
			biWidth:     int32(iconSize),
			biHeight:    -int32(iconSize),
			biPlanes:    1,
			biBitCount:  32,
			biSizeImage: uint32(len(iconBits)),
		}
		pStretchDIBits.Call(hdc,
			uintptr(x), 40, uintptr(iconSize), uintptr(iconSize),
			0, 0, uintptr(iconSize), uintptr(iconSize),
			uintptr(unsafe.Pointer(&iconBits[0])),
			uintptr(unsafe.Pointer(&bmi)), 0, 0x00CC0020)
	}

	drawText(hdc, "中育Toolbox", 188, 20, 700, 0x001F1B1B)
	drawText(hdc, status, 226, 13, 400, 0x00725D5A)
	drawText(hdc, hint, 266, 9, 400, 0x00999999)
}

func drawText(hdc uintptr, text string, top, size, weight int, color uintptr) {
	fontName, _ := windows.UTF16PtrFromString("Microsoft YaHei UI")
	font, _, _ := pCreateFontW.Call(
		uintptr(-size*96/72), 0, 0, 0, uintptr(weight),
		0, 0, 0, 0x86, 0, 0, 0, 0,
		uintptr(unsafe.Pointer(fontName)))
	old, _, _ := pSelectObject.Call(hdc, font)
	pSetTextColor.Call(hdc, color)
	wtext, _ := windows.UTF16PtrFromString(text)
	rc := rect{0, int32(top), int32(windowWidth), int32(top + 34)}
	pDrawTextW.Call(hdc, uintptr(unsafe.Pointer(wtext)), ^uintptr(0),
		uintptr(unsafe.Pointer(&rc)), 0x0001|0x0004)
	pSelectObject.Call(hdc, old)
	pDeleteObject.Call(font)
}

func loadIcon() {
	img, err := png.Decode(bytes.NewReader(iconPNG))
	if err != nil {
		return
	}
	iconBits = make([]byte, iconSize*iconSize*4)
	src := img.Bounds()
	for y := 0; y < iconSize; y++ {
		for x := 0; x < iconSize; x++ {
			sx := src.Min.X + (x*src.Dx())/iconSize
			sy := src.Min.Y + (y*src.Dy())/iconSize
			r, g, b, a := img.At(sx, sy).RGBA()
			na := uint32(0xFFFF) - a
			r = r + uint32(bgR)*na/0xFF
			g = g + uint32(bgG)*na/0xFF
			b = b + uint32(bgB)*na/0xFF
			if r > 0xFFFF {
				r = 0xFFFF
			}
			if g > 0xFFFF {
				g = 0xFFFF
			}
			if b > 0xFFFF {
				b = 0xFFFF
			}
			i := (y*iconSize + x) * 4
			iconBits[i] = byte(b >> 8)
			iconBits[i+1] = byte(g >> 8)
			iconBits[i+2] = byte(r >> 8)
			iconBits[i+3] = 0xFF
		}
	}
}

func sleepMS(ms int) { time.Sleep(time.Duration(ms) * time.Millisecond) }


func debugf(format string, args ...any) {
	if f, err := os.OpenFile(filepath.Join(os.TempDir(), "tb-update", "updater.log"),
		os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o644); err == nil {
		defer f.Close()
		fmt.Fprintf(f, "[%s] %s\n", time.Now().Format("2006-01-02 15:04:05"),
			fmt.Sprintf(format, args...))
	}
}

// stopRunningApp 关掉正在运行的客户端（手动双击更新时用）
func stopRunningApp() {
	if isProcessRunning(flagExeName) {
		debugf("检测到客户端在运行，尝试关闭")
		_ = exec.Command("taskkill", "/IM", flagExeName).Run()
		for i := 0; i < 20; i++ {
			if !isProcessRunning(flagExeName) {
				return
			}
			sleepMS(300)
		}
		debugf("客户端没有正常退出，强制结束")
		_ = exec.Command("taskkill", "/F", "/IM", flagExeName).Run()
		sleepMS(500)
	}
}

func isProcessRunning(name string) bool {
	out, err := exec.Command("tasklist", "/FI", "IMAGENAME eq "+name, "/NH").Output()
	if err != nil {
		return false
	}
	return strings.Contains(strings.ToLower(string(out)), strings.ToLower(name))
}
