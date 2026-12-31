using Page = LinkMeter.Page;
using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using LinkMeter;

internal static class Lifecycle
{
    private static void Check(bool ok, string label)
    {
        if (!ok) throw new InvalidOperationException(label);
        Console.WriteLine("PASS " + label);
    }

    private static IEnumerable<T> Find<T>(DependencyObject parent) where T : DependencyObject
    {
        for (int i = 0; i < VisualTreeHelper.GetChildrenCount(parent); i++)
        {
            var x = VisualTreeHelper.GetChild(parent, i);
            if (x is T item) yield return item;
            foreach (var child in Find<T>(x)) yield return child;
        }
    }

    private static void Render(Window window, string name)
    {
        window.UpdateLayout();
        var client = (FrameworkElement)window.Content;
        int scale = Environment.GetEnvironmentVariable("LINKMETER_HIGH_DPI") == "1" ? 2 : 1;
        var image = new RenderTargetBitmap((int)(client.ActualWidth * scale), (int)(client.ActualHeight * scale),
            96 * scale, 96 * scale, PixelFormats.Pbgra32);
        // Capture the complete WPF root so RTL layout is resolved in window coordinates.
        image.Render(window);
        var png = new PngBitmapEncoder();
        png.Frames.Add(BitmapFrame.Create(image));
        using var file = File.Create("dist/" + name + ".png");
        png.Save(file);
        Check(file.Length > 5000, "Rendered " + name);
    }

    private static Size? listingSize;

    private static void RenderListingPair(Window window, Session session, string name)
    {
        bool original = session.Pref.Arabic;
        try
        {
            foreach (bool arabic in new[] { false, true })
            {
                session.Pref.Arabic = arabic;
                session.Redraw();
                window.UpdateLayout();
                var client = (FrameworkElement)window.Content;
                listingSize ??= client.RenderSize;
                Check(client.RenderSize == listingSize,
                    "consistent desktop screenshot size for " + name);
                Check(window.FlowDirection == (arabic ? FlowDirection.RightToLeft : FlowDirection.LeftToRight),
                    "screenshot language direction for " + name);
                Render(window, arabic ? name + "-ar" : name);
            }
        }
        finally
        {
            session.Pref.Arabic = original;
            session.Redraw();
            window.UpdateLayout();
        }
    }

    [STAThread]
    public static int Main()
    {
        Directory.CreateDirectory("dist");
        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        app.Startup += async (_, _) =>
        {
            try { await Exercise(); app.Shutdown(0); }
            catch (Exception error) { Console.Error.WriteLine(error); app.Shutdown(1); }
        };
        return app.Run();
    }

    private static async Task Exercise()
    {
        using var server = Process.Start(new ProcessStartInfo("python", "Scripts/fixture.py")
        { RedirectStandardOutput = true, UseShellExecute = false })!;
        try
        {
            var port = int.Parse((await server.StandardOutput.ReadLineAsync().WaitAsync(TimeSpan.FromSeconds(8)))!);
            var file = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString(), "prefs.json");
            var m = new Session(file, $"http://127.0.0.1:{port}/line");
            Check(m.Pref.Automatic == null && !m.NeedsSample, "no reference without consent");
            m.Ingest(new string('a', 131073));
            Check(m.Lines.Length == 0 && m.Notice.Length > 0, "oversize paste");
            m.Edit(string.Join("\n", Enumerable.Repeat($"http://127.0.0.1:{port}/small", 33)));
            await m.Run();
            Check(!m.Busy && m.Consumed == 0 && m.Notice.Length > 0, "reject large batch before requests");
            m.Edit("");
            m.SetAutomatic(false);
            using var desktop = new Desktop(m);
            desktop.LaunchApp();
            await Task.Delay(300);
            var window = desktop.Dashboard!;
            Check(window.IsVisible && desktop.IconVisible, "first launch");
            Check(window.Width <= 900 && window.Height <= 660, "compact dashboard");
            Check(SystemParameters.HighContrast || window.Background == Brushes.Black, "black dashboard");
            RenderListingPair(window, m, "home");
            window.Navigate(Page.Settings);
            RenderListingPair(window, m, "settings");
            // Continue testing the minimum size without mixing it into Store screenshots.
            window.Width = window.MinWidth;
            window.Height = window.MinHeight;
            window.UpdateLayout();
            Check(window.ActualWidth <= window.MinWidth + 1 && window.ActualHeight <= window.MinHeight + 1,
                "minimum settings size");
            var colors = Find<ComboBox>(window).Single(c => c.Name == "AccentPicker");
            Check(colors.SelectedIndex == 0 && m.Pref.Accent == "Amber" && new Palette("unknown").Index == 0,
                "amber by default and after an unknown accent");
            var brush = m.Palette.Accent;
            for (int i = colors.Items.Count - 1; i >= 0; i--)
            {
                colors.SelectedIndex = i;
                var restoredColor = new Session(file).Palette;
                Check(restoredColor.Index == i && brush.Color == Palette.Options[i].Color &&
                    ReferenceEquals(brush, m.Palette.Accent), "live and restored " + Palette.Options[i].Name);
            }
            Check(Find<Button>(window).Any(b => b.Content?.ToString()?.Contains("FAST.com") == true), "optional external comparison");
            m.StartMode(Launch.Window);
            Check(!desktop.IconVisible, "remove tray icon");
            m.StartMode(Launch.Both);
            Check(desktop.IconVisible, "restore tray icon");
            m.StartMode(Launch.Tray);
            window.Close();
            desktop.LaunchApp();
            Check(desktop.Dashboard == null && desktop.IconVisible, "tray without window");
            desktop.Toggle();
            await Task.Delay(100);
            var panel = desktop.Quick!;
            Check(panel.IsVisible, "quick panel");
            Check(SystemParameters.HighContrast || panel.Background == Brushes.Black, "black quick panel");
            var input = Find<TextBox>(panel).Single(b => b.Name == "Links");
            m.Pref.Private = true;
            Check(m.Pref.Trials == 3 && m.Pref.ModeIndex == 0, "three quick trials by default");
            m.Pref.ModeIndex = 0;
            input.Text = $"http://127.0.0.1:{port}/fast?marker=fixture_only";
            Find<Button>(panel).Single(b => b.Name == "Run").RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Check(m.Busy, "button starts a test");
            for (int i = 0; i < 100 && m.Busy; ++i) await Task.Delay(100);
            Check(m.Winner?.Mbps > 0 && m.Pref.History.Count == 0 && m.WinningLink == input.Text, "private quick result");
            Check(m.Winner?.TrialStability != null && m.Winner.Attempts == 3, "between trials");
            m.Edit($"http://127.0.0.1:{port}/small\nhttp://127.0.0.1:{port}/different");
            await m.Run();
            Check(m.Match == "mismatch" && m.WinningLink == null, "no recommendation on conflicting bytes");
            m.Edit("");
            Check(m.WinningLink == null, "stale link removed");
            desktop.Show();
            window = desktop.Dashboard!;
            m.Pref.Private = false;
            m.ReferenceInput = $"http://127.0.0.1:{port}/line";
            await m.Run(true);
            Check(m.Reference != null, "reference accepted");
            m.Ingest($"http://127.0.0.1:{port}/fast/archive.bin\nhttp://localhost:{port}/medium/archive.bin\nhttp://127.0.0.1:{port}/429");
            m.Size = "12";
            await m.Run();
            Check(m.Results.Count == 3 && m.Winner != null && m.Winner.Size == 12000000000 &&
                m.Results.Last().Row.Problem == "limited", "ranking, file size and 429");
            m.Redraw();
            await Task.Delay(200);
            RenderListingPair(window, m, "results");
            var links = Find<TextBox>(window).Single(b => b.Name == "Links");
            Check(!links.IsVisible, "collapse links after success");
            Find<Button>(window).Single(b => b.Name == "EditLinks").RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            window.UpdateLayout();
            Check(links.IsVisible && links.Text == m.Links && m.Results.Count == 3, "edit preserves sources and results");
            window.Width = 900;
            window.Height = 660;
            m.Pref.Arabic = true;
            m.Redraw();
            Check(window.FlowDirection == FlowDirection.RightToLeft, "Arabic");
            foreach (var page in Enum.GetValues<Page>())
            {
                window.Navigate(page);
                window.UpdateLayout();
                if (page == Page.Compare) RenderListingPair(window, m, "compare");
            }
            m.Edit($"http://127.0.0.1:{port}/wait");
            var active = m.Run();
            await Task.Delay(100);
            m.Cancel();
            await active;
            Check(!m.Busy && m.Results.Count == 0 && m.Winner == null, "cancel");
            var restored = new Session(file);
            Check(restored.Pref.History.Count == 3 && restored.Pref.Start == Launch.Tray &&
                !File.ReadAllText(file).Contains("fixture_only") && !File.ReadAllText(file).Contains("http://"), "redacted history");
            m.SetAutomatic(true);
            m.Pref.Private = true;
            m.Edit($"http://127.0.0.1:{port}/small");
            await m.Run();
            Check(m.Winner?.MeasuredReference == true && !m.NeedsSample, "automatic baseline");
            long before = m.Consumed;
            await m.Run();
            Check(m.Consumed == before + m.Pref.Trials * 10000, "reuse for another batch");
            m.InvalidateNetwork();
            Check(m.NeedsSample && m.Reference == null, "new network");
            var waiting = m.Run();
            m.Cancel();
            await waiting;
            Check(m.NeedsSample && m.Results.Count == 0, "cancel during calibration");
            var failed = new Session(file, $"http://127.0.0.1:{port}/small");
            failed.Edit(m.Links);
            await failed.Run();
            Check(failed.NeedsSample && failed.Winner == null && failed.Consumed == 10000, "short reference fails closed");
            var moved = new Session(file, $"http://127.0.0.1:{port}/redirect");
            moved.Edit(m.Links);
            await moved.Run();
            Check(moved.NeedsSample && moved.Winner == null && moved.Consumed == 0, "reject automatic redirects");
            failed.SetAutomatic(false);
            await failed.Run();
            Check(failed.Winner?.MeasuredReference == false, "manual override");
            File.Delete(file);
        }
        finally { if (!server.HasExited) server.Kill(); }
    }
}
