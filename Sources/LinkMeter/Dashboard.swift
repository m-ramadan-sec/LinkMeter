import SwiftUI
import UniformTypeIdentifiers

struct RunButton: View {
  @ObservedObject var m: Model
  @State private var chooseSpeed = false
  var body: some View {
    Button {
      if m.busy { m.stop() } else if m.automatic == nil { chooseSpeed = true } else { m.run() }
    } label: {
      Label(
        m.busy
          ? m.t("Stop", "إيقاف")
          : (m.lines.count > 1 ? m.t("Compare", "قارن الروابط") : m.t("Start test", "ابدأ القياس")),
        systemImage: m.busy ? "stop.fill" : "play.fill"
      )
      .fontWeight(.semibold).frame(minWidth: 94)
    }.buttonStyle(.borderedProminent).tint(m.busy ? .red : ocean).controlSize(.large)
      .keyboardShortcut(.return, modifiers: .command)
      .disabled(!m.busy && m.lines.isEmpty)
      .alert(
        m.t("Estimate connection speed automatically?", "قياس سرعة الشبكة تلقائيًا؟"),
        isPresented: $chooseSpeed
      ) {
        Button(m.t("Use automatic speed", "قياس تلقائي")) {
          m.setAutomatic(true)
          m.run()
        }
        Button(m.t("Use manual", "استخدام اليدوي")) {
          m.setAutomatic(false)
          m.run()
        }
        Button(m.t("Cancel", "إلغاء"), role: .cancel) {}
      } message: {
        Text(m.autoMessage)
      }
  }
}

struct InputBox: View {
  @ObservedObject var m: Model
  var compact = false
  @State private var targeting = false
  @State private var more = false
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
            m.clearSession()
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
              "Paste a direct link or drop several links to the same file, one per line",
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
      HStack(spacing: 10) {
        if m.busy {
          ProgressView().controlSize(.small)
          Text(m.calibrating ? m.t("Connection…", "قياس الشبكة…") : "\(m.step) / \(m.total)")
            .monospacedDigit()
        } else {
          Button {
            more.toggle()
          } label: {
            Label(m.t("Options", "الخيارات"), systemImage: "slider.horizontal.3")
          }.buttonStyle(.borderless).foregroundStyle(.primary)
          if !compact {
            Text(m.modeName(m.mode) + " · \(m.repeats)×").foregroundStyle(.secondary)
          }
        }
        Spacer()
        if !m.busy {
          Text("≈ \(m.estimate) MB · \(m.mode.seconds)s").font(.caption).foregroundStyle(.secondary)
            .environment(\.layoutDirection, .leftToRight)
        }
        RunButton(m: m)
      }
      if more {
        VStack(alignment: .leading, spacing: 10) {
          HStack {
            Picker(m.t("Mode", "الوضع"), selection: $m.mode) {
              ForEach(Mode.allCases, id: \.self) { mode in Text(m.modeName(mode)).tag(mode) }
            }.labelsHidden().pickerStyle(.segmented).frame(maxWidth: 225)
            Picker(m.t("Trials", "المحاولات"), selection: $m.repeats) {
              ForEach([1, 3, 5], id: \.self) { n in Text("\(n)×").tag(n) }
            }.labelsHidden().frame(width: 72)
          }
          HStack {
            Text(m.t("File size", "حجم الملف"))
            TextField(m.t("Auto", "تلقائي"), text: $m.fileMB).frame(width: 90)
            Picker(m.t("Unit", "الوحدة"), selection: $m.useGB) {
              Text("GB").tag(true)
              Text("MB").tag(false)
            }
            .labelsHidden().pickerStyle(.segmented).frame(width: 94)
          }
        }.disabled(m.busy)
      }
      if !more && !m.fileMB.isEmpty {
        Text(m.t("File size", "حجم الملف") + " · " + m.fileMB + (m.useGB ? " GB" : " MB")).font(
          .caption)
      }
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
        Text(m.t("Speed", "السرعة")).frame(width: 107, alignment: .trailing)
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

struct Welcome: View {
  @ObservedObject var m: Model
  var body: some View {
    ZStack(alignment: .leading) {
      Canvas { context, size in
        for i in 0..<24 {
          let h = CGFloat(i)
          var path = Path()
          path.move(to: CGPoint(x: 0, y: 140 + h))
          path.addCurve(
            to: CGPoint(x: size.width, y: 24 + 4 * h),
            control1: CGPoint(x: size.width * 0.62, y: 150 - h * 0.4),
            control2: CGPoint(x: size.width * 0.73, y: -44 + 9 * h))
          context.stroke(
            path,
            with: .linearGradient(
              Gradient(colors: [aqua.opacity(0), aqua.opacity(0.08), aqua.opacity(0.65)]),
              startPoint: CGPoint(x: size.width * 0.4, y: 0), endPoint: CGPoint(x: size.width, y: 0)
            ), lineWidth: 1)
        }
      }.environment(\.layoutDirection, .leftToRight).scaleEffect(x: m.arabic ? -1 : 1, y: 1)
      VStack(alignment: .leading, spacing: 10) {
        Label(m.t("DIRECT DOWNLOADS", "تنزيل مباشر"), systemImage: "arrow.down.to.line")
          .font(.caption.bold()).foregroundStyle(aqua)
        Text(m.t("Find your fastest link", "اعرف أسرع رابط")).font(
          .system(size: 32, weight: .bold, design: .rounded))
        Text(
          m.t(
            "Test a single file or compare mirrors before downloading.",
            "اختبر رابطًا أو قارن بين مصادر الملف نفسه قبل التنزيل.")
        )
        .foregroundStyle(.white.opacity(0.8))
      }.padding(28).foregroundStyle(.white)
    }.frame(height: 166)
      .background(
        LinearGradient(
          colors: [ink, Color(red: 0.045, green: 0.22, blue: 0.31)], startPoint: .leading,
          endPoint: .trailing)
      )
      .clipShape(RoundedRectangle(cornerRadius: 20))
  }
}

struct Dashboard: View {
  @ObservedObject var m: Model
  var body: some View {
    VStack(spacing: 14) {
      if !m.busy && m.results.isEmpty { Welcome(m: m) }
      InputBox(m: m).panel(20)
      if let best = m.winner, !m.busy {
        HStack(spacing: 15) {
          Image(systemName: "crown.fill").font(.title2).foregroundStyle(.orange)
          VStack(alignment: .leading, spacing: 4) {
            Text(
              (m.lines.count > 1 ? m.t("Fastest", "الأسرع") : m.t("Result", "النتيجة"))
                + " · #\(best.ordinal)  " + best.host
            )
            .font(.headline).lineLimit(1).truncationMode(.middle)
            Text(
              rate(best.mbps)
                + (best.eta.map { "  ·  " + m.t("Estimated time ", "الوقت المتوقع ") + eta($0) }
                  ?? "")
            )
            .font(.callout).foregroundStyle(.secondary)
          }
          Spacer()
          Button {
            m.copyWinner()
          } label: {
            Label(m.t("Copy link", "نسخ الرابط"), systemImage: "doc.on.doc")
          }
          .help(
            m.t("Copies the full URL, including any signature", "ينسخ الرابط كاملًا بما فيه التوقيع")
          )
        }.panel()
      }
      if m.calibrating {
        HStack {
          Text(m.t("Measuring connection speed", "قياس سرعة الشبكة")).font(.headline)
          Spacer()
          Text(rate(m.live?.average ?? 0) + " · " + mb(m.live?.bytes ?? 0)).monospacedDigit()
        }.panel()
      } else if m.busy || m.winner != nil {
        Hero(m: m)
      }
      if !m.results.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          HStack {
            Text(m.t("Results", "النتائج")).font(.headline)
            Spacer()
            ShareResults(m: m, rows: m.ranked)
          }
          Rows(m: m, rows: m.ranked, recommended: m.winner?.id, selection: $m.selected)
          if let row = m.active {
            if row.problem != nil {
              Detail(m: m, row: row)
            } else {
              DisclosureGroup(m.t("Network details", "تفاصيل الشبكة")) { Detail(m: m, row: row) }
            }
          }
        }.panel()
      } else if !m.busy {
        Label(
          m.t(
            "Only a sample is requested. Small files may finish.",
            "نطلب عيّنة فقط، وقد يكتمل تنزيل الملفات الصغيرة."), systemImage: "info.circle"
        )
        .font(.callout).foregroundStyle(.secondary)
      }
    }
  }
}
