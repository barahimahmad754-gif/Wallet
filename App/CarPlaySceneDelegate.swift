import UIKit
import CarPlay
import Combine

final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private var interfaceController: CPInterfaceController?
    private var carWindow: CPWindow?
    private var mapTemplate: CPMapTemplate?
    private var screen: CarScreenController?
    private var bag = Set<AnyCancellable>()
    private let store = MirrorStore.shared

    func templateApplicationScene(_ scene: CPTemplateApplicationScene,
                                  didConnect interfaceController: CPInterfaceController,
                                  to window: CPWindow) {
        self.interfaceController = interfaceController
        carWindow = window

        let screen = CarScreenController()
        self.screen = screen
        window.rootViewController = screen

        let template = CPMapTemplate()
        template.automaticallyHidesNavigationBar = true
        template.hidesButtonsWithNavigationBar = false
        mapTemplate = template
        interfaceController.setRootTemplate(template, animated: false, completion: nil)

        store.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in DispatchQueue.main.async { self?.refresh() } }
            .store(in: &bag)
        refresh()
        store.receiver.requestKeyframe()
    }

    func templateApplicationScene(_ scene: CPTemplateApplicationScene,
                                  didDisconnect interfaceController: CPInterfaceController,
                                  from window: CPWindow) {
        bag.removeAll()
        self.interfaceController = nil
        carWindow = nil
        mapTemplate = nil
        screen = nil
    }

    private func refresh() {
        screen?.update(store: store)
        store.receiver.renderer.paused = store.paused

        guard let template = mapTemplate else { return }
        let quality = CPBarButton(title: store.quality.title) { [weak self] _ in
            guard let self else { return }
            self.store.quality = self.store.quality.next
        }
        template.leadingNavigationBarButtons = [quality]

        guard store.showControls else {
            template.mapButtons = []
            return
        }
        let fill = CPMapButton { [weak self] _ in self?.store.fillScreen.toggle() }
        fill.image = symbol(store.fillScreen ? "arrow.down.right.and.arrow.up.left"
                                              : "arrow.up.left.and.arrow.down.right")
        let pause = CPMapButton { [weak self] _ in
            guard let self else { return }
            self.store.paused.toggle()
            if !self.store.paused { self.store.receiver.requestKeyframe() }
        }
        pause.image = symbol(store.paused ? "play.fill" : "pause.fill")
        let qualityButton = CPMapButton { [weak self] _ in
            guard let self else { return }
            self.store.quality = self.store.quality.next
        }
        qualityButton.image = symbol("sparkles")
        template.mapButtons = [pause, fill, qualityButton]
    }

    private func symbol(_ name: String) -> UIImage? {
        UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold))?
            .withTintColor(store.accent, renderingMode: .alwaysOriginal)
    }
}

/// شاشة السيارة: الفيديو + رسالة الانتظار + شارة الإيقاف.
final class CarScreenController: UIViewController {
    private let videoLayer = MirrorStore.shared.receiver.renderer.layer
    private let waiting = UIStackView()
    private let icon = UIImageView(image: UIImage(systemName: "iphone.radiowaves.left.and.right"))
    private let pausedBadge = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        view.layer.addSublayer(videoLayer)

        icon.contentMode = .scaleAspectFit
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 44, weight: .regular)
        let title = UILabel()
        title.text = "مرآتي"
        title.font = .boldSystemFont(ofSize: 24)
        title.textColor = .white
        let hint = UILabel()
        hint.text = "افتح التطبيق في الجوال واضغط «ابدأ البث»"
        hint.textColor = UIColor(white: 1, alpha: 0.7)
        hint.font = .systemFont(ofSize: 15)
        [icon, title, hint].forEach(waiting.addArrangedSubview)
        waiting.axis = .vertical
        waiting.alignment = .center
        waiting.spacing = 10
        waiting.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(waiting)

        pausedBadge.text = "  ⏸ متوقف مؤقتاً  "
        pausedBadge.textColor = .white
        pausedBadge.font = .boldSystemFont(ofSize: 15)
        pausedBadge.layer.cornerRadius = 12
        pausedBadge.clipsToBounds = true
        pausedBadge.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pausedBadge)

        NSLayoutConstraint.activate([
            waiting.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            waiting.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            pausedBadge.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            pausedBadge.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            pausedBadge.heightAnchor.constraint(equalToConstant: 30),
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.frame = view.bounds
        CATransaction.commit()
    }

    func update(store: MirrorStore) {
        loadViewIfNeeded()
        videoLayer.videoGravity = store.fillScreen ? .resizeAspectFill : .resizeAspect
        waiting.isHidden = store.connected
        icon.tintColor = store.accent
        pausedBadge.isHidden = !(store.paused && store.connected)
        pausedBadge.backgroundColor = store.accent.withAlphaComponent(0.85)
    }
}
