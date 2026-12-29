import Charts
import SwiftUI

let aqua = Color(red: 0.19, green: 0.87, blue: 0.78)
let ocean = Color(red: 0.02, green: 0.49, blue: 0.52)
let ink = Color(red: 0.04, green: 0.105, blue: 0.193)

func decimal(_ value: Double, _ digits: Int = 1) -> String {
  String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), value)
}
func mb(_ bytes: Int64) -> String { decimal(Double(bytes) / 1e6, 2) + " MB" }
func rate(_ n: Double) -> String { decimal(n, 2) + " Mbps" }
func eta(_ seconds: Double?) -> String {
  guard let seconds, seconds.isFinite, seconds >= 0, seconds < 1e12 else { return "—" }
  let s = Int(seconds.rounded(.up))
  if s >= 86400 { return decimal(seconds / 86400, 1) + " d" }
  if s >= 3600 { return "\(s/3600) h \(s/60%60) m" }
  return s >= 60 ? "\(s/60) m \(s%60) s" : "\(s) s"
}
func ms(_ n: Double?) -> String { n.map { decimal($0, 1) + " ms" } ?? "—" }
extension Grade {
  var color: Color {
    switch self {
    case .excellent: return .green
    case .good: return .teal
    case .average: return .orange
    case .slow: return .orange
    case .verySlow: return .red
    }
  }
}
extension View {
  func panel(_ padding: CGFloat = 16) -> some View {
    self.padding(padding).background(.background, in: RoundedRectangle(cornerRadius: 16))
      .overlay(RoundedRectangle(cornerRadius: 16).stroke(.primary.opacity(0.08)))
  }
  func eyebrow() -> some View {
    self.font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
  }
}
struct SpeedGraph: View {
  let points: [Point]
  let reference: Double
  @State private var hover: Point?
  private var top: Double { max(reference * 1.18, (points.map(\.mbps).max() ?? 0) * 1.17, 1) }
  var body: some View {
    Chart {
      RuleMark(y: .value("Mbps", reference)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 5]))
        .foregroundStyle(.white.opacity(0.42))
      ForEach(points.indices, id: \.self) { i in
        let p = points[i]
        AreaMark(x: .value("s", p.time), y: .value("Mbps", p.mbps))
          .interpolationMethod(.monotone)
          .foregroundStyle(
            LinearGradient(
              colors: [aqua.opacity(0.45), aqua.opacity(0.01)], startPoint: .top, endPoint: .bottom)
          )
        LineMark(x: .value("s", p.time), y: .value("Mbps", p.mbps))
          .interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
          .foregroundStyle(aqua)
      }
      if let point = hover ?? points.last {
        PointMark(x: .value("s", point.time), y: .value("Mbps", point.mbps)).symbolSize(50)
          .foregroundStyle(.white)
      }
      if let hover {
        RuleMark(x: .value("s", hover.time)).foregroundStyle(.white.opacity(0.35))
      }
    }
    .chartXScale(domain: 0...max(points.last?.time ?? 15, 1))
    .chartYScale(domain: 0...top)
    .chartYAxis {
      AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
        AxisGridLine().foregroundStyle(.white.opacity(0.09))
        AxisValueLabel().foregroundStyle(.white.opacity(0.7))
      }
    }
    .chartXAxis {
      AxisMarks(values: .automatic(desiredCount: 5)) { value in
        AxisGridLine().foregroundStyle(.white.opacity(0.07))
        AxisValueLabel {
          if let s = value.as(Double.self) {
            Text(decimal(s, s < 1 ? 1 : 0) + "s").foregroundStyle(.white.opacity(0.7))
          }
        }
      }
    }
    .chartOverlay { proxy in
      GeometryReader { geo in
        Rectangle().fill(.clear).contentShape(Rectangle())
          .onContinuousHover { phase in
            switch phase {
            case .active(let point):
              let x = point.x - geo[proxy.plotAreaFrame].origin.x
              if let seconds: Double = proxy.value(atX: x) {
                hover = points.min(by: { abs($0.time - seconds) < abs($1.time - seconds) })
              }
            case .ended: hover = nil
            }
          }
      }
    }
    .overlay(alignment: .topLeading) {
      if let hover {
        Text("\(decimal(hover.time,2)) s   \(rate(hover.mbps))").font(.caption.monospacedDigit())
          .padding(6)
          .background(ink, in: Capsule()).allowsHitTesting(false)
      }
    }
    .environment(\.layoutDirection, .leftToRight)
  }
}

struct Hero: View {
  @ObservedObject var m: Model
  var body: some View {
    let row = m.active
    let active = m.busy && !m.calibrating
    let sample = active ? m.live : row.flatMap { m.readings[$0.id] }
    let speed = active ? sample?.points.last?.mbps ?? 0 : row?.mbps ?? 0
    let reference = (active ? m.reference : row?.reference ?? m.reference) ?? 30
    let peak = active ? sample?.peak : row?.peak
    let stability = active ? sample?.stability : row?.stability
    let usage = active ? sample?.bytes ?? 0 : row?.bytes ?? 0
    VStack(spacing: 16) {
      HStack(spacing: 26) {
        VStack(alignment: .leading, spacing: 8) {
          HStack(spacing: 7) {
            Circle().fill(aqua).frame(width: 7, height: 7)
            Text(active ? m.t("LIVE SPEED", "السرعة الآن") : m.t("DOWNLOAD SPEED", "سرعة التنزيل"))
              .font(.system(size: 11, weight: .bold)).tracking(m.arabic ? 0 : 1.1)
          }.foregroundStyle(aqua)
          HStack(alignment: .lastTextBaseline, spacing: 7) {
            Text(decimal(speed, 2)).font(.system(size: 55, weight: .semibold, design: .rounded))
              .monospacedDigit().lineLimit(1).minimumScaleFactor(0.48)
            Text("Mbps").font(.title3.weight(.medium)).foregroundStyle(.white.opacity(0.8))
          }.environment(\.layoutDirection, .leftToRight)
          Text("\(decimal(speed/8,2)) MB/s    ·    \(decimal(speed*125,0)) KB/s").font(
            .system(size: 13, weight: .medium, design: .rounded)
          ).foregroundStyle(.white.opacity(0.78))
          HStack(spacing: 6) {
            Image(systemName: "arrow.down.to.line.compact")
            Text(sample?.host ?? m.t("Ready to measure", "جاهز للقياس")).lineLimit(1)
              .truncationMode(.middle)
          }.font(.caption).foregroundStyle(.white.opacity(0.72))
        }.frame(width: 235, alignment: .leading)
        VStack(alignment: .leading, spacing: 9) {
          HStack {
            Text(m.t("Throughput", "معدل النقل")).fontWeight(.medium)
            Spacer()
            Text("┄  \(m.t("Reference","المرجع"))  \(rate(reference))").font(.caption)
              .foregroundStyle(.white.opacity(0.78))
          }
          SpeedGraph(points: sample?.points ?? [], reference: reference).id(sample?.host ?? "idle")
            .frame(height: 110)
            .overlay {
              if sample == nil {
                Text(m.t("Start a test to see the live trace", "ابدأ القياس لعرض الرسم المباشر"))
                  .font(.callout).foregroundStyle(.white.opacity(0.6))
              }
            }
        }
      }
      Divider().overlay(.white.opacity(0.12))
      HStack(spacing: 12) {
        metric(
          m.t("Utilization", "الاستفادة"), speed > 0 ? decimal(speed / reference * 100) + "%" : "—",
          "chart.pie")
        metric(m.t("Peak", "الذروة"), peak.map(rate) ?? "—", "arrow.up.right")
        metric(
          m.t("Stability", "الاستقرار"), stability.map { decimal($0, 0) + "%" } ?? "—",
          "waveform.path.ecg")
        metric(m.t("Data received", "حجم البيانات"), mb(usage), "arrow.down.circle")
      }
    }
    .padding(.horizontal, 24).padding(.vertical, 20)
    .foregroundStyle(.white)
    .background(
      LinearGradient(
        colors: [ink, Color(red: 0.055, green: 0.207, blue: 0.29)], startPoint: .bottomLeading,
        endPoint: .topTrailing), in: RoundedRectangle(cornerRadius: 20))
  }
  private func metric(_ label: String, _ value: String, _ icon: String) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Label(label, systemImage: icon).font(.caption).foregroundStyle(.white.opacity(0.75))
      Text(value).font(.system(size: 17, weight: .semibold, design: .rounded)).monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.7)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
