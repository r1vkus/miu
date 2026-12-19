// Which T3 Code chat is open right now? Reads one property (the page address) of the foreground T3 window through
// UI Automation. Never reads chat text, titles or inputs. Prints one line on change and every 2 s:
//   "F\t<thread id>"  T3 is in front with that chat     "F\t"  T3 is in front without a chat     "-"  something else is in front
// Build: sh tools/build.sh
using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Automation;

class T3Route {
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out int pid);
    static readonly Condition Document = new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.Document);
    const string Prefix = "t3code://app/#/";
    static AutomationElement doc;
    static IntPtr window;
    static bool isT3;

    static string Read() {
        IntPtr fg = GetForegroundWindow();
        if (fg == IntPtr.Zero) return "-";
        if (fg != window) {
            window = fg; doc = null;
            int pid; GetWindowThreadProcessId(fg, out pid);
            using (var proc = Process.GetProcessById(pid)) isT3 = proc.ProcessName.StartsWith("T3 Code", StringComparison.OrdinalIgnoreCase);
        }
        if (!isT3) return "-";
        if (doc == null) doc = AutomationElement.FromHandle(fg).FindFirst(TreeScope.Descendants, Document);
        if (doc == null) return "F\t";
        var url = doc.GetCurrentPropertyValue(ValuePattern.ValueProperty) as string;
        if (url == null || !url.StartsWith(Prefix)) { doc = null; return "F\t"; }
        var parts = url.Substring(Prefix.Length).Split('?')[0].Split('/');
        string id = parts.Length < 2 ? "" : Uri.UnescapeDataString(parts[1]);
        return "F\t" + (id.Length > 300 || id.IndexOfAny(new[] { '\r', '\n', '\t' }) >= 0 ? "" : id);
    }

    [MTAThread] static void Main(string[] args) {
        string last = null; int same = 0;
        try {
            using (var owner = Process.GetProcessById(Int32.Parse(args[0]))) {
                do {
                    string line;
                    try { line = Read(); } catch (Exception) { doc = null; window = IntPtr.Zero; line = "-"; }
                    if (line != last || ++same >= 6) { last = line; same = 0; Console.WriteLine(line); Console.Out.Flush(); }
                } while (!owner.WaitForExit(330));
            }
        } catch (IOException) { } catch (ArgumentException) { }
    }
}
