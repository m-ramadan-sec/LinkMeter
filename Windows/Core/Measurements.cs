using System.Globalization;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace LinkMeter;

public record Mode(int MB, int Seconds)
{
    public static readonly Mode[] Options = [new(4, 5), new(15, 15), new(40, 30)];
}

public record Point(double Seconds, double Mbps);
public record Timings(double? Dns, double? Connect, double? Tls, double? FirstByte);
public record Sample(string Host, long Bytes, double Elapsed, string Range, long? Size, int? Status,
    string? Problem, Timings Timings, Point[] Trace, string? Filename)
{
    public double Mbps => Bytes * 8 / Math.Max(Elapsed, 0.000001) / 1e6;
    public double Peak => Math.Max(Mbps, Trace.Select(x => x.Mbps).DefaultIfEmpty().Max());
    public double? Stability
    {
        get
        {
            if (Trace.Length < 4) return null;
            double mean = Trace.Average(p => p.Mbps);
            if (mean <= 0) return null;
            double variance = Trace.Average(p => Math.Pow(p.Mbps - mean, 2));
            return Math.Max(0, 1 - Math.Sqrt(variance) / mean) * 100;
        }
    }
}

// Only this reduced record crosses the history/export boundary.
public record Result(int Ordinal, string Host, DateTimeOffset Date, double Reference, bool MeasuredReference,
    double Mbps, double Peak, double? Stability, long Bytes, long? Size, int? Status, string Range,
    Timings Timings, string? Problem, int Attempts, int Successes, double Elapsed)
{
    public double? UtilizationPercent => Problem == null ? Mbps * 100 / Reference : null;
    public double? EtaSeconds => Mbps > 0 ? Size * 8d / (Mbps * 1e6) : null;
    public bool PossibleCap => MeasuredReference && Elapsed >= 4 && UtilizationPercent < 55 && Stability >= 90;
    public string? Grade => UtilizationPercent switch
    {
        null => null, >= 90 => "excellent", >= 70 => "good", >= 40 => "average", >= 15 => "slow", _ => "verySlow"
    };

    public static (Result Row, Sample Detail) Summarize(IReadOnlyList<Sample> samples, int ordinal,
        double reference, bool measured = false, long? size = null)
    {
        if (samples.Count == 0 || !double.IsFinite(reference) || reference <= 0)
            throw new ArgumentException("Invalid trial or reference.");
        var ok = samples.Where(x => x.Problem == null && x.Bytes > 0).OrderBy(x => x.Mbps).ToArray();
        var detail = ok.Length == 0 ? samples[^1] : ok[ok.Length / 2];
        var speed = ok.Length == 0 ? 0 : (detail.Mbps + ok[(ok.Length - 1) / 2].Mbps) / 2;
        return (new Result(ordinal, detail.Host, DateTimeOffset.UtcNow, reference, measured, speed,
            ok.Select(x => x.Peak).DefaultIfEmpty().Max(), detail.Stability, samples.Sum(x => x.Bytes),
            size ?? detail.Size, detail.Status, detail.Range, detail.Timings, ok.Length > 0 ? null : detail.Problem ?? "empty",
            samples.Count, ok.Length, detail.Elapsed), detail);
    }
}

public static class Reports
{
    public static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web)
    {
        WriteIndented = true, DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull
    };
    public static string Csv(IEnumerable<Result> rows)
    {
        const string header = "date,server,position,mbps,reference_mbps,reference_source,utilization_pct,peak_mbps,stability_pct,body_bytes,file_bytes,eta_s,dns_ms,connect_ms,tls_ms,ttfb_ms,range,grade,error,http_status,successful,attempts";
        static string Cell(object? value)
        {
            var s = Convert.ToString(value, CultureInfo.InvariantCulture) ?? "";
            if (value is string && s.Length > 0 && "=+-@\t\r\n".Contains(s[0])) s = "'" + s;
            return "\"" + s.Replace("\"", "\"\"") + "\"";
        }
        return header + "\r\n" + string.Concat(rows.Select(r =>
            string.Join(",", new object?[] { r.Date.ToString("O"), r.Host, r.Ordinal, r.Mbps, r.Reference,
                r.MeasuredReference ? "measured" : "manual", r.UtilizationPercent, r.Peak, r.Stability,
                r.Bytes, r.Size, r.EtaSeconds, r.Timings.Dns, r.Timings.Connect, r.Timings.Tls, r.Timings.FirstByte,
                r.Range, r.Grade, r.Problem, r.Status, r.Successes, r.Attempts }.Select(Cell)) + "\r\n"));
    }
}
