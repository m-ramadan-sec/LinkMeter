import SwiftUI

struct HistoryView: View {
  @ObservedObject var m: Model
  let compare: Bool
  @State private var selection: UUID?
  @State private var confirm = false
  var body: some View {
    let filtered = m.history.filter { !m.favoriteFilter || m.favorites.contains($0.host) }
    let rows = compare ? ResultRow.ranked(filtered) : filtered
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Toggle(m.t("Favorites only", "المفضلة فقط"), isOn: $m.favoriteFilter).toggleStyle(.checkbox)
        Spacer()
        if !compare {
          Button(m.t("Clear history", "مسح السجل"), role: .destructive) { confirm = true }.disabled(
            m.history.isEmpty
          )
          .alert(
            m.t("Delete all saved results?", "حذف كل النتائج المحفوظة؟"), isPresented: $confirm
          ) {
            Button(m.t("Delete", "حذف"), role: .destructive) { m.clearHistory() }
            Button(m.t("Cancel", "إلغاء"), role: .cancel) {}
          }
        }
        ShareResults(m: m, rows: rows)
      }
      if rows.isEmpty {
        VStack(spacing: 14) {
          Image(systemName: compare ? "chart.bar" : "clock").font(.largeTitle).foregroundStyle(
            m.accent.color)
          Text(m.t("No saved measurements here", "لا توجد قياسات محفوظة هنا")).font(.headline)
          Text(m.t("Private tests stay out of history.", "لا تُحفظ الاختبارات الخاصة في السجل."))
            .foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, minHeight: 220).panel()
      } else {
        if compare {
          let successes = rows.filter { $0.problem == nil }
          VStack(alignment: .leading, spacing: 13) {
            Text(m.t("Fastest saved trials", "أسرع القياسات المحفوظة")).font(.headline)
            Text(
              m.t(
                "Raw speeds across sessions. Reference speeds and network conditions can differ.",
                "مقارنة السرعات عبر الجلسات. قد تختلف السرعة المرجعية وظروف الاتصال.")
            ).font(.callout).foregroundStyle(.secondary)
            ForEach(successes.prefix(6)) { r in
              Button {
                selection = r.id
              } label: {
                HStack {
                  Text(r.host + " · \(r.ordinal)").lineLimit(1).frame(
                    width: 170, alignment: .leading)
                  GeometryReader { g in
                    Capsule().fill(.secondary.opacity(0.1)).overlay(alignment: .leading) {
                      Capsule().fill(m.accent.color).frame(
                        width: g.size.width * r.mbps / (successes.first?.mbps ?? 1))
                    }
                  }.frame(height: 10)
                  Text(rate(r.mbps)).monospacedDigit().frame(width: 110, alignment: .trailing)
                }
              }.buttonStyle(.plain)
            }
          }.panel()
        }
        VStack(spacing: 14) {
          if let r = rows.first(where: { $0.id == selection }) ?? rows.first {
            HStack {
              Text(r.host + " · \(r.ordinal)").font(.headline)
              Spacer()
              Text(r.date.formatted()).foregroundStyle(.secondary)
            }
            Detail(m: m, row: r)
          }
          Divider()
          Rows(m: m, rows: rows, historical: true, selection: $selection)
        }.panel()
      }
    }
  }
}

struct Preferences: View {
  @ObservedObject var m: Model
  @State private var confirm = false
  @State private var confirmAuto = false
  @State private var confirmFast = false
  @Environment(\.openURL) private var openURL
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 12) {
        Label(m.t("Connection reference", "سرعة الاتصال المرجعية"), systemImage: "speedometer")
          .font(.headline)
        Text(
          m.t(
            "Measure a separate large file from a fast endpoint you trust. This estimates this Mac’s throughput to that host, not your guaranteed line speed. No link is sent to a speed-test provider.",
            "اختر ملفًا كبيرًا من مصدر سريع تثق به. القياس يقدّر سرعة جهازك لهذا المصدر فقط ولا يضمن سرعة الخط. لا نرسل روابطك لأي خدمة قياس."
          )
        ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        HStack {
          Text(m.t("Current reference", "المرجع الحالي"))
          Spacer()
          Text(m.needsSample ? m.t("Next test", "الاختبار التالي") : m.reference.map(rate) ?? "—")
            .font(.title2.bold()).foregroundStyle(m.accent.color)
          Text(m.sourceLabel).foregroundStyle(
            .secondary)
        }
        Button(m.t("Automatic speed…", "قياس تلقائي…")) { confirmAuto = true }
          .disabled(m.busy)
          .alert(
            m.t("Enable automatic speed?", "تفعيل القياس التلقائي؟"), isPresented: $confirmAuto
          ) {
            Button(m.t("Enable", "تفعيل")) { m.setAutomatic(true) }
            Button(m.t("Cancel", "إلغاء"), role: .cancel) {}
          } message: {
            Text(m.autoMessage)
          }
        if let r = m.measured {
          Text(r.host + " · " + mb(r.bytes) + " · " + decimal(r.elapsed) + " s").font(.caption)
        }
        HStack {
          TextField(m.t("Direct reference URL", "رابط ملف مرجعي مباشر"), text: $m.referenceInput)
            .disableAutocorrection(true)
            .environment(\.layoutDirection, .leftToRight).disabled(m.busy)
          if m.calibrating {
            Button(m.t("Stop", "إيقاف")) { m.stop() }
          } else {
            Button(m.t("Measure reference…", "قياس المرجع…")) { confirm = true }.disabled(
              m.busy || m.referenceInput.isEmpty
            )
            .alert(
              m.t("Use data for a separate test?", "استخدام البيانات لقياس منفصل؟"),
              isPresented: $confirm
            ) {
              Button(m.t("Measure", "قياس")) { m.run(referenceTest: true) }
              Button(m.t("Cancel", "إلغاء"), role: .cancel) {}
            } message: {
              Text(
                m.t(
                  "One request to the chosen source and its redirects. Up to about 15 MB or 15 seconds, plus network overhead. This updates the reference for this session.",
                  "طلب واحد للمصدر الذي اخترته وتحويلاته. نحو 15 ميجابايت أو 15 ثانية كحد أقصى، بخلاف حمل الشبكة. يتغير المرجع لهذه الجلسة فقط."
                ))
            }
          }
        }
        if m.calibrating {
          ProgressView(value: min(1, Double(m.live?.bytes ?? 0) / 15e6))
          Text(rate(m.live?.average ?? 0) + " · " + mb(m.live?.bytes ?? 0))
        }
        if !m.referenceNotice.isEmpty { Text(m.referenceNotice).foregroundStyle(.secondary) }
        Divider()
        HStack {
          Text(m.t("Manual connection speed", "سرعة الاتصال اليدوية"))
          TextField("30", text: $m.manual).frame(width: 90).disabled(m.busy)
          Text("Mbps")
          Spacer()
          Button(m.t("Use manual", "استخدام اليدوي")) {
            m.setAutomatic(false)
          }.disabled(m.busy)
        }
        HStack {
          Button(m.t("Compare on FAST.com ↗", "مقارنة عبر FAST.com ↗")) { confirmFast = true }
            .disabled(m.busy)
            .alert(
              m.t("Open Netflix’s FAST.com?", "فتح FAST.com من Netflix؟"), isPresented: $confirmFast
            ) {
              Button(m.t("Open in browser", "فتح في المتصفح")) {
                openURL(URL(string: "https://fast.com/")!) { accepted in
                  if !accepted {
                    DispatchQueue.main.async {
                      m.referenceNotice = m.t("Could not open FAST.com.", "تعذر فتح FAST.com.")
                    }
                  }
                }
              }
              Button(m.t("Cancel", "إلغاء"), role: .cancel) {}
            } message: {
              Text(
                m.t(
                  "FAST.com starts a separate test immediately and can use significant data. Netflix sees your IP. LinkMeter sends no links and cannot read the result. Wait until it finishes before testing here.",
                  "يبدأ FAST.com اختبارًا منفصلًا فورًا وقد يستهلك بيانات كثيرة. يظهر عنوان IP لخدمة Netflix. لا يرسل التطبيق روابطك ولا يقرأ النتيجة. انتظر انتهاء الاختبار قبل القياس هنا."
                ))
            }
          Text(
            m.t(
              "Enter the result above to use it manually.", "أدخل النتيجة بالأعلى لاستخدامها يدويًا."
            )
          ).font(.caption).foregroundStyle(.secondary)
        }
        if !m.needsSample && m.reference == nil {
          Text(m.t("Enter 0.01–1,000,000 Mbps.", "أدخل سرعة بين 0.01 و1,000,000 Mbps."))
            .foregroundStyle(.orange)
        }
      }.panel()
      VStack(alignment: .leading, spacing: 16) {
        Picker(m.t("Language", "اللغة"), selection: $m.arabic) {
          Text("English").tag(false)
          Text("العربية").tag(true)
        }.frame(width: 250)
        HStack(spacing: 10) {
          Picker(m.t("Accent color", "لون الواجهة"), selection: $m.accent) {
            ForEach(Accent.allCases, id: \.self) { option in
              Text(m.t(option.rawValue.capitalized, option.arabicName)).tag(option)
            }
          }.frame(width: 250)
          Circle().fill(m.accent.color).frame(width: 14, height: 14).accessibilityHidden(true)
        }
        Picker(m.t("On launch", "عند التشغيل"), selection: $m.launch) {
          Text(m.t("Menu bar only", "شريط القوائم فقط")).tag(Model.Launch.menu)
          Text(m.t("Window and menu bar", "النافذة وشريط القوائم")).tag(Model.Launch.both)
          Text(m.t("Window only", "النافذة فقط")).tag(Model.Launch.window)
        }.frame(width: 330)
        if m.launch == .menu {
          Text(
            m.t(
              "Close the dashboard to hide the Dock icon. Future launches start with only the menu bar icon. Choose Open app there to return, or Quit to exit completely.",
              "أغلق النافذة لإخفاء أيقونة Dock. عند التشغيل التالي ستظهر أيقونة شريط القوائم فقط. اختر فتح التطبيق للعودة، أو إنهاء لإغلاقه بالكامل."
            )
          )
          .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        Toggle(m.t("Private mode", "الوضع الخاص"), isOn: $m.privacy).toggleStyle(.switch)
        Text(
          m.t(
            "History stores the latest 300 domain names and measurements on this Mac. Private mode prevents new history and favorite entries. Exports include domains, never paths or queries.",
            "يحفظ السجل آخر 300 قياس وأسماء النطاقات محليًا. الوضع الخاص يمنع الإضافة للسجل والمفضلة. يتضمن التصدير أسماء النطاقات دون بقية الرابط."
          )
        ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        if !m.favorites.isEmpty {
          Text(m.t("Favorite domains", "النطاقات المفضلة")).font(.headline)
          ForEach(m.favorites.sorted(), id: \.self) { host in
            HStack {
              Text(host)
              Spacer()
              Button(m.t("Remove", "إزالة")) { m.toggleStar(host) }
            }
          }
        }
      }.panel()
    }
  }
}

struct About: View {
  @ObservedObject var m: Model
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 88, height: 88)
        VStack(alignment: .leading) {
          Text("LinkMeter").font(.largeTitle.bold())
          Text("1.5.1  ·  Mohamed Ramadan  ·  MIT").foregroundStyle(.secondary)
        }
      }
      Text(m.t("How to read a test", "كيف تقرأ القياس")).font(.title2.bold())
      Text(
        m.t(
          "Compare mirrors of the same file. The crown marks the highest successful median speed. Your connection reference is separate. Results above 100% mean the reference was lower than this transfer.",
          "قارن روابط لنفس الملف. يحدد التاج أعلى وسيط للسرعة الناجحة. المرجع مستقل، وتجاوز 100٪ يعني أن القياس أسرع من المرجع."
        ))
      Text(
        m.t(
          "Quick samples 4 MB or 5 s. Normal samples 15 MB or 15 s. Accurate samples 40 MB or 30 s. The first limit wins. A small file may finish. A network buffer can arrive after the limit.",
          "السريع 4 ميجابايت أو 5 ثوانٍ، العادي 15 أو 15، الدقيق 40 أو 30. يتوقف القياس عند أول حد. قد يكتمل ملف صغير أو تصل دفعة إضافية."
        ))
      Text(m.t("Ratings by share of the reference", "التقييم حسب النسبة من المرجع")).font(.headline)
      ForEach([90, 70, 40, 15, 0], id: \.self) { n in
        let g = Grade(percent: Double(n))
        HStack {
          Circle().fill(g.color(accent: m.accent.color)).frame(width: 10, height: 10)
          Text(m.gradeName(g))
          Spacer()
          Text(n > 0 ? "≥ \(n)%" : "< 15%")
        }
      }
      Text(
        m.t(
          "Stability describes variation between speed samples. A steady low rate may indicate a cap, but it cannot identify the cause. Use only links you have permission to test.",
          "الاستقرار يصف تغير السرعة بين العينات. قد تشير السرعة الثابتة المنخفضة لحد أقصى دون إثبات السبب. اختبر فقط الروابط المصرح لك بها."
        ))
      Link("GitHub  ↗", destination: URL(string: "https://github.com/m-ramadan-sec/LinkMeter")!)
    }.fixedSize(horizontal: false, vertical: true).panel(24)
  }
}
