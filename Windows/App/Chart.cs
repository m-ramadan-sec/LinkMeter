using WPoint = System.Windows.Point;

namespace LinkMeter;

public sealed class Chart : FrameworkElement
{
    public Sample? Sample;
    public double Reference;
    private int hover = -1;
    private readonly Brush traceColor;
    public Chart(Brush accent)
    {
        traceColor = accent;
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
        if (Sample == null) return;
        double max = Math.Max(1, Math.Max(Reference, Sample.Peak)) * 1.1;
        double Y(double v) => h - v / max * h;
        var grid = new Pen(new SolidColorBrush(Color.FromArgb(35, 220, 240, 255)), 1);
        for (int i = 0; i <= 4; i++) dc.DrawLine(grid, new(0, h * i / 4), new(w, h * i / 4));
        var reference = new Pen(Brushes.LightGray, 1) { DashStyle = DashStyles.Dash };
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
        dc.PushOpacityMask(new LinearGradientBrush(Color.FromArgb(72, 255, 255, 255), Colors.Transparent, 90));
        dc.DrawGeometry(traceColor, null, plot);
        dc.Pop();
        dc.DrawGeometry(null, new Pen(traceColor, 2.6), plot);
        dc.DrawEllipse(Brushes.White, null, XY(hover >= 0 && hover < data.Length ? data[hover] : data[^1]), 4, 4);
    }
}
