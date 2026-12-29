using System.Net.NetworkInformation;
using System.Windows.Interop;
using System.Windows.Media.Imaging;
using Forms = System.Windows.Forms;

namespace LinkMeter;

public sealed class Desktop : IDisposable
{
    private readonly Session session;
    private readonly Forms.NotifyIcon tray = new();
    private readonly System.Drawing.Icon icon;
    public Shell? Dashboard { get; private set; }
    public Shell? Quick { get; private set; }
    public bool IconVisible => tray.Visible;

    public Desktop(Session model)
    {
        session = model;
        NetworkChange.NetworkAddressChanged += OnNetworkChange;
        using var stream = Application.GetResourceStream(new Uri("pack://application:,,,/LinkMeter;component/LinkMeter.ico")).Stream;
        icon = new System.Drawing.Icon(stream, 32, 32);
        tray.Icon = icon;
        tray.Text = "LinkMeter";
        tray.MouseClick += (_, e) => { if (e.Button == Forms.MouseButtons.Left) Toggle(); };
        session.TrayChanged += UpdateIcon;
        session.Rebuild += UpdateIcon;
        UpdateIcon();
    }

    private void OnNetworkChange(object? sender, EventArgs args) =>
        Application.Current?.Dispatcher.BeginInvoke(session.InvalidateNetwork);

    private void UpdateIcon()
    {
        if (session.Pref.Start == Launch.Window) Quick?.Close();
        tray.ContextMenuStrip?.Dispose();
        var menu = new Forms.ContextMenuStrip();
        menu.Items.Add(session.T("Open app", "فتح التطبيق"), null, (_, _) => Show());
        menu.Items.Add(session.T("Settings", "الإعدادات"), null, (_, _) => Show(Page.Settings));
        menu.Items.Add(session.T("Quit", "إنهاء"), null, (_, _) => Application.Current.Shutdown());
        tray.ContextMenuStrip = menu;
        tray.Visible = session.Pref.Start != Launch.Window;
    }
    public void LaunchApp()
    {
        if (!session.Pref.Introduced || session.Pref.Start != Launch.Tray) Show();
        if (!session.Pref.Introduced)
        {
            session.Pref.Introduced = true;
            session.Save();
        }
    }
    public void Show(Page page = Page.Test)
    {
        Quick?.Close();
        if (Dashboard == null)
        {
            Dashboard = new Shell(session, this, false);
            Dashboard.Closed += (_, _) =>
            {
                Dashboard = null;
                if (!tray.Visible) Application.Current.Shutdown();
            };
        }
        Dashboard.Navigate(page);
        Dashboard.Show();
        Dashboard.WindowState = WindowState.Normal;
        Dashboard.Activate();
    }
    public void Toggle()
    {
        if (!tray.Visible) return;
        if (Quick != null) { Quick.Close(); return; }
        var panel = new Shell(session, this, true);
        Quick = panel;
        panel.Closed += (_, _) => Quick = null;
        panel.Deactivated += (_, _) =>
        {
            panel.Dispatcher.BeginInvoke(() => { if (!panel.ChoosingSpeed && !panel.IsActive && panel.IsVisible) panel.Close(); });
        };
        panel.SourceInitialized += (_, _) =>
        {
            var bounds = Forms.Screen.FromPoint(Forms.Cursor.Position).WorkingArea;
            var scale = VisualTreeHelper.GetDpi(panel);
            panel.Left = Math.Max(bounds.Left / scale.DpiScaleX, bounds.Right / scale.DpiScaleX - panel.Width - 12);
            panel.Top = Math.Max(bounds.Top / scale.DpiScaleY, bounds.Bottom / scale.DpiScaleY - panel.Height - 12);
        };
        panel.Show();
        panel.Activate();
    }
    public void Dispose()
    {
        NetworkChange.NetworkAddressChanged -= OnNetworkChange;
        session.TrayChanged -= UpdateIcon;
        session.Rebuild -= UpdateIcon;
        session.Cancel();
        tray.Visible = false;
        tray.ContextMenuStrip?.Dispose();
        tray.Dispose();
        icon.Dispose();
    }
}

internal static class Program
{
    [STAThread]
    public static void Main()
    {
        using var mutex = new Mutex(true, @"Local\LinkMeter.Desktop", out bool first);
        using var reopen = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\LinkMeter.Reopen");
        if (!first) { reopen.Set(); return; }
        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        var file = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "LinkMeter", "settings.json");
        using var desktop = new Desktop(new Session(file));
        var signal = ThreadPool.RegisterWaitForSingleObject(reopen,
            (_, _) => app.Dispatcher.BeginInvoke(() => desktop.Show()), null, Timeout.Infinite, false);
        desktop.LaunchApp();
        try { app.Run(); }
        finally { signal.Unregister(null); }
    }
}
