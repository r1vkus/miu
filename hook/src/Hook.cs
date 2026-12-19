// Claude Code hook -> Iskra (desktop companion).
// Reads the hook JSON from stdin, keeps ONLY: event name, tool name, project folder name, short session hash,
// notification type and a coarse tag for shell commands (test/commit). Sends one UDP datagram to 127.0.0.1.
// Never blocks, never fails: always exits 0, hard stop after 150 ms. Prompts and code never leave this process.
// Run by the "miu" plugin (--plugin) it also starts her light version with your next prompt when she isn't running.
using System;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;

static class Hook
{
    const int Port = 47391;
    static readonly Regex Commit = new Regex(@"\bgit\b[^|;&\n]*\bcommit\b", RegexOptions.IgnoreCase);
    static readonly Regex Test = new Regex(@"\b(pytest|jest|vitest|mocha|go\s+test|cargo\s+test|dotnet\s+test|(npm|pnpm|yarn|bun)\s+(run\s+)?test|unittest|rspec|phpunit|ctest|gradle\w*\s+test|mvn\s+test|lune\s+run\s+\S*test|run-?tests?)\b|\btests?[\\/]|\btest_\w+\.py|\.test\.[jt]s", RegexOptions.IgnoreCase);

    static int Main(string[] args)
    {
        var watchdog = new Timer(_ => Environment.Exit(0), null, 150, Timeout.Infinite);
        try
        {
            string input;
            using (var r = new StreamReader(Console.OpenStandardInput(), Encoding.UTF8)) input = r.ReadToEnd();
            if (string.IsNullOrWhiteSpace(input)) return 0;
            using var doc = JsonDocument.Parse(input);
            var root = doc.RootElement;
            string ev = S(root, "hook_event_name");
            bool plugin = Array.IndexOf(args, "--plugin") >= 0;
            if (Array.IndexOf(args, "--style") >= 0) { if (ev == "UserPromptSubmit") Style(); return 0; }   // sync hook: tone line only
            string tool = S(root, "tool_name");
            string cwd = S(root, "cwd");
            string proj = "";
            try { proj = Path.GetFileName(cwd.TrimEnd('\\', '/')); } catch { }
            string sid = S(root, "session_id");
            string nt = S(root, "notification_type");
            // AI provider (only on SessionStart): "claude" for any Claude model; lets Iskra pick her accent colour
            string model = S(root, "model");
            if (model.Length == 0 && root.TryGetProperty("model", out var mo) && mo.ValueKind == JsonValueKind.Object) model = S(mo, "id");
            string prov = Provider(model);
            string kind = "";
            if ((tool == "Bash" || tool == "PowerShell") && root.TryGetProperty("tool_input", out var ti) && ti.ValueKind == JsonValueKind.Object)
            {
                string cmd = S(ti, "command");
                if (cmd.Length > 4000) cmd = cmd.Substring(0, 4000);
                if (Commit.IsMatch(cmd)) kind = "commit";
                else if (Test.IsMatch(cmd)) kind = "test";
            }
            var sb = new StringBuilder(160);
            sb.Append("{\"e\":").Append(J(ev)).Append(",\"t\":").Append(J(tool)).Append(",\"p\":").Append(J(proj))
              .Append(",\"s\":").Append(J(Short(sid))).Append(",\"k\":").Append(J(kind)).Append(",\"n\":").Append(J(nt)).Append(",\"m\":").Append(J(prov)).Append('}');
            var data = Encoding.UTF8.GetBytes(sb.ToString());
            using var u = new UdpClient();
            u.Send(data, data.Length, new IPEndPoint(IPAddress.Loopback, Port));
            if (plugin && (ev == "UserPromptSubmit" || ev == "SessionStart")) Start();
        }
        catch { }
        return 0;
    }

    // "Claude też pisze w stylu Miu" (off by default): the app keeps the tone line in data/styl.txt, empty = off.
    // Printed as UserPromptSubmit additionalContext, so Claude sees it with each prompt. Nothing is sent anywhere.
    static void Style()
    {
        string root = AppRoot();
        if (root == null) return;
        string f = Path.Combine(root, "data", "styl.txt");
        if (!File.Exists(f)) return;
        string txt = File.ReadAllText(f, Encoding.UTF8).Trim();
        if (txt.Length == 0) return;
        if (txt.Length > 400) txt = txt.Substring(0, 400);
        using var ms = new MemoryStream();
        using (var w = new Utf8JsonWriter(ms))
        {
            w.WriteStartObject(); w.WriteStartObject("hookSpecificOutput");
            w.WriteString("hookEventName", "UserPromptSubmit"); w.WriteString("additionalContext", txt);
            w.WriteEndObject(); w.WriteEndObject();
        }
        using var o = Console.OpenStandardOutput();
        o.Write(ms.ToArray()); o.Flush();
    }

    [DllImport("shell32.dll")] static extern int SHQueryUserNotificationState(out int s);

    // where the app lives: next to the hook (repo: hook/bin or plugin/hooks), else where she wrote it on her last start
    // (%LOCALAPPDATA%\Miu\root.txt), because the plugin's copy of this exe sits in Claude's plugin cache
    static string AppRoot()
    {
        foreach (var up in new[] { "..", Path.Combine("..", "..") })
        {
            string r = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, up));
            if (File.Exists(Path.Combine(r, "Iskra.vbs"))) return r;
        }
        try
        {
            string r = File.ReadAllText(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Miu", "root.txt")).Trim();
            if (File.Exists(Path.Combine(r, "Iskra.vbs"))) return r;
        }
        catch { }
        return null;
    }

    static void Start()
    {
        try { using var probe = new UdpClient(new IPEndPoint(IPAddress.Loopback, Port)); } catch (SocketException) { return; }   // she already runs
        if (SHQueryUserNotificationState(out int q) == 0 && q >= 2 && q <= 4) return;                       // full-screen game / presentation
        string root = AppRoot();
        if (root == null) return;
        string pause = Path.Combine(root, "data", "pauza"), mark = Path.Combine(root, "data", "start");
        if (File.Exists(pause) && File.GetLastWriteTime(pause).Date == DateTime.Today) return;              // you closed her today
        if (File.Exists(mark) && DateTime.Now - File.GetLastWriteTime(mark) < TimeSpan.FromSeconds(15)) return;   // just starting
        File.WriteAllText(mark, "");
        Process.Start(new ProcessStartInfo("wscript.exe", "\"" + Path.Combine(root, "Iskra.vbs") + "\" plugin") { UseShellExecute = false, CreateNoWindow = true });
    }

    // AI provider for her colours. Only this short key leaves the hook, never the model name or the URL.
    // 1) a non-Anthropic API behind Claude Code (ANTHROPIC_BASE_URL: DeepSeek, Qwen, Kimi, GLM, OpenRouter...) wins,
    // 2) else the model id (SessionStart payload or ANTHROPIC_MODEL), 3) else nothing (keep the last one).
    static string Provider(string model)
    {
        string url = (Environment.GetEnvironmentVariable("ANTHROPIC_BASE_URL") ?? "").ToLowerInvariant();
        bool foreign = url.Length > 0 && !url.Contains("anthropic.com");
        string m = (model.Length > 0 ? model : Environment.GetEnvironmentVariable("ANTHROPIC_MODEL") ?? "").ToLowerInvariant();
        string fromUrl = foreign ? FromText(url, false) : "";
        string fromModel = m.Length == 0 ? "" : FromText(m, true);
        if (fromUrl != "" && fromUrl != "inny") return fromUrl;          // api.deepseek.com, dashscope, api.x.ai...
        if (fromModel != "") return fromModel;                            // openrouter "deepseek/deepseek-chat", "gpt-5"...
        if (fromUrl == "inny") return "inny";                             // kimi / glm / openrouter with an unknown model
        if (m.Length > 0) return foreign && !url.Contains("localhost") && !url.Contains("127.0.0.1") ? "inny" : "claude";
        return "";                                                        // nothing known: keep the last one
    }

    static string FromText(string t, bool isModel)
    {
        if (t.Contains("deepseek")) return "deepseek";
        if (t.Contains("qwen") || t.Contains("dashscope") || t.Contains("aliyun")) return "qwen";
        if (t.Contains("grok") || t.Contains("x.ai")) return "grok";
        if (t.Contains("gemini") || t.Contains("generativelanguage")) return "gemini";
        if (t.Contains("gpt") || t.Contains("codex") || t.Contains("openai") || (isModel && (t.StartsWith("o3") || t.StartsWith("o4")))) return "codex";
        if (t.Contains("kimi") || t.Contains("moonshot") || t.Contains("glm") || t.Contains("bigmodel") || t.Contains("z.ai") || t.Contains("zhipu")
            || t.Contains("mistral") || t.Contains("devstral") || t.Contains("llama") || t.Contains("minimax") || t.Contains("openrouter") || t.Contains("ollama")) return "inny";
        // last: compat endpoints often end in /anthropic
        if (t.Contains("claude") || t.Contains("opus") || t.Contains("sonnet") || t.Contains("haiku") || t.Contains("fable") || t.Contains("anthropic")) return "claude";
        return "";
    }

    static string S(JsonElement e, string k) => e.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() ?? "" : "";
    static string Short(string s) { if (string.IsNullOrEmpty(s)) return ""; uint h = 2166136261; foreach (char c in s) h = (h ^ c) * 16777619; return h.ToString("x8"); }
    static string J(string s)
    {
        if (s == null) s = "";
        if (s.Length > 60) s = s.Substring(0, 60);
        var sb = new StringBuilder("\"");
        foreach (char c in s) { if (c == '"' || c == '\\') sb.Append('\\').Append(c); else if (c < 32) sb.Append(' '); else sb.Append(c); }
        return sb.Append('"').ToString();
    }
}
