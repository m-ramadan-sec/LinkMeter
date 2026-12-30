using System.Text.Json;
using Microsoft.Win32;

namespace LinkMeter;

public sealed partial class Shell
{
    private string Grade(string? grade) => grade switch
    {
        "excellent" => T("Excellent", "ممتاز"), "good" => T("Good", "جيد"),
        "average" => T("Average", "متوسط"), "slow" => T("Slow", "بطيء"),
        "verySlow" => T("Very slow", "بطيء جدًا"), _ => T("Failed", "فشل")
    };

    private void Export(List<Result> rows, bool json)
    {
        var panel = new SaveFileDialog { FileName = json ? "LinkMeter.json" : "LinkMeter.csv",
            Filter = json ? "JSON|*.json" : "CSV|*.csv" };
        if (panel.ShowDialog(this) != true) return;
        try { File.WriteAllText(panel.FileName, json ? JsonSerializer.Serialize(rows, Reports.Json) : Reports.Csv(rows)); }
        catch (Exception e) when (e is UnauthorizedAccessException or IOException)
        { MessageBox.Show(this, T("Could not save the file.", "تعذر حفظ الملف.")); }
    }
    private FrameworkElement Results(List<Result> rows, bool history)
    {
        var stack = new StackPanel();
        if (!mini)
        {
            var header = Row(0, Txt(T("Results", "النتائج"), 16, text, true),
                Btn(T("Copy results", "نسخ النتائج"), () => ClipboardAction(() => Clipboard.SetText(Reports.Csv(rows)))),
                Btn("CSV", () => Export(rows, false)), Btn("JSON", () => Export(rows, true)));
            header.Margin = new Thickness(0, 0, 0, 10);
            stack.Children.Add(header);
        }
        foreach (var r in mini ? rows.Take(4) : rows)
        {
            var result = Btn("", () => { selected = r; Build(); });
            var label = Txt($"#{r.Ordinal}   {r.Host}", 14, text, true);
            label.TextWrapping = TextWrapping.NoWrap;
            label.TextTrimming = TextTrimming.CharacterEllipsis;
            var value = Txt(r.Problem != null ? m.Error(r.Problem) : Rate(r.Mbps), 14,
                r.Problem != null ? Paint("#FF8484") : accent, true);
            FrameworkElement content;
            if (mini) content = Row(0, label, value);
            else
            {
                var grade = Txt(Grade(r.Grade), 13, r.Grade is "good" or "excellent" ? accent : Paint("#FFBC6B"), true);
                grade.Width = 78;
                value.Width = 111;
                var time = Txt(history ? r.Date.LocalDateTime.ToString("g") : Eta(r.EtaSeconds), 13, muted);
                time.Width = 119;
                content = Row(0, label, value, grade, time);
            }
            result.Content = content;
            result.HorizontalContentAlignment = HorizontalAlignment.Stretch;
            result.Background = r == selected ? soft : Brushes.Transparent;
            if (mini) { stack.Children.Add(result); continue; }
            var star = Btn(m.Pref.Stars.Contains(r.Host) ? "★" : "☆", () =>
            {
                if (!m.Pref.Stars.Add(r.Host)) m.Pref.Stars.Remove(r.Host);
                m.Save();
                Build();
            });
            star.IsEnabled = !m.Pref.Private;
            star.ToolTip = T("Favorite domain", "تفضيل النطاق");
            stack.Children.Add(Row(0, result, star));
        }
        if (!mini && rows.Count > 0)
        {
            var r = rows.Contains(selected!) ? selected! : rows.First();
            string Ms(double? v) => v == null ? "—" : $"{v:F1} ms";
            var times = r.Timings;
            var detail = Stack(Txt(r.Problem == null ?
                $"{r.UtilizationPercent:F1}% · {(r.MeasuredReference ? T("Measured", "مقاس") : T("Manual", "يدوي"))} {Rate(r.Reference)} · {r.Successes}/{r.Attempts} {T("successful", "ناجحة")}" :
                m.Error(r.Problem) + (r.Status != null ? $" · HTTP {r.Status}" : "")),
                Txt($"DNS {Ms(times.Dns)}    TCP {Ms(times.Connect)}    TLS {Ms(times.Tls)}    TTFB {Ms(times.FirstByte)}   ·   Range {r.Range}   ·   {MB(r.Bytes)}", 13, muted));
            if (!history && m.Results.FirstOrDefault(x => x.Row == r).Detail?.Filename is { } name)
                detail.Children.Add(Txt(name + (r.Size is long bytes ? " · " + MB(bytes) : ""), 13, muted));
            if (r.PossibleCap) detail.Children.Add(Txt(T("Possible cap. Routing or congestion can also limit throughput.", "حد محتمل للسرعة، وقد يكون السبب ازدحام الشبكة.")));
            if (r.Elapsed < .5 && r.Problem == null) detail.Children.Add(Txt(T("Short sample. Results may vary.", "عينة قصيرة، قد تختلف النتائج.")));
            stack.Children.Add(new Expander { Header = T("Network details", "تفاصيل الشبكة"), Content = detail,
                IsExpanded = history || selected != null || r.Problem != null, Foreground = text, Margin = new Thickness(0, 12, 0, 0) });
        }
        return Card(stack);
    }

    private FrameworkElement HistoryView()
    {
        var filter = new CheckBox { Content = T("Favorites only", "المفضلة فقط"), IsChecked = onlyStars, Foreground = text };
        filter.Click += (_, _) => { onlyStars = !onlyStars; Build(); };
        var clear = Btn(T("Clear history", "مسح السجل"), () =>
        {
            if (MessageBox.Show(this, T("Delete saved measurements?", "حذف القياسات المحفوظة؟"), "LinkMeter", MessageBoxButton.YesNo) != MessageBoxResult.Yes) return;
            m.Pref.History.Clear(); m.Save(); Build();
        });
        clear.Visibility = page == Page.History ? Visibility.Visible : Visibility.Collapsed;
        var rows = m.Pref.History.Where(r => !onlyStars || m.Pref.Stars.Contains(r.Host));
        if (page == Page.Compare) rows = rows.OrderByDescending(r => r.Mbps);
        var items = rows.ToList();
        var body = Stack(Row(0, filter, clear));
        if (page == Page.Compare && items.Any(x => x.Mbps > 0))
        {
            var plot = Stack(Txt(T("Fastest saved measurements", "أسرع القياسات المحفوظة"), 16, text, true),
                Txt(T("Network conditions may differ across sessions.", "قد تختلف ظروف الشبكة بين الجلسات."), 13, muted));
            foreach (var item in items.Where(x => x.Mbps > 0).Take(6))
            {
                var host = Txt(item.Host);
                host.Width = 160;
                var bar = new ProgressBar { Maximum = items[0].Mbps, Value = item.Mbps, Height = 9,
                    Foreground = accent, Background = soft, BorderThickness = new Thickness(0) };
                var line = Row(1, host, bar, Txt(Rate(item.Mbps)));
                line.Margin = new Thickness(0, 9, 0, 0);
                plot.Children.Add(line);
            }
            body.Children.Add(Card(plot));
        }
        var list = items.Count == 0 ? Card(Txt(T("No saved measurements here. Private tests stay out of history.", "لا توجد قياسات محفوظة. الوضع الخاص لا يسجل النتائج."))) : Results(items, true);
        list.Margin = new Thickness(0, 14, 0, 0);
        body.Children.Add(list);
        return body;
    }

    private void CompareFast()
    {
        if (m.Busy || MessageBox.Show(this, T(
            "Netflix’s FAST.com starts a separate test immediately and can use significant data. Netflix sees your IP. LinkMeter sends no links and cannot read the result. Wait until it finishes before testing here. Open in browser?",
            "يبدأ FAST.com اختبارًا منفصلًا فورًا وقد يستهلك بيانات كثيرة. يظهر عنوان IP لخدمة Netflix. لا يرسل التطبيق روابطك ولا يقرأ النتيجة. انتظر انتهاء الاختبار قبل القياس هنا. فتح في المتصفح؟"),
            "FAST.com", MessageBoxButton.YesNo, MessageBoxImage.Question, MessageBoxResult.No) != MessageBoxResult.Yes) return;
        try
        {
            using var browser = System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo("https://fast.com/") { UseShellExecute = true });
        }
        catch (Exception ex) when (ex is System.ComponentModel.Win32Exception or InvalidOperationException)
        {
            m.Notice = T("Could not open FAST.com.", "تعذر فتح FAST.com.");
            m.Refresh();
        }
    }

    private FrameworkElement SettingsView()
    {
        var reference = Field(T("Direct reference URL", "رابط مرجعي مباشر"), m.ReferenceInput);
        reference.TextChanged += (_, _) => m.ReferenceInput = reference.Text;
        var run = Btn("", () =>
        {
            if (m.Calibrating) { m.Cancel(); return; }
            if (MessageBox.Show(this, T("Request about 15 MB or 15 seconds from this file and its redirects? Extra network traffic may apply.",
                "قياس نحو 15 ميجابايت أو 15 ثانية من هذا الملف وتحويلاته؟ قد يزيد استهلاك الشبكة."), "LinkMeter",
                MessageBoxButton.YesNo, MessageBoxImage.Question, MessageBoxResult.No) == MessageBoxResult.Yes) Start(true);
        }, true);
        var manual = Field("Mbps", m.Pref.Manual.ToString(CultureInfo.InvariantCulture));
        var apply = Btn(T("Use manual", "استخدام اليدوي"), () =>
        {
            var v = Session.Number(manual.Text);
            if (v is not (>= .01 and <= 1000000)) { m.Notice = T("Use 0.01–1,000,000 Mbps.", "أدخل سرعة بين 0.01 و1,000,000."); m.Refresh(); return; }
            m.Pref.Manual = v; m.SetAutomatic(false);
        });
        var fast = Btn(T("Compare on FAST.com ↗", "مقارنة عبر FAST.com ↗"), CompareFast);
        var auto = Btn(T("Automatic speed…", "قياس تلقائي…"), () => ChooseSpeed(false));
        var source = Txt("", 20, accent, true);
        var notice = Txt("", 14, accent);
        update += () =>
        {
            fast.IsEnabled = auto.IsEnabled = !m.Busy;
            source.Text = m.Source + " · " + (m.NeedsSample ? T("Next test", "الاختبار التالي") : Rate(m.Baseline)) +
                (m.Reference == null ? "" : " · " + m.Reference.Host);
            notice.Text = m.Calibrating ? Rate(m.Live?.Mbps ?? 0) + " · " + MB(m.Live?.Bytes ?? 0) : m.Notice;
            run.Content = m.Calibrating ? T("Stop", "إيقاف") : T("Measure reference…", "قياس المرجع…");
            run.IsEnabled = !m.Busy || m.Calibrating;
            reference.IsEnabled = manual.IsEnabled = apply.IsEnabled = !m.Busy;
        };
        var baseline = Card(Stack(Txt(T("Connection reference", "سرعة الاتصال المرجعية"), 19, text, true),
            Txt(T("Choose a large file from a trusted source. This measures throughput to that host for this session. Your actual line capacity may differ.",
            "اختر ملفًا كبيرًا من مصدر موثوق. القياس يخص هذا المصدر وهذه الجلسة فقط، وقد تختلف سرعة الخط."), 14, muted),
            Row(0, source, auto),
            Row(0, reference, run), notice, Row(1, Txt(T("Manual speed", "سرعة يدوية")), manual, Txt("Mbps"), apply),
            Row(1, fast, Txt(T("Enter the result above to use it manually.", "أدخل النتيجة بالأعلى لاستخدامها يدويًا."), 13, muted))));
        var label = T("Accent color", "لون الواجهة");
        var colors = Picker(label, Palette.Options.Select(x => T(x.Name, x.Arabic)).ToArray(), m.Palette.Index, m.SetAccent);
        colors.Name = "AccentPicker";
        var swatch = new Border { Width = 14, Height = 14, CornerRadius = new CornerRadius(7), Background = accent };
        var prefs = Stack(Row(0, Txt(T("Language", "اللغة")), Picker("Language", ["English", "العربية"], m.Pref.Arabic ? 1 : 0,
            i => { m.Pref.Arabic = i == 1; m.Save(); m.Redraw(); })),
            Row(0, Txt(label), swatch, colors),
            Row(0, Txt(T("On launch", "عند التشغيل")), Picker("Launch", [T("Tray only", "منطقة الإشعارات فقط"), T("Window and tray", "النافذة والأيقونة"), T("Window only", "النافذة فقط")],
            (int)m.Pref.Start, i => m.StartMode((Launch)i))),
            Txt(T("Tray mode keeps the quick panel available after you close the window. Right-click the icon to quit. Launch again to restore the window.",
            "وضع الأيقونة يبقي القياس السريع متاحًا عند إغلاق النافذة. انقر بالزر الأيمن للإنهاء، وشغّل التطبيق مجددًا لإظهار النافذة."), 14, muted),
            Txt(T("Private mode skips new history and favorites. Up to 300 measurements are saved locally with domains only. Exports include domains.",
            "يحفظ السجل 300 قياس محليًا بأسماء النطاقات فقط. الوضع الخاص يمنع الإضافة للسجل والمفضلة. التصدير يشمل النطاقات."), 14, muted));
        foreach (var host in m.Pref.Stars.Order())
            prefs.Children.Add(Row(0, Txt(host), Btn(T("Remove", "إزالة"), () => { m.Pref.Stars.Remove(host); m.Save(); Build(); })));
        return Stack(baseline, Card(prefs));
    }

    private FrameworkElement AboutView() => Card(Stack(Txt("LinkMeter   1.5.0", 25, text, true), Txt("Mohamed Ramadan · MIT", 14, accent),
        Txt(T("Compare direct links to the same file. Each runs separately. The fastest successful median wins. A result above 100% means the transfer exceeded the reference.",
        "قارن روابط مباشرة لنفس الملف بالتتابع. يفوز أعلى وسيط ناجح، وتجاوز 100٪ يعني أن النقل أسرع من المرجع.")),
        Txt(T("Quick 4 MB / 5 s    ·    Normal 15 MB / 15 s    ·    Accurate 40 MB / 30 s", "سريع 4 م.ب / 5 ث   ·   عادي 15 م.ب / 15 ث   ·   دقيق 40 م.ب / 30 ث")),
        Txt(T("The first limit wins. Small files may finish. Actual traffic includes additional network buffers. Use authorized links only.",
        "يتوقف عند الحد الأول. قد يكتمل ملف صغير وقد يزيد الاستهلاك بسبب الشبكة. استخدم روابط مصرّحًا بها فقط.")),
        Txt(T("Excellent ≥90%   ·   Good ≥70%   ·   Average ≥40%   ·   Slow ≥15%   ·   Very slow <15%",
            "ممتاز 90٪ فأكثر، جيد 70٪، متوسط 40٪، بطيء 15٪ وأقل من ذلك بطيء جدًا.")),
        Txt("Ctrl+Enter   ·   Ctrl+.   ·   Ctrl+K   ·   Ctrl+1…5   ·   Ctrl+Shift+M", 14, muted)));
}
