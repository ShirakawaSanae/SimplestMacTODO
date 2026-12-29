#define NOMINMAX
#define WIN32_LEAN_AND_MEAN

#include <windows.h>
#include <windowsx.h>
#include <commctrl.h>
#include <commdlg.h>
#include <dwmapi.h>
#include <richedit.h>
#include <shellapi.h>
#include <shlobj.h>
#include <objidl.h>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <string>
#include <vector>

namespace Gdiplus {
using std::max;
using std::min;
}
#include <gdiplus.h>

#pragma comment(lib, "user32.lib")
#pragma comment(lib, "gdi32.lib")
#pragma comment(lib, "comctl32.lib")
#pragma comment(lib, "comdlg32.lib")
#pragma comment(lib, "dwmapi.lib")
#pragma comment(lib, "shell32.lib")
#pragma comment(lib, "ole32.lib")
#pragma comment(lib, "gdiplus.lib")

#ifndef DWMWA_WINDOW_CORNER_PREFERENCE
#define DWMWA_WINDOW_CORNER_PREFERENCE 33
#endif
#ifndef DWMWCP_ROUND
#define DWMWCP_ROUND 2
#endif

namespace {

constexpr int kAppIconId = 101;
constexpr wchar_t kMainWindowClass[] = L"SimplestTODO_MainWindow";
constexpr wchar_t kPopoverWindowClass[] = L"SimplestTODO_AppearancePopover";
constexpr wchar_t kAppTitle[] = L"SimplestTODO";

constexpr UINT kMsgTrayIcon = WM_APP + 1;
constexpr UINT_PTR kTimerAutoSave = 1;
constexpr UINT_PTR kEditSubclassId = 1;

constexpr int kCmdTrayShow = 1001;
constexpr int kCmdTrayQuit = 1002;
constexpr int kCmdCut = 2001;
constexpr int kCmdCopy = 2002;
constexpr int kCmdPaste = 2003;
constexpr int kCmdBold = 2004;
constexpr int kCmdItalic = 2005;
constexpr int kCmdSelectAll = 2006;
constexpr int kSliderId = 3001;

constexpr int kHeaderDip = 28;
constexpr int kResizeBorderDip = 6;
constexpr int kMinWidthDip = 210;
constexpr int kMinHeightDip = 190;
constexpr int kDefaultWidthDip = 310;
constexpr int kDefaultHeightDip = 390;
constexpr int kMinOpacityPct = 25;
constexpr int kMaxOpacityPct = 100;

constexpr LONG kFontHeightTwips = 220;    // 11 pt (~14.7 px at 96 DPI)
constexpr LONG kLineSpacingTwips = 440;   // 22 pt (~29.3 px at 96 DPI)

struct ColorPreset {
    const wchar_t* name;
    COLORREF color;
};

constexpr ColorPreset kPresets[] = {
    {L"\u6696\u9EC4", RGB(0xFF, 0xF7, 0xC2)}, // #FFF7C2 Warm Yellow
    {L"\u7C73\u767D", RGB(0xFA, 0xF8, 0xF2)}, // #FAF8F2 Soft Ivory
    {L"\u8584\u8377", RGB(0xE2, 0xF6, 0xEB)}, // #E2F6EB Pale Mint
    {L"\u6674\u7A7A", RGB(0xE3, 0xF1, 0xFF)}, // #E3F1FF Sky Mist
    {L"\u6A31\u7C89", RGB(0xFF, 0xE7, 0xEC)}, // #FFE7EC Soft Blush
    {L"\u66AE\u7070", RGB(0x28, 0x2A, 0x2E)}, // #282A2E Deep Charcoal
};
constexpr int kPresetCount = static_cast<int>(sizeof(kPresets) / sizeof(kPresets[0]));

int ScaleDpi(int dip, int dpi) {
    return MulDiv(dip, dpi, 96);
}

COLORREF BlendColor(COLORREF base, COLORREF overlay, double alpha) {
    const double inv = 1.0 - alpha;
    const BYTE r = static_cast<BYTE>(std::clamp<int>(static_cast<int>(std::lround(GetRValue(base) * inv + GetRValue(overlay) * alpha)), 0, 255));
    const BYTE g = static_cast<BYTE>(std::clamp<int>(static_cast<int>(std::lround(GetGValue(base) * inv + GetGValue(overlay) * alpha)), 0, 255));
    const BYTE b = static_cast<BYTE>(std::clamp<int>(static_cast<int>(std::lround(GetBValue(base) * inv + GetBValue(overlay) * alpha)), 0, 255));
    return RGB(r, g, b);
}

Gdiplus::Color ToGdiColor(COLORREF c, BYTE alpha = 255) {
    return Gdiplus::Color(alpha, GetRValue(c), GetGValue(c), GetBValue(c));
}

bool IsDarkColor(COLORREF c) {
    const double r = GetRValue(c) / 255.0;
    const double g = GetGValue(c) / 255.0;
    const double b = GetBValue(c) / 255.0;
    const double lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    return lum < 0.45;
}

struct NoteTheme {
    COLORREF baseColor = kPresets[0].color;
    int opacityPct = 95;

    bool isDark() const { return IsDarkColor(baseColor); }

    COLORREF textColor() const {
        return isDark() ? RGB(240, 240, 245) : RGB(33, 33, 38);
    }

    COLORREF ruleColor() const {
        return isDark()
            ? BlendColor(baseColor, RGB(255, 255, 255), 0.14)
            : BlendColor(baseColor, RGB(0, 0, 0), 0.11);
    }

    COLORREF headerColor() const {
        return isDark()
            ? BlendColor(baseColor, RGB(255, 255, 255), 0.055)
            : BlendColor(baseColor, RGB(0, 0, 0), 0.045);
    }

    COLORREF headerSepColor() const {
        return isDark()
            ? BlendColor(baseColor, RGB(255, 255, 255), 0.11)
            : BlendColor(baseColor, RGB(0, 0, 0), 0.09);
    }

    COLORREF borderColor() const {
        return isDark()
            ? BlendColor(baseColor, RGB(255, 255, 255), 0.16)
            : BlendColor(baseColor, RGB(0, 0, 0), 0.14);
    }

    COLORREF gripColor() const {
        return isDark()
            ? BlendColor(baseColor, RGB(255, 255, 255), 0.24)
            : BlendColor(baseColor, RGB(0, 0, 0), 0.18);
    }

    COLORREF controlColor(bool hovered) const {
        const double alpha = hovered ? 0.90 : 0.55;
        return isDark()
            ? BlendColor(baseColor, RGB(240, 240, 245), alpha)
            : BlendColor(baseColor, RGB(36, 36, 40), alpha);
    }

    BYTE windowAlphaByte() const {
        const int clamped = std::clamp(opacityPct, kMinOpacityPct, kMaxOpacityPct);
        return static_cast<BYTE>(std::lround(clamped * 255.0 / 100.0));
    }
};

struct AppState {
    HINSTANCE hInstance = nullptr;
    HWND hMainWnd = nullptr;
    HWND hEdit = nullptr;
    HWND hPopover = nullptr;
    HWND hSlider = nullptr;
    HICON hAppIcon = nullptr;
    NOTIFYICONDATAW trayData{};
    bool trayAdded = false;

    NoteTheme theme;
    int dpi = 96;
    bool paletteHovered = false;
    bool trackingMouse = false;
    bool allowQuit = false;
    bool colorDialogOpen = false;
    bool isLoadingNote = false;
    COLORREF customColors[16]{};

    std::wstring dataDir;
    std::wstring notePath;
    std::wstring settingsPath;
};

AppState g_app;

void EnsureStoragePaths() {
    PWSTR appData = nullptr;
    if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_RoamingAppData, 0, nullptr, &appData)) && appData) {
        g_app.dataDir = std::wstring(appData) + L"\\SimplestTODO";
        CoTaskMemFree(appData);
    } else {
        wchar_t tempPath[MAX_PATH]{};
        GetTempPathW(MAX_PATH, tempPath);
        g_app.dataDir = std::wstring(tempPath) + L"SimplestTODO";
    }
    CreateDirectoryW(g_app.dataDir.c_str(), nullptr);
    g_app.notePath = g_app.dataDir + L"\\note.rtf";
    g_app.settingsPath = g_app.dataDir + L"\\settings.ini";
}

void SaveSettings() {
    if (g_app.settingsPath.empty()) return;

    const auto writeInt = [](const wchar_t* key, int value) {
        std::wstring s = std::to_wstring(value);
        WritePrivateProfileStringW(L"Settings", key, s.c_str(), g_app.settingsPath.c_str());
    };

    writeInt(L"ColorR", GetRValue(g_app.theme.baseColor));
    writeInt(L"ColorG", GetGValue(g_app.theme.baseColor));
    writeInt(L"ColorB", GetBValue(g_app.theme.baseColor));
    writeInt(L"OpacityPct", g_app.theme.opacityPct);

    if (g_app.hMainWnd && IsWindow(g_app.hMainWnd)) {
        RECT rc{};
        if (GetWindowRect(g_app.hMainWnd, &rc)) {
            writeInt(L"WindowX", rc.left);
            writeInt(L"WindowY", rc.top);
            writeInt(L"WindowW", rc.right - rc.left);
            writeInt(L"WindowH", rc.bottom - rc.top);
            writeInt(L"HasFrame", 1);
        }
    }
}

RECT LoadSettingsAndInitialRect(int dpi) {
    const int r = GetPrivateProfileIntW(L"Settings", L"ColorR", -1, g_app.settingsPath.c_str());
    const int g = GetPrivateProfileIntW(L"Settings", L"ColorG", -1, g_app.settingsPath.c_str());
    const int b = GetPrivateProfileIntW(L"Settings", L"ColorB", -1, g_app.settingsPath.c_str());
    if (r >= 0 && r <= 255 && g >= 0 && g <= 255 && b >= 0 && b <= 255) {
        g_app.theme.baseColor = RGB(r, g, b);
    } else {
        g_app.theme.baseColor = kPresets[0].color;
    }

    const int op = GetPrivateProfileIntW(L"Settings", L"OpacityPct", 95, g_app.settingsPath.c_str());
    g_app.theme.opacityPct = std::clamp(op, kMinOpacityPct, kMaxOpacityPct);

    const int hasFrame = GetPrivateProfileIntW(L"Settings", L"HasFrame", 0, g_app.settingsPath.c_str());
    if (hasFrame == 1) {
        const int x = GetPrivateProfileIntW(L"Settings", L"WindowX", 100, g_app.settingsPath.c_str());
        const int y = GetPrivateProfileIntW(L"Settings", L"WindowY", 100, g_app.settingsPath.c_str());
        const int w = GetPrivateProfileIntW(L"Settings", L"WindowW", ScaleDpi(kDefaultWidthDip, dpi), g_app.settingsPath.c_str());
        const int h = GetPrivateProfileIntW(L"Settings", L"WindowH", ScaleDpi(kDefaultHeightDip, dpi), g_app.settingsPath.c_str());
        RECT saved{x, y, x + std::max(w, ScaleDpi(kMinWidthDip, dpi)), y + std::max(h, ScaleDpi(kMinHeightDip, dpi))};
        if (MonitorFromRect(&saved, MONITOR_DEFAULTTONULL) != nullptr) {
            return saved;
        }
    }

    RECT workArea{};
    SystemParametersInfoW(SPI_GETWORKAREA, 0, &workArea, 0);
    const int w = ScaleDpi(kDefaultWidthDip, dpi);
    const int h = ScaleDpi(kDefaultHeightDip, dpi);
    const int margin = ScaleDpi(28, dpi);
    return RECT{
        workArea.right - w - margin,
        workArea.top + margin,
        workArea.right - margin,
        workArea.top + margin + h
    };
}

// MARK: - RichEdit RTF Streaming & Normalization

struct StreamOutBuffer {
    std::string data;
};

DWORD CALLBACK RtfStreamOutCallback(DWORD_PTR dwCookie, LPBYTE pbBuff, LONG cb, LONG* pcb) {
    auto* buf = reinterpret_cast<StreamOutBuffer*>(dwCookie);
    if (cb > 0) {
        buf->data.append(reinterpret_cast<const char*>(pbBuff), static_cast<size_t>(cb));
    }
    *pcb = cb;
    return 0;
}

struct StreamInBuffer {
    const char* ptr = nullptr;
    size_t remaining = 0;
};

DWORD CALLBACK RtfStreamInCallback(DWORD_PTR dwCookie, LPBYTE pbBuff, LONG cb, LONG* pcb) {
    auto* buf = reinterpret_cast<StreamInBuffer*>(dwCookie);
    if (buf->remaining == 0) {
        *pcb = 0;
        return 0;
    }
    const size_t toCopy = std::min(static_cast<size_t>(cb), buf->remaining);
    memcpy(pbBuff, buf->ptr, toCopy);
    buf->ptr += toCopy;
    buf->remaining -= toCopy;
    *pcb = static_cast<LONG>(toCopy);
    return 0;
}

void ApplyDefaultEditorFormat(bool applyToAllText) {
    if (!g_app.hEdit) return;

    SendMessageW(g_app.hEdit, EM_SETBKGNDCOLOR, 0, static_cast<LPARAM>(g_app.theme.baseColor));

    CHARFORMAT2W cf{};
    cf.cbSize = sizeof(cf);
    cf.dwMask = CFM_FACE | CFM_SIZE | CFM_COLOR | CFM_BACKCOLOR | CFM_UNDERLINE | CFM_STRIKEOUT | CFM_OFFSET | CFM_CHARSET;
    cf.dwEffects = CFE_AUTOBACKCOLOR;
    cf.yHeight = kFontHeightTwips;
    cf.yOffset = 0;
    cf.crTextColor = g_app.theme.textColor();
    cf.bCharSet = DEFAULT_CHARSET;
    wcscpy_s(cf.szFaceName, L"Microsoft YaHei UI");

    SendMessageW(g_app.hEdit, EM_SETCHARFORMAT, SCF_DEFAULT, reinterpret_cast<LPARAM>(&cf));

    PARAFORMAT2 pf{};
    pf.cbSize = sizeof(pf);
    pf.dwMask = PFM_LINESPACING | PFM_SPACEBEFORE | PFM_SPACEAFTER | PFM_STARTINDENT | PFM_RIGHTINDENT | PFM_OFFSET | PFM_ALIGNMENT;
    pf.bLineSpacingRule = 4; // Exact line height in twips
    pf.dyLineSpacing = kLineSpacingTwips;
    pf.dySpaceBefore = 0;
    pf.dySpaceAfter = 0;
    pf.dxStartIndent = 0;
    pf.dxRightIndent = 0;
    pf.dxOffset = 0;
    pf.wAlignment = PFA_LEFT;

    if (applyToAllText) {
        CHARRANGE prevSel{};
        SendMessageW(g_app.hEdit, EM_EXGETSEL, 0, reinterpret_cast<LPARAM>(&prevSel));
        POINT prevScroll{0, 0};
        SendMessageW(g_app.hEdit, EM_GETSCROLLPOS, 0, reinterpret_cast<LPARAM>(&prevScroll));

        SendMessageW(g_app.hEdit, WM_SETREDRAW, FALSE, 0);
        CHARRANGE allRange{0, -1};
        SendMessageW(g_app.hEdit, EM_EXSETSEL, 0, reinterpret_cast<LPARAM>(&allRange));
        SendMessageW(g_app.hEdit, EM_SETCHARFORMAT, SCF_SELECTION, reinterpret_cast<LPARAM>(&cf));
        SendMessageW(g_app.hEdit, EM_SETPARAFORMAT, 0, reinterpret_cast<LPARAM>(&pf));
        SendMessageW(g_app.hEdit, EM_EXSETSEL, 0, reinterpret_cast<LPARAM>(&prevSel));
        SendMessageW(g_app.hEdit, EM_SETSCROLLPOS, 0, reinterpret_cast<LPARAM>(&prevScroll));
        SendMessageW(g_app.hEdit, WM_SETREDRAW, TRUE, 0);
        InvalidateRect(g_app.hEdit, nullptr, TRUE);
    } else {
        SendMessageW(g_app.hEdit, EM_SETPARAFORMAT, 0, reinterpret_cast<LPARAM>(&pf));
    }
}

void SaveNoteNow() {
    if (!g_app.hEdit || g_app.notePath.empty() || g_app.isLoadingNote) return;

    StreamOutBuffer outBuf;
    EDITSTREAM es{};
    es.dwCookie = reinterpret_cast<DWORD_PTR>(&outBuf);
    es.pfnCallback = RtfStreamOutCallback;
    SendMessageW(g_app.hEdit, EM_STREAMOUT, SF_RTF, reinterpret_cast<LPARAM>(&es));

    const std::wstring tmpPath = g_app.notePath + L".tmp";
    std::ofstream ofs(tmpPath, std::ios::binary | std::ios::trunc);
    if (ofs) {
        ofs.write(outBuf.data.data(), static_cast<std::streamsize>(outBuf.data.size()));
        ofs.close();
        MoveFileExW(tmpPath.c_str(), g_app.notePath.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH);
    }
}

void LoadNoteFromDisk() {
    if (!g_app.hEdit) return;
    g_app.isLoadingNote = true;

    std::ifstream ifs(g_app.notePath, std::ios::binary);
    if (ifs) {
        std::string content((std::istreambuf_iterator<char>(ifs)), std::istreambuf_iterator<char>());
        if (!content.empty()) {
            StreamInBuffer inBuf{content.data(), content.size()};
            EDITSTREAM es{};
            es.dwCookie = reinterpret_cast<DWORD_PTR>(&inBuf);
            es.pfnCallback = RtfStreamInCallback;
            SendMessageW(g_app.hEdit, EM_STREAMIN, SF_RTF, reinterpret_cast<LPARAM>(&es));
        }
    }

    ApplyDefaultEditorFormat(true);
    const LRESULT textLen = SendMessageW(g_app.hEdit, WM_GETTEXTLENGTH, 0, 0);
    CHARRANGE endSel{static_cast<LONG>(textLen), static_cast<LONG>(textLen)};
    SendMessageW(g_app.hEdit, EM_EXSETSEL, 0, reinterpret_cast<LPARAM>(&endSel));
    SendMessageW(g_app.hEdit, EM_EMPTYUNDOBUFFER, 0, 0);
    g_app.isLoadingNote = false;
}

void ScheduleAutoSave() {
    if (!g_app.hMainWnd || g_app.isLoadingNote) return;
    SetTimer(g_app.hMainWnd, kTimerAutoSave, 350, nullptr);
}

// MARK: - Formatting & Clean Paste

void ToggleSelectionTrait(DWORD maskBit, DWORD effectBit) {
    if (!g_app.hEdit) return;
    CHARFORMAT2W cf{};
    cf.cbSize = sizeof(cf);
    SendMessageW(g_app.hEdit, EM_GETCHARFORMAT, SCF_SELECTION, reinterpret_cast<LPARAM>(&cf));

    const bool currentlyOn = ((cf.dwMask & maskBit) != 0) && ((cf.dwEffects & effectBit) != 0);
    CHARFORMAT2W next{};
    next.cbSize = sizeof(next);
    next.dwMask = maskBit;
    next.dwEffects = currentlyOn ? 0 : effectBit;
    SendMessageW(g_app.hEdit, EM_SETCHARFORMAT, SCF_SELECTION, reinterpret_cast<LPARAM>(&next));
    ScheduleAutoSave();
}

void PastePlainNormalized() {
    if (!g_app.hEdit) return;
    if (!OpenClipboard(g_app.hEdit)) return;

    std::wstring text;
    if (HANDLE hData = GetClipboardData(CF_UNICODETEXT)) {
        if (const wchar_t* raw = static_cast<const wchar_t*>(GlobalLock(hData))) {
            text = raw;
            GlobalUnlock(hData);
        }
    }
    CloseClipboard();

    if (text.empty()) return;

    // Normalize CRLF -> CR for RichEdit internal representation
    std::wstring clean;
    clean.reserve(text.size());
    for (size_t i = 0; i < text.size(); ++i) {
        if (text[i] == L'\r' && i + 1 < text.size() && text[i + 1] == L'\n') {
            clean.push_back(L'\r');
            ++i;
        } else if (text[i] == L'\n') {
            clean.push_back(L'\r');
        } else {
            clean.push_back(text[i]);
        }
    }

    CHARRANGE beforeSel{};
    SendMessageW(g_app.hEdit, EM_EXGETSEL, 0, reinterpret_cast<LPARAM>(&beforeSel));
    SendMessageW(g_app.hEdit, EM_REPLACESEL, TRUE, reinterpret_cast<LPARAM>(clean.c_str()));

    CHARRANGE afterSel{};
    SendMessageW(g_app.hEdit, EM_EXGETSEL, 0, reinterpret_cast<LPARAM>(&afterSel));

    // Enforce system font + theme color + exact line height on the pasted region
    CHARRANGE pastedRange{beforeSel.cpMin, afterSel.cpMax};
    CHARFORMAT2W cf{};
    cf.cbSize = sizeof(cf);
    cf.dwMask = CFM_FACE | CFM_SIZE | CFM_COLOR | CFM_BACKCOLOR | CFM_UNDERLINE | CFM_STRIKEOUT | CFM_OFFSET;
    cf.dwEffects = CFE_AUTOBACKCOLOR;
    cf.yHeight = kFontHeightTwips;
    cf.crTextColor = g_app.theme.textColor();
    wcscpy_s(cf.szFaceName, L"Microsoft YaHei UI");

    PARAFORMAT2 pf{};
    pf.cbSize = sizeof(pf);
    pf.dwMask = PFM_LINESPACING | PFM_SPACEBEFORE | PFM_SPACEAFTER | PFM_STARTINDENT | PFM_RIGHTINDENT | PFM_OFFSET | PFM_ALIGNMENT;
    pf.bLineSpacingRule = 4;
    pf.dyLineSpacing = kLineSpacingTwips;
    pf.wAlignment = PFA_LEFT;

    SendMessageW(g_app.hEdit, WM_SETREDRAW, FALSE, 0);
    SendMessageW(g_app.hEdit, EM_EXSETSEL, 0, reinterpret_cast<LPARAM>(&pastedRange));
    SendMessageW(g_app.hEdit, EM_SETCHARFORMAT, SCF_SELECTION, reinterpret_cast<LPARAM>(&cf));
    SendMessageW(g_app.hEdit, EM_SETPARAFORMAT, 0, reinterpret_cast<LPARAM>(&pf));
    SendMessageW(g_app.hEdit, EM_EXSETSEL, 0, reinterpret_cast<LPARAM>(&afterSel));
    SendMessageW(g_app.hEdit, WM_SETREDRAW, TRUE, 0);
    InvalidateRect(g_app.hEdit, nullptr, TRUE);
    ScheduleAutoSave();
}

// MARK: - Ruled Lines Painting & RichEdit Subclass

void DrawRuledLinesOverlay(HWND hEdit) {
    RECT rcClient{};
    GetClientRect(hEdit, &rcClient);
    RECT rcEdit{};
    SendMessageW(hEdit, EM_GETRECT, 0, reinterpret_cast<LPARAM>(&rcEdit));
    POINT scrollPos{0, 0};
    SendMessageW(hEdit, EM_GETSCROLLPOS, 0, reinterpret_cast<LPARAM>(&scrollPos));

    const int dpi = g_app.dpi;
    int lineHeightPx = MulDiv(kLineSpacingTwips, dpi, 1440);
    if (lineHeightPx < 14) lineHeightPx = 28;

    const int leftX = std::max(0L, rcEdit.left - ScaleDpi(2, dpi));
    const int rightX = std::min(rcClient.right, rcEdit.right + ScaleDpi(2, dpi));
    if (rightX <= leftX) return;

    HDC hdc = GetDC(hEdit);
    if (!hdc) return;

    HPEN pen = CreatePen(PS_SOLID, 1, g_app.theme.ruleColor());
    HGDIOBJ oldPen = SelectObject(hdc, pen);

    const int offset = ((scrollPos.y % lineHeightPx) + lineHeightPx) % lineHeightPx;
    int y = rcEdit.top - offset + lineHeightPx;
    while (y < rcEdit.top + 4) {
        y += lineHeightPx;
    }

    for (; y < rcClient.bottom; y += lineHeightPx) {
        const int lineY = y - 1;
        MoveToEx(hdc, leftX, lineY, nullptr);
        LineTo(hdc, rightX, lineY);
    }

    SelectObject(hdc, oldPen);
    DeleteObject(pen);
    ReleaseDC(hEdit, hdc);
}

void ShowEditorContextMenu(HWND hEdit, int screenX, int screenY) {
    HMENU menu = CreatePopupMenu();
    if (!menu) return;

    AppendMenuW(menu, MF_STRING, kCmdCut, L"\u526A\u5207\tCtrl+X");
    AppendMenuW(menu, MF_STRING, kCmdCopy, L"\u590D\u5236\tCtrl+C");
    AppendMenuW(menu, MF_STRING, kCmdPaste, L"\u7C98\u8D34\tCtrl+V");
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(menu, MF_STRING, kCmdBold, L"\u52A0\u7C97\tCtrl+B");
    AppendMenuW(menu, MF_STRING, kCmdItalic, L"\u659C\u4F53\tCtrl+I");
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(menu, MF_STRING, kCmdSelectAll, L"\u5168\u9009\tCtrl+A");

    const UINT cmd = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON, screenX, screenY, 0, hEdit, nullptr);
    DestroyMenu(menu);

    switch (cmd) {
        case kCmdCut:
            SendMessageW(hEdit, WM_CUT, 0, 0);
            break;
        case kCmdCopy:
            SendMessageW(hEdit, WM_COPY, 0, 0);
            break;
        case kCmdPaste:
            PastePlainNormalized();
            break;
        case kCmdBold:
            ToggleSelectionTrait(CFM_BOLD, CFE_BOLD);
            break;
        case kCmdItalic:
            ToggleSelectionTrait(CFM_ITALIC, CFE_ITALIC);
            break;
        case kCmdSelectAll: {
            CHARRANGE all{0, -1};
            SendMessageW(hEdit, EM_EXSETSEL, 0, reinterpret_cast<LPARAM>(&all));
            break;
        }
        default:
            break;
    }
}

LRESULT CALLBACK EditSubclassProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam, UINT_PTR, DWORD_PTR) {
    switch (msg) {
        case WM_SYSKEYDOWN: {
            if (wParam == VK_F4) {
                return 0; // Block Alt+F4
            }
            break;
        }
        case WM_KEYDOWN: {
            const bool ctrl = (GetKeyState(VK_CONTROL) & 0x8000) != 0;
            const bool alt = (GetKeyState(VK_MENU) & 0x8000) != 0;
            const bool shift = (GetKeyState(VK_SHIFT) & 0x8000) != 0;
            if (ctrl && !alt) {
                if (wParam == 'B') {
                    ToggleSelectionTrait(CFM_BOLD, CFE_BOLD);
                    return 0;
                }
                if (wParam == 'I') {
                    ToggleSelectionTrait(CFM_ITALIC, CFE_ITALIC);
                    return 0;
                }
                if (wParam == 'V') {
                    PastePlainNormalized();
                    return 0;
                }
                if (wParam == 'Z' && shift) {
                    SendMessageW(hwnd, EM_REDO, 0, 0);
                    return 0;
                }
                // Block close shortcut & unused RichEdit formatting shortcuts
                if (wParam == 'W' || wParam == 'U' || wParam == 'E' || wParam == 'L' ||
                    wParam == 'R' || wParam == 'J' || wParam == VK_OEM_PLUS || wParam == VK_OEM_MINUS) {
                    return 0;
                }
            }
            break;
        }
        case WM_CHAR: {
            const bool ctrl = (GetKeyState(VK_CONTROL) & 0x8000) != 0;
            if (ctrl && (wParam == 0x02 || wParam == 0x09 || wParam == 0x15 || wParam == 0x17)) {
                return 0; // Suppress ^B, ^I (Tab), ^U, ^W control chars
            }
            break;
        }
        case WM_PASTE: {
            PastePlainNormalized();
            return 0;
        }
        case WM_CONTEXTMENU: {
            int x = GET_X_LPARAM(lParam);
            int y = GET_Y_LPARAM(lParam);
            if (x == -1 && y == -1) {
                RECT rc{};
                GetWindowRect(hwnd, &rc);
                x = rc.left + 20;
                y = rc.top + 20;
            }
            ShowEditorContextMenu(hwnd, x, y);
            return 0;
        }
        case WM_VSCROLL:
        case WM_MOUSEWHEEL: {
            const LRESULT res = DefSubclassProc(hwnd, msg, wParam, lParam);
            InvalidateRect(hwnd, nullptr, FALSE);
            return res;
        }
        case WM_PAINT: {
            const LRESULT res = DefSubclassProc(hwnd, msg, wParam, lParam);
            DrawRuledLinesOverlay(hwnd);
            return res;
        }
        default:
            break;
    }
    return DefSubclassProc(hwnd, msg, wParam, lParam);
}

// MARK: - Theme Application & Geometry Helpers

RECT GetPaletteButtonRect(const RECT& clientRect, int dpi) {
    const int headerH = ScaleDpi(kHeaderDip, dpi);
    const int btnSize = ScaleDpi(22, dpi);
    const int rightPad = ScaleDpi(6, dpi);
    const int x = clientRect.right - rightPad - btnSize;
    const int y = (headerH - btnSize) / 2;
    return RECT{x, y, x + btnSize, y + btnSize};
}

void UpdateEditorLayout() {
    if (!g_app.hMainWnd || !g_app.hEdit) return;
    RECT rc{};
    GetClientRect(g_app.hMainWnd, &rc);
    const int dpi = g_app.dpi;
    const int border = 1;
    const int headerH = ScaleDpi(kHeaderDip, dpi);

    const int editW = std::max(10L, rc.right - rc.left - border * 2);
    const int editH = std::max(10L, rc.bottom - rc.top - headerH - border);
    MoveWindow(g_app.hEdit, border, headerH, editW, editH, TRUE);

    const int padX = ScaleDpi(15, dpi);
    const int padTop = ScaleDpi(6, dpi);
    RECT formatRect{padX, padTop, std::max(padX + 10, editW - padX), std::max(padTop + 10, editH - padTop)};
    SendMessageW(g_app.hEdit, EM_SETRECT, 0, reinterpret_cast<LPARAM>(&formatRect));
    InvalidateRect(g_app.hEdit, nullptr, TRUE);
}

void ApplyThemeToApp() {
    if (g_app.hMainWnd) {
        SetLayeredWindowAttributes(g_app.hMainWnd, 0, g_app.theme.windowAlphaByte(), LWA_ALPHA);
        InvalidateRect(g_app.hMainWnd, nullptr, TRUE);
    }
    if (g_app.hEdit) {
        ApplyDefaultEditorFormat(true);
    }
    if (g_app.hPopover && IsWindowVisible(g_app.hPopover)) {
        InvalidateRect(g_app.hPopover, nullptr, TRUE);
    }
}

// MARK: - Appearance Popover (Color Presets + Custom Picker + Opacity Slider)

RECT GetSwatchRect(int index, int dpi) {
    const int size = ScaleDpi(24, dpi);
    const int gap = ScaleDpi(8, dpi);
    const int startX = ScaleDpi(14, dpi);
    const int y = ScaleDpi(34, dpi);
    const int x = startX + index * (size + gap);
    return RECT{x, y, x + size, y + size};
}

void OpenSystemColorPicker() {
    g_app.colorDialogOpen = true;
    CHOOSECOLORW cc{};
    cc.lStructSize = sizeof(cc);
    cc.hwndOwner = g_app.hMainWnd;
    cc.rgbResult = g_app.theme.baseColor;
    cc.lpCustColors = g_app.customColors;
    cc.Flags = CC_RGBINIT | CC_FULLOPEN;

    if (ChooseColorW(&cc)) {
        g_app.theme.baseColor = cc.rgbResult;
        ApplyThemeToApp();
        SaveSettings();
    }
    g_app.colorDialogOpen = false;
    if (g_app.hPopover && IsWindowVisible(g_app.hPopover)) {
        InvalidateRect(g_app.hPopover, nullptr, TRUE);
    }
}

LRESULT CALLBACK PopoverWndProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    const int dpi = g_app.dpi;
    switch (msg) {
        case WM_CREATE: {
            const int sliderX = ScaleDpi(12, dpi);
            const int sliderY = ScaleDpi(94, dpi);
            const int sliderW = ScaleDpi(226, dpi);
            const int sliderH = ScaleDpi(26, dpi);
            g_app.hSlider = CreateWindowExW(
                0, TRACKBAR_CLASSW, L"",
                WS_CHILD | WS_VISIBLE | TBS_HORZ | TBS_NOTICKS,
                sliderX, sliderY, sliderW, sliderH,
                hwnd, reinterpret_cast<HMENU>(static_cast<INT_PTR>(kSliderId)), g_app.hInstance, nullptr
            );
            SendMessageW(g_app.hSlider, TBM_SETRANGE, TRUE, MAKELPARAM(kMinOpacityPct, kMaxOpacityPct));
            SendMessageW(g_app.hSlider, TBM_SETPOS, TRUE, g_app.theme.opacityPct);
            return 0;
        }
        case WM_CTLCOLORSTATIC: {
            HDC hdc = reinterpret_cast<HDC>(wParam);
            SetBkColor(hdc, RGB(248, 248, 250));
            return reinterpret_cast<LRESULT>(GetStockObject(WHITE_BRUSH));
        }
        case WM_HSCROLL: {
            if (reinterpret_cast<HWND>(lParam) == g_app.hSlider) {
                const int pos = static_cast<int>(SendMessageW(g_app.hSlider, TBM_GETPOS, 0, 0));
                g_app.theme.opacityPct = std::clamp(pos, kMinOpacityPct, kMaxOpacityPct);
                ApplyThemeToApp();
                SaveSettings();
                InvalidateRect(hwnd, nullptr, FALSE);
            }
            return 0;
        }
        case WM_LBUTTONDOWN: {
            const POINT pt{GET_X_LPARAM(lParam), GET_Y_LPARAM(lParam)};
            for (int i = 0; i < kPresetCount; ++i) {
                const RECT r = GetSwatchRect(i, dpi);
                if (PtInRect(&r, pt)) {
                    g_app.theme.baseColor = kPresets[i].color;
                    ApplyThemeToApp();
                    SaveSettings();
                    InvalidateRect(hwnd, nullptr, FALSE);
                    return 0;
                }
            }
            const RECT customRect = GetSwatchRect(kPresetCount, dpi);
            if (PtInRect(&customRect, pt)) {
                OpenSystemColorPicker();
                return 0;
            }
            return 0;
        }
        case WM_ACTIVATE: {
            if (LOWORD(wParam) == WA_INACTIVE && !g_app.colorDialogOpen) {
                ShowWindow(hwnd, SW_HIDE);
            }
            return 0;
        }
        case WM_KEYDOWN: {
            if (wParam == VK_ESCAPE) {
                ShowWindow(hwnd, SW_HIDE);
                return 0;
            }
            break;
        }
        case WM_PAINT: {
            PAINTSTRUCT ps{};
            HDC hdc = BeginPaint(hwnd, &ps);
            RECT rc{};
            GetClientRect(hwnd, &rc);

            Gdiplus::Graphics g(hdc);
            g.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);
            g.SetTextRenderingHint(Gdiplus::TextRenderingHintClearTypeGridFit);

            Gdiplus::SolidBrush bgBrush(Gdiplus::Color(255, 250, 250, 252));
            g.FillRectangle(&bgBrush, 0, 0, rc.right, rc.bottom);

            Gdiplus::Pen borderPen(Gdiplus::Color(45, 0, 0, 0), 1.0f);
            g.DrawRectangle(&borderPen, 0, 0, rc.right - 1, rc.bottom - 1);

            Gdiplus::FontFamily ff(L"Microsoft YaHei UI");
            Gdiplus::Font labelFont(&ff, static_cast<Gdiplus::REAL>(ScaleDpi(12, dpi)), Gdiplus::FontStyleRegular, Gdiplus::UnitPixel);
            Gdiplus::SolidBrush textBrush(Gdiplus::Color(255, 95, 95, 102));

            // Section 1: Color label
            g.DrawString(L"\u989C\u8272", -1, &labelFont,
                Gdiplus::PointF(static_cast<Gdiplus::REAL>(ScaleDpi(14, dpi)), static_cast<Gdiplus::REAL>(ScaleDpi(12, dpi))),
                &textBrush);

            // Swatches
            bool matchedPreset = false;
            for (int i = 0; i < kPresetCount; ++i) {
                const RECT r = GetSwatchRect(i, dpi);
                const bool selected = (g_app.theme.baseColor == kPresets[i].color);
                if (selected) matchedPreset = true;

                const Gdiplus::REAL pad = static_cast<Gdiplus::REAL>(ScaleDpi(2, dpi));
                const Gdiplus::RectF circle(r.left + pad, r.top + pad, (r.right - r.left) - pad * 2, (r.bottom - r.top) - pad * 2);
                Gdiplus::SolidBrush fill(ToGdiColor(kPresets[i].color));
                g.FillEllipse(&fill, circle);
                Gdiplus::Pen rim(Gdiplus::Color(55, 0, 0, 0), 1.0f);
                g.DrawEllipse(&rim, circle);

                if (selected) {
                    Gdiplus::Pen ring(Gdiplus::Color(255, 0, 120, 212), 2.0f);
                    g.DrawEllipse(&ring, Gdiplus::RectF(
                        static_cast<Gdiplus::REAL>(r.left), static_cast<Gdiplus::REAL>(r.top),
                        static_cast<Gdiplus::REAL>(r.right - r.left), static_cast<Gdiplus::REAL>(r.bottom - r.top)
                    ));
                }
            }

            // Custom rainbow color wheel button
            {
                const RECT r = GetSwatchRect(kPresetCount, dpi);
                const Gdiplus::REAL pad = static_cast<Gdiplus::REAL>(ScaleDpi(2, dpi));
                const Gdiplus::RectF circle(r.left + pad, r.top + pad, (r.right - r.left) - pad * 2, (r.bottom - r.top) - pad * 2);
                const COLORREF wheelColors[6] = {
                    RGB(245, 92, 92), RGB(248, 179, 68), RGB(244, 224, 77),
                    RGB(92, 206, 134), RGB(86, 165, 245), RGB(178, 114, 240)
                };
                for (int s = 0; s < 6; ++s) {
                    Gdiplus::SolidBrush wb(ToGdiColor(wheelColors[s]));
                    g.FillPie(&wb, circle, static_cast<Gdiplus::REAL>(s * 60), 62.0f);
                }
                const Gdiplus::REAL innerInset = circle.Width * 0.28f;
                Gdiplus::RectF inner(circle.X + innerInset, circle.Y + innerInset, circle.Width - innerInset * 2, circle.Height - innerInset * 2);
                Gdiplus::SolidBrush centerBrush(matchedPreset ? Gdiplus::Color(255, 255, 255, 255) : ToGdiColor(g_app.theme.baseColor));
                g.FillEllipse(&centerBrush, inner);
                Gdiplus::Pen rim(Gdiplus::Color(55, 0, 0, 0), 1.0f);
                g.DrawEllipse(&rim, circle);

                if (!matchedPreset) {
                    Gdiplus::Pen ring(Gdiplus::Color(255, 0, 120, 212), 2.0f);
                    g.DrawEllipse(&ring, Gdiplus::RectF(
                        static_cast<Gdiplus::REAL>(r.left), static_cast<Gdiplus::REAL>(r.top),
                        static_cast<Gdiplus::REAL>(r.right - r.left), static_cast<Gdiplus::REAL>(r.bottom - r.top)
                    ));
                }
            }

            // Divider
            const int divY = ScaleDpi(68, dpi);
            Gdiplus::Pen divPen(Gdiplus::Color(30, 0, 0, 0), 1.0f);
            g.DrawLine(&divPen, ScaleDpi(14, dpi), divY, rc.right - ScaleDpi(14, dpi), divY);

            // Section 2: Opacity label + value
            g.DrawString(L"\u900F\u660E\u5EA6", -1, &labelFont,
                Gdiplus::PointF(static_cast<Gdiplus::REAL>(ScaleDpi(14, dpi)), static_cast<Gdiplus::REAL>(ScaleDpi(76, dpi))),
                &textBrush);

            const std::wstring pctText = std::to_wstring(g_app.theme.opacityPct) + L"%";
            Gdiplus::StringFormat rightFmt;
            rightFmt.SetAlignment(Gdiplus::StringAlignmentFar);
            Gdiplus::RectF pctRect(
                static_cast<Gdiplus::REAL>(ScaleDpi(160, dpi)),
                static_cast<Gdiplus::REAL>(ScaleDpi(76, dpi)),
                static_cast<Gdiplus::REAL>(rc.right - ScaleDpi(174, dpi)),
                static_cast<Gdiplus::REAL>(ScaleDpi(18, dpi))
            );
            g.DrawString(pctText.c_str(), -1, &labelFont, pctRect, &rightFmt, &textBrush);

            EndPaint(hwnd, &ps);
            return 0;
        }
        default:
            break;
    }
    return DefWindowProcW(hwnd, msg, wParam, lParam);
}

void ToggleAppearancePopover() {
    if (!g_app.hPopover) {
        const int dpi = g_app.dpi;
        const int popW = ScaleDpi(250, dpi);
        const int popH = ScaleDpi(128, dpi);
        g_app.hPopover = CreateWindowExW(
            WS_EX_TOPMOST | WS_EX_TOOLWINDOW,
            kPopoverWindowClass,
            L"",
            WS_POPUP,
            0, 0, popW, popH,
            g_app.hMainWnd,
            nullptr,
            g_app.hInstance,
            nullptr
        );
        const DWORD cornerPref = DWMWCP_ROUND;
        DwmSetWindowAttribute(g_app.hPopover, DWMWA_WINDOW_CORNER_PREFERENCE, &cornerPref, sizeof(cornerPref));
    }

    if (IsWindowVisible(g_app.hPopover)) {
        ShowWindow(g_app.hPopover, SW_HIDE);
        return;
    }

    const int dpi = g_app.dpi;
    const int popW = ScaleDpi(250, dpi);
    const int popH = ScaleDpi(128, dpi);
    RECT mainRc{};
    GetWindowRect(g_app.hMainWnd, &mainRc);

    int x = mainRc.right - popW - ScaleDpi(6, dpi);
    int y = mainRc.top + ScaleDpi(kHeaderDip + 4, dpi);

    // Keep popover inside monitor work area
    HMONITOR mon = MonitorFromWindow(g_app.hMainWnd, MONITOR_DEFAULTTONEAREST);
    MONITORINFO mi{};
    mi.cbSize = sizeof(mi);
    if (GetMonitorInfoW(mon, &mi)) {
        if (x < mi.rcWork.left + 8) x = mi.rcWork.left + 8;
        if (x + popW > mi.rcWork.right - 8) x = mi.rcWork.right - popW - 8;
        if (y + popH > mi.rcWork.bottom - 8) y = mainRc.top - popH - 6;
    }

    SendMessageW(g_app.hSlider, TBM_SETPOS, TRUE, g_app.theme.opacityPct);
    SetWindowPos(g_app.hPopover, HWND_TOPMOST, x, y, popW, popH, SWP_SHOWWINDOW);
    SetForegroundWindow(g_app.hPopover);
    InvalidateRect(g_app.hPopover, nullptr, TRUE);
}

// MARK: - System Tray Helpers

void AddTrayIcon(HWND hwnd) {
    g_app.trayData = {};
    g_app.trayData.cbSize = sizeof(NOTIFYICONDATAW);
    g_app.trayData.hWnd = hwnd;
    g_app.trayData.uID = 1;
    g_app.trayData.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
    g_app.trayData.uCallbackMessage = kMsgTrayIcon;
    g_app.trayData.hIcon = g_app.hAppIcon;
    wcscpy_s(g_app.trayData.szTip, L"SimplestTODO (\u53F3\u952E\u9000\u51FA)");
    g_app.trayAdded = Shell_NotifyIconW(NIM_ADD, &g_app.trayData) == TRUE;
}

void RemoveTrayIcon() {
    if (g_app.trayAdded) {
        Shell_NotifyIconW(NIM_DELETE, &g_app.trayData);
        g_app.trayAdded = false;
    }
}

void ShowTrayMenu(HWND hwnd) {
    HMENU menu = CreatePopupMenu();
    if (!menu) return;
    AppendMenuW(menu, MF_STRING, kCmdTrayShow, L"\u663E\u793A\u5E76\u7F6E\u9876 SimplestTODO");
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(menu, MF_STRING, kCmdTrayQuit, L"\u9000\u51FA SimplestTODO");

    POINT pt{};
    GetCursorPos(&pt);
    SetForegroundWindow(hwnd);
    const UINT cmd = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON, pt.x, pt.y, 0, hwnd, nullptr);
    DestroyMenu(menu);

    if (cmd == kCmdTrayShow) {
        ShowWindow(hwnd, SW_SHOW);
        SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
        SetForegroundWindow(hwnd);
        if (g_app.hEdit) SetFocus(g_app.hEdit);
    } else if (cmd == kCmdTrayQuit) {
        g_app.allowQuit = true;
        PostMessageW(hwnd, WM_CLOSE, 0, 0);
    }
}

// MARK: - Main Window Painting & Procedure

void PaintMainWindow(HWND hwnd, HDC hdc) {
    RECT rc{};
    GetClientRect(hwnd, &rc);
    const int dpi = g_app.dpi;
    const int headerH = ScaleDpi(kHeaderDip, dpi);

    Gdiplus::Graphics g(hdc);
    g.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);

    const int w = static_cast<int>(rc.right);
    const int h = static_cast<int>(rc.bottom);

    // Base fill
    Gdiplus::SolidBrush baseBrush(ToGdiColor(g_app.theme.baseColor));
    g.FillRectangle(&baseBrush, 0, 0, w, h);

    // Subtle header bar tint
    Gdiplus::SolidBrush headerBrush(ToGdiColor(g_app.theme.headerColor()));
    g.FillRectangle(&headerBrush, 0, 0, w, headerH);

    // Header separator hairline
    Gdiplus::Pen sepPen(ToGdiColor(g_app.theme.headerSepColor()), 1.0f);
    g.DrawLine(&sepPen, 0, headerH - 1, w, headerH - 1);

    // Centered subtle drag grip pill
    const Gdiplus::REAL gripW = static_cast<Gdiplus::REAL>(ScaleDpi(28, dpi));
    const Gdiplus::REAL gripH = static_cast<Gdiplus::REAL>(ScaleDpi(3, dpi));
    const Gdiplus::REAL gripX = (static_cast<Gdiplus::REAL>(w) - gripW) * 0.5f;
    const Gdiplus::REAL gripY = (static_cast<Gdiplus::REAL>(headerH) - gripH) * 0.5f;
    Gdiplus::GraphicsPath pillPath;
    pillPath.AddArc(gripX, gripY, gripH, gripH, 90.0f, 180.0f);
    pillPath.AddArc(gripX + gripW - gripH, gripY, gripH, gripH, 270.0f, 180.0f);
    pillPath.CloseFigure();
    Gdiplus::SolidBrush gripBrush(ToGdiColor(g_app.theme.gripColor()));
    g.FillPath(&gripBrush, &pillPath);

    // Top-right minimalist palette button icon (3-dot ring / palette glyph)
    const RECT btnRc = GetPaletteButtonRect(rc, dpi);
    const Gdiplus::REAL cx = (btnRc.left + btnRc.right) * 0.5f;
    const Gdiplus::REAL cy = (btnRc.top + btnRc.bottom) * 0.5f;
    const Gdiplus::REAL iconR = static_cast<Gdiplus::REAL>(ScaleDpi(6, dpi));
    const COLORREF ctrlCol = g_app.theme.controlColor(g_app.paletteHovered);

    Gdiplus::Pen iconPen(ToGdiColor(ctrlCol), std::max(1.2f, ScaleDpi(12, dpi) / 10.0f));
    g.DrawEllipse(&iconPen, cx - iconR, cy - iconR, iconR * 2.0f, iconR * 2.0f);

    Gdiplus::SolidBrush dotBrush(ToGdiColor(ctrlCol));
    const Gdiplus::REAL dotR = std::max(1.2f, iconR * 0.24f);
    const float angles[3] = {-2.2f, -0.7f, 1.3f};
    for (float a : angles) {
        const Gdiplus::REAL dx = cx + std::cos(a) * (iconR * 0.45f) - dotR;
        const Gdiplus::REAL dy = cy + std::sin(a) * (iconR * 0.45f) - dotR;
        g.FillEllipse(&dotBrush, dx, dy, dotR * 2.0f, dotR * 2.0f);
    }

    // Crisp outer 1px border
    Gdiplus::Pen borderPen(ToGdiColor(g_app.theme.borderColor()), 1.0f);
    g.DrawRectangle(&borderPen, 0, 0, w - 1, h - 1);
}

LRESULT CALLBACK MainWndProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    switch (msg) {
        case WM_CREATE: {
            g_app.dpi = static_cast<int>(GetDpiForWindow(hwnd));
            if (g_app.dpi <= 0) g_app.dpi = 96;

            const DWORD cornerPref = DWMWCP_ROUND;
            DwmSetWindowAttribute(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE, &cornerPref, sizeof(cornerPref));

            g_app.hEdit = CreateWindowExW(
                0,
                MSFTEDIT_CLASS,
                L"",
                WS_CHILD | WS_VISIBLE | WS_VSCROLL | ES_MULTILINE | ES_AUTOVSCROLL | ES_WANTRETURN | ES_NOHIDESEL,
                0, 0, 100, 100,
                hwnd,
                nullptr,
                g_app.hInstance,
                nullptr
            );

            if (g_app.hEdit) {
                SendMessageW(g_app.hEdit, EM_SETTEXTMODE, TM_RICHTEXT | TM_MULTILEVELUNDO | TM_MULTICODEPAGE, 0);
                SendMessageW(g_app.hEdit, EM_SETUNDOLIMIT, 100, 0);
                SendMessageW(g_app.hEdit, EM_SETEVENTMASK, 0, ENM_CHANGE | ENM_SCROLL | ENM_SELCHANGE);
                SetWindowSubclass(g_app.hEdit, EditSubclassProc, kEditSubclassId, 0);
            }

            UpdateEditorLayout();
            ApplyThemeToApp();
            LoadNoteFromDisk();
            AddTrayIcon(hwnd);
            return 0;
        }
        case WM_NCCALCSIZE: {
            if (wParam == TRUE) {
                return 0; // Borderless client area while preserving DWM shadow & resize frame
            }
            break;
        }
        case WM_NCHITTEST: {
            POINT pt{GET_X_LPARAM(lParam), GET_Y_LPARAM(lParam)};
            ScreenToClient(hwnd, &pt);
            RECT rc{};
            GetClientRect(hwnd, &rc);

            const int border = ScaleDpi(kResizeBorderDip, g_app.dpi);
            const bool left = pt.x < border;
            const bool right = pt.x >= rc.right - border;
            const bool top = pt.y < border;
            const bool bottom = pt.y >= rc.bottom - border;

            if (top && left) return HTTOPLEFT;
            if (top && right) return HTTOPRIGHT;
            if (bottom && left) return HTBOTTOMLEFT;
            if (bottom && right) return HTBOTTOMRIGHT;
            if (left) return HTLEFT;
            if (right) return HTRIGHT;
            if (top) return HTTOP;
            if (bottom) return HTBOTTOM;

            const int headerH = ScaleDpi(kHeaderDip, g_app.dpi);
            if (pt.y < headerH) {
                const RECT btnRc = GetPaletteButtonRect(rc, g_app.dpi);
                if (PtInRect(&btnRc, pt)) {
                    return HTCLIENT;
                }
                return HTCAPTION;
            }
            return HTCLIENT;
        }
        case WM_GETMINMAXINFO: {
            auto* mmi = reinterpret_cast<MINMAXINFO*>(lParam);
            mmi->ptMinTrackSize.x = ScaleDpi(kMinWidthDip, g_app.dpi);
            mmi->ptMinTrackSize.y = ScaleDpi(kMinHeightDip, g_app.dpi);
            return 0;
        }
        case WM_MOUSEMOVE: {
            if (!g_app.trackingMouse) {
                TRACKMOUSEEVENT tme{sizeof(tme), TME_LEAVE, hwnd, 0};
                TrackMouseEvent(&tme);
                g_app.trackingMouse = true;
            }
            POINT pt{GET_X_LPARAM(lParam), GET_Y_LPARAM(lParam)};
            RECT rc{};
            GetClientRect(hwnd, &rc);
            const RECT btnRc = GetPaletteButtonRect(rc, g_app.dpi);
            const bool nowHovered = PtInRect(&btnRc, pt) == TRUE;
            if (nowHovered != g_app.paletteHovered) {
                g_app.paletteHovered = nowHovered;
                InvalidateRect(hwnd, &btnRc, FALSE);
            }
            return 0;
        }
        case WM_MOUSELEAVE: {
            g_app.trackingMouse = false;
            if (g_app.paletteHovered) {
                g_app.paletteHovered = false;
                RECT rc{};
                GetClientRect(hwnd, &rc);
                RECT btnRc = GetPaletteButtonRect(rc, g_app.dpi);
                InvalidateRect(hwnd, &btnRc, FALSE);
            }
            return 0;
        }
        case WM_LBUTTONUP: {
            POINT pt{GET_X_LPARAM(lParam), GET_Y_LPARAM(lParam)};
            RECT rc{};
            GetClientRect(hwnd, &rc);
            const RECT btnRc = GetPaletteButtonRect(rc, g_app.dpi);
            if (PtInRect(&btnRc, pt)) {
                ToggleAppearancePopover();
            }
            return 0;
        }
        case WM_SETCURSOR: {
            if (LOWORD(lParam) == HTCLIENT) {
                POINT pt{};
                GetCursorPos(&pt);
                ScreenToClient(hwnd, &pt);
                RECT rc{};
                GetClientRect(hwnd, &rc);
                const RECT btnRc = GetPaletteButtonRect(rc, g_app.dpi);
                if (PtInRect(&btnRc, pt)) {
                    SetCursor(LoadCursorW(nullptr, IDC_HAND));
                    return TRUE;
                }
            }
            break;
        }
        case WM_SIZE: {
            UpdateEditorLayout();
            InvalidateRect(hwnd, nullptr, FALSE);
            return 0;
        }
        case WM_EXITSIZEMOVE: {
            SaveSettings();
            return 0;
        }
        case WM_DPICHANGED: {
            g_app.dpi = HIWORD(wParam);
            const RECT* suggested = reinterpret_cast<const RECT*>(lParam);
            SetWindowPos(hwnd, HWND_TOPMOST,
                suggested->left, suggested->top,
                suggested->right - suggested->left, suggested->bottom - suggested->top,
                SWP_NOACTIVATE);
            UpdateEditorLayout();
            return 0;
        }
        case WM_COMMAND: {
            if (reinterpret_cast<HWND>(lParam) == g_app.hEdit) {
                const WORD code = HIWORD(wParam);
                if (code == EN_CHANGE && !g_app.isLoadingNote) {
                    if (SendMessageW(g_app.hEdit, WM_GETTEXTLENGTH, 0, 0) == 0) {
                        ApplyDefaultEditorFormat(false);
                    }
                    ScheduleAutoSave();
                } else if (code == EN_VSCROLL) {
                    InvalidateRect(g_app.hEdit, nullptr, FALSE);
                }
            }
            return 0;
        }
        case WM_TIMER: {
            if (wParam == kTimerAutoSave) {
                KillTimer(hwnd, kTimerAutoSave);
                SaveNoteNow();
            }
            return 0;
        }
        case WM_ACTIVATE: {
            if (LOWORD(wParam) == WA_INACTIVE) {
                SaveNoteNow();
                SaveSettings();
            } else if (g_app.hEdit) {
                SetFocus(g_app.hEdit);
            }
            return 0;
        }
        case WM_SYSKEYDOWN: {
            if (wParam == VK_F4) {
                return 0; // Permanently ignore Alt+F4
            }
            break;
        }
        case WM_SYSCOMMAND: {
            const UINT cmd = static_cast<UINT>(wParam & 0xFFF0);
            if (cmd == SC_MINIMIZE || cmd == SC_MAXIMIZE || cmd == SC_RESTORE) {
                return 0; // Block minimize / maximize
            }
            if (cmd == SC_CLOSE) {
                // Allow closing from Taskbar right-click ("Close window"), but block Alt+F4
                const bool altDown = (GetKeyState(VK_MENU) & 0x8000) != 0;
                if (altDown) {
                    return 0;
                }
                g_app.allowQuit = true;
            }
            break;
        }
        case WM_CLOSE: {
            if (!g_app.allowQuit) {
                return 0;
            }
            KillTimer(hwnd, kTimerAutoSave);
            SaveNoteNow();
            SaveSettings();
            RemoveTrayIcon();
            DestroyWindow(hwnd);
            return 0;
        }
        case WM_QUERYENDSESSION: {
            g_app.allowQuit = true;
            SaveNoteNow();
            SaveSettings();
            return TRUE;
        }
        case WM_DESTROY: {
            RemoveTrayIcon();
            PostQuitMessage(0);
            return 0;
        }
        case kMsgTrayIcon: {
            if (lParam == WM_RBUTTONUP || lParam == WM_CONTEXTMENU) {
                ShowTrayMenu(hwnd);
            } else if (lParam == WM_LBUTTONUP || lParam == WM_LBUTTONDBLCLK) {
                ShowWindow(hwnd, SW_SHOW);
                SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
                SetForegroundWindow(hwnd);
                if (g_app.hEdit) SetFocus(g_app.hEdit);
            }
            return 0;
        }
        case WM_ERASEBKGND: {
            return 1;
        }
        case WM_PAINT: {
            PAINTSTRUCT ps{};
            HDC hdc = BeginPaint(hwnd, &ps);
            PaintMainWindow(hwnd, hdc);
            EndPaint(hwnd, &ps);
            return 0;
        }
        default:
            break;
    }
    return DefWindowProcW(hwnd, msg, wParam, lParam);
}

} // namespace

int WINAPI wWinMain(HINSTANCE hInstance, HINSTANCE, PWSTR lpCmdLine, int) {
    // Support headless CI smoke check: SimplestTODO.exe --self-test
    if (lpCmdLine && wcsstr(lpCmdLine, L"--self-test") != nullptr) {
        if (IsDarkColor(kPresets[0].color)) return 10;
        if (!IsDarkColor(kPresets[5].color)) return 11;
        HMODULE hRich = LoadLibraryW(L"Msftedit.dll");
        if (!hRich) return 12;
        FreeLibrary(hRich);
        return 0;
    }

    // Single instance guard
    HANDLE hMutex = CreateMutexW(nullptr, TRUE, L"Local\\SimplestTODO_SingleInstance");
    if (hMutex && GetLastError() == ERROR_ALREADY_EXISTS) {
        if (HWND existing = FindWindowW(kMainWindowClass, nullptr)) {
            ShowWindow(existing, SW_SHOW);
            SetWindowPos(existing, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
            SetForegroundWindow(existing);
        }
        CloseHandle(hMutex);
        return 0;
    }

    g_app.hInstance = hInstance;
    for (int i = 0; i < kPresetCount && i < 16; ++i) {
        g_app.customColors[i] = kPresets[i].color;
    }

    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);

    INITCOMMONCONTROLSEX icc{sizeof(icc), ICC_BAR_CLASSES | ICC_STANDARD_CLASSES};
    InitCommonControlsEx(&icc);

    Gdiplus::GdiplusStartupInput gdiInput{};
    ULONG_PTR gdiToken = 0;
    Gdiplus::GdiplusStartup(&gdiToken, &gdiInput, nullptr);

    HMODULE hRichEdit = LoadLibraryW(L"Msftedit.dll");
    if (!hRichEdit) {
        MessageBoxW(nullptr, L"Failed to load Msftedit.dll", kAppTitle, MB_ICONERROR);
        Gdiplus::GdiplusShutdown(gdiToken);
        if (hMutex) CloseHandle(hMutex);
        return 1;
    }

    EnsureStoragePaths();
    g_app.hAppIcon = LoadIconW(hInstance, MAKEINTRESOURCEW(kAppIconId));
    if (!g_app.hAppIcon) {
        g_app.hAppIcon = LoadIconW(nullptr, IDI_APPLICATION);
    }

    WNDCLASSEXW mainWc{};
    mainWc.cbSize = sizeof(mainWc);
    mainWc.style = CS_HREDRAW | CS_VREDRAW;
    mainWc.lpfnWndProc = MainWndProc;
    mainWc.hInstance = hInstance;
    mainWc.hIcon = g_app.hAppIcon;
    mainWc.hIconSm = g_app.hAppIcon;
    mainWc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    mainWc.lpszClassName = kMainWindowClass;
    RegisterClassExW(&mainWc);

    WNDCLASSEXW popWc{};
    popWc.cbSize = sizeof(popWc);
    popWc.style = CS_HREDRAW | CS_VREDRAW | CS_DROPSHADOW;
    popWc.lpfnWndProc = PopoverWndProc;
    popWc.hInstance = hInstance;
    popWc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    popWc.lpszClassName = kPopoverWindowClass;
    RegisterClassExW(&popWc);

    const int initDpi = static_cast<int>(GetDpiForSystem());
    const RECT initRc = LoadSettingsAndInitialRect(initDpi > 0 ? initDpi : 96);

    g_app.hMainWnd = CreateWindowExW(
        WS_EX_TOPMOST | WS_EX_LAYERED | WS_EX_APPWINDOW,
        kMainWindowClass,
        kAppTitle,
        WS_POPUP | WS_THICKFRAME | WS_CLIPCHILDREN,
        initRc.left,
        initRc.top,
        initRc.right - initRc.left,
        initRc.bottom - initRc.top,
        nullptr,
        nullptr,
        hInstance,
        nullptr
    );

    if (!g_app.hMainWnd) {
        FreeLibrary(hRichEdit);
        Gdiplus::GdiplusShutdown(gdiToken);
        if (hMutex) CloseHandle(hMutex);
        return 1;
    }

    ShowWindow(g_app.hMainWnd, SW_SHOW);
    UpdateWindow(g_app.hMainWnd);
    if (g_app.hEdit) SetFocus(g_app.hEdit);

    MSG msg{};
    while (GetMessageW(&msg, nullptr, 0, 0) > 0) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }

    FreeLibrary(hRichEdit);
    Gdiplus::GdiplusShutdown(gdiToken);
    if (hMutex) CloseHandle(hMutex);
    return static_cast<int>(msg.wParam);
}
