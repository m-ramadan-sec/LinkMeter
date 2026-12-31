using System.Windows.Controls.Primitives;
using System.Runtime.InteropServices;
using System.Windows.Input;

namespace LinkMeter;

public sealed partial class Shell
{
    private void ClipboardAction(Action action)
    {
        try { action(); }
        catch (ExternalException) { m.Notice = T("Clipboard unavailable.", "الحافظة غير متاحة."); m.Refresh(); }
    }

    private FrameworkElement TestView()
    {
        var links = Field(T("Direct links, one per line", "روابط مباشرة، رابط في كل سطر"), m.Links);
        links.Name = "Links";
        links.AcceptsReturn = true;
        links.Height = mini ? 60 : 105;
        links.VerticalContentAlignment = VerticalAlignment.Top;
        links.VerticalScrollBarVisibility = ScrollBarVisibility.Auto;
        links.TextWrapping = TextWrapping.NoWrap;
        links.AllowDrop = true;
        links.PreviewDragOver += (_, e) =>
        {
            e.Effects = e.Data.GetDataPresent(DataFormats.UnicodeText) ? DragDropEffects.Copy : DragDropEffects.None;
            e.Handled = true;
        };
        links.PreviewDrop += (_, e) =>
        {
            e.Handled = true;
            if (e.Data.GetData(DataFormats.UnicodeText) is string raw) m.Ingest(raw);
        };
        links.TextChanged += (_, _) => { if (!editing) m.Edit(links.Text); };
        var paste = Btn(T("Paste", "لصق"), () => ClipboardAction(() => m.Ingest(Clipboard.GetText())));
        var clear = Btn(T("Clear", "مسح"), () => { m.Size = ""; m.Edit(""); m.Redraw(); });
        var go = Btn("", () => Start(), true);
        go.Name = "Run";
        var mode = Picker(T("Mode", "الوضع"), [T("Quick", "سريع"), T("Normal", "عادي"), T("Accurate", "دقيق")], m.Pref.ModeIndex,
            i => { m.Pref.ModeIndex = i; m.Save(); m.Refresh(); });
        var trials = Picker(T("Trials", "المحاولات"), ["1×", "3×", "5×"], (m.Pref.Trials - 1) / 2,
            i => { m.Pref.Trials = 1 + 2 * i; m.Save(); m.Refresh(); });
        var size = Field(T("Optional file size", "حجم الملف الاختياري"), m.Size);
        size.TextChanged += (_, _) => m.Size = size.Text;
        var unit = Picker(T("Unit", "الوحدة"), ["GB", "MB"], m.Gigabytes ? 0 : 1, i => m.Gigabytes = i == 0);
        var settings = Stack(Row(0, Txt(T("Sample  /  Trials", "العينة  /  المحاولات")), mode, trials),
            Row(1, Txt(T("File size (optional)", "حجم الملف (اختياري)")), size, unit));
        settings.Visibility = options ? Visibility.Visible : Visibility.Collapsed;
        var more = Btn(T("Options", "الخيارات"), () =>
        {
            options = !options;
            settings.Visibility = options ? Visibility.Visible : Visibility.Collapsed;
        });
        var data = Txt("", 13, muted);
        var notice = Txt("", 13, accent);
        var linkBox = new Grid();
        linkBox.Children.Add(links);
        var hint = Txt(T("Paste or drop direct links, one per line", "الصق رابطًا مباشرًا في كل سطر"), 14, muted);
        hint.Margin = new Thickness(12, 9, 12, 0);
        hint.VerticalAlignment = VerticalAlignment.Top;
        hint.IsHitTestVisible = false;
        linkBox.Children.Add(hint);
        var input = Card(Stack(Row(0, Txt(T("Download links", "روابط التنزيل"), 15, text, true), clear, paste),
            linkBox, Row(1, more, data, go), settings, notice));
        bool editingLinks = false;
        var edit = Btn(T("Edit links", "تعديل الروابط"), () => { editingLinks = true; m.Refresh(); links.Focus(); });
        edit.Name = "EditLinks";
        var again = Btn(T("New test", "اختبار جديد"), () => { m.Size = ""; m.Edit(""); m.Redraw(); });
        var rerun = Btn(T("Start test", "ابدأ القياس"), () => Start(), true);
        var estimate = Txt("", 13, muted);
        estimate.HorizontalAlignment = HorizontalAlignment.Right;
        var summary = Row(2, edit, again, estimate, rerun);
        var status = Txt("", 13, accent);
        var tip = mini ? Txt(T("Small files may download completely.", "قد يكتمل تنزيل الملفات الصغيرة."), 13, muted) :
            Txt(T("Compare the same file from different servers. Put each link on its own line.\n\nLinkMeter samples each file in turn. Small files may download completely.\n\nUse Options to enter a file size for a time estimate.",
                "لمقارنة نفس الملف من خوادم مختلفة، ضع كل رابط في سطر منفصل.\n\nيختبر التطبيق عيّنة من كل ملف بالتتابع. قد يكتمل تنزيل الملفات الصغيرة.\n\nأدخل حجم الملف من الخيارات لمعرفة وقت التنزيل المتوقع."), 14, muted);
        var result = new StackPanel();
        var chart = new Chart(accent);
        var headline = Txt("", 12, accent, true);
        var speed = Txt("", mini ? 22 : 30, Brushes.White, true);
        var units = Txt("", 14, Brushes.LightGray);
        var metrics = Txt("", 13, Brushes.White);
        var rate = Stack(headline, speed, units);
        if (!mini) rate.Width = 200;
        var graph = Card(Stack(mini ? (FrameworkElement)rate : Row(1, rate, chart), metrics), Brushes.Black);
        var best = new StackPanel();
        int shown = -1;
        bool previousBusy = false;
        update += () =>
        {
            editing = true;
            if (links.Text != m.Links) links.Text = m.Links;
            editing = false;
            hint.Visibility = links.Text.Length == 0 ? Visibility.Visible : Visibility.Collapsed;
            clear.Visibility = links.Text.Length == 0 ? Visibility.Collapsed : Visibility.Visible;
            links.IsReadOnly = m.Busy;
            paste.IsEnabled = clear.IsEnabled = settings.IsEnabled = !m.Busy;
            go.Content = m.Busy ? T("Stop", "إيقاف") : m.Lines.Length > 1 ? T("Compare", "قارن الروابط") : T("Start test", "ابدأ القياس");
            go.Background = m.Busy ? Paint("#B63841") : accent;
            go.Foreground = m.Busy ? Brushes.White : canvas;
            go.IsEnabled = m.Busy || m.Lines.Length > 0;
            var current = Mode.Options[m.Pref.ModeIndex];
            int extra = m.NeedsSample && m.Lines.Length > 0 ? 10 : 0;
            data.Text = m.Calibrating ? T("Measuring connection…", "قياس الشبكة…") : m.Busy ? $"{m.Step} / {m.Total}" : $"≈ {current.MB * m.Pref.Trials * m.Lines.Length + extra} MB · {current.Seconds}s";
            notice.Text = m.Notice;
            notice.Visibility = m.Notice.Length > 0 ? Visibility.Visible : Visibility.Collapsed;
            bool empty = !m.Busy && m.Results.Count == 0;
            if (m.Busy || empty) editingLinks = false;
            bool collapse = !mini && !m.Busy && m.Winner != null && !editingLinks;
            input.Visibility = collapse ? Visibility.Collapsed : Visibility.Visible;
            summary.Visibility = collapse ? Visibility.Visible : Visibility.Collapsed;
            estimate.Text = data.Text;
            rerun.Content = go.Content;
            status.Text = m.Notice;
            status.Visibility = collapse && m.Notice.Length > 0 ? Visibility.Visible : Visibility.Collapsed;
            tip.Visibility = empty ? Visibility.Visible : Visibility.Collapsed;
            graph.Visibility = m.Busy || m.Winner != null ? Visibility.Visible : Visibility.Collapsed;
            var active = m.Results.FirstOrDefault(x => x.Row == (selected ?? m.Winner));
            var r = m.Busy ? null : active.Row;
            var reading = m.Busy ? m.Live : active.Detail;
            double value = r?.Mbps ?? reading?.Trace.LastOrDefault()?.Mbps ?? 0;
            double baseline = r?.Reference ?? m.Baseline;
            chart.Reference = m.Calibrating ? 0 : baseline;
            chart.Sample = reading;
            chart.InvalidateVisual();
            headline.Text = m.Calibrating ? T("CONNECTION REFERENCE", "سرعة الشبكة المرجعية") : (m.Busy ? T("LIVE", "مباشر") : T("DOWNLOAD", "التنزيل")) + "   ·   " + (reading?.Host ?? "…");
            speed.Text = Rate(value);
            units.Text = $"{value / 8:F2} MB/s    ·    {value * 125:F0} KB/s";
            var stability = r?.TrialStability ?? r?.Stability ?? reading?.Stability;
            metrics.Text = m.Calibrating ? MB(m.Live?.Bytes ?? 0) : $"{T("Utilization", "الاستفادة")} {100 * value / baseline:F1}%   ·   {T("Peak", "الذروة")} {Rate(r?.Peak ?? reading?.Peak ?? 0)}   ·   " +
                $"{(r?.TrialStability != null ? T("Across trials", "بين المحاولات") : T("Stability", "الاستقرار"))} {(stability.HasValue ? $"{stability:F0}%" : "—")}   ·   {MB(r?.Bytes ?? reading?.Bytes ?? 0)}";
            if (shown == m.Results.Count && previousBusy == m.Busy) return;
            previousBusy = m.Busy;
            shown = m.Results.Count;
            best.Children.Clear();
            result.Children.Clear();
            if (!m.Busy && m.Winner is { } winner)
            {
                var copy = Btn(T("Copy link", "نسخ الرابط"), () => ClipboardAction(() =>
                {
                    if (m.WinningLink is not { } link) return;
                    Clipboard.SetText(link);
                    m.Notice = T("Full link copied.", "تم نسخ الرابط الكامل.");
                    m.Refresh();
                }));
                if (m.Match == "mismatch") copy.Visibility = Visibility.Collapsed;
                copy.ToolTip = T("Copies the full URL including signatures", "ينسخ الرابط كاملاً مع التوقيع");
                best.Children.Add(Card(Row(0, Stack(Txt($"{(m.Match != "mismatch" && m.Lines.Length > 1 ? T("Fastest", "الأسرع") : T("Result", "النتيجة"))}  ·  #{winner.Ordinal}  {winner.Host}", 15, accent, true),
                    Txt(Rate(winner.Mbps) + "    ·    " + T("Estimated time ", "الوقت المتوقع ") + Eta(winner.EtaSeconds), 13, muted)), copy)));
            }
            if (!m.Busy && m.Match != null)
            {
                var label = m.Match switch
                {
                    "verified" => T("Full SHA-256 match", "تطابق بصمات الملفات الكاملة"),
                    "reported" => T("SHA-256 agrees · server metadata", "تطابق البصمات المعلنة من الخادم"),
                    "sizeOnly" => T("Same size · content unverified", "نفس الحجم · المحتوى غير مؤكّد"),
                    "mismatch" => T("Size or SHA-256 mismatch", "اختلاف في الحجم أو البصمة"),
                    _ => T("File match unknown", "تعذّر التأكد من تطابق الملفات")
                };
                best.Children.Add(Txt(label, 13, m.Match == "mismatch" ? Paint("#FFBC6B") : muted));
            }
            if (shown > 0) result.Children.Add(Results(m.Ranked.Select(x => x.Row).ToList(), false));
        };
        return Stack(input, summary, status, best, graph, result, tip);
    }
}
