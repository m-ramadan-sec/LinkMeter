namespace LinkMeter;

// Share live brushes between the dashboard and tray without rebuilding either view.
public sealed class Palette
{
    public static readonly (string Name, string Arabic, Color Color)[] Options =
    [
        ("Amber", "عنبري", Color.FromRgb(255, 183, 83)),
        ("Blue", "أزرق", Color.FromRgb(103, 173, 255)),
        ("Iris", "بنفسجي", Color.FromRgb(179, 159, 255)),
        ("Coral", "مرجاني", Color.FromRgb(255, 128, 139)),
        ("Copper", "نحاسي", Color.FromRgb(230, 156, 115)),
        ("Silver", "فضي", Color.FromRgb(220, 226, 235))
    ];

    public SolidColorBrush Accent { get; } = new();
    public SolidColorBrush Highlight { get; } = new() { Opacity = 0.14 };
    public int Index { get; private set; }

    public Palette(string name) => Select(Math.Max(0, Array.FindIndex(Options, x => x.Name == name)));

    internal void Select(int index)
    {
        Accent.Color = Highlight.Color = Options[index].Color;
        Index = index;
    }
}
