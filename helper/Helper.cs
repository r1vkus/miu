// iskra-helper: tiny native sidekick for the Godot window (no UI, no network beyond 127.0.0.1).
// - makes the Iskra window a tool window that never takes focus and never shows in the taskbar
// - hides it while a fullscreen app/game covers its monitor, shows it again afterwards (SW_SHOWNOACTIVATE)
// - keeps it topmost without activating; tells Godot the state over UDP 127.0.0.1:47391 ({"e":"_fs","v":0|1})
// - tells Godot which KIND of app is in the foreground ({"e":"_app","v":"studio","x":..,"y":..}) so Iskra can react;
//   only a category computed here from the process name (+ "YouTube" in a browser title) leaves this process, never titles
// - while Iskra's "Żywe reakcje" is on: how many ms since the last keyboard/mouse input (GetLastInputInfo), nothing more
// - reports the foreground window rectangle ({"e":"_win","h":id,"l","t","r","b","z":maximized}) so Iskra can sit on its top edge
// - listens on 127.0.0.1:47393 for "hide" / "show" (user menu), "flash" (blink the T3 Code taskbar button when Claude
//   finished or waits) and "focus" (user clicked Iskra while Claude waits: bring the T3 Code window to the front) ; exits when the Godot process exits
using System;
using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

static unsafe class Helper
{
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int v, int size);
    [DllImport("user32.dll")] static extern bool EnumWindows(delegate* unmanaged<IntPtr, IntPtr, int> cb, IntPtr p);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint f);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfoW(IntPtr m, ref MONITORINFO mi);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassNameW(IntPtr h, char* buf, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowTextW(IntPtr h, char* buf, int n);
    [DllImport("user32.dll")] static extern long GetWindowLongPtrW(IntPtr h, int i);
    [DllImport("user32.dll")] static extern long SetWindowLongPtrW(IntPtr h, int i, long v);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] static extern bool IsZoomed(IntPtr h);
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
    [DllImport("user32.dll")] static extern bool SetLayeredWindowAttributes(IntPtr h, uint key, byte alpha, uint flags);
    [DllImport("user32.dll")] static extern bool FlashWindowEx(ref FLASHWINFO fi);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr h);
    [StructLayout(LayoutKind.Sequential)] struct FLASHWINFO { public uint cbSize; public IntPtr hwnd; public uint dwFlags, uCount, dwTimeout; }
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint access, bool inherit, uint pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageNameW(IntPtr h, int flags, char* buf, ref int size);
    [DllImport("shell32.dll")] static extern int SHQueryUserNotificationState(out int s);
    [DllImport("psapi.dll")] static extern bool EmptyWorkingSet(IntPtr h);

    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct MONITORINFO { public int cbSize; public RECT rcMonitor, rcWork; public int dwFlags; }

    const int GWL_EXSTYLE = -20;
    const long WS_EX_TOOLWINDOW = 0x80, WS_EX_APPWINDOW = 0x40000, WS_EX_NOACTIVATE = 0x8000000;
    const uint SWP_NOMOVE = 2, SWP_NOSIZE = 1, SWP_NOACTIVATE = 0x10, SWP_FRAMECHANGED = 0x20;
    static readonly IntPtr TOPMOST = new IntPtr(-1);
    static uint targetPid; static IntPtr found;

    [UnmanagedCallersOnly]
    static int EnumCb(IntPtr h, IntPtr p)
    {
        GetWindowThreadProcessId(h, out uint pid);
        if (pid != targetPid) return 1;
        char* b = stackalloc char[64];
        int n = GetWindowTextW(h, b, 64);
        string ttl = new string(b, 0, n);
        if (ttl == "Iskra" || ttl == "Iskra (DEBUG)") { found = h; return 0; }   // Godot adds " (DEBUG)" when run from the editor binary   // exact: the panel / quick menu are ours too
        return 1;
    }

    // the T3 Code / Claude window (where the user talks to Claude): flash its taskbar button or bring it to front
    static IntPtr claudeWin;
    static volatile string pending = "";    // set by the UDP thread, run on the main loop
    [UnmanagedCallersOnly]
    static int EnumClaude(IntPtr h, IntPtr p)
    {
        if (!IsWindowVisible(h)) return 1;
        char* b = stackalloc char[8]; if (GetWindowTextW(h, b, 8) == 0) return 1;
        GetWindowThreadProcessId(h, out uint pid);
        string n = ProcName(pid);
        if (n.StartsWith("t3 code") || n == "claude") { claudeWin = h; return 0; }
        return 1;
    }
    static volatile bool dockOn = false, strict = false;    // strict (plugin version): only the Claude apps themselves count
    static volatile bool checkPress, menuOpen, peek;
    // The window is click-through (WS_EX_LAYERED | WS_EX_TRANSPARENT) except while the cursor is right on the character:
    // Godot says "hit1"/"hit0". Without a fresh "hit1" it falls back to click-through, so it can never block the mouse.
    const long LAYERED = 0x80000, THROUGH = 0x20;
    static IntPtr hwndMain; static volatile bool hit; static long hitAt;
    static void SetHit(bool on)
    {
        hitAt = Environment.TickCount64;
        if (hit == on) return;
        hit = on;
        IntPtr h = hwndMain; if (h == IntPtr.Zero) return;
        long ex = GetWindowLongPtrW(h, GWL_EXSTYLE), want = on ? (ex | LAYERED) & ~THROUGH : ex | LAYERED | THROUGH;
        if (want != ex) SetWindowLongPtrW(h, GWL_EXSTYLE, want);
    }

    // Godot activates its window once at startup. Hand the focus to the window right below; nothing else ever touches focus.
    static void GiveFocusBack(IntPtr self)
    {
        IntPtr h = self;
        for (int i = 0; i < 400; i++)
        {
            h = GetWindow(h, 2);                                        // GW_HWNDNEXT (z-order)
            if (h == IntPtr.Zero) return;
            if (!IsWindowVisible(h) || IsIconic(h)) continue;
            GetWindowThreadProcessId(h, out uint pid);
            if (pid == targetPid || (GetWindowLongPtrW(h, GWL_EXSTYLE) & WS_EX_TOOLWINDOW) != 0) continue;
            char* b = stackalloc char[4]; if (GetWindowTextW(h, b, 4) == 0) continue;
            SetForegroundWindow(h); Log("focus back to " + ProcName(pid)); return;
        }
    }
    // the app she is "stuck" to: T3 Code / Claude desktop first, also VS Code, Cursor, Windsurf, Windows Terminal
    static bool IsHostApp(IntPtr h)
    {
        if (h == IntPtr.Zero) return false;
        GetWindowThreadProcessId(h, out uint pid);
        string n = ProcName(pid);
        if (n.StartsWith("t3 code") || n == "claude") return true;
        return !strict && (n == "code" || n == "cursor" || n == "windsurf" || n == "windowsterminal");
    }
    static IntPtr FindClaude() { claudeWin = IntPtr.Zero; EnumWindows(&EnumClaude, IntPtr.Zero); return claudeWin; }

    static void Flash()
    {
        IntPtr h = FindClaude();
        if (h == IntPtr.Zero || GetForegroundWindow() == h) return;
        var fi = new FLASHWINFO { cbSize = (uint)sizeof(FLASHWINFO), hwnd = h, dwFlags = 2 | 12, uCount = 5, dwTimeout = 0 };   // TRAY | TIMERNOFG
        FlashWindowEx(ref fi);
    }

    static void Focus()
    {
        IntPtr h = FindClaude();
        if (h == IntPtr.Zero) return;
        if (IsIconic(h)) ShowWindow(h, 9);                        // SW_RESTORE
        BringWindowToTop(h); SetForegroundWindow(h);
    }

    static string Cls(IntPtr h) { char* b = stackalloc char[128]; int n = GetClassNameW(h, b, 128); return new string(b, 0, n); }

    static readonly System.Collections.Generic.Dictionary<uint, string> names = new();
    static string ProcName(uint pid)
    {
        if (names.TryGetValue(pid, out var n)) return n;
        n = "";
        IntPtr h = OpenProcess(0x1000, false, pid);              // PROCESS_QUERY_LIMITED_INFORMATION
        if (h != IntPtr.Zero)
        {
            char* b = stackalloc char[520]; int sz = 520;
            if (QueryFullProcessImageNameW(h, 0, b, ref sz)) n = System.IO.Path.GetFileNameWithoutExtension(new string(b, 0, sz)).ToLowerInvariant();
            CloseHandle(h);
        }
        if (names.Count > 256) names.Clear();
        names[pid] = n; return n;
    }

    // process name -> coarse category; the window title is only checked for "YouTube" and never sent
    static string Category(IntPtr fg, uint pid)
    {
        if (pid == targetPid) return "iskra";
        string n = ProcName(pid);
        switch (n)
        {
            case "robloxstudiobeta": return "studio";
            case "robloxplayerbeta": return "roblox";
            case "blender": return "blender";
            case "code": case "cursor": case "devenv": case "rider64": case "notepad++": case "zed": case "sublime_text":
            case "idea64": case "pycharm64": case "windsurf": return "code";
            case "discord": return "discord";
            case "leagueclientux": case "leagueclient": case "league of legends": case "riotclientux": return "lol";
            case "projectzomboid64": case "projectzomboid32": return "pz";
            case "spotify": case "tidal": case "deezer": case "applemusic": case "itunes": case "musicbee": case "foobar2000": case "aimp":
            case "winamp": case "amazon music": case "youtube music": case "youtube music desktop app": return "music";
            case "windowsterminal": case "cmd": case "powershell": case "pwsh": case "wezterm-gui": case "alacritty": return "term";
            case "chrome": case "msedge": case "firefox": case "opera": case "brave": case "vivaldi": case "librewolf":
            {
                char* b = stackalloc char[256]; int k = GetWindowTextW(fg, b, 256);
                string t = new string(b, 0, k);              // read here, never sent: only the category below leaves
                return t.Contains("YouTube Music") ? "music" : t.Contains("YouTube") ? "youtube" : "browser";
            }
        }
        if (n.StartsWith("godot")) return "godot";
        if (n.StartsWith("t3 code") || n == "claude") return "t3";
        if (n == "explorer" || n.Length == 0) return "desktop";
        return "other";
    }

    static string? logPath = Environment.GetEnvironmentVariable("ISKRA_HELPER_LOG");
    static void Log(string m) { if (logPath != null) try { System.IO.File.AppendAllText(logPath, DateTime.Now.ToString("HH:mm:ss ") + m + "\n"); } catch { } }

    static IntPtr Mon(IntPtr h, out RECT r)
    {
        var m = MonitorFromWindow(h, 2);
        var mi = new MONITORINFO { cbSize = sizeof(MONITORINFO) };
        GetMonitorInfoW(m, ref mi); r = mi.rcMonitor; return m;
    }

    // ---------------------------------------------------------------- activity (23.12): only "is the user doing something"
    // GetLastInputInfo = the time of the last keyboard/mouse input anywhere (the same thing the screen saver uses). No keys, no
    // sound, nothing about what was pressed; only while Godot keeps saying "act1" (setting on), sent only to 127.0.0.1.
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO li);
    [StructLayout(LayoutKind.Sequential)] struct LASTINPUTINFO { public uint cbSize, dwTime; }
    static long actAt = -100000;                       // last "act1" (TickCount64); off after 12 s without one
    static bool ActOn => Environment.TickCount64 - Interlocked.Read(ref actAt) < 12000;
    static int IdleMs()
    {
        var li = new LASTINPUTINFO { cbSize = 8 };
        return GetLastInputInfo(ref li) ? Math.Max(0, (int)((uint)Environment.TickCount - li.dwTime)) : -1;
    }

    static int Main(string[] args)
    {
        if (args.Length < 1 || !uint.TryParse(args[0], out targetPid)) return 1;
        Log("start " + targetPid);
        Process parent;
        try { parent = Process.GetProcessById((int)targetPid); } catch { return 0; }
        using var udp = new UdpClient();
        var dst = new IPEndPoint(IPAddress.Loopback, 47391);
        bool userHidden = false;
        try
        {
            var rx = new UdpClient(new IPEndPoint(IPAddress.Loopback, 47393));
            new Thread(() =>
            {
                var ep = new IPEndPoint(IPAddress.Any, 0);
                while (true)
                {
                    try { var s = Encoding.UTF8.GetString(rx.Receive(ref ep)); if (s == "hide") userHidden = true; else if (s == "show") userHidden = false; else if (s == "flash" || s == "focus") pending = s; else if (s == "dock1") { strict = false; dockOn = true; } else if (s == "dock2") { strict = true; dockOn = true; } else if (s == "dock0") dockOn = false;
                        else if (s == "press") checkPress = true;
                        else if (s == "menu1") menuOpen = true;
                        else if (s == "menu0") menuOpen = false;
                        else if (s.StartsWith("round:"))
                        {   // Windows 11 native rounded corners + 1px border for an opaque popup (menu): no transparency needed
                            var parts = s.Substring(6).Split(':');
                            var h = (IntPtr)long.Parse(parts[0]);
                            int pref = 2; DwmSetWindowAttribute(h, 33, ref pref, 4);
                            if (parts.Length > 1) { int col = int.Parse(parts[1]); DwmSetWindowAttribute(h, 34, ref col, 4); }
                        }
                        else if (s == "hit1") SetHit(true);
                        else if (s == "hit0") SetHit(false);
                        else if (s == "peek1") peek = true;
                        else if (s == "peek0") peek = false;
                        else if (s == "act1") Interlocked.Exchange(ref actAt, Environment.TickCount64);
                        else if (s == "act0") Interlocked.Exchange(ref actAt, -100000); }
                    catch { Thread.Sleep(200); }
                }
            }) { IsBackground = true }.Start();
        }
        catch { }
        // RAM: after loading she touches only ~20 MB per frame; the rest (glTF parsing, driver start-up) is handed back to Windows.
        // 20 s after start, then every minute (pages still in use come straight back from the standby list, no stutter).
        new Thread(() =>
        {
            Thread.Sleep(20000);
            while (true) { try { EmptyWorkingSet(parent.Handle); EmptyWorkingSet(Process.GetCurrentProcess().Handle); } catch { return; } Thread.Sleep(60000); }
        }) { IsBackground = true, Priority = ThreadPriority.Lowest }.Start();

        bool fsState = false, shown = true; int tick = 0, sub = 0; IntPtr hwnd = IntPtr.Zero;
        string appSent = "", appCand = ""; int appStable = 0, appX = 0, appY = 0;
        string winSent = ""; int winAge = 0;
        IntPtr host = IntPtr.Zero; string dockSent = ""; int dockAge = 0, dockFind = 0; bool dockShow = true, dockWas = true; int focusTries = 0; long movedAt = 0;
        while (!parent.HasExited)
        {
            // fast part (every 100 ms): foreground window rectangle, for sitting on / riding windows
            Thread.Sleep(Environment.TickCount64 - movedAt < 400 ? 15 : 100);          // the host window is being moved: follow closely
            // Recover if Windows routed the release outside our window. Never
            // capture the cursor or attach to another thread's input queue.
            if (checkPress && GetAsyncKeyState(1) >= 0)
            {
                checkPress = false;
                var up = Encoding.UTF8.GetBytes("{\"e\":\"_released\"}");
                udp.Send(up, up.Length, dst);
            }
            if (hit && Environment.TickCount64 - hitAt > 1500) SetHit(false);       // Godot busy or gone: never keep the mouse
            if (menuOpen && ((GetAsyncKeyState(1) | GetAsyncKeyState(2)) & 0x8001) != 0)
            {
                var click = Encoding.UTF8.GetBytes("{\"e\":\"_menu_press\"}");
                udp.Send(click, click.Length, dst);
            }
            try
            {
                IntPtr fw = GetForegroundWindow();
                if (hwnd != IntPtr.Zero && fw == hwnd && sub % 5 == 0 && focusTries++ < 20) GiveFocusBack(hwnd);
                if (hwnd != IntPtr.Zero && fw != IntPtr.Zero && fw != hwnd)
                {
                    GetWindowThreadProcessId(fw, out uint wp);
                    string wc = Cls(fw);
                    bool shell = wc == "Progman" || wc == "WorkerW" || wc.StartsWith("Shell_") || wc == "XamlExplorerHostIslandWindow";
                    if (wp != targetPid && GetWindowRect(fw, out var r))
                    {
                        int z = shell ? 2 : (IsZoomed(fw) || IsIconic(fw) ? 1 : 0);
                        string w = "{\"e\":\"_win\",\"h\":" + ((long)fw & 0x7fffffff) + ",\"l\":" + r.L + ",\"t\":" + r.T + ",\"r\":" + r.R + ",\"b\":" + r.B + ",\"z\":" + z + "}";
                        if (w != winSent || ++winAge > 20)
                        {
                            winSent = w; winAge = 0;
                            var wm = Encoding.UTF8.GetBytes(w); udp.Send(wm, wm.Length, dst);
                        }
                    }
                }
            }
            catch (Exception ex) { Log("win " + ex.Message); }
            // docked to the host app window: follow its rectangle, show only while it (or her own menu/panel) is in front
            try
            {
                if (dockOn && hwnd != IntPtr.Zero)
                {
                    IntPtr fw = GetForegroundWindow();
                    uint fp = 0; if (fw != IntPtr.Zero) GetWindowThreadProcessId(fw, out fp);
                    if (fp != targetPid && IsHostApp(fw) && IsWindowVisible(fw) && GetWindowRect(fw, out var fr) && fr.R - fr.L > 400 && fr.B - fr.T > 300) host = fw;
                    if (host != IntPtr.Zero && (!IsWindow(host) || (strict && !IsHostApp(host)))) host = IntPtr.Zero;
                    if (host == IntPtr.Zero && ++dockFind % 10 == 1) host = FindClaude();
                    string d;
                    if (host == IntPtr.Zero) { dockShow = !strict; d = "{\"e\":\"_dock\",\"n\":0}"; }
                    else
                    {
                        GetWindowThreadProcessId(host, out uint hp);
                        bool vis = IsWindowVisible(host) && !IsIconic(host);
                        dockShow = vis && (fp == hp || fp == targetPid);
                        string hn = ProcName(hp);
                        GetWindowRect(host, out var hr);
                        d = "{\"e\":\"_dock\",\"n\":1,\"l\":" + hr.L + ",\"t\":" + hr.T + ",\"r\":" + hr.R + ",\"b\":" + hr.B + ",\"v\":" + (dockShow ? 1 : 0) + ",\"z\":" + (IsZoomed(host) ? 1 : 0) + ",\"k\":\"" + (hn.StartsWith("t3 code") ? "t3" : "app") + "\"}";
                    }
                    if (d != dockSent) movedAt = Environment.TickCount64;
                    if (d != dockSent || ++dockAge > 20) { dockSent = d; dockAge = 0; var dm = Encoding.UTF8.GetBytes(d); udp.Send(dm, dm.Length, dst); }
                }
                else dockShow = true;
            }
            catch (Exception ex) { Log("dock " + ex.Message); }
            var cmd = pending;
            if (cmd != "") { pending = ""; try { if (cmd == "flash") Flash(); else Focus(); } catch { } }
            bool dockNow = dockShow || peek;
            if (++sub % 4 != 0 && dockNow == dockWas) continue;                       // the slower part, or at once when she has to come / go
            dockWas = dockNow;
            tick++;
            if (hwnd == IntPtr.Zero || tick % 10 == 0)
            {
                found = IntPtr.Zero; EnumWindows(&EnumCb, IntPtr.Zero);
                if (found != IntPtr.Zero && found != hwnd) { hwnd = found; hwndMain = found; Log("iskra window " + (long)hwnd); }
                if (hwnd == IntPtr.Zero) continue;
                long ex = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
                long want = (ex | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | LAYERED) & ~WS_EX_APPWINDOW;
                want = hit ? want & ~THROUGH : want | THROUGH;
                if (want != ex && ((want ^ ex) & (WS_EX_TOOLWINDOW | WS_EX_APPWINDOW)) == 0) SetWindowLongPtrW(hwnd, GWL_EXSTYLE, want);
                else if (want != ex)
                {
                    bool vis = IsWindowVisible(hwnd);
                    if (vis) ShowWindow(hwnd, 0);           // taskbar button only goes away on re-show
                    SetWindowLongPtrW(hwnd, GWL_EXSTYLE, want);
                    if (vis) ShowWindow(hwnd, 4);           // SW_SHOWNOACTIVATE
                    SetWindowPos(hwnd, TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_FRAMECHANGED);
                }
                if ((ex & LAYERED) == 0) SetLayeredWindowAttributes(hwnd, 0, 255, 2);
            }
            if (ActOn && tick % 2 == 0)                                               // ~0.8 s: ms since the last input, nothing else
            {
                var am = Encoding.UTF8.GetBytes("{\"e\":\"_act\",\"i\":" + IdleMs() + "}");
                try { udp.Send(am, am.Length, dst); } catch { }
            }
            bool fs = false;
            try
            {
                if (SHQueryUserNotificationState(out int q) == 0 && (q == 3 || q == 4)) fs = true;   // D3D fullscreen / presentation
                IntPtr fg = GetForegroundWindow();
                if (!fs && fg != IntPtr.Zero && fg != hwnd)
                {
                    GetWindowThreadProcessId(fg, out uint pid);
                    string c = Cls(fg);
                    if (pid != targetPid && c != "Progman" && c != "WorkerW" && c != "Shell_TrayWnd" && c != "Shell_SecondaryTrayWnd" && c != "XamlExplorerHostIslandWindow")
                    {
                        GetWindowRect(fg, out var wr);
                        var fm = Mon(fg, out var b); var mm = Mon(hwnd, out _);
                        if (fm == mm && wr.L <= b.L && wr.T <= b.T && wr.R >= b.R && wr.B >= b.B) fs = true;
                    }
                }
            }
            catch { }
            // foreground app category (debounced ~2 s so alt-tabbing through doesn't spam)
            try
            {
                IntPtr fg = GetForegroundWindow();
                if (fg != IntPtr.Zero && fg != hwnd)
                {
                    GetWindowThreadProcessId(fg, out uint fpid);
                    string c = Cls(fg);
                    string cat = (c == "Progman" || c == "WorkerW" || c.StartsWith("Shell_")) ? "desktop" : Category(fg, fpid);
                    if (cat != "iskra")
                    {
                        if (cat == appCand) appStable++; else { appCand = cat; appStable = 0; }
                        if (GetWindowRect(fg, out var r)) { appX = (r.L + r.R) / 2; appY = (r.T + r.B) / 2; }
                    }
                }
                if (appStable >= 5 && (appCand != appSent || tick % 15 == 0))
                {
                    appSent = appCand;
                    Log("app " + appSent);
                    var msg = Encoding.UTF8.GetBytes("{\"e\":\"_app\",\"v\":\"" + appSent + "\",\"x\":" + appX + ",\"y\":" + appY + "}");
                    udp.Send(msg, msg.Length, dst);
                }
            }
            catch (Exception ex) { Log("app " + ex.Message); }
            bool show = !fs && !userHidden && (dockShow || peek);
            bool showChanged = show != shown;
            if (show != shown)
            {
                shown = show;
                ShowWindow(hwnd, show ? 4 : 0);
                if (show) SetWindowPos(hwnd, TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
            }
            if (fs != fsState || showChanged || tick % 12 == 0)
            {
                fsState = fs;
                var msg = Encoding.UTF8.GetBytes("{\"e\":\"_fs\",\"v\":" + (show ? 0 : 1) + "}");
                try { udp.Send(msg, msg.Length, dst); } catch { }
            }
        }
        return 0;
    }
}
