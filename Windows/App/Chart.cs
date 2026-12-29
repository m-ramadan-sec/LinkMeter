using WPoint = System.Windows.Point;

namespace LinkMeter;

public sealed class Chart : FrameworkElement
{
    public Sample? Sample;
    public double Reference;
    private int hover = -1;
    public Chart()
    {
        Height = 100;
        FlowDirection = FlowDirection.LeftToRight;
        MouseMove += (_, e) =>
        {
            if (Sample?.Trace is not { Length: > 0 } trace) return;
            double t = e.GetPosition(this).X / Math.Max(1, ActualWidth) * Sample.Elapsed;
            hover = Array.IndexOf(trace, trace.MinBy(x => Math.Abs(x.Seconds - t)));
            ToolTip = $"{trace[hover].Seconds:F2} s    {trace[hover].Mbps:F2} Mbps";
            InvalidateVisual();
        };
        MouseLeave += (_, _) => { hover = -1; InvalidateVisual(); };
    }

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight;
        dc.DrawRectangle(Brushes.Transparent, null, new Rect(0, 0, w, h));
        if (Sample == null)
        {
            for (int i = 0; i < 23; i++)
            {
                var line = new PathGeometry();
                var path = new PathFigure { StartPoint = new WPoint(0, h - i) };
                path.Segments.Add(new BezierSegment(new(w * .52, h - 15), new(w * .69, i * 7 - 28), new(w, i * 4 + 12), true));
                line.Figures.Add(path);
                dc.DrawGeometry(null, new Pen(new SolidColorBrush(Color.FromArgb((byte)(180 - i * 5), 60, 228, 205)), 1.1), line);
            }
            return;
        }
        double max = Math.Max(1, Math.Max(Reference, Sample.Peak)) * 1.1;
        double Y(double v) => h - v / max * h;
        var grid = new Pen(new SolidColorBrush(Color.FromArgb(35, 220, 240, 255)), 1);
        for (int i = 0; i <= 4; i++) dc.DrawLine(grid, new(0, h * i / 4), new(w, h * i / 4));
        var reference = new Pen(Brushes.LightSteelBlue, 1) { DashStyle = DashStyles.Dash };
        dc.DrawLine(reference, new(0, Y(Reference)), new(w, Y(Reference)));
        var data = Sample.Trace;
        if (data.Length == 0) return;
        WPoint XY(Point p) => new(p.Seconds / Math.Max(.001, Sample.Elapsed) * w, Y(p.Mbps));
        var plot = new StreamGeometry();
        using (var context = plot.Open())
        {
            context.BeginFigure(new(XY(data[0]).X, h), true, false);
            context.LineTo(XY(data[0]), false, false);
            foreach (var dot in data) context.LineTo(XY(dot), true, true);
            context.LineTo(new(XY(data[^1]).X, h), false, false);
        }
        dc.DrawGeometry(new LinearGradientBrush(Color.FromArgb(105, 57, 224, 204), Colors.Transparent, 90),
            new Pen(Brushes.Turquoise, 2.6), plot);
        dc.DrawEllipse(Brushes.White, null, XY(hover >= 0 && hover < data.Length ? data[hover] : data[^1]), 4, 4);
    }
}
