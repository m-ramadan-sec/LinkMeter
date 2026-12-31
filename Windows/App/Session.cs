global using System;
global using System.Collections.Generic;
global using System.Globalization;
global using System.IO;
global using System.Linq;
global using System.Threading;
global using System.Threading.Tasks;
global using System.Windows;
global using System.Windows.Controls;
global using System.Windows.Media;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace LinkMeter;

public enum Launch { Tray, Both, Window }
public enum Page { Test, Compare, History, Settings, About }

public sealed class Preferences
{
    public Launch Start { get; set; }
    public bool Introduced { get; set; }
    public bool Arabic { get; set; } = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "ar";
    public string Accent { get; set; } = "Amber";
    public bool Private { get; set; }
    public int ModeIndex { get; set; } = 0;
    public int Trials { get; set; } = 3;
    [System.Text.Json.Serialization.JsonPropertyName("automaticOVH1")]
    public bool? Automatic { get; set; }
    public double Manual { get; set; } = 30;
    public List<Result> History { get; set; } = [];
    public HashSet<string> Stars { get; set; } = [];

    public static Preferences Read(string path)
    {
        try
        {
            var p = JsonSerializer.Deserialize<Preferences>(File.ReadAllText(path), Reports.Json);
            if (p is { ModeIndex: >= 0 and < 3, Trials: 1 or 3 or 5, Manual: >= 0.01 and <= 1000000,
                History: not null, Stars: not null } && Enum.IsDefined(p.Start)
                && p.History.All(x => x?.Host != null && x.Timings != null && x.Reference > 0)) return p;
        }
        catch (Exception e) when (e is IOException or JsonException or UnauthorizedAccessException) { }
        return new();
    }
}

// Lives on the WPF dispatcher. Both views subscribe to the same test session.
public sealed class Session(string path, string autoSource = "https://lil1-rbx.speedtest.network.ovh.net/files/10Mb.dat")
{
    public Preferences Pref { get; } = Preferences.Read(path);
    private Palette? palette;
    public Palette Palette => palette ??= new Palette(Pref.Accent);
    public void SetAccent(int index)
    {
        Palette.Select(index);
        Pref.Accent = Palette.Options[index].Name;
        Save();
    }

    public event Action? Changed;
    public event Action? Rebuild;
    public event Action? TrayChanged;
    public string Links { get; private set; } = "";
    public string Size = "";
    public bool Gigabytes = true;
    public string ReferenceInput = "";
    public Sample? Reference;
    private DateTimeOffset sampledAt;
    private bool networkChanged;
    public bool NeedsSample => Pref.Automatic == true && (Reference == null ||
        DateTimeOffset.UtcNow < sampledAt || DateTimeOffset.UtcNow - sampledAt >= TimeSpan.FromMinutes(15));
    public string Source => Pref.Automatic == true ? T("Auto", "تلقائي") :
        Reference == null ? T("Manual", "يدوي") : T("Measured", "مقاس");

    public void SetAutomatic(bool enabled)
    {
        if (Busy) return;
        Pref.Automatic = enabled;
        Reference = null;
        Notice = "";
        Save();
        Redraw();
    }

    public void InvalidateNetwork()
    {
        if (Reference == null && !Calibrating) return;
        Reference = null;
        networkChanged = true;
        Cancel();
        Notice = T("Network changed. Previous reference cleared.", "تغيرت الشبكة. تم مسح المرجع السابق.");
        Refresh();
    }

    public double Baseline => Reference?.Mbps ?? Pref.Manual;
    private const int MaxLinks = 32;
    private const int MaxInputBytes = 128 * 1024;
    private static bool TooLarge(string value) =>
        value.Length > MaxInputBytes || System.Text.Encoding.UTF8.GetByteCount(value) > MaxInputBytes;
    private void LimitNotice()
    {
        Notice = T("Use up to 32 links and 128 KiB of text per test.", "الحد الأقصى 32 رابطًا و128 كيلوبايت لكل اختبار.");
        Refresh();
    }
    public string[] Lines { get; private set; } = [];
    public List<(Result Row, Sample Detail)> Results { get; } = [];
    public IEnumerable<(Result Row, Sample Detail)> Ranked => Results.OrderByDescending(x => x.Row.Mbps);
    public Result? Winner => Ranked.Select(x => x.Row).FirstOrDefault(x => x.Problem == null);
    public string? Match => Results.FirstOrDefault().Row?.FileMatch;
    public string? WinningLink => Match != "mismatch" && !Busy && Winner is { } best ? Lines.ElementAtOrDefault(best.Ordinal - 1) : null;
    public string Notice = "";
    public long Consumed;
    public int Step, Total;
    public bool Calibrating;
    public bool Busy => worker != null;
    public Sample? Live;
    private CancellationTokenSource? worker;
    private int generation;

    public string T(string en, string ar) => Pref.Arabic ? ar : en;
    public void Refresh() => Changed?.Invoke();
    public void Redraw() => Rebuild?.Invoke();
    public void StartMode(Launch setting)
    {
        Pref.Start = setting;
        Save();
        TrayChanged?.Invoke();
    }

    public void Save()
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            File.WriteAllText(path + ".new", JsonSerializer.Serialize(Pref, Reports.Json));
            File.Move(path + ".new", path, true);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            Notice = T("Could not save preferences.", "تعذر حفظ الإعدادات.");
            Refresh();
        }
    }

    public void Edit(string text)
    {
        if (Busy || text == Links) return;
        if (TooLarge(text)) { LimitNotice(); return; }
        Links = text;
        Lines = text.Split(['\r', '\n'], MaxLinks + 1, StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        Results.Clear();
        if (Lines.Length > MaxLinks) { LimitNotice(); return; }
        Notice = "";
        Refresh();
    }

    public void Ingest(string raw)
    {
        if (Busy) return;
        if (TooLarge(raw)) { LimitNotice(); return; }
        var items = Regex.Split(raw, @"\s+").Select(s => s.Trim('<', '>', '"')).Where(s => Probe.Parse(s) != null).ToList();
        if (Lines.Length + items.Count > MaxLinks) { LimitNotice(); return; }
        if (items.Count != 0) Edit(string.Join(Environment.NewLine, Lines.Concat(items)));
        else { Notice = T("No direct links found.", "لم يتم العثور على روابط مباشرة."); Refresh(); }
    }

    public static double Number(string text)
    {
        var ascii = new string(text.Select(c => char.IsDigit(c) ? (char)('0' + (int)char.GetNumericValue(c)) : c).ToArray());
        return double.TryParse(ascii.Trim().Replace(',', '.').Replace('٫', '.'), NumberStyles.AllowDecimalPoint,
            CultureInfo.InvariantCulture, out double value) ? value : 0;
    }
    public void Cancel() => worker?.Cancel();

    private async Task<Sample> Transfer(Uri url, Mode mode, CancellationToken token, bool allowRedirects = true)
    {
        int id = ++generation;
        long offset = Consumed;
        Live = null;
        Refresh();
        IProgress<Sample> progress = new Progress<Sample>(s =>
        {
            if (id != generation) return;
            Live = s;
            Consumed = offset + s.Bytes;
            Refresh();
        });
        var sample = await Task.Run(() => Probe.Run(url, mode, token, progress.Report, allowRedirects));
        ++generation;
        Consumed = offset + sample.Bytes;
        return sample;
    }

    public async Task Run(bool reference = false)
    {
        if (Busy) return;
        if (!reference && Lines.Length > MaxLinks) { LimitNotice(); return; }
        var urls = (reference ? new[] { ReferenceInput } : Lines).Select(Probe.Parse).ToArray();
        if (urls.Length == 0 || urls.Any(u => u == null))
        {
            Notice = T("Use one HTTP(S) file link per line without credentials.", "أدخل رابط HTTP أو HTTPS مباشرًا في كل سطر دون بيانات دخول.");
            Refresh();
            return;
        }
        long? size = null;
        if (!reference && Size.Length != 0)
        {
            var n = Number(Size);
            if (n is not (>= .000001 and < 1e9))
            {
                Notice = T("Enter a positive file size.", "أدخل حجمًا موجبًا."); Refresh(); return;
            }
            size = (long)(n * (Gigabytes ? 1e9 : 1e6));
        }
        bool historyChanged = false;
        bool store = !Pref.Private && !reference;
        int attempts = reference ? 1 : Pref.Trials;
        var mode = Mode.Options[reference ? 1 : Pref.ModeIndex];
        bool automatic = !reference && NeedsSample;
        networkChanged = false;
        using var job = new CancellationTokenSource();
        worker = job;
        Step = 0;
        Total = attempts * urls.Length;
        Notice = "";
        Calibrating = reference || automatic;
        if (!reference) Results.Clear();
        try
        {
            if (Calibrating)
            {
                if (automatic) Reference = null;
                var source = automatic ? new Uri(autoSource) : urls[0]!;
                var sample = await Transfer(source, automatic ? new Mode(10, 15) : Mode.Options[1], job.Token, allowRedirects: !automatic);
                if (job.IsCancellationRequested) return;
                if (sample.Problem != null || sample.Bytes < 500000 ||
                    (sample.Elapsed < .2 && !(automatic && sample.Bytes >= 10000000)))
                {
                    Notice = T("Reference unavailable. Retry or use Manual in Settings. ",
                        "تعذر قياس الشبكة. أعد المحاولة أو اختر السرعة اليدوية في الإعدادات. ") +
                        (sample.Problem != null ? Error(sample.Problem) : T("Sample too short.", "عينة قصيرة جدًا."));
                    return;
                }
                Reference = sample;
                sampledAt = DateTimeOffset.UtcNow;
                Calibrating = false;
                if (reference)
                {
                    Pref.Automatic = false;
                    ReferenceInput = "";
                    Notice = T("Measured reference applied for this session.", "تم اعتماد القياس لهذه الجلسة.");
                    Save();
                    return;
                }
            }
            var baseline = Baseline;
            var files = new MirrorCheck();
            for (int i = 0; i < urls.Length; ++i)
            {
                var url = urls[i]!;
                var samples = new List<Sample>();
                for (int trial = 0; trial < attempts; ++trial)
                {
                    Step++;
                    var sample = await Transfer(url, mode, job.Token);
                    if (job.IsCancellationRequested) return;
                    samples.Add(sample);
                    if (sample.Problem != null) break;
                }
                var result = Result.Summarize(samples, i + 1, baseline, Reference != null, size);
                files.Include(samples);
                Results.Add(result);
                for (int j = 0; j < Results.Count; j++)
                    Results[j] = (Results[j].Row with { FileMatch = files.Verdict }, Results[j].Detail);
                if (store && !Pref.Private)
                {
                    Pref.History.Insert(0, result.Row);
                    if (Pref.History.Count > 300) Pref.History.RemoveRange(300, Pref.History.Count - 300);
                    historyChanged = true;
                }
            }
        }
        finally
        {
            if (historyChanged) Save();
            if (job.IsCancellationRequested && !networkChanged) Notice = T("Cancelled", "تم الإلغاء");
            ++generation;
            worker = null;
            Live = null;
            Calibrating = false;
            Refresh();
        }
    }

    public string Error(string? key) => key switch
    {
        "auth" => T("Login required", "يتطلب تسجيل الدخول"),
        "forbidden" => T("Access denied or expired", "الوصول مرفوض أو الرابط منتهي"),
        "expired" => T("Removed or expired", "محذوف أو منتهي"),
        "limited" => T("Rate limited", "تم تقييد الطلبات"),
        "timeout" => T("Timed out", "انتهت المهلة"),
        "redirect" => T("Unsupported redirect", "تحويل غير مدعوم"),
        "html" => T("HTML page", "صفحة ويب"),
        "invalid" => T("Invalid response", "رد غير صالح"),
        "empty" => T("Empty file", "ملف فارغ"),
        "tls" => T("TLS verification failed", "فشل التحقق من التشفير"),
        "incomplete" => T("Incomplete transfer", "نقل غير مكتمل"),
        "http" => T("HTTP error", "خطأ HTTP"),
        _ => T("Connection failed", "فشل الاتصال")
    };
}
