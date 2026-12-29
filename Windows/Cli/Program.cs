using System.Globalization;
using System.Text.Json;
using LinkMeter;

if (args is ["--help"])
{
    Console.WriteLine("linkmeter-cli [quick|normal|accurate] [reference-Mbps] < urls.txt");
    return 0;
}
var index = Array.IndexOf(new[] { "quick", "normal", "accurate" }, args.FirstOrDefault() ?? "normal");
if (args.Length > 2 || index < 0 || !double.TryParse(args.ElementAtOrDefault(1) ?? "30", NumberStyles.Float,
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
foreach (var input in inputs)
{
    var sample = await Probe.Run(input, Mode.Options[index], cancel.Token);
    if (cancel.IsCancellationRequested) return 130;
    rows.Add(Result.Summarize([sample], rows.Count + 1, reference).Row);
}
Console.WriteLine(JsonSerializer.Serialize(rows.OrderByDescending(x => x.Mbps), Reports.Json));
return rows.Any(x => x.Problem != null) ? 1 : 0;
