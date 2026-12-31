using System.Globalization;
using System.Text.Json;
using LinkMeter;

if (args is ["--help"])
{
    Console.WriteLine("linkmeter-cli [quick|normal|accurate] [reference-Mbps] [1|3|5] < urls.txt");
    return 0;
}
var index = Array.IndexOf(new[] { "quick", "normal", "accurate" }, args.FirstOrDefault() ?? "normal");
if (!int.TryParse(args.ElementAtOrDefault(2) ?? "1", out int trials) || trials is not (1 or 3 or 5)) return 2;
if (args.Length > 3 || index < 0 || !double.TryParse(args.ElementAtOrDefault(1) ?? "30", NumberStyles.Float,
    CultureInfo.InvariantCulture, out double reference) || reference is not (>= .01 and <= 1e6)) return 2;
List<Uri> inputs = [];
while (Console.ReadLine() is { } line)
{
    if (string.IsNullOrWhiteSpace(line)) continue;
    if (Probe.Parse(line) is not { } uri) return 2;
    inputs.Add(uri);
}
if (inputs.Count == 0) return 2;
List<Result> rows = [];
using var cancel = new CancellationTokenSource();
Console.CancelKeyPress += (_, e) => { e.Cancel = true; cancel.Cancel(); };
var files = new MirrorCheck();
foreach (var input in inputs)
{
    var samples = new List<Sample>();
    for (int i = 0; i < trials; i++)
    {
        var sample = await Probe.Run(input, Mode.Options[index], cancel.Token);
        if (cancel.IsCancellationRequested) return 130;
        samples.Add(sample);
        if (sample.Problem != null) break;
    }
    files.Include(samples);
    rows.Add(Result.Summarize(samples, rows.Count + 1, reference).Row);
}
Console.WriteLine(JsonSerializer.Serialize(rows.Select(x => x with { FileMatch = files.Verdict }).OrderByDescending(x => x.Mbps), Reports.Json));
return files.Verdict == "mismatch" || rows.Any(x => x.Problem != null) ? 1 : 0;
