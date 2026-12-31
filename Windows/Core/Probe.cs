using System.Diagnostics;
using System.Security.Cryptography;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Sockets;
using System.Text;

namespace LinkMeter;

public static class Probe
{
    public static Uri? Parse(string raw)
    {
        if (raw.Length > 16384 || Encoding.UTF8.GetByteCount(raw) > 16384) return null;
        string s = raw.Trim();
        if (s.Length == 0 || s.Contains('\\') || s.Any(char.IsControl) ||
            !Uri.TryCreate(s, UriKind.Absolute, out var u) || u.Scheme is not ("http" or "https") ||
            u.UserInfo.Length != 0 || string.IsNullOrWhiteSpace(u.Host) || u.Port <= 0 ||
            s[(s.IndexOf("://", StringComparison.Ordinal) + 3)..].Split('/', '?', '#')[0].Contains('@')) return null;
        return u;
    }

    // On a partial response, Content-Digest covers the part, not the representation.
    public static string? RepresentationDigest(string value)
    {
        var parts = value.Split(',').Select(x => x.Trim()).Where(x => x.StartsWith("sha-256=", StringComparison.Ordinal)).ToArray();
        if (parts.Length != 1 || parts[0].Length != 54 ||
            !parts[0].StartsWith("sha-256=:", StringComparison.Ordinal) || !parts[0].EndsWith(':')) return null;
        Span<byte> bytes = stackalloc byte[32];
        return Convert.TryFromBase64String(parts[0][9..^1], bytes, out var n) && n == 32
            ? Convert.ToBase64String(bytes) : null;
    }

    public static async Task<Sample> Run(Uri input, Mode mode, CancellationToken cancel,
        Action<Sample>? update = null, bool allowRedirects = true)
    {
        if (Parse(input.OriginalString) == null) throw new ArgumentException("Invalid HTTP input.");
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancel);
        timeout.CancelAfter(TimeSpan.FromSeconds(mode.Seconds));
        var token = timeout.Token;
        var clock = Stopwatch.StartNew();
        long count = 0, previousBytes = 0;
        double last = 0, previousTime = 0;
        long? size = null;
        int? status = null;
        string range = "unknown";
        string? name = null, declared = null, computed = null;
        List<Point> trace = [];
        var timing = new ConnectionClock(clock);
        Sample Snapshot(string? problem) => new(input.IdnHost, count, clock.Elapsed.TotalSeconds, range,
            size, status, problem, timing.Value, trace.ToArray(), name, declared, computed);
        Sample Deadline() => Snapshot(cancel.IsCancellationRequested ? "cancelled" :
            count == 0 || clock.Elapsed.TotalSeconds - last > 2 ? "timeout" : null);

        try
        {
            Uri current = input;
            long cap = mode.MB * 1_000_000L;
            for (int hop = 0; hop <= 8; hop++)
            {
                timing = new ConnectionClock(clock);
                using var client = new HttpClient(timing.Handler()) { Timeout = Timeout.InfiniteTimeSpan };
                using var request = new HttpRequestMessage(HttpMethod.Get, current);
                request.Headers.Range = new RangeHeaderValue(0, cap - 1);
                request.Headers.AcceptEncoding.ParseAdd("identity");
                request.Headers.CacheControl = new CacheControlHeaderValue { NoStore = true };
                using var response = await client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, token);
                status = (int)response.StatusCode;
                if (status is 301 or 302 or 303 or 307 or 308)
                {
                    if (!allowRedirects || response.Headers.Location is not { } location ||
                        !Uri.TryCreate(current, location, out var next) || Parse(next.AbsoluteUri) == null ||
                        current.Scheme == "https" && next.Scheme == "http") return Snapshot("redirect");
                    current = next;
                    continue;
                }
                if (status is not (200 or 206)) return Snapshot(status switch
                {
                    401 or 407 => "auth", 403 => "forbidden", 410 => "expired", 429 => "limited", _ => "http"
                });
                var h = response.Content.Headers;
                if (h.ContentType?.MediaType?.ToLowerInvariant() is "text/html" or "application/xhtml+xml")
                    return Snapshot("html");
                if (h.ContentEncoding.Any(x => !x.Equals("identity", StringComparison.OrdinalIgnoreCase)))
                    return Snapshot("invalid");
                long? expected = h.ContentLength;
                if (status == 206)
                {
                    var span = h.ContentRange;
                    if (span == null || !span.Unit.Equals("bytes", StringComparison.OrdinalIgnoreCase) ||
                        span.From != 0 || span.To == null || span.To >= cap || span.Length <= span.To ||
                        expected != null && expected != span.To + 1) return Snapshot("invalid");
                    expected = span.To + 1;
                    size = span.Length;
                    range = "confirmed";
                }
                else { range = "ignored"; size = expected; }
                if (expected == 0) return Snapshot("empty");
                var suggested = h.ContentDisposition?.FileNameStar ?? h.ContentDisposition?.FileName ??
                    current.Segments.LastOrDefault();
                name = suggested?.Trim('"').Split('/', '\\').LastOrDefault();
                if (name?.Length > 180 || name?.IndexOfAny(['?', '#', '\r', '\n']) >= 0) name = null;

                if (response.Headers.TryGetValues("Repr-Digest", out var values))
                    declared = RepresentationDigest(string.Join(",", values));
                using var hash = size.HasValue && size == expected && size <= cap
                    ? IncrementalHash.CreateHash(HashAlgorithmName.SHA256) : null;
                using Stream stream = await response.Content.ReadAsStreamAsync(token);
                byte[] data = new byte[32768], prefix = new byte[512];
                using var ticker = new PeriodicTimer(TimeSpan.FromMilliseconds(200));
                var tick = ticker.WaitForNextTickAsync(token).AsTask();
                while (count < cap)
                {
                    token.ThrowIfCancellationRequested();
                    var read = stream.ReadAsync(data.AsMemory(0, (int)Math.Min(data.Length, cap - count)), token).AsTask();
                    while (await Task.WhenAny(tick, read) == tick)
                    {
                        if (!await tick) break;
                        var t = clock.Elapsed.TotalSeconds;
                        trace.Add(new(t, (count - previousBytes) * 8e-6 / Math.Max(.001, t - previousTime)));
                        previousTime = t;
                        previousBytes = count;
                        update?.Invoke(Snapshot(null));
                        tick = ticker.WaitForNextTickAsync(token).AsTask();
                    }
                    int n = await read;
                    if (n == 0) break;
                    long before = count;
                    hash?.AppendData(data, 0, n);
                    count += n;
                    last = clock.Elapsed.TotalSeconds;
                    if (before < prefix.Length)
                    {
                        Array.Copy(data, 0, prefix, before, Math.Min(n, prefix.Length - before));
                        var text = Encoding.UTF8.GetString(prefix, 0, (int)Math.Min(count, prefix.Length))
                            .TrimStart('\uFEFF', ' ', '\r', '\n', '\t').ToLowerInvariant();
                        if (text.StartsWith("<html") || text.StartsWith("<!doctype html") || text.StartsWith("<head>"))
                            return Snapshot("html");
                    }
                }
                if (count == 0) return Snapshot("empty");
                if (count < cap && expected.HasValue && count != expected) return Snapshot("incomplete");
                if (hash != null && count == size) computed = Convert.ToBase64String(hash.GetHashAndReset());
                if (trace.Count == 0) trace.Add(new(last, count * 8e-6 / Math.Max(last, .000001)));
                return Snapshot(null);
            }
            return Snapshot("redirect");
        }
        catch (OperationCanceledException) { return Deadline(); }
        catch (HttpRequestException ex) when (ex.HttpRequestError == HttpRequestError.SecureConnectionError)
        { return Snapshot("tls"); }
        catch (Exception ex) when (ex is HttpRequestException or IOException or SocketException or FormatException or ArgumentException)
        {
            return token.IsCancellationRequested ? Deadline() : Snapshot(count > 0 ? "incomplete" : "connection");
        }
    }
}

// One handler per hop. Time the final transport without reading or retaining request headers.
internal sealed class ConnectionClock(Stopwatch clock)
{
    private double? dns, connect, tls, firstByte;
    private double connected;
    private double Now => clock.Elapsed.TotalMilliseconds;
    public Timings Value => new(dns, connect, tls, firstByte);

    public SocketsHttpHandler Handler() => new()
    {
        AllowAutoRedirect = false, UseCookies = false, Credentials = null, MaxResponseDrainSize = 0,
        AutomaticDecompression = DecompressionMethods.None,
        ConnectCallback = async (ctx, ct) =>
        {
            var start = Now;
            var peer = ctx.DnsEndPoint;
            var addresses = await Dns.GetHostAddressesAsync(peer.Host, ct);
            dns = Now - start;
            var socket = new Socket(SocketType.Stream, ProtocolType.Tcp) { NoDelay = true };
            try
            {
                start = Now;
                await socket.ConnectAsync(addresses, peer.Port, ct);
                connected = Now;
                connect = connected - start;
                return new NetworkStream(socket, ownsSocket: true);
            }
            catch { socket.Dispose(); throw; }
        },
        PlaintextStreamFilter = (ctx, _) =>
        {
            if (ctx.InitialRequestMessage.RequestUri?.Scheme == "https") tls = Now - connected;
            double start = Now;
            return ValueTask.FromResult<Stream>(new FirstRead(ctx.PlaintextStream, () => firstByte ??= Now - start));
        }
    };

    private sealed class FirstRead(Stream inner, Action received) : Stream
    {
        public override bool CanRead => inner.CanRead;
        public override bool CanWrite => inner.CanWrite;
        public override bool CanSeek => false;
        public override long Position { get => throw new NotSupportedException(); set => throw new NotSupportedException(); }
        public override long Length => throw new NotSupportedException();
        public override long Seek(long offset, SeekOrigin origin) => throw new NotSupportedException();
        public override void SetLength(long value) => throw new NotSupportedException();
        public override void Flush() => inner.Flush();
        public override Task FlushAsync(CancellationToken ct) => inner.FlushAsync(ct);
        public override void Write(byte[] b, int offset, int n) => inner.Write(b, offset, n);
        public override ValueTask WriteAsync(ReadOnlyMemory<byte> b, CancellationToken ct = default) => inner.WriteAsync(b, ct);
        public override int Read(byte[] b, int offset, int n)
        {
            int length = inner.Read(b, offset, n);
            if (length > 0) received();
            return length;
        }
        public override async ValueTask<int> ReadAsync(Memory<byte> buffer, CancellationToken ct = default)
        {
            int n = await inner.ReadAsync(buffer, ct);
            if (n > 0) received();
            return n;
        }
        protected override void Dispose(bool disposing) { if (disposing) inner.Dispose(); base.Dispose(disposing); }
    }
}
