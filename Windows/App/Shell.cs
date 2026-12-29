using System.Windows.Input;
using System.Windows.Media.Imaging;
using System.Windows.Automation;
using System.Windows.Controls.Primitives;
using System.Runtime.InteropServices;

namespace LinkMeter;

public sealed partial class Shell : Window
{
    private readonly Session m;
    private readonly Desktop desktop;
    private readonly bool mini;
    private Page page;
    private bool options, onlyStars, editing;
    private Result? selected;
    private Action? update;
    private readonly Brush canvas, card, soft, text, muted, edge, accent;
    private static readonly Brush Mint = Paint("#55E5D2");
    private static readonly Brush GraphSurface = Paint("#090909");
    private static readonly Brush Teal = Paint("#08797D");

    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int key, ref int value, int length);

    public Shell(Session session, Desktop owner, bool compact)
    {
        m = session;
        desktop = owner;
        mini = compact;
        bool highContrast = SystemParameters.HighContrast;
        if (!highContrast)
        {
            // Use the native dark WPF templates for pickers and scroll bars too.
#pragma warning disable WPF0001
            ThemeMode = System.Windows.ThemeMode.Dark;
#pragma warning restore WPF0001
        }
        canvas = highContrast ? SystemColors.WindowBrush : Brushes.Black;
        card = highContrast ? SystemColors.WindowBrush : Paint("#111111");
        soft = highContrast ? SystemColors.ControlBrush : Paint("#242424");
        text = highContrast ? SystemColors.WindowTextBrush : Paint("#F6F6F6");
        muted = highContrast ? text : Paint("#B9BDBF");
        edge = highContrast ? text : Paint("#363636");
        accent = highContrast ? text : Mint;
        Background = canvas;
        Foreground = text;
        Title = "LinkMeter";
        FontFamily = new FontFamily("Segoe UI");
        FontSize = 14;
        WindowStartupLocation = mini ? WindowStartupLocation.Manual : WindowStartupLocation.CenterScreen;
        Width = mini ? 410 : Math.Min(900, SystemParameters.WorkArea.Width);
        Height = mini ? Math.Min(500, SystemParameters.WorkArea.Height) : Math.Min(660, SystemParameters.WorkArea.Height);
        MinWidth = mini ? 380 : Math.Min(820, SystemParameters.WorkArea.Width);
        MinHeight = mini ? 360 : 500;
        if (mini) { ShowInTaskbar = false; Topmost = true; WindowStyle = WindowStyle.None; ResizeMode = ResizeMode.NoResize; }
        Icon = BitmapFrame.Create(new Uri("pack://application:,,,/LinkMeter;component/LinkMeter.ico"));
        Resources.MergedDictionaries.Add(new ResourceDictionary { Source = new Uri("pack://application:,,,/LinkMeter;component/Theme.xaml") });
        SourceInitialized += (_, _) =>
        {
            if (highContrast) return;
            int active = 1;
            DwmSetWindowAttribute(new System.Windows.Interop.WindowInteropHelper(this).Handle, 20, ref active, sizeof(int));
        };
        m.Rebuild += Build;
        m.Changed += Render;
        Closed += (_, _) => { m.Changed -= Render; m.Rebuild -= Build; };
        PreviewKeyDown += (_, e) =>
        {
            if (e.Key == Key.Escape && mini) { Close(); return; }
            if ((Keyboard.Modifiers & ModifierKeys.Control) == 0) return;
            if (e.Key == Key.Enter && page == Page.Test) Start();
            else if (e.Key == Key.OemPeriod) m.Cancel();
            else if (e.Key == Key.K && !m.Busy) { m.Size = ""; m.Edit(""); Build(); }
            else if (e.Key == Key.M && Keyboard.Modifiers.HasFlag(ModifierKeys.Shift)) desktop.Toggle();
            else if (e.Key >= Key.D1 && e.Key <= Key.D5 && !mini) Navigate((Page)(e.Key - Key.D1));
            else if (e.Key == Key.OemComma && !mini) Navigate(Page.Settings);
            else return;
            e.Handled = true;
        };
        Build();
    }

    private string T(string en, string ar) => m.T(en, ar);
    private static SolidColorBrush Paint(string hex) => new((Color)ColorConverter.ConvertFromString(hex));
    private static string Rate(double x) => $"{x:F2} Mbps";
    private static string MB(long x) => $"{x / 1e6:F2} MB";
    private static string Eta(double? seconds) => seconds switch
    {
        null or > 1e12 => "—", >= 86400 => $"{seconds / 86400:F1} d",
        >= 3600 => $"{(long)(seconds / 3600)} h {(long)(seconds % 3600 / 60)} m",
        >= 60 => $"{(long)(seconds / 60)} m {(long)(seconds % 60)} s", _ => $"{Math.Ceiling(seconds.Value)} s"
    };
    private string NameOf(Page p) => p switch
    {
        Page.Test => T("Speed test", "قياس السرعة"), Page.Compare => T("Compare", "المقارنة"),
        Page.History => T("History", "السجل"), Page.Settings => T("Settings", "الإعدادات"), _ => T("About", "حول التطبيق")
    };
    private TextBlock Txt(string s, double size = 14, Brush? brush = null, bool bold = false) => new()
    {
        Text = s, FontSize = size, Foreground = brush ?? text, TextWrapping = TextWrapping.Wrap,
        VerticalAlignment = VerticalAlignment.Center, FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal
    };
    private static StackPanel Stack(params FrameworkElement[] elements)
    {
        var stack = new StackPanel();
        foreach (var x in elements) { if (stack.Children.Count > 0) x.Margin = new Thickness(0, 9, 0, 0); stack.Children.Add(x); }
        return stack;
    }
    private static Grid Row(int fill, params FrameworkElement[] elements)
    {
        var grid = new Grid();
        for (int i = 0; i < elements.Length; i++)
        {
            var e = elements[i];
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = i == fill ? new GridLength(1, GridUnitType.Star) : GridLength.Auto });
            if (i > 0 && e.Margin == new Thickness(0)) e.Margin = new Thickness(10, 0, 0, 0);
            Grid.SetColumn(e, i);
            grid.Children.Add(e);
        }
        return grid;
    }
    private Border Card(UIElement body, Brush? background = null) => new()
    {
        Background = background ?? card, CornerRadius = new CornerRadius(11),
        Padding = new Thickness(mini ? 10 : 14), BorderThickness = new Thickness(1), BorderBrush = edge, Child = body
    };
    private Button Btn(string name, Action click, bool primary = false)
    {
        var b = new Button { Content = name, Background = primary ? Teal : soft,
            Foreground = primary ? Brushes.White : text, BorderBrush = Brushes.Transparent };
        b.Click += (_, _) => click();
        return b;
    }
    private TextBox Field(string name, string value)
    {
        var input = new TextBox { Text = value, Background = canvas, Foreground = text, CaretBrush = text,
            BorderBrush = edge, ToolTip = name, FlowDirection = FlowDirection.LeftToRight, VerticalContentAlignment = VerticalAlignment.Center };
        AutomationProperties.SetName(input, name);
        return input;
    }
    private ComboBox Picker(string name, string[] entries, int current, Action<int> apply)
    {
        var box = new ComboBox { ItemsSource = entries, SelectedIndex = current, Padding = new Thickness(8, 6, 8, 6), MinWidth = 68 };
        AutomationProperties.SetName(box, name);
        box.SelectionChanged += (_, _) => { if (box.SelectedIndex >= 0) apply(box.SelectedIndex); };
        return box;
    }

    public void Navigate(Page p) { page = p; selected = null; Build(); }

    private void Build()
    {
        FlowDirection = m.Pref.Arabic ? FlowDirection.RightToLeft : FlowDirection.LeftToRight;
        update = null;
        var brand = Row(1, new Image { Source = BitmapFrame.Create(new Uri("pack://application:,,,/LinkMeter;component/LinkMeter.ico")).Decoder!.Frames.Last(), Height = 29, Width = 29,
            FlowDirection = FlowDirection.LeftToRight }, Txt("LinkMeter", 17, text, true));
        var used = Txt("", 13, muted, true);
        var privacy = new CheckBox { Content = T("Private", "خاص"), Foreground = text, IsChecked = m.Pref.Private,
            VerticalAlignment = VerticalAlignment.Center };
        privacy.Click += (_, _) => { m.Pref.Private = privacy.IsChecked == true; m.Save(); m.Refresh(); };
        var connection = Btn("", () => Navigate(Page.Settings));
        var top = mini ? Row(0, brand, Btn(T("Open app", "فتح التطبيق"), () => desktop.Show())) :
            Row(0, Txt(NameOf(page), 22, text, true), connection, privacy);
        var content = page switch
        {
            Page.Test => TestView(), Page.Settings => SettingsView(), Page.About => AboutView(), _ => HistoryView()
        };
        var scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Content = content };
        var pane = new DockPanel { Margin = new Thickness(mini ? 10 : 16) };
        top.Margin = new Thickness(0, 0, 0, 16);
        DockPanel.SetDock(top, Dock.Top);
        pane.Children.Add(top);
        if (mini)
        {
            var bottom = Row(0, used, privacy, Btn(T("Quit", "إنهاء"), () => Application.Current.Shutdown()));
            DockPanel.SetDock(bottom, Dock.Bottom);
            pane.Children.Add(bottom);
        }
        pane.Children.Add(scroll);
        if (mini) Content = pane;
        else
        {
            var nav = new DockPanel { Width = 155, Background = card, LastChildFill = false };
            brand.Margin = new Thickness(12, 20, 0, 22);
            DockPanel.SetDock(brand, Dock.Top);
            nav.Children.Add(brand);
            used.Margin = new Thickness(20);
            DockPanel.SetDock(used, Dock.Bottom);
            nav.Children.Add(used);
            foreach (Page p in new[] { Page.Test, Page.Compare, Page.History, Page.About, Page.Settings })
            {
                var b = Btn(NameOf(p), () => Navigate(p));
                b.Content = Row(1, new TextBlock { Text = new[] { "\uE945", "\uE9D2", "\uE81C", "\uE713", "\uE946" }[(int)p],
                    FontFamily = new FontFamily("Segoe MDL2 Assets"), VerticalAlignment = VerticalAlignment.Center }, Txt(NameOf(p), 14, p == page ? accent : text, true));
                b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
                b.Background = p == page ? soft : Brushes.Transparent;
                b.Margin = new Thickness(10, 3, 10, 3);
                DockPanel.SetDock(b, p is Page.Settings or Page.About ? Dock.Bottom : Dock.Top);
                nav.Children.Add(b);
            }
            Content = Row(1, nav, pane);
        }
        update += () =>
        {
            connection.Content = m.Pref.Automatic == null ? T("Connection speed…", "سرعة الاتصال…") : m.Source + " · " + (m.NeedsSample ? T("Next test", "الاختبار التالي") : Rate(m.Baseline));
            used.Text = T("Session", "الجلسة") + " · " + MB(m.Consumed);
            privacy.IsChecked = m.Pref.Private;
        };
        Render();
    }
    private void Render() { if (!editing) update?.Invoke(); }
    public bool ChoosingSpeed { get; private set; }
    private bool ChooseSpeed(bool first)
    {
        ChoosingSpeed = true;
        try { return PromptSpeed(first); }
        finally { ChoosingSpeed = false; }
    }
    private bool PromptSpeed(bool first)
    {
        var choice = MessageBox.Show(this, T(
            "Estimate your connection speed automatically? Before the first test, after a network change or after 15 minutes, LinkMeter downloads about 10 MB or 15 seconds from OVHcloud (Roubaix, France). Extra traffic may apply. OVHcloud sees your IP, never your links. This estimates throughput to that host. Your choice is saved. No keeps manual speed.",
            "قياس سرعة الشبكة تلقائيًا؟ قبل أول اختبار وبعد تغيّر الشبكة أو مرور 15 دقيقة، ينزّل التطبيق عينة من OVHcloud (Roubaix, France) بنحو 10 ميجابايت أو 15 ثانية وقد يزيد الاستهلاك. يرى المصدر عنوان IP ولا تصله روابطك. التقدير لهذا المصدر. يُحفظ اختيارك. اختر لا للسرعة اليدوية."),
            T("Automatic speed", "السرعة التلقائية"), MessageBoxButton.YesNoCancel, MessageBoxImage.Question, MessageBoxResult.Cancel);
        if (choice == MessageBoxResult.Cancel || (!first && choice != MessageBoxResult.Yes)) return false;
        m.SetAutomatic(choice == MessageBoxResult.Yes);
        return true;
    }

    private async void Start(bool reference = false)
    {
        if (m.Busy) { m.Cancel(); return; }
        if (!reference && m.Pref.Automatic == null && !ChooseSpeed(true)) return;
        selected = null;
        try { await m.Run(reference); }
        catch (Exception) { m.Notice = T("Test could not finish.", "تعذر إكمال الاختبار."); }
        m.Redraw();
    }
}
