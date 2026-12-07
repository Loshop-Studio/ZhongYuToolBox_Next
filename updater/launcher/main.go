// 中育Toolbox 更新启动器
//
// 作用：给增量更新包套一层「正在更新中」的大图窗口。
// Inno Setup 7 是 stub + 自解压结构，无法在同一进程里既显示自定义窗口又静默安装，
// 所以这里用一个独立的小程序：
//
//	zhongyu_update_launcher.exe -setup <更新包.exe> [-dir <安装目录>]
//
// 流程：居中显示大图 → 以管理员身份静默运行更新包 → 等它结束 → 关窗口。
// 更新包自己负责关掉 App、替换文件、更新卸载信息、装完重启（[Run]）。
package main

import (
	"bytes"
	_ "embed"
	"flag"
	"fmt"
	"image/png"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
)

//go:embed icon.png
var iconPNG []byte

var (
	flagSetup = flag.String("setup", "", "更新包路径（Inno setup）")
	flagDir   = flag.String("dir", "", "安装目录，省略则让安装包按注册表定位")
)

const (
	windowWidth  = 560
	windowHeight = 340
	bgB, bgG, bgR = 0xFB, 0xF6, 0xF7 // #F7F6FB
)

var (
	user32   = windows.NewLazySystemDLL("user32.dll")
	gdi32    = windows.NewLazySystemDLL("gdi32.dll")
	shell32  = windows.NewLazySystemDLL("shell32.dll")
	kernel32 = windows.NewLazySystemDLL("kernel32.dll")

	pRegisterClassExW = user32.NewProc("RegisterClassExW")
	pCreateWindowExW  = user32.NewProc("CreateWindowExW")
	pDefWindowProcW   = user32.NewProc("DefWindowProcW")
	pShowWindow       = user32.NewProc("ShowWindow")
	pGetMessageW      = user32.NewProc("GetMessageW")
	pTranslateMessage = user32.NewProc("TranslateMessage")
	pDispatchMessageW = user32.NewProc("DispatchMessageW")
	pBeginPaint       = user32.NewProc("BeginPaint")
	pEndPaint         = user32.NewProc("EndPaint")
	pGetClientRect    = user32.NewProc("GetClientRect")
	pPostQuitMessage  = user32.NewProc("PostQuitMessage")
	pPostMessageW     = user32.NewProc("PostMessageW")
	pFillRect         = user32.NewProc("FillRect")
	pDrawTextW        = user32.NewProc("DrawTextW")
	pSetWindowRgn     = user32.NewProc("SetWindowRgn")
	pGetSystemMetric  = user32.NewProc("GetSystemMetrics")
	pSetProcessDpiCtx = user32.NewProc("SetProcessDpiAwarenessContext")

	pCreateSolidBrush = gdi32.NewProc("CreateSolidBrush")
	pSetTextColor     = gdi32.NewProc("SetTextColor")
	pSetBkMode        = gdi32.NewProc("SetBkMode")
	pCreateFontW      = gdi32.NewProc("CreateFontW")
	pSelectObject     = gdi32.NewProc("SelectObject")
	pDeleteObject     = gdi32.NewProc("DeleteObject")
	pStretchDIBits    = gdi32.NewProc("StretchDIBits")
	pCreateRoundRect  = gdi32.NewProc("CreateRoundRectRgn")

	pShellExecuteExW  = shell32.NewProc("ShellExecuteExW")
	pWaitForSingleObj = kernel32.NewProc("WaitForSingleObject")
	pGetModuleHandleW = kernel32.NewProc("GetModuleHandleW")
	pCloseHandle      = kernel32.NewProc("CloseHandle")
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

type shellExecuteInfo struct {
	cbSize       uint32
	fMask        uint32
	hwnd         windows.Handle
	lpVerb       *uint16
	lpFile       *uint16
	lpParameters *uint16
	lpDirectory  *uint16
	nShow        int32
	hInstApp     windows.Handle
	lpIDList     uintptr
	lpClass      *uint16
	hkeyClass    windows.Handle
	dwHotKey     uint32
	hIcon        windows.Handle
	hProcess     windows.Handle
}

var (
	iconSize = 128
	iconBits []byte
	hwndMain windows.Handle
	status   = "正在更新中…"
)

func main() {
	flag.Parse()
	if *flagSetup == "" {
		// 双击运行：自动找同目录下的更新包（*-update*.exe）
		*flagSetup = findUpdatePackage()
	}
	if *flagSetup == "" {
		fmt.Fprintln(os.Stderr, "缺少 -setup 参数，且同目录下没有找到 *-update*.exe")
		os.Exit(2)
	}
	loadIcon()
	runUI()
}

// findUpdatePackage 在启动器所在目录里找最新的 *update*.exe
func findUpdatePackage() string {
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
		if !strings.Contains(name, "update") || !strings.HasSuffix(name, ".exe") {
			continue
		}
		if name == strings.ToLower(filepath.Base(exe)) {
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

func runUI() {
	// 高 DPI 下文字不糊（DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 = -4）
	pSetProcessDpiCtx.Call(^uintptr(3))

	className, _ := windows.UTF16PtrFromString("TbUpdateLauncherWnd")
	title, _ := windows.UTF16PtrFromString("中育Toolbox 正在更新中")
	hInst, _, _ := pGetModuleHandleW.Call(0)

	wc := wndClassExW{
		style:         0x0003, // CS_VREDRAW|CS_HREDRAW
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
	pShowWindow.Call(hwnd, 5) // SW_SHOW

	go install()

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

func install() {
	time.Sleep(700 * time.Millisecond)

	setup, err := filepath.Abs(*flagSetup)
	if err != nil || !fileExists(setup) {
		fail("更新包不存在，请重新下载")
		return
	}

	verb, _ := windows.UTF16PtrFromString("runas")
	file, _ := windows.UTF16PtrFromString(setup)
	params, _ := windows.UTF16PtrFromString(buildParams())
	dir, _ := windows.UTF16PtrFromString(filepath.Dir(setup))

	sei := shellExecuteInfo{
		fMask:        0x00000040, // SEE_MASK_NOCLOSEPROCESS
		lpVerb:       verb,
		lpFile:       file,
		lpParameters: params,
		lpDirectory:  dir,
		nShow:        0, // SW_HIDE
	}
	sei.cbSize = uint32(unsafe.Sizeof(sei))

	ok, _, _ := pShellExecuteExW.Call(uintptr(unsafe.Pointer(&sei)))
	if ok == 0 || sei.hProcess == 0 {
		fail("无法启动更新包（可能取消了管理员授权）")
		return
	}
	pWaitForSingleObj.Call(uintptr(sei.hProcess), 0xFFFFFFFF) // INFINITE
	pCloseHandle.Call(uintptr(sei.hProcess))
	closeWindow()
}

func buildParams() string {
	p := "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS"
	if *flagDir != "" {
		p += ` /DIR="` + *flagDir + `"`
	}
	return p
}

func fail(text string) {
	status = text
	repaint()
	time.Sleep(5 * time.Second)
	closeWindow()
}

func closeWindow() {
	if hwndMain != 0 {
		pPostMessageW.Call(uintptr(hwndMain), 0x0010, 0, 0) // WM_CLOSE
	}
}

func repaint() {
	if hwndMain != 0 {
		pPostMessageW.Call(uintptr(hwndMain), 0x000F, 0, 0) // WM_PAINT
	}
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

	pSetBkMode.Call(hdc, 1) // TRANSPARENT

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
		pStretchDIBits.Call(
			hdc,
			uintptr(x), 40, uintptr(iconSize), uintptr(iconSize),
			0, 0, uintptr(iconSize), uintptr(iconSize),
			uintptr(unsafe.Pointer(&iconBits[0])),
			uintptr(unsafe.Pointer(&bmi)),
			0, 0x00CC0020, // SRCCOPY
		)
	}

	drawText(hdc, "中育Toolbox", 188, 20, 700, 0x001F1B1B)
	drawText(hdc, status, 226, 13, 400, 0x00725D5A)
	drawText(hdc, "请稍候，更新完成后会自动启动", 266, 9, 400, 0x00999999)
}

func drawText(hdc uintptr, text string, top, size, weight int, color uintptr) {
	fontName, _ := windows.UTF16PtrFromString("Microsoft YaHei UI")
	font, _, _ := pCreateFontW.Call(
		uintptr(-size*96/72), 0, 0, 0, uintptr(weight),
		0, 0, 0, 0x86, // GB2312_CHARSET
		0, 0, 0, 0,
		uintptr(unsafe.Pointer(fontName)),
	)
	old, _, _ := pSelectObject.Call(hdc, font)
	pSetTextColor.Call(hdc, color)

	wtext, _ := windows.UTF16PtrFromString(text)
	rc := rect{0, int32(top), int32(windowWidth), int32(top + 34)}
	pDrawTextW.Call(hdc, uintptr(unsafe.Pointer(wtext)), ^uintptr(0),
		uintptr(unsafe.Pointer(&rc)), 0x0001|0x0004) // DT_CENTER|DT_SINGLELINE

	pSelectObject.Call(hdc, old)
	pDeleteObject.Call(font)
}

// loadIcon 把内嵌 PNG 缩放到 128x128，按背景色合成成 BGRA（GDI 不处理 alpha）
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
			r, g, b, a := img.At(sx, sy).RGBA() // 预乘 alpha 的 16 位值
			na := uint32(0xFFFF) - a
			r = r + uint32(bgR)*na/0xFF
			g = g + uint32(bgG)*na/0xFF
			b = b + uint32(bgB)*na/0xFF
			i := (y*iconSize + x) * 4
			if r > 0xFFFF {
				r = 0xFFFF
			}
			if g > 0xFFFF {
				g = 0xFFFF
			}
			if b > 0xFFFF {
				b = 0xFFFF
			}
			iconBits[i] = byte(b >> 8)
			iconBits[i+1] = byte(g >> 8)
			iconBits[i+2] = byte(r >> 8)
			iconBits[i+3] = 0xFF
		}
	}
}

func fileExists(p string) bool {
	st, err := os.Stat(p)
	return err == nil && !st.IsDir()
}
