import SwiftUI
import UniformTypeIdentifiers

struct RunButton: View {
  @ObservedObject var m: Model
  var body: some View {
    Button {
      if m.busy { m.stop() } else { m.run() }
    } label: {
      Label(
        m.busy ? m.t("Stop", "إيقاف") : m.t("Start test", "ابدأ القياس"),
        systemImage: m.busy ? "stop.fill" : "play.fill"
      )
      .fontWeight(.semibold).frame(minWidth: 94)
    }.buttonStyle(.borderedProminent).tint(m.busy ? .red : ocean).controlSize(.large)
      .keyboardShortcut(.return, modifiers: .command)
      .disabled(!m.busy && m.lines.isEmpty)
  }
}

struct InputBox: View {
  @ObservedObject var m: Model
  var compact = false
  @State private var targeting = false
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Label(m.t("Download links", "روابط التنزيل"), systemImage: "link").font(.headline)
        if !m.lines.isEmpty {
          Text("\(m.lines.count)").font(.caption.bold()).foregroundStyle(ocean)
        }
        Spacer()
        if !m.text.isEmpty {
          Button(m.t("Clear", "مسح")) {
            m.text = ""
            m.notice = ""
          }.buttonStyle(.plain).foregroundStyle(.secondary).disabled(m.busy)
        }
        Button {
          m.paste()
        } label: {
          Label(m.t("Paste", "لصق"), systemImage: "doc.on.clipboard")
        }.disabled(m.busy)
      }
      ZStack(alignment: .topLeading) {
        if m.text.isEmpty {
          Text(
            m.t(
              "Paste or drop direct links, one per line",
              "الصق أو اسحب روابط مباشرة، رابط واحد في كل سطر")
          ).foregroundStyle(.secondary).padding(.horizontal, 9).padding(.top, 7)
        }
        TextEditor(text: $m.text).font(.system(size: 13, design: .monospaced))
          .scrollContentBackground(.hidden)
          .disableAutocorrection(true).environment(\.layoutDirection, .leftToRight)
          .padding(4).disabled(m.busy)
      }.frame(height: compact ? 60 : 64)
        .background(.secondary.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
        .overlay(
          RoundedRectangle(cornerRadius: 9).stroke(
            targeting ? ocean : .secondary.opacity(0.22), lineWidth: targeting ? 2 : 1)
        )
        .onDrop(of: [UTType.url, UTType.plainText], isTargeted: $targeting) { providers in
          guard !m.busy else { return false }
          for provider in providers {
            if provider.canLoadObject(ofClass: NSURL.self) {
              _ = provider.loadObject(ofClass: NSURL.self) { value, _ in
                if let url = value as? URL {
                  DispatchQueue.main.async { m.ingest(url.absoluteString) }
                }
              }
            } else {
              _ = provider.loadObject(ofClass: NSString.self) { value, _ in
                if let link = value as? String { DispatchQueue.main.async { m.ingest(link) } }
              }
            }
          }
          return true
        }
      HStack {
        Picker(m.t("Mode", "الوضع"), selection: $m.mode) {
          ForEach(Mode.allCases, id: \.self) { mode in Text(m.modeName(mode)).tag(mode) }
        }.labelsHidden().pickerStyle(.segmented).frame(maxWidth: compact ? 230 : 245).disabled(
          m.busy)
        if !compact {
          Picker(m.t("Trials", "المحاولات"), selection: $m.repeats) {
            ForEach([1, 3, 5], id: \.self) { n in Text("\(n)×").tag(n) }
          }.frame(width: 115).disabled(m.busy)
          Spacer()
          TextField(m.t("File MB (optional)", "حجم اختياري MB"), text: $m.fileMB).frame(width: 128)
            .disabled(m.busy).help(
              m.t(
                "Override the file size for all mirrors in decimal MB",
                "حجم يدوي لكل الروابط بالميجابايت"))
        }
        Spacer(minLength: 4)
        if !compact { RunButton(m: m) }
      }
      HStack {
        if m.busy && !m.calibrating {
          ProgressView().controlSize(.small)
          Text("\(m.step) / \(m.total)  ·  \(m.live?.host ?? "")").lineLimit(1)
        } else {
          Text(
            m.t(
              "≈ \(m.estimate) MB max  ·  \(m.mode.seconds)s per trial",
              "حد تقريبي \(m.estimate) MB  ·  \(m.mode.seconds) ث للمحاولة"))
        }
        Spacer()
        if compact {
          RunButton(m: m)
        } else {
          Text(m.t("Sequential", "بالتتابع")).foregroundStyle(.secondary)
        }
      }.font(.caption).foregroundStyle(.secondary)
      if !m.notice.isEmpty { Text(m.notice).foregroundStyle(.orange).font(.caption) }
    }
  }
}

struct ShareResults: View {
  @ObservedObject var m: Model
  let rows: [ResultRow]
  var body: some View {
    Menu {
      Button(m.t("Copy results", "نسخ النتائج")) { m.copy(rows) }
      Button(m.t("Export CSV…", "تصدير CSV…")) { m.export(rows, json: false) }
      Button(m.t("Export JSON…", "تصدير JSON…")) { m.export(rows, json: true) }
    } label: {
      Label(m.t("Share", "مشاركة"), systemImage: "square.and.arrow.up")
    }
    .fixedSize().disabled(rows.isEmpty)
  }
}
struct Rows: View {
  @ObservedObject var m: Model
  let rows: [ResultRow]
  var historical = false
  var recommended: UUID?
  @Binding var selection: UUID?
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 12) {
        Text("#").frame(width: 24)
        Text(m.t("Server", "السيرفر")).frame(maxWidth: .infinity, alignment: .leading)
        Text(m.t("Median", "الوسيط")).frame(width: 107, alignment: .trailing)
        Text(m.t("Rating", "التقييم")).frame(width: 102)
        Text(historical ? m.t("Tested", "التاريخ") : m.t("Full download", "زمن التنزيل")).frame(
          width: 115, alignment: .trailing)
        Color.clear.frame(width: 22, height: 1)
      }.eyebrow().padding(.horizontal, 8)
      ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
        HStack(spacing: 12) {
          Button {
            selection = row.id
          } label: {
            HStack(spacing: 12) {
              Text("\(index+1)").foregroundStyle(.secondary).frame(width: 24)
              HStack(spacing: 7) {
                if row.id == recommended {
                  Image(systemName: "crown.fill").foregroundStyle(.orange).help(
                    m.t("Fastest measured server", "أسرع سيرفر في القياس"))
                }
                Text(row.host).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                Text("· \(row.ordinal)").foregroundStyle(.secondary)
              }.frame(maxWidth: .infinity, alignment: .leading)
              Text(row.problem == nil ? rate(row.mbps) : "—").monospacedDigit().fontWeight(.medium)
                .frame(width: 107, alignment: .trailing)
              Group {
                if let grade = row.grade {
                  Text(m.gradeName(grade)).foregroundStyle(grade.color).padding(.horizontal, 9)
                    .padding(.vertical, 4).background(grade.color.opacity(0.12), in: Capsule())
                } else {
                  Label(m.t("Failed", "فشل"), systemImage: "exclamationmark.circle")
                    .foregroundStyle(.red)
                }
              }.font(.caption.weight(.semibold)).frame(width: 102)
              Text(historical ? row.date.formatted(date: .numeric, time: .shortened) : eta(row.eta))
                .font(.caption).lineLimit(1).minimumScaleFactor(0.7).frame(
                  width: 115, alignment: .trailing)
            }.contentShape(Rectangle())
          }.buttonStyle(.plain)
          Button {
            m.toggleStar(row.host)
          } label: {
            Image(systemName: m.favorites.contains(row.host) ? "star.fill" : "star")
              .foregroundStyle(m.favorites.contains(row.host) ? Color.orange : .secondary).frame(
                width: 22)
          }.buttonStyle(.plain).help(m.t("Favorite domain", "تفضيل النطاق")).disabled(m.privacy)
        }.padding(.horizontal, 8).frame(height: 37)
          .background(
            row.id == selection ? ocean.opacity(0.12) : Color.clear,
            in: RoundedRectangle(cornerRadius: 8))
      }
    }
  }
}

struct Detail: View {
  @ObservedObject var m: Model
  let row: ResultRow
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Divider()
      if let p = row.problem {
        Label(
          m.problemLabel(p) + (row.status.map { " · HTTP \($0)" } ?? ""),
          systemImage: "exclamationmark.triangle"
        ).foregroundStyle(.red)
      } else {
        let source = row.measuredReference ? m.t("measured", "المقاس") : m.t("manual", "اليدوي")
        Text(
          m.t(
            "\(decimal(row.percent))% of the \(source) \(rate(row.reference)) reference · \(row.successes) of \(row.attempts) trials succeeded",
            "\(decimal(row.percent))% من المرجع \(source) \(rate(row.reference)) · نجحت \(row.successes) من \(row.attempts) محاولات"
          )
        ).font(.callout)
        if row.possibleCap {
          Label(
            m.t(
              "Possible rate cap. Routing or congestion can also limit speed.",
              "قد يوجد حد للسرعة، وقد يكون السبب ازدحام الشبكة أو مسار الاتصال."),
            systemImage: "info.circle"
          ).foregroundStyle(.orange)
        }
        if row.elapsed < 0.5 {
          Text(m.t("Short sample. Results may vary.", "العينة قصيرة وقد تختلف النتائج."))
            .foregroundStyle(.secondary)
        }
      }
      let timing = row.timings
      HStack {
        item("DNS", ms(timing.dns))
        item("TCP / QUIC", ms(timing.connect))
        item("TLS", ms(timing.tls))
        item("TTFB", ms(timing.firstByte))
        item(
          "Range",
          row.range == .confirmed
            ? m.t("Supported", "مدعوم") : row.range == .ignored ? m.t("Ignored", "تم تجاهله") : "—")
        item(m.t("Received", "المستلم"), mb(row.bytes))
      }
      if let filename = m.readings[row.id]?.filename {
        Label(
          filename + "  ·  " + (row.size.map(mb) ?? m.t("Unknown size", "حجم غير معروف")),
          systemImage: "doc"
        ).lineLimit(1).truncationMode(.middle).font(.caption).foregroundStyle(.secondary)
      }
    }.font(.callout)
  }
  private func item(_ label: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(label).eyebrow()
      Text(value).font(.callout.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}
struct Dashboard: View {
  @ObservedObject var m: Model
  var body: some View {
    VStack(spacing: 14) {
      InputBox(m: m).panel()
      Hero(m: m)
      VStack(alignment: .leading, spacing: 13) {
        HStack {
          Text(m.t("Server results", "نتائج السيرفرات")).font(.headline)
          if let best = m.winner, !m.busy {
            Label(
              m.t("Recommended #\(best.ordinal)", "الموصى به رقم \(best.ordinal)"),
              systemImage: "crown.fill"
            )
            .font(.caption.bold()).foregroundStyle(ocean)
          }
          Spacer()
          ShareResults(m: m, rows: m.ranked)
        }
        if m.results.isEmpty {
          Label(
            m.busy
              ? m.t("Waiting for the first sample…", "في انتظار أول عينة…")
              : m.t(
                "Test mirrors of the same file to compare them here.",
                "قارن روابط مختلفة لنفس الملف لعرض النتائج هنا."), systemImage: "rectangle.stack"
          )
          .foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 45)
        } else {
          Rows(m: m, rows: m.ranked, recommended: m.winner?.id, selection: $m.selected)
          if let row = m.active { Detail(m: m, row: row) }
        }
      }.panel()
    }
  }
}
