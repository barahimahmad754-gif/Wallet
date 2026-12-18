import UIKit
import SwiftUI
import ReplayKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        _ = MirrorStore.shared   // يبدأ الاستقبال مبكراً
        return true
    }
}

final class PhoneSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UIHostingController(rootView: PhoneView())
        window.makeKeyAndVisible()
        self.window = window
    }
}

struct PhoneView: View {
    @ObservedObject private var store = MirrorStore.shared

    private var accent: Color { Color(store.accent) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 14) {
                        HStack(spacing: 8) {
                            Circle().fill(store.connected ? Color.green : Color.gray).frame(width: 10, height: 10)
                            Text(store.connected ? "البث شغّال على السيارة" : "البث متوقف")
                                .font(.subheadline.weight(.semibold))
                        }
                        BroadcastButton(accent: store.accent)
                            .frame(width: 84, height: 84)
                            .background(Circle().fill(accent.opacity(0.15)))
                        Text("اضغط الزر واختر «مرآتي» ثم «ابدأ البث»")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }

                Section("الجودة") {
                    Picker("الجودة", selection: $store.quality) {
                        ForEach(Quality.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(qualityNote).font(.footnote).foregroundStyle(.secondary)
                }

                Section("شاشة السيارة") {
                    Toggle("ملء الشاشة بالكامل", isOn: $store.fillScreen)
                    Toggle("إظهار أزرار التحكم", isOn: $store.showControls)
                    Toggle("إيقاف مؤقت", isOn: $store.paused)
                }

                Section("اللون") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6)) {
                        ForEach(MirrorStore.accents.indices, id: \.self) { i in
                            Circle()
                                .fill(Color(MirrorStore.accents[i].color))
                                .frame(width: 34, height: 34)
                                .overlay(Circle().stroke(Color.primary, lineWidth: store.accentIndex == i ? 3 : 0))
                                .onTapGesture { store.accentIndex = i }
                                .accessibilityLabel(MirrorStore.accents[i].name)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    Text("⚠️ شغّل الفيديو بس وأنت واقف.\nتطبيقات الفيديو المحمية (مثل نتفلكس) تظهر سوداء، وهذا من النظام نفسه.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("مرآتي")
        }
        .tint(accent)
        .environment(\.layoutDirection, .rightToLeft)
    }

    private var qualityNote: String {
        switch store.quality {
        case .smooth: return "٦٠ إطار بالثانية، أخف على الجوال والسيارة."
        case .balanced: return "٦٠ إطار بالثانية بوضوح أعلى. الخيار المناسب لأغلب الناس."
        case .sharp: return "دقة 1080p بـ ٣٠ إطار بالثانية. أوضح صورة ممكنة."
        }
    }
}

/// زر البث الرسمي من النظام (RPSystemBroadcastPickerView).
struct BroadcastButton: UIViewRepresentable {
    var accent: UIColor

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 84, height: 84))
        picker.showsMicrophoneButton = false
        // نقرأ معرّف الإضافة من داخل التطبيق نفسه (يبقى صحيح حتى لو المثبّت غيّر المعرّفات)
        if let plugins = Bundle.main.builtInPlugInsURL,
           let items = try? FileManager.default.contentsOfDirectory(at: plugins, includingPropertiesForKeys: nil),
           let appex = items.first(where: { $0.pathExtension == "appex" }),
           let id = Bundle(url: appex)?.bundleIdentifier {
            picker.preferredExtension = id
        }
        style(picker)
        return picker
    }

    func updateUIView(_ picker: RPSystemBroadcastPickerView, context: Context) { style(picker) }

    private func style(_ picker: RPSystemBroadcastPickerView) {
        for case let button as UIButton in picker.subviews {
            button.imageView?.tintColor = accent
            button.setImage(UIImage(systemName: "record.circle",
                                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 46)), for: .normal)
            button.tintColor = accent
        }
    }
}
