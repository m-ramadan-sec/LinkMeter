using System.Diagnostics;
using System.Text.Json;
using LinkMeter;

int passed = 0;
void Check(bool condition, string name)
{
    if (!condition) throw new Exception($"Failed: {name}");
    Console.WriteLine($"PASS {++passed}: {name}");
}
foreach (string invalid in new[] { "file:///bad", "ftp://host", "https://user:pwd@host", "http://", "https://bad\n.test", "https://a:99999" })
    Check(Probe.Parse(invalid) == null, "invalid input");
Check(Probe.Parse("https://files.test/" + new string('x', 16384)) == null, "oversize link");
Check(Probe.Parse("https://files.test/a?x=" + new string('x', 8000)) != null, "long link");
var trace = Enumerable.Range(1, 10).Select(i => new Point(i, 2)).ToArray();
Sample Trial(int n) => new("example.test", n * 1000000, 4, "confirmed", 10000000, 206, null,
    new(null, null, null, 2), trace, "fixture_only");
var row = Result.Summarize([Trial(2), Trial(10), Trial(3)], 1, 30, true, 6000000).Row;
Check(row.Mbps == 6 && row.EtaSeconds == 8 && row.Bytes == 15000000, "median, override and consumption");
Check(row.Grade == "slow" && row.PossibleCap && row.Stability == 100, "rating and cap");
Check(!Reports.Csv([row]).Contains("fixture_only") && !JsonSerializer.Serialize(row).Contains("fixture_only"), "export privacy");
Check(Result.Summarize([Trial(20)], 1, 30).Row.UtilizationPercent > 100, "uncapped utilization");
using var server = Process.Start(new ProcessStartInfo(OperatingSystem.IsWindows() ? "python" : "python3", "Scripts/fixture.py")
{ RedirectStandardOutput = true, UseShellExecute = false })!;
try
{
    int port = int.Parse((await server.StandardOutput.ReadLineAsync().WaitAsync(TimeSpan.FromSeconds(8)))!);
    Task<Sample> Run(string path, CancellationToken ct = default) => Probe.Run(
        new Uri($"http://127.0.0.1:{port}/{path}?marker=fixture_only"), new Mode(1, 3), ct);
    string? Match(params Sample[] samples)
    {
        var check = new MirrorCheck();
        foreach (var sample in samples) check.Include([sample]);
        return check.Verdict;
    }
    var tiny = await Run("small");
    var digest = await Run("digest");
    Check(Match(tiny,tiny) == "verified", "complete SHA-256");
    Check(Match(tiny,await Run("different")) == "mismatch", "same length and different content");
    Check(Match(tiny,digest) == "mismatch", "size mismatch");
    Check(Match(digest,digest) == "reported", "Repr-Digest match");
    Check(Match(digest,await Run("other-digest")) == "mismatch", "digest conflict");
    Check(Match(await Run("malformed"),await Run("part-only")) == "sizeOnly", "ignore partial digests");
    Check(Match(tiny,await Run("wrong")) == "mismatch", "full digest conflict");
    Check(Match(digest with { Size = null, Declared = null },digest) == "unknown", "unknown length");
    Check(Result.Summarize([Trial(1),Trial(3)],1,30).Row.TrialStability == 50,"between trials");
    foreach ((string path, string error) in new (string, string)[] {
        ("challenge","auth"), ("403","forbidden"), ("410","expired"), ("404","http"),
        ("429","limited"), ("html","html"), ("sniff","html"), ("bad-range","invalid"),
        ("loop","redirect"), ("unsafe","redirect"), ("truncate","incomplete"), ("stall","timeout")
    })
        Check((await Run(path)).Problem == error, path);
    Check((await Run("broken")).Problem != null, "invalid HTTP");
    foreach (var path in new[] { "cookie", "redirect", "ignore" })
    {
        var r = await Run(path);
        Check(r.Problem == null && r.Bytes == 1000000 && r.Timings.FirstByte >= 0 &&
            r.Range == (path == "ignore" ? "ignored" : "confirmed") && r.Size == 1500000000L, path);
    }
    using var cts = new CancellationTokenSource(150);
    var cancelled = await Run("wait", cts.Token);
    Check(cancelled.Problem == "cancelled" && cancelled.Elapsed < 2, "cancellation");
}
finally
{
    if (!server.HasExited) server.Kill();
    await server.WaitForExitAsync();
}
